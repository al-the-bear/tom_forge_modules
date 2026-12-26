/// The Documents area's tabs as kit editors (D4 §2.2): every tab kind —
/// a section or document root, a Workspace file, a registered view, the
/// Settings page — is a [WebworkTabEditor] in the area layout's panes, and a
/// remembered tab that cannot be reopened without asking is a
/// [WebworkPlaceholderEditor] (D4 §2.7).
library;

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tom_forge_core/tom_forge_core.dart' show FileHandlingResult;
import 'package:tom_forge_kit/editor_state.dart';
import 'package:tom_forge_kit/tom_forge_kit.dart';

import '../content/attachment.dart' show webworkUiScope;
import '../controller/workspace_controller.dart';
import '../lifecycle/open_flow.dart' show runWebworkOpen;
import '../shell/app_state.dart';
import '../shell/panels/settings_panel.dart';
import '../shell/section_editor_grade.dart';

/// The URI a tab is kept and reopened by: `webwork:/section?document=…&
/// section=…`, `webwork:/file?root=…&path=…`, `webwork:/view?id=…&root=…&
/// path=…`, `webwork:/settings`.
Uri webworkTabUri(WebworkPaneTab tab) => switch (tab) {
  WebworkTab() => Uri(
    scheme: 'webwork',
    path: '/section',
    queryParameters: {
      'document': tab.documentLocator,
      'section': tab.sectionId,
    },
  ),
  WebworkFileTab() => Uri(
    scheme: 'webwork',
    path: '/file',
    queryParameters: {'root': tab.root, 'path': tab.path},
  ),
  WebworkViewTab() => Uri(
    scheme: 'webwork',
    path: '/view',
    queryParameters: {'id': tab.viewId, 'root': tab.root, 'path': tab.path},
  ),
  WebworkSettingsTab() => Uri(scheme: 'webwork', path: '/settings'),
};

/// The tab [uri] names, or null for a URI that is no tab's.
WebworkPaneTab? webworkTabOf(Uri uri) {
  if (uri.scheme != 'webwork') return null;
  final q = uri.queryParameters;
  return switch (uri.path) {
    '/section' when q['document'] != null && q['section'] != null => WebworkTab(
      documentLocator: q['document']!,
      sectionId: q['section']!,
    ),
    '/file' when q['root'] != null && q['path'] != null => WebworkFileTab(
      root: q['root']!,
      path: q['path']!,
    ),
    '/view' when q['id'] != null && q['root'] != null && q['path'] != null =>
      WebworkViewTab(viewId: q['id']!, root: q['root']!, path: q['path']!),
    '/settings' => WebworkSettingsTab(),
    _ => null,
  };
}

/// The history a tab's undo and redo act on (D2 §7, D36 §6.4): its
/// document's D2 stack, or a file's own through its Workspace host.
@immutable
class WebworkTabHistory {
  const WebworkTabHistory({
    required this.canUndo,
    required this.canRedo,
    required this.undo,
    required this.redo,
  });

  final bool Function() canUndo;
  final bool Function() canRedo;
  final void Function() undo;
  final void Function() redo;
}

/// One tab of the Documents area as a kit editor: [tab] says what it shows —
/// the section editor, a file's editor through the registered Workspace
/// host, a registered view, the Settings page — and the editor draws it as
/// the tab drew it. Its title and dirty mark are set by `WebworkTabs`,
/// which follows the documents and files they come from; its view mode is
/// the state it keeps with the layout.
class WebworkTabEditor extends ForgeEditor {
  WebworkTabEditor(this.tab);

  /// What the tab shows.
  final WebworkPaneTab tab;

  final ValueNotifier<String> _title = ValueNotifier('');
  final ValueNotifier<String?> _titleExtension = ValueNotifier(null);
  final ValueNotifier<bool> _dirty = ValueNotifier(false);
  final StreamController<void> _stateChanges =
      StreamController<void>.broadcast();

  /// What the kit's standard undo and redo (`forge.edit.undo`,
  /// `forge.edit.redo`) act on in this tab; set by `WebworkTabs`. Null:
  /// the tab has no history (a view, the Settings page).
  WebworkTabHistory? history;

  /// Says that what [stateSnapshot] answers may have changed (an edit, an
  /// undo, a save), so the action bar reads it again.
  void stateChanged() {
    if (!_stateChanges.isClosed) _stateChanges.add(null);
  }

  @override
  Set<String> get supportedActionIds => history == null
      ? const {}
      : const {
          StandardEditingActions.undoActionId,
          StandardEditingActions.redoActionId,
        };

  @override
  EditorStateSnapshot get stateSnapshot => EditorStateSnapshot(
    canUndo: history?.canUndo() ?? false,
    canRedo: history?.canRedo() ?? false,
  );

  @override
  Stream<void> get onStateChanged => _stateChanges.stream;

  /// Undo and redo through [history]; false when there is nothing to undo
  /// or redo, so the key goes on to whatever is above.
  @override
  bool executeAction(String actionId) {
    final history = this.history;
    if (history == null) return false;
    switch (actionId) {
      case StandardEditingActions.undoActionId when history.canUndo():
        history.undo();
        return true;
      case StandardEditingActions.redoActionId when history.canRedo():
        history.redo();
        return true;
      default:
        return false;
    }
  }

  /// Sets what the tab row shows for it.
  void describe({required String title, String? extension, bool? dirty}) {
    _title.value = title;
    _titleExtension.value = extension;
    if (dirty != null) _dirty.value = dirty;
  }

  @override
  Uri get uri => webworkTabUri(tab);

  @override
  ValueListenable<String> get title => _title;

  @override
  ValueListenable<String?> get titleExtension => _titleExtension;

  @override
  ValueListenable<bool> get isDirty => _dirty;

  /// Saving is the document's (or the file's), never the tab's.
  @override
  void markClean() {}

  @override
  IconData get icon => switch (tab) {
    WebworkTab() => Icons.article_outlined,
    WebworkFileTab() => Icons.insert_drive_file_outlined,
    WebworkViewTab() => Icons.dashboard_outlined,
    WebworkSettingsTab() => Icons.settings_outlined,
  };

  @override
  ForgeComponentSizeHints get sizeHints => const ForgeComponentSizeHints();

  @override
  FileHandlingResult canHandle(Uri uri) => webworkTabOf(uri) == null
      ? FileHandlingResult.reject
      : FileHandlingResult.accept;

  @override
  Widget buildMain(BuildContext context) => _TabBody(tab: tab);

  @override
  Widget buildCopy(BuildContext context) => _TabBody(tab: tab);

  /// The view mode when it is not the rendered default, and where the user
  /// is (D4 §4.3): the scroll offset and the selected block — positions,
  /// never content.
  @override
  Map<String, dynamic>? saveState() {
    final state = <String, dynamic>{
      if (tab.viewMode != WebworkViewMode.rendered) 'view': tab.viewMode.name,
      if (tab.scroll >= 1) 'scroll': tab.scroll.round(),
      'block': ?tab.selection,
    };
    return state.isEmpty ? null : state;
  }

  @override
  void restoreState(Map<String, dynamic> state) {
    final view = state['view'];
    for (final mode in WebworkViewMode.values) {
      if (mode.name == view) tab.viewMode = mode;
    }
    if (state['scroll'] case final num scroll when scroll > 0) {
      tab.scroll = scroll.toDouble();
    }
    if (state['block'] case final String block when block.isNotEmpty) {
      tab.selection = block;
    }
  }

  @override
  String toString() => 'WebworkTabEditor($uri)';
}

class _TabBody extends StatelessWidget {
  const _TabBody({required this.tab});

  final WebworkPaneTab tab;

  @override
  Widget build(BuildContext context) => WebworkTabScrollKeeper(
    tab: tab,
    child: webworkPaneTabBody(context, WebworkAppState.of(context), tab),
  );
}

/// Keeps how far [tab]'s body is scrolled (D4 §4.3): the body's own vertical
/// scrolling — the first scrollable [child] holds — is recorded when a
/// scroll ends, and a tab that comes back with an offset is scrolled there
/// once its content is long enough, unless the user scrolled first.
class WebworkTabScrollKeeper extends StatefulWidget {
  const WebworkTabScrollKeeper({
    super.key,
    required this.tab,
    required this.child,
  });

  final WebworkPaneTab tab;
  final Widget child;

  @override
  State<WebworkTabScrollKeeper> createState() => _WebworkTabScrollKeeperState();
}

class _WebworkTabScrollKeeperState extends State<WebworkTabScrollKeeper> {
  /// Whether the remembered offset was reached, or given up on.
  bool _settled = false;
  bool _restoring = false;

  static bool _isBody(ScrollMetrics metrics, int depth) =>
      depth == 0 && metrics.axis == Axis.vertical;

  bool _onMetrics(ScrollMetricsNotification notification) {
    if (_settled || !_isBody(notification.metrics, notification.depth)) {
      return false;
    }
    final target = widget.tab.scroll;
    if (target < 1) {
      _settled = true;
      return false;
    }
    final metrics = notification.metrics;
    // The content may still be laying out: go as far as it reaches now, and
    // on until the offset is reached.
    final reach = target.clamp(
      metrics.minScrollExtent,
      metrics.maxScrollExtent,
    );
    if (metrics.maxScrollExtent >= target) _settled = true;
    if ((metrics.pixels - reach).abs() < 1) return false;
    final position = Scrollable.maybeOf(notification.context)?.position;
    if (position == null) return false;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !position.hasPixels) return;
      _restoring = true;
      position.jumpTo(reach);
      _restoring = false;
    });
    return false;
  }

  bool _onScroll(ScrollNotification notification) {
    if (!_isBody(notification.metrics, notification.depth)) return false;
    // The user scrolled before the offset came back: theirs wins.
    if (notification is UserScrollNotification) _settled = true;
    if (notification is ScrollEndNotification && !_restoring) {
      if (!_settled && widget.tab.scroll >= 1) return false;
      WebworkAppState.of(context).tabs
          .setPlace(widget.tab, scroll: notification.metrics.pixels);
    }
    return false;
  }

  @override
  Widget build(BuildContext context) =>
      NotificationListener<ScrollMetricsNotification>(
        onNotification: _onMetrics,
        child: NotificationListener<ScrollNotification>(
          onNotification: _onScroll,
          child: widget.child,
        ),
      );
}

/// The body of a tab: a section's editor, a file's editor (D36 §5.3, through
/// the registered Workspace host), a registered view (§11) or the Settings
/// page (D4 §5). The desktop's panes and the phone draw a tab through this
/// one switch.
Widget webworkPaneTabBody(
  BuildContext context,
  WebworkAppState app,
  WebworkPaneTab item,
) {
  final textScope = ForgeTextScope(webworkUiScope());
  return switch (item) {
    // Graded by its editor (`editors.<type>Editor`): read-only below `full`,
    // the not-permitted text at `none`.
    WebworkTab() => WebworkGradedSectionEditor(
      tab: item,
      onViewMode: (mode) =>
          WebworkAppState.of(context).tabs.setViewMode(item, mode),
    ),
    WebworkFileTab() =>
      app.workspaceHost?.buildFileTab(context, item) ??
          Center(child: Text(textScope.text('tabs.noWorkspaceText.label'))),
    WebworkViewTab() =>
      app.paneViews[item.viewId]?.build(context, item) ??
          Center(child: Text(textScope.text('tabs.noViewText.label'))),
    WebworkSettingsTab() => const WebworkSettingsPanel(),
  };
}

/// A remembered tab a start could not reopen without asking (D4 §2.7: a
/// restore never prompts): it says why, and offers to locate the document
/// (the open flow, which asks as every open does) or to close the tab. A tab
/// of an encrypted document whose key this device does not hold is [locked]
/// (D4 §4.3): it offers to enter the key, and opens once it is entered.
class WebworkPlaceholderEditor extends ForgeEditor {
  WebworkPlaceholderEditor({
    required this.uri,
    required this.reason,
    required this.headline,
    this.documentLocator,
    this.locked = false,
  });

  /// The document the tab is of, which *Enter key* opens; null for a tab
  /// that is not a document's.
  final String? documentLocator;

  /// Whether the document waits for its key: the tab shows it locked.
  final bool locked;

  /// The tab it stands for: reopening that URI later finds the editor.
  @override
  final Uri uri;

  /// Why it was not reopened, in the reader's words.
  final String reason;

  /// What the tab was (a section's id, a file's name).
  final String headline;

  @override
  late final ValueListenable<String> title = ValueNotifier(headline);

  @override
  ValueListenable<String?> get titleExtension => _none;
  static final ValueNotifier<String?> _none = ValueNotifier(null);

  @override
  ValueListenable<bool> get isDirty => _clean;
  static final ValueNotifier<bool> _clean = ValueNotifier(false);

  @override
  void markClean() {}

  @override
  IconData get icon => locked ? Icons.lock_outline : Icons.link_off_outlined;

  @override
  ForgeComponentSizeHints get sizeHints => const ForgeComponentSizeHints();

  @override
  FileHandlingResult canHandle(Uri uri) => FileHandlingResult.reject;

  @override
  Widget buildMain(BuildContext context) => _PlaceholderBody(editor: this);

  @override
  Widget buildCopy(BuildContext context) => _PlaceholderBody(editor: this);

  @override
  String toString() => 'WebworkPlaceholderEditor($uri)';
}

class _PlaceholderBody extends StatelessWidget {
  const _PlaceholderBody({required this.editor});

  final WebworkPlaceholderEditor editor;

  @override
  Widget build(BuildContext context) {
    final app = WebworkAppState.of(context);
    final textScope = ForgeTextScope(webworkUiScope());
    final locate = textScope.auth('tabs.locateButton');
    final close = textScope.auth('tabs.closeButton');
    final unlock = textScope.auth('tabs.unlockButton');
    final locator = editor.documentLocator;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (editor.locked) ...[
                const Icon(Icons.lock_outline, size: 32),
                const SizedBox(height: 8),
              ],
              Text(
                editor.locked
                    ? textScope.text(
                        'tabs.lockedMessage.text',
                        params: {'name': editor.headline},
                      )
                    : textScope.text(
                        'tabs.notReopenedMessage.text',
                        params: {'name': editor.headline},
                      ),
                key: const Key('webwork-placeholder-title'),
                style: Theme.of(context).textTheme.titleMedium,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              Text(editor.reason, textAlign: TextAlign.center),
              const SizedBox(height: 16),
              Wrap(
                spacing: 12,
                children: [
                  if (editor.locked && locator != null && unlock.isVisible)
                    FilledButton(
                      key: const Key('webwork-placeholder-unlock'),
                      onPressed: unlock.isInteractive
                          ? () => runWebworkOpen(
                              context,
                              pickLocator: (_) async => locator,
                              reveal: false,
                            )
                          : null,
                      child: Text(textScope.text('tabs.unlockButton.label')),
                    )
                  else if (locate.isVisible && app.actions != null)
                    FilledButton(
                      key: const Key('webwork-placeholder-locate'),
                      onPressed: locate.isInteractive
                          ? () => app.actions!.openDocument(context)
                          : null,
                      child: Text(textScope.text('tabs.locateButton.label')),
                    ),
                  if (close.isVisible)
                    OutlinedButton(
                      key: const Key('webwork-placeholder-close'),
                      onPressed: close.isInteractive
                          ? () => app.areaLayout.closeEditor(editor)
                          : null,
                      child: Text(textScope.text('tabs.closeButton.label')),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
