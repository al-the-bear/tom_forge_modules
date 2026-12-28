import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tom_editors_shared/tom_editors_shared.dart'
    show EditorCapabilities, EditorStateSnapshot, StandardEditingActions;
import 'package:tom_file_session/tom_file_session.dart' show TomDocumentStorage;
import 'package:tom_forge_core/tom_forge_core.dart' show FileHandlingResult;
import 'package:tom_forge_kit/tom_forge_kit.dart';
import 'package:tom_forge_shared_ui/tom_forge_shared_ui.dart' show ForgeGraded;
import 'package:tom_pdf_pdfjs/tom_pdf_pdfjs.dart';

import 'forge_pdfjs_host.dart';
import 'forge_pdfjs_platform.dart'
    if (dart.library.js_interop) 'forge_pdfjs_platform_web.dart';
import 'forge_pdfjs_trail.dart';

/// The pdf.js view as a Forge editor (choice `pdf.pdfjs`, under *Open
/// With*): `TomPdfJsView` in `full` mode (pdf.js's own viewer, DPEV-5),
/// switched to `components` or `integrated` from the tab's actions (*pdf.js
/// view: components / integrated / full*). Save, undo, redo and find go to
/// the view's controller; history and dirty are pdf.js's own.
///
/// While [authorizationReadOnly] is true (the user's authorization grades
/// the editor `read`) the controller holds the document read-only as the
/// host's request ([TomPdfJsController.setReadOnly]): the page takes no
/// annotation or form edit, save, undo and redo are refused, the tool bar's
/// tools, undo and redo (and pdf.js's own annotation tools in the full and
/// integrated modes) are greyed out with the view's own not-permitted
/// text and [capabilities] report it. Paging,
/// zooming, finding, selecting and copying text go on; unsaved changes stay
/// and are saved once the grade ends.
class ForgePdfJsEditor extends ForgeEditor implements ForgeFindTarget {
  /// An editor of [uri] over [host] in [mode]. [storage] is the storage
  /// hook ([TomPdfJsController.storage]). [channelForTesting] replaces the
  /// webview; [testBaseUri] keeps the controller offline (widget tests
  /// under a fake clock).
  ForgePdfJsEditor({
    required this.uri,
    required this.host,
    this.storage,
    TomPdfJsMode mode = defaultMode,
    this.server,
    this.channelForTesting,
    this.testBaseUri,
    this.onShowMain,
    ForgeTextScope? textScope,
  }) : textScope = textScope ?? ForgeTextScope() {
    _title = ValueNotifier(host.name);
    host.onHistoryChanged = _changed;
    _controller = ValueNotifier(_make(mode));
    authorizationReadOnly.addListener(_authorizationChanged);
    forgePdfJsTrail('pdf.js editor for ${host.name} (${mode.name})');
  }

  /// The grade changed: the document is held read-only or editable again.
  void _authorizationChanged() {
    if (_closed) return;
    forgePdfJsTrail(
      'pdf.js: authorization read-only ${authorizationReadOnly.value}',
    );
    _applyAuthorization(controller);
  }

  void _applyAuthorization(TomPdfJsController c) {
    final readOnly = authorizationReadOnly.value;
    if (readOnly == c.hostReadOnly) return;
    // The view words its own not-permitted text on what it disables.
    unawaited(c.setReadOnly(readOnly));
  }

  /// The mode a new tab opens in: `full`, pdf.js's own viewer, with the
  /// fewest slow frames of the three modes in the evaluation (DPEV-5).
  static const defaultMode = TomPdfJsMode.full;

  @override
  final Uri uri;

  /// The host.
  final ForgePdfJsHost host;

  /// The storage hook, or `null`: the host's file path.
  final TomDocumentStorage? storage;

  /// The scope the editor's texts and parts are read under: its module's
  /// (default: the scope it is constructed in).
  final ForgeTextScope textScope;

  /// The content server (default: the process's shared one; none in a
  /// browser).
  final ForgePdfJsServer? server;

  /// Replaces the webview in widget tests.
  final TomPdfJsChannel? channelForTesting;

  /// Keeps the controller offline in widget tests.
  final Uri? testBaseUri;

  /// Brings the main view forward (the split copy's button).
  final VoidCallback? onShowMain;

  late final ValueNotifier<String> _title;
  final _titleExtension = ValueNotifier<String?>(null);
  final _dirty = ValueNotifier(false);
  final _states = StreamController<void>.broadcast();
  late final ValueNotifier<TomPdfJsController> _controller;
  final _mainView = GlobalKey<TomPdfJsViewState>();
  bool _closed = false;

  /// The view's controller now (a mode switch makes a new one).
  TomPdfJsController get controller => _controller.value;

  /// The mode shown.
  TomPdfJsMode get mode => controller.mode;

  TomPdfJsController _make(TomPdfJsMode mode) {
    final base = testBaseUri;
    final content = base != null
        ? TomPdfJsOfflineContent(base)
        : forgePdfJsContent(server);
    final c = TomPdfJsController(
      host,
      // Where the generic viewer's pages cannot be served (a browser), only
      // the components page runs.
      mode: content.servesGenericPages ? mode : TomPdfJsMode.components,
      storage: storage,
      content: content,
    );
    // A new mode's controller starts under the grade as it stands.
    _applyAuthorization(c);
    c.addListener(_changed);
    return c;
  }

  final _findStatus = ValueNotifier(ForgeFindStatus.none);
  String _findQuery = '';
  bool _findCase = false;
  bool _findWord = false;

  void _changed() {
    if (_closed) return;
    _dirty.value = controller.isDirty;
    final count = controller.findCount;
    _findStatus.value = count == null || _findQuery.isEmpty
        ? ForgeFindStatus.none
        : ForgeFindStatus(current: count.current, total: count.total);
    // The mode is named when it is not the default one, and only where there
    // is a choice of modes.
    _titleExtension.value =
        controller.mode == defaultMode || !controller.content.servesGenericPages
        ? null
        : _modeTitle(controller.mode);
    if (!_states.isClosed) _states.add(null);
  }

  /// The tab title's extension naming [mode].
  String _modeTitle(TomPdfJsMode mode) => switch (mode) {
    TomPdfJsMode.components => textScope.text('modes.componentsModeText.label'),
    TomPdfJsMode.integrated => textScope.text('modes.integratedModeText.label'),
    TomPdfJsMode.full => textScope.text('modes.fullModeText.label'),
  };

  /// Shows the document in [next] mode. A document with unsaved changes is
  /// not switched (the page is loaded anew): answers false with a notice.
  bool setMode(TomPdfJsMode next) {
    if (next == mode) return true;
    if (!servesMode(next)) return false;
    if (controller.isDirty) {
      unawaited(
        host.api.notifications.showWarningText(
          textScope,
          ForgeText.id('modes.saveFirstMessage.text'),
        ),
      );
      return false;
    }
    forgePdfJsTrail('pdf.js view: ${mode.name} → ${next.name}');
    final old = controller;
    old.removeListener(_changed);
    final view = old.viewPosition;
    _controller.value = _make(next);
    // The new page goes where the old one stood.
    if (view != null) controller.restoreView(view);
    unawaited(old.close().then((_) => old.dispose()));
    _changed();
    return true;
  }

  /// Whether the editor's content can show [mode]: every mode on a desktop,
  /// only `components` where the generic viewer's pages cannot be served (a
  /// browser).
  bool servesMode(TomPdfJsMode mode) =>
      mode == TomPdfJsMode.components || controller.content.servesGenericPages;

  @override
  List<ForgeAction> get headerActions => [
    for (final (m, title, icon) in const [
      (
        TomPdfJsMode.components,
        ForgeText.id('actions.componentsViewAction.label'),
        Icons.view_compact_outlined,
      ),
      (
        TomPdfJsMode.integrated,
        ForgeText.id('actions.integratedViewAction.label'),
        Icons.view_sidebar_outlined,
      ),
      (
        TomPdfJsMode.full,
        ForgeText.id('actions.fullViewAction.label'),
        Icons.web_asset_outlined,
      ),
    ])
      ForgeAction(
        id: 'pdf.pdfjs.mode.${m.name}',
        title: title,
        textResolver: textScope,
        icon: icon,
        execute: (_) async => setMode(m),
        isEnabled: () => mode != m,
        isVisible: () => servesMode(m),
      ),
  ];

  @override
  ValueListenable<String> get title => _title;

  @override
  ValueListenable<String?> get titleExtension => _titleExtension;

  @override
  IconData get icon => Icons.picture_as_pdf;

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

  /// pdf.js keeps the modified state; the application never marks this
  /// editor clean.
  @override
  void markClean() {}

  @override
  bool replaceContent(String content) => false;

  @override
  Set<String> get supportedActionIds => const {
    StandardEditingActions.saveActionId,
    StandardEditingActions.undoActionId,
    StandardEditingActions.redoActionId,
  };

  @override
  bool isActionEnabled(String actionId) => switch (actionId) {
    StandardEditingActions.saveActionId =>
      controller.state == TomPdfJsState.open && !controller.isReadOnly,
    StandardEditingActions.undoActionId => controller.canUndo,
    StandardEditingActions.redoActionId => controller.canRedo,
    _ => false,
  };

  @override
  bool executeAction(String actionId) {
    if (!supportedActionIds.contains(actionId)) return false;
    forgePdfJsTrail('pdf.js: $actionId');
    try {
      switch (actionId) {
        case StandardEditingActions.saveActionId:
          unawaited(controller.save());
        case StandardEditingActions.undoActionId:
          unawaited(controller.undo());
        case StandardEditingActions.redoActionId:
          unawaited(controller.redo());
      }
      return true;
    } catch (e, s) {
      forgePdfJsReport(e, s, 'pdf.js: $actionId');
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
    isReadOnly: authorizationReadOnly.value || controller.isReadOnly,
  );

  @override
  EditorStateSnapshot get stateSnapshot => EditorStateSnapshot(
    hasContent: controller.state == TomPdfJsState.open,
    isEditable: !controller.isReadOnly,
    canUndo: controller.canUndo,
    canRedo: controller.canRedo,
    isTextMode: false,
  );

  @override
  Stream<void> get onStateChanged => _states.stream;

  // ------------------------------------------------------------------ find

  /// The application's find bar ([forgeFindActionId]), opened by Cmd+F in
  /// the page or the toolbar.
  void _openShellFind() {
    forgePdfJsTrail('pdf.js: find → the application\'s find bar');
    host.api.executeAction(forgeFindActionId);
  }

  @override
  void find(
    String query, {
    bool caseSensitive = false,
    bool wholeWord = false,
  }) {
    forgePdfJsTrail('pdf.js: find ${query.length} chars');
    _findQuery = query;
    _findCase = caseSensitive;
    _findWord = wholeWord;
    if (query.isEmpty) _findStatus.value = ForgeFindStatus.none;
    unawaited(
      controller.find(
        query,
        caseSensitive: caseSensitive,
        entireWord: wholeWord,
      ),
    );
  }

  void _again({required bool previous}) {
    if (_findQuery.isEmpty) return;
    unawaited(
      controller.find(
        _findQuery,
        caseSensitive: _findCase,
        entireWord: _findWord,
        again: true,
        previous: previous,
      ),
    );
  }

  @override
  void findNext() => _again(previous: false);

  @override
  void findPrevious() => _again(previous: true);

  @override
  void clearFind() => find('');

  @override
  ValueListenable<ForgeFindStatus> get findStatus => _findStatus;

  // ----------------------------------------------------------------- state

  /// The mode, the page and pdf.js's scale (`.forge/state/editors/`).
  @override
  Map<String, dynamic>? saveState() {
    final p = controller.viewPosition;
    return {'route': 'pdfjs', 'mode': mode.name, ...?p?.toJson()};
  }

  /// The kept mode first (a reopened tab shows the mode it was left in),
  /// then the page and scale.
  @override
  void restoreState(Map<String, dynamic> state) {
    final kept = TomPdfJsMode.values
        .where((m) => m.name == state['mode'])
        .firstOrNull;
    if (kept != null && kept != mode) {
      forgePdfJsTrail('pdf.js: restore ${kept.name} mode');
      setMode(kept);
    }
    final p = PdfJsViewPosition.fromJson(state);
    if (p == null) return;
    forgePdfJsTrail('pdf.js: restore $p');
    controller.restoreView(p);
  }

  @override
  Widget buildMain(BuildContext context) =>
      ValueListenableBuilder<TomPdfJsController>(
        valueListenable: _controller,
        builder: (context, controller, _) => TomPdfJsView(
          key: _mainView,
          controller: controller,
          channelForTesting: channelForTesting,
          onFind: _openShellFind,
        ),
      );

  /// A webview page cannot be shown twice: the copy says so.
  @override
  Widget buildCopy(BuildContext context) => Center(
    key: const ValueKey('forge-pdfjs-no-split'),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(textScope.text('split.noSplitText.label')),
        if (onShowMain != null)
          ForgeGraded(
            grade: textScope.auth('split.showMainButton'),
            child: TextButton(
              onPressed: onShowMain,
              child: Text(textScope.text('split.showMainButton.label')),
            ),
          ),
      ],
    ),
  );

  /// The file changed on disk? (Asked when the window regains focus.)
  Future<void> checkExternal() => controller.checkExternal();

  /// Ends the editor: the page, its content site and the webview go.
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    forgePdfJsTrail('pdf.js editor closed');
    final c = controller;
    c.removeListener(_changed);
    authorizationReadOnly.removeListener(_authorizationChanged);
    host.onHistoryChanged = null;
    await c.close();
    c.dispose();
    await _states.close();
  }
}
