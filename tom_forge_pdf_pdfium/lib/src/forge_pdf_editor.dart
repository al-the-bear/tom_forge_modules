import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:tom_editors_shared/tom_editors_shared.dart'
    show EditorCapabilities, EditorStateSnapshot, StandardEditingActions;
import 'package:tom_forge_core/tom_forge_core.dart' show FileHandlingResult;
import 'package:tom_forge_kit/tom_forge_kit.dart';
import 'package:tom_file_session/tom_file_session.dart' show TomDocumentStorage;
import 'package:tom_pdf_editor/tom_pdf_editor.dart';

import 'forge_pdf_host.dart';
import 'forge_pdf_trail.dart';

/// The PDFium editor as a Forge editor (choice `pdf.pdfium`, the default for
/// `.pdf`): `TomPdfEditor` over its controller, the application's save,
/// undo, redo, copy and find routed to the controller, the dirty marker the
/// controller's (the annotation history's saved marker). It is written
/// against the kit alone: any application that shows a [ForgeEditor] can
/// host it.
///
/// While [authorizationReadOnly] is true (the user's authorization grades
/// the editor `read`) the controller holds the document read-only as the
/// host's request ([TomPdfEditorController.setReadOnly]): annotations and
/// form fields take no edit, save, undo and redo are refused, the tool bar's
/// tools, colours, note editing, delete, undo and redo are greyed out with
/// the not-permitted tooltip ([forgeNotPermittedTooltip]) and [capabilities]
/// report it. Paging, zooming, finding, selecting and copying text go on;
/// unsaved edits stay and are saved once the grade ends.
class ForgePdfEditor extends ForgeEditor implements ForgeFindTarget {
  /// An editor of [uri] over [host]; it opens the document at once.
  /// [storage] is the storage hook ([TomPdfEditorController.storage]).
  ForgePdfEditor({
    required this.uri,
    required this.host,
    TomDocumentStorage? storage,
    this.decoder = decodeBgra,
  }) : controller = TomPdfEditorController(host, storage: storage) {
    _title = ValueNotifier(host.name);
    host.onHistoryChanged = _changed;
    controller.addListener(_changed);
    authorizationReadOnly.addListener(_authorizationChanged);
    _authorizationChanged();
    unawaited(controller.open());
    forgePdfiumTrail('pdfium editor for ${host.name}');
  }

  /// The grade changed: the document is held read-only or editable again.
  void _authorizationChanged() {
    if (_closed) return;
    final readOnly = authorizationReadOnly.value;
    if (readOnly == controller.hostReadOnly) return;
    forgePdfiumTrail('pdfium: authorization read-only $readOnly');
    unawaited(
      controller.setReadOnly(
        readOnly,
        tooltip: readOnly ? forgeNotPermittedTooltip() : null,
      ),
    );
  }

  @override
  final Uri uri;

  /// The host.
  final ForgePdfHost host;

  /// Decodes rendered pixels (a test gives its own).
  final PdfImageDecoder decoder;

  /// The controller.
  final TomPdfEditorController controller;

  late final ValueNotifier<String> _title;
  final _titleExtension = ValueNotifier<String?>(null);
  final _dirty = ValueNotifier(false);
  final _states = StreamController<void>.broadcast();
  bool _closed = false;

  final _findStatus = ValueNotifier(ForgeFindStatus.none);

  void _changed() {
    if (_closed) return;
    _dirty.value = controller.isDirty;
    final hits = controller.hits.length;
    _findStatus.value = ForgeFindStatus(
      current: hits == 0 ? 0 : controller.currentHit + 1,
      total: hits,
      searching: controller.searching,
    );
    if (!_states.isClosed) _states.add(null);
  }

  @override
  ValueListenable<String> get title => _title;

  @override
  ValueListenable<String?> get titleExtension => _titleExtension;

  @override
  IconData get icon => Icons.picture_as_pdf_outlined;

  @override
  ForgeComponentSizeHints get sizeHints => const ForgeComponentSizeHints(
    minSize: Size(240, 200),
    preferredSize: Size(800, 900),
  );

  @override
  FileHandlingResult canHandle(Uri uri) =>
      uri == this.uri ? FileHandlingResult.accept : FileHandlingResult.reject;

  @override
  ValueListenable<bool> get isDirty => _dirty;

  /// The controller keeps its own saved marker (it saves the file itself);
  /// the application never marks this editor clean.
  @override
  void markClean() {}

  /// A binary document cannot take a string: the application closes the
  /// editor and opens the file again (a new controller, an empty history).
  @override
  bool replaceContent(String content) => false;

  @override
  Set<String> get supportedActionIds => const {
    StandardEditingActions.saveActionId,
    StandardEditingActions.undoActionId,
    StandardEditingActions.redoActionId,
    StandardEditingActions.copyActionId,
  };

  @override
  bool isActionEnabled(String actionId) => switch (actionId) {
    StandardEditingActions.saveActionId =>
      controller.state == TomPdfEditorState.open && !controller.isReadOnly,
    StandardEditingActions.undoActionId => controller.canUndo,
    StandardEditingActions.redoActionId => controller.canRedo,
    StandardEditingActions.copyActionId =>
      controller.selection.isNotEmpty && controller.canCopy,
    _ => false,
  };

  @override
  bool executeAction(String actionId) {
    if (!supportedActionIds.contains(actionId)) return false;
    forgePdfiumTrail('pdfium: $actionId');
    try {
      switch (actionId) {
        case StandardEditingActions.saveActionId:
          unawaited(controller.save());
        case StandardEditingActions.undoActionId:
          unawaited(controller.undo());
        case StandardEditingActions.redoActionId:
          unawaited(controller.redo());
        case StandardEditingActions.copyActionId:
          unawaited(_copy());
      }
      return true;
    } catch (e, s) {
      forgePdfiumReport(e, s, 'pdfium: $actionId');
      return false;
    }
  }

  Future<void> _copy() async {
    final text = await controller.selectedText();
    if (text != null && text.isNotEmpty) {
      await Clipboard.setData(ClipboardData(text: text));
    }
  }

  @override
  EditorCapabilities get capabilities => EditorCapabilities(
    hasTextBuffer: false,
    supportsUndoRedo: true,
    supportsClipboard: true,
    supportsLineEditing: false,
    supportsSelection: true,
    isReadOnly: authorizationReadOnly.value || controller.isReadOnly,
  );

  @override
  EditorStateSnapshot get stateSnapshot => EditorStateSnapshot(
    hasSelection: controller.selection.isNotEmpty,
    hasContent: controller.state == TomPdfEditorState.open,
    isEditable: controller.canAnnotate,
    canUndo: controller.canUndo,
    canRedo: controller.canRedo,
    isTextMode: false,
  );

  @override
  Stream<void> get onStateChanged => _states.stream;

  // ------------------------------------------------------------------ find

  /// The application's find bar ([forgeFindActionId]), opened by Cmd+F
  /// inside the editor.
  void _openShellFind() {
    forgePdfiumTrail('pdfium: find → the application\'s find bar');
    host.api.executeAction(forgeFindActionId);
  }

  @override
  void find(
    String query, {
    bool caseSensitive = false,
    bool wholeWord = false,
  }) {
    forgePdfiumTrail('pdfium: find ${query.length} chars');
    if (controller.hasTextLayer == false && query.isNotEmpty) {
      controller.showFind(); // says the PDF has no text layer
      return;
    }
    controller.find(query, matchCase: caseSensitive, wholeWord: wholeWord);
  }

  @override
  void findNext() => controller.nextHit();

  @override
  void findPrevious() => controller.previousHit();

  @override
  void clearFind() => controller.hideFind();

  @override
  ValueListenable<ForgeFindStatus> get findStatus => _findStatus;

  // ----------------------------------------------------------------- state

  /// The page, the offset into it and the zoom (`.forge/state/editors/`).
  @override
  Map<String, dynamic>? saveState() {
    final p = controller.viewPosition;
    return p == null ? null : {'route': 'pdfium', ...p.toJson()};
  }

  @override
  void restoreState(Map<String, dynamic> state) {
    final p = PdfViewPosition.fromJson(state);
    if (p == null) return;
    forgePdfiumTrail('pdfium: restore $p');
    controller.restoreView(p);
  }

  @override
  Widget buildMain(BuildContext context) => TomPdfEditor(
    controller: controller,
    decoder: decoder,
    onFind: _openShellFind,
  );

  /// A second view of the same document and history, with its own viewport.
  @override
  Widget buildCopy(BuildContext context) => TomPdfEditor(
    controller: controller,
    decoder: decoder,
    onFind: _openShellFind,
    showPageList: false,
  );

  /// The file changed on disk? (Asked when the window regains focus.)
  Future<void> checkExternal() => controller.checkExternal();

  /// Ends the editor: the document and the engine share are given up.
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    forgePdfiumTrail('pdfium editor closed');
    controller.removeListener(_changed);
    authorizationReadOnly.removeListener(_authorizationChanged);
    host.onHistoryChanged = null;
    controller.dispose();
    await _states.close();
  }
}
