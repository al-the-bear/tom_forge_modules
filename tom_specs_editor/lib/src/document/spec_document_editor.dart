import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tom_editors_shared/tom_editors_shared.dart'
    show EditorCapabilities, EditorStateSnapshot, StandardEditingActions;
import 'package:tom_forge_core/tom_forge_core.dart';
import 'package:tom_forge_kit/tom_forge_kit.dart';
import 'package:tom_specs_document_editor/tom_specs_document_editor.dart';

/// The model-driven document editor (`tom_specs_editor_specification.md` §13).
///
/// Walks the [SpecModel] class graph for the active root and renders each
/// `SpecField` by kind, backed by the shared [SpecDocumentController] so the
/// human UI and the agent tools (`tom_specs_editor_specification.md` §8) edit
/// one document. The body is a compact, variable-height tree
/// (`tom_specs_editor_specification.md` §13.1): empty nodes/subtrees collapse
/// to a single clickable chip that inline-expands the editor in place;
/// non-empty nodes render expanded; lists carry add/remove.
///
/// The active root is driven by the `tom_specs_editor_specification.md` §14
/// root navigator through the shared [SpecDocumentController] (step 20): the
/// editor projects the *same* document through whichever root is selected (the
/// Solution Blueprint master by default), so switching roots re-renders
/// consistently without copying data. An optional fixed [rootType] override
/// pins a single projection (used by focused tests).
class SpecDocumentEditor extends ForgeEditor {
  SpecDocumentEditor({
    required this.controller,
    this.rootType,
    String title = 'Document',
    Uri? uri,
    this.markdownLoader,
    this.documentFolder,
    this.readableBase,
  }) : _title = ValueNotifier<String>(title),
       _titleExtension = ValueNotifier<String?>(null),
       _isDirty = ValueNotifier<bool>(controller.isDirty),
       uri = uri ?? Uri(scheme: 'specs', host: 'docspecs', path: '/document') {
    controller.addListener(_onControllerChanged);
    authorizationReadOnly.addListener(_syncReadOnly);
    _syncReadOnly();
  }

  /// The user's authorization grade reaches the document: while
  /// [authorizationReadOnly] is true the shared controller takes no edit —
  /// from the tree, its own changing actions or an agent's tools — and the
  /// tree shows its fields read-only and its changing controls under the
  /// not-permitted tooltip (`ui_authorization.md` section 3; Forge's page,
  /// "Read-only editors").
  void _syncReadOnly() {
    controller.readOnly.value = authorizationReadOnly.value;
    if (!_stateChanges.isClosed) _stateChanges.add(null);
  }

  /// The shared document controller (also driven by the agent tools).
  final SpecDocumentController controller;

  /// The root type/section id to render; null selects the model's first root.
  final String? rootType;

  final ValueNotifier<String> _title;
  final ValueNotifier<String?> _titleExtension;
  final ValueNotifier<bool> _isDirty;

  /// Fires on every controller change so the shell rebuilds the action bar's
  /// undo/redo enablement against the latest [stateSnapshot] (OE-11).
  final StreamController<void> _stateChanges =
      StreamController<void>.broadcast();

  void _onControllerChanged() {
    _isDirty.value = controller.isDirty;
    if (!_stateChanges.isClosed) _stateChanges.add(null);
  }

  @override
  final Uri uri;

  @override
  IconData get icon => Icons.article_outlined;

  @override
  ValueListenable<String> get title => _title;

  @override
  ValueListenable<String?> get titleExtension => _titleExtension;

  @override
  ValueListenable<bool> get isDirty => _isDirty;

  @override
  ForgeComponentSizeHints get sizeHints => const ForgeComponentSizeHints();

  /// The document as it is now is the saved state: moves the controller's
  /// save point, which [isDirty] follows.
  @override
  void markClean() => controller.save();

  // The document editor is a fixed split, not a file-routing target.
  @override
  FileHandlingResult canHandle(Uri uri) => FileHandlingResult.reject;

  @override
  Widget buildMain(BuildContext context) => SpecDocumentPane(
    controller: controller,
    rootType: rootType,
    readOnlyTooltip: forgeNotPermittedTooltip(),
    markdownLoader: markdownLoader,
    documentFolder: documentFolder,
    readableBase: readableBase,
  );

  /// Reads an external Markdown document a link of the specification names,
  /// shown in the MD Browser component in a window of its own
  /// (`tom_specs_editor_specification.md` §23.6); null leaves such links.
  final Future<String> Function(String path)? markdownLoader;

  /// The folder of the document's file, external links are resolved
  /// against.
  final String? documentFolder;

  /// Reads the document at a stripped rendition's commit, for the Markdown
  /// import's three-way merge back (`tom_specs_editor_specification.md`
  /// §15.2); null when the document has no file in a git repository.
  final SpecReadableBaseLoader? readableBase;

  @override
  Widget buildCopy(BuildContext context) => buildMain(context);

  // ── EditorActionProvider: shell global undo/redo
  // ── (`tom_specs_editor_specification.md` §10, OE-11) ───────────────────────
  //
  // The shell routes the standard `forge.edit.undo`/`forge.edit.redo` actions
  // to the *active editor* (`DefaultShellApi.executeAction`), and derives their
  // enablement from this editor's [stateSnapshot]. Wiring those to the shared
  // controller's own [DefaultUndoManager] makes the shell's global undo button,
  // menu, and shortcut reflect and drive the document's snapshot stack — the
  // single authority; the shell's own undo manager holds no text edits.

  @override
  Set<String> get supportedActionIds => const {
    StandardEditingActions.undoActionId,
    StandardEditingActions.redoActionId,
  };

  @override
  EditorCapabilities get capabilities => EditorCapabilities(
    hasTextBuffer: false,
    supportsUndoRedo: true,
    supportsClipboard: false,
    supportsLineEditing: false,
    supportsSelection: false,
    isReadOnly: authorizationReadOnly.value,
  );

  /// Undo and redo change the document: refused while
  /// [authorizationReadOnly] is set, as the host refuses them too.
  @override
  bool isActionEnabled(String actionId) {
    if (authorizationReadOnly.value) return false;
    return super.isActionEnabled(actionId);
  }

  @override
  EditorStateSnapshot get stateSnapshot => EditorStateSnapshot(
    // A model-driven tree, not a text buffer: line-editing actions stay
    // disabled (isTextMode false); only undo/redo enablement is live.
    isTextMode: false,
    canUndo: controller.canUndo,
    canRedo: controller.canRedo,
  );

  @override
  bool executeAction(String actionId) {
    if (authorizationReadOnly.value) return false;
    switch (actionId) {
      case StandardEditingActions.undoActionId:
        unawaited(controller.undo());
        return true;
      case StandardEditingActions.redoActionId:
        unawaited(controller.redo());
        return true;
      default:
        return false;
    }
  }

  @override
  Stream<void> get onStateChanged => _stateChanges.stream;
}

/// The document controller wired into the Forge shell: its undo and redo are
/// the shell's (`tom_specs_editor_specification.md` §10, §4.5). The
/// controller's own undo stack is the single authority; the shell's undo and
/// redo actions dispatch to it.
extension SpecDocumentShellIntegration on SpecDocumentController {
  /// Registers [undo] and [redo] with [integration].
  void attachIntegration(ShellEditorIntegration integration) {
    integration.registerAction(
      StandardEditingActions.undoActionId,
      undo,
      isEnabled: () => canUndo,
    );
    integration.registerAction(
      StandardEditingActions.redoActionId,
      redo,
      isEnabled: () => canRedo,
    );
  }
}
