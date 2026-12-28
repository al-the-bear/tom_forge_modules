import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tom_editors_shared/tom_editors_shared.dart'
    show EditorCapabilities, EditorStateSnapshot, StandardEditingActions;
import 'package:tom_file_session/tom_file_session.dart' show TomDocumentStorage;
import 'package:tom_forge_core/tom_forge_core.dart' show FileHandlingResult;
import 'package:tom_forge_kit/tom_forge_kit.dart';
import 'package:tom_forge_shared_ui/tom_forge_shared_ui.dart' show ForgeGraded;
import 'package:tom_office_zetaoffice/tom_office_zetaoffice.dart'
    if (dart.library.js_interop) 'package:tom_office_zetaoffice/web.dart';

import 'forge_zetaoffice_host.dart';
import 'forge_zetaoffice_kind.dart';
import 'forge_zetaoffice_trail.dart';

/// ZetaOffice in the webview as a Forge editor (choice `office.zetaoffice`,
/// the comparison route): `TomZetaOfficeView` over its controller — the
/// download prompt before the files are cached, ZetaOffice's full interface.
/// Save, undo, redo and dirty go through the office editor's host contract
/// (`TomOfficeEditorHost`), as the LibreOfficeKit adapter's do; ZetaOffice
/// runs in one tab at a time.
///
/// While [authorizationReadOnly] is true (the user's authorization grades
/// the editor `read`) the document is shown read-only in ZetaOffice
/// ([TomZetaOfficeController.setReadOnly]): LibreOffice refuses every edit
/// and greys out its editing commands, without *Edit Document*; save, undo
/// and redo are refused here too, and the host greys them out under the
/// not-permitted tooltip. Selecting, copying, finding, scrolling and zooming
/// keep working. A document with unsaved changes is loaded read-only with
/// them and saved once the grade ends.
class ForgeZetaOfficeEditor extends ForgeEditor {
  /// An editor of [uri] over [host], with ZetaOffice's cached [files],
  /// served by [serving]; [storage] is the storage hook
  /// ([TomZetaOfficeController.storage]); [fileDownload] offers the file's
  /// download when ZetaOffice fails (a browser). [channelForTesting]
  /// replaces the webview.
  ForgeZetaOfficeEditor({
    required this.uri,
    required this.host,
    required this.kind,
    required TomZetaOfficeFiles files,
    required TomZetaOfficeServing serving,
    TomDocumentStorage? storage,
    Future<void> Function(String name, Uint8List bytes)? fileDownload,
    this.channelForTesting,
    this.onShowMain,
    ForgeTextScope? textScope,
  }) : textScope = textScope ?? ForgeTextScope(),
       controller = TomZetaOfficeController(
         host: host,
         storage: storage,
         files: files,
         serving: serving,
         fileDownload: fileDownload,
       ) {
    _title = ValueNotifier(host.name);
    host.onHistoryChanged = _changed;
    controller.addListener(_changed);
    authorizationReadOnly.addListener(_authorizationChanged);
    _authorizationChanged();
    unawaited(controller.prepare());
    forgeZetaOfficeTrail('zetaoffice editor for ${host.name} (${kind.name})');
  }

  @override
  final Uri uri;

  /// The host.
  final ForgeZetaOfficeHost host;

  /// The file's kind.
  final ForgeZetaOfficeKind kind;

  /// The controller.
  final TomZetaOfficeController controller;

  /// Replaces the webview in widget tests.
  final TomZetaOfficeChannel? channelForTesting;

  /// Brings the main view forward (the split copy's button).
  final VoidCallback? onShowMain;

  /// The scope the editor's texts and parts are read under: its module's
  /// (default: the scope it is constructed in).
  final ForgeTextScope textScope;

  late final ValueNotifier<String> _title;
  final _titleExtension = ValueNotifier<String?>('ZetaOffice');
  final _dirty = ValueNotifier(false);
  final _states = StreamController<void>.broadcast();
  bool _closed = false;

  void _changed() {
    if (_closed) return;
    _dirty.value = controller.isDirty;
    _titleExtension.value = controller.isReadOnly
        ? textScope.text('title.readOnlyText.label')
        : 'ZetaOffice';
    if (!_states.isClosed) _states.add(null);
  }

  /// The grade changed: the document is held read-only or editable again.
  void _authorizationChanged() {
    if (_closed) return;
    forgeZetaOfficeTrail(
      'zetaoffice: authorization read-only ${authorizationReadOnly.value}',
    );
    controller.setReadOnly(authorizationReadOnly.value);
    _changed();
  }

  bool get _readOnly => controller.isReadOnly;

  @override
  ValueListenable<String> get title => _title;

  @override
  ValueListenable<String?> get titleExtension => _titleExtension;

  @override
  IconData get icon => kind.icon;

  @override
  ForgeComponentSizeHints get sizeHints => const ForgeComponentSizeHints(
    minSize: Size(320, 240),
    preferredSize: Size(1000, 900),
  );

  @override
  FileHandlingResult canHandle(Uri uri) =>
      uri == this.uri ? FileHandlingResult.accept : FileHandlingResult.reject;

  @override
  ValueListenable<bool> get isDirty => _dirty;

  /// The controller keeps the dirty state (ZetaOffice's modified flag, and a
  /// failed save); the application never marks this editor clean.
  @override
  void markClean() {}

  /// A binary document cannot take a string: the application closes the
  /// editor and opens the file again.
  @override
  bool replaceContent(String content) => false;

  bool get _open => controller.state == TomZetaOfficeState.open;

  @override
  Set<String> get supportedActionIds => const {
    StandardEditingActions.saveActionId,
    StandardEditingActions.undoActionId,
    StandardEditingActions.redoActionId,
  };

  @override
  bool isActionEnabled(String actionId) => switch (actionId) {
    StandardEditingActions.saveActionId => _open && !_readOnly,
    StandardEditingActions.undoActionId =>
      _open && !_readOnly && controller.canUndo,
    StandardEditingActions.redoActionId =>
      _open && !_readOnly && controller.canRedo,
    _ => false,
  };

  @override
  bool executeAction(String actionId) {
    if (!supportedActionIds.contains(actionId)) return false;
    // Every action of this editor changes or saves the document.
    if (_readOnly) {
      forgeZetaOfficeTrail('zetaoffice: $actionId refused (read-only)');
      return false;
    }
    forgeZetaOfficeTrail('zetaoffice: $actionId');
    try {
      switch (actionId) {
        case StandardEditingActions.saveActionId:
          unawaited(
            controller.save().then(
              (outcome) =>
                  forgeZetaOfficeTrail('zetaoffice: save → ${outcome.name}'),
            ),
          );
        case StandardEditingActions.undoActionId:
          unawaited(controller.undo());
        case StandardEditingActions.redoActionId:
          unawaited(controller.redo());
      }
      return true;
    } catch (e, s) {
      forgeZetaOfficeReport(e, s, 'zetaoffice: $actionId');
      return false;
    }
  }

  @override
  EditorCapabilities get capabilities => EditorCapabilities(
    hasTextBuffer: false,
    supportsUndoRedo: true,
    supportsClipboard: false,
    supportsLineEditing: false,
    supportsSelection: false,
    isReadOnly: authorizationReadOnly.value || _readOnly,
  );

  @override
  EditorStateSnapshot get stateSnapshot => EditorStateSnapshot(
    hasSelection: false,
    hasContent: _open,
    isEditable: _open && !_readOnly,
    canUndo: !_readOnly && controller.canUndo,
    canRedo: !_readOnly && controller.canRedo,
    isTextMode: false,
  );

  @override
  Stream<void> get onStateChanged => _states.stream;

  @override
  Widget buildMain(BuildContext context) => TomZetaOfficeView(
    controller: controller,
    channelForTesting: channelForTesting,
  );

  /// A webview page cannot be shown twice: the copy says so.
  @override
  Widget buildCopy(BuildContext context) => Center(
    key: const ValueKey('forge-zetaoffice-no-split'),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(textScope.text('split.noSplitText.label')),
        const SizedBox(height: 12),
        if (onShowMain != null)
          ForgeGraded(
            grade: textScope.auth('split.showDocumentButton'),
            child: OutlinedButton(
              onPressed: onShowMain,
              child: Text(textScope.text('split.showDocumentButton.label')),
            ),
          ),
      ],
    ),
  );

  /// The file changed on disk? (Asked when the window regains focus.)
  Future<void> checkExternal() async {
    if (_open) await controller.checkExternal();
  }

  /// Ends the editor: the page and its local site are closed, and the
  /// ZetaOffice slot is free for another tab.
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    forgeZetaOfficeTrail('zetaoffice editor closed');
    authorizationReadOnly.removeListener(_authorizationChanged);
    controller.removeListener(_changed);
    host.onHistoryChanged = null;
    await controller.close();
    controller.dispose();
    await _states.close();
  }
}
