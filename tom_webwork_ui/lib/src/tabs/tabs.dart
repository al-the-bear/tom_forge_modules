/// The Documents area's tabs (D4 §2.2): kit editors in the area layout's
/// panes, opened, moved and closed through the layout's editor host. This is
/// the one place Webwork asks "which tab is in front" or "open this section
/// as a tab"; the open documents stay the workspace's.
library;

import 'package:flutter/foundation.dart';
import 'package:tom_area_layout/tom_area_layout.dart';
import 'package:tom_forge_kit/tom_forge_kit.dart' show ForgeEditor;
import 'package:tom_webwork_core/tom_webwork_core.dart' show WebworkDocument;

import '../controller/workspace_controller.dart';
import 'tab_editor.dart';

/// A read-only view of one Documents pane: its tabs, the one in front, its
/// share of the width.
@immutable
class WebworkPaneTabs {
  const WebworkPaneTabs({
    required this.tabs,
    required this.activeIndex,
    required this.weight,
  });

  final List<WebworkPaneTab> tabs;
  final int activeIndex;
  final double weight;

  /// The tab in front, whatever its kind.
  WebworkPaneTab? get activeItem =>
      activeIndex >= 0 && activeIndex < tabs.length ? tabs[activeIndex] : null;

  /// The tab in front when it is a section tab — what every section command
  /// (format, structure, AI, print) acts on.
  WebworkTab? get activeTab => switch (activeItem) {
    final WebworkTab tab => tab,
    _ => null,
  };

  /// The section tabs, in order.
  Iterable<WebworkTab> get sectionTabs => tabs.whereType<WebworkTab>();

  bool get isEmpty => tabs.isEmpty;
}

/// The Documents area's tabs over the area layout ([layout], area
/// [areaId]) and the open documents ([workspace]).
///
/// Every tab is a [WebworkTabEditor] (a placeholder, D4 §2.7, a
/// [WebworkPlaceholderEditor]). It follows the workspace: a document's tabs
/// go when it closes, move with it on Save as (same model, new locator), and
/// its root opens as a tab when the workspace is asked to show it
/// ([WebworkWorkspaceController.takeRevealRequests]).
class WebworkTabs extends ChangeNotifier {
  WebworkTabs({
    required this.layout,
    required this.workspace,
    this.areaId = 'documents',
  }) {
    layout.addListener(_layoutChanged);
    workspace.addListener(_workspaceChanged);
  }

  final TomAreaLayoutController layout;
  final WebworkWorkspaceController workspace;

  /// The area whose panes hold the tabs.
  final String areaId;

  /// Asked before a tab is closed from the tab row (D4 §4.5: the last tab of
  /// a dirty document asks; a file's host guards its own). Set by the shell,
  /// which has the context the questions need; null: tabs close unasked.
  Future<bool> Function(WebworkPaneTab tab)? closeGuard;

  /// Asked before a kit editor shown in a pane ([showKitEditor]) is closed
  /// from the tab row: an office editor with unsaved changes asks save,
  /// don't save or cancel. Set by the shell; null: it closes unasked.
  Future<bool> Function(ForgeEditor editor)? kitEditorCloseGuard;

  /// Told when a kit editor shown in a pane has left the panes (closed from
  /// its tab row, or taken out with [removeKitEditor]), so its owner closes
  /// it (Webforge: Forge's editor host, which ends the editor).
  void Function(ForgeEditor editor)? kitEditorClosed;

  /// The kit editors the panes show that are no Webwork tabs ([showKitEditor]).
  final Set<ForgeEditor> _kitEditors = {};

  /// The documents the section tabs were opened on, by editor: what finds a
  /// tab's document again after Save as moved it to a new locator.
  final Map<WebworkTabEditor, WebworkDocument> _models = {};

  /// The section tab of each document that was last in front, by locator.
  final Map<String, WebworkTab> _latest = {};

  /// Why a document a start remembered was not reopened, by locator: what
  /// its tabs' placeholders say (D4 §2.7). Cleared when it opens.
  final Map<String, String> notReopened = {};

  /// Whether a restore reopens the remembered documents: false while a
  /// start that chose Start fresh restores the layout (D4 §4.3).
  bool restoresDocuments = true;

  /// The documents among [notReopened] that wait only for their key: their
  /// tabs show locked until it is entered (D4 §4.3).
  final Set<String> lockedDocuments = {};

  bool _disposed = false;

  // ── Reading ──────────────────────────────────────────────────────────────

  /// The panes, left to right.
  List<WebworkPaneTabs> get panes => [
    for (final pane in layout.panesOf(areaId))
      WebworkPaneTabs(
        tabs: [for (final e in pane.editors) ?_tabOf(e)],
        activeIndex: _tabIndex(pane, pane.active),
        weight: pane.weight,
      ),
  ];

  /// The editors of the panes, left to right (placeholders included).
  List<List<ForgeEditor>> get editorPanes => [
    for (final pane in layout.panesOf(areaId)) List.of(pane.editors),
  ];

  int get activePaneIndex => layout.activePaneIndexOf(areaId);

  WebworkPaneTabs get activePane => panes[activePaneIndex];

  /// The editor in front of the active pane: a tab, or a restore's
  /// placeholder.
  ForgeEditor? get activeEditor => layout.activePaneOf(areaId)?.activeEditor;

  /// The kit editors the panes show that are no Webwork tabs — a host
  /// kit's office or PDF editor on a file section ([showKitEditor]).
  Iterable<ForgeEditor> get kitEditors => _kitEditors;

  /// The kit editor in front of the active pane when it is one of
  /// [kitEditors]; null for a tab or a placeholder.
  ForgeEditor? get activeKitEditor {
    final editor = activeEditor;
    return editor != null && _kitEditors.contains(editor) ? editor : null;
  }

  /// The tab in front of the active pane, whatever its kind.
  WebworkPaneTab? get activeItem =>
      _tabOf(layout.activePaneOf(areaId)?.activeEditor);

  /// The tab in front of the active pane when it is a section tab.
  WebworkTab? get activeTab => switch (activeItem) {
    final WebworkTab tab => tab,
    _ => null,
  };

  /// Every tab editor, in pane order.
  Iterable<WebworkTabEditor> get tabEditors => [
    for (final pane in layout.panesOf(areaId))
      ...pane.editors.whereType<WebworkTabEditor>(),
  ];

  /// Every section tab, in pane order.
  Iterable<WebworkTab> get sectionTabs =>
      tabEditors.map((e) => e.tab).whereType<WebworkTab>();

  /// The section tabs another host holds and draws with a [WebworkTabEditor]
  /// of its own — Tom Forge's section tab in its panel applications (D37
  /// §2.3) — which the area layout does not hold: their grade holds the
  /// document read-only as an open tab's does.
  Iterable<WebworkTab> get hostedTabs => _hosted;
  final Set<WebworkTab> _hosted = {};

  /// Tells the tabs that [tab] is shown by another host until [unhostTab].
  void hostTab(WebworkTab tab) {
    if (_hosted.add(tab) && !_disposed) notifyListeners();
  }

  /// [tab] is no longer shown by its host: its grade's hold goes.
  void unhostTab(WebworkTab tab) {
    if (_hosted.remove(tab) && !_disposed) notifyListeners();
  }

  /// The editor showing [tab], or null when it is not open.
  WebworkTabEditor? editorOf(WebworkPaneTab tab) {
    for (final editor in tabEditors) {
      if (identical(editor.tab, tab)) return editor;
    }
    return null;
  }

  /// Whether [tab] is open.
  bool isOpen(WebworkPaneTab tab) => editorOf(tab) != null;

  /// Where [tab] is: its pane and its index in that pane's tabs, or null.
  (int, int)? positionOf(WebworkPaneTab tab) {
    final all = panes;
    for (var p = 0; p < all.length; p++) {
      final i = all[p].tabs.indexOf(tab);
      if (i != -1) return (p, i);
    }
    return null;
  }

  /// The section tab of [locator] that was last in front and is still open,
  /// else its first open section tab, else null — what a host showing one
  /// document at a time draws for it (D12 §2.2).
  WebworkTab? latestTabFor(String locator) {
    final latest = _latest[locator];
    if (latest != null && latest.documentLocator == locator && isOpen(latest)) {
      return latest;
    }
    for (final tab in sectionTabs) {
      if (tab.documentLocator == locator) return tab;
    }
    return null;
  }

  // ── Opening ──────────────────────────────────────────────────────────────

  /// Opens [sectionId] of [locator] as a tab in [paneIndex] (default the
  /// active pane), revealing the tab already showing it there. [split] opens
  /// it in a new pane right of that one, [newPaneAt] in a new pane inserted
  /// at that index (a drop on a pane's edge); at four panes it opens in
  /// [paneIndex].
  WebworkTab openSection({
    required String locator,
    required String sectionId,
    int? paneIndex,
    bool split = false,
    int? newPaneAt,
  }) {
    final target = _targetPane(paneIndex, split: split, newPaneAt: newPaneAt);
    final existing = _inPane(
      target,
      (t) =>
          t is WebworkTab &&
          t.documentLocator == locator &&
          t.sectionId == sectionId,
    );
    if (existing != null) return _reveal(existing).tab as WebworkTab;
    final tab = WebworkTab(documentLocator: locator, sectionId: sectionId);
    _place(WebworkTabEditor(tab), target);
    return tab;
  }

  /// Opens the file [path] of [root] (D36 §3.3) in [paneIndex] (default the
  /// active pane), revealing the tab already showing it there — or, with
  /// [newTab], as a fresh tab beside the others.
  WebworkFileTab openFile({
    required String root,
    required String path,
    int? paneIndex,
    bool newTab = false,
  }) {
    final target = _targetPane(paneIndex);
    final wanted = WebworkFileTab(root: root, path: path);
    if (!newTab) {
      final existing = _inPane(
        target,
        (t) => t is WebworkFileTab && t.sameFile(wanted),
      );
      if (existing != null) return _reveal(existing).tab as WebworkFileTab;
    }
    _place(WebworkTabEditor(wanted), target);
    return wanted;
  }

  /// Opens the registered view [viewId] over the folder [path] of [root]
  /// (D36 §11), revealing the tab already showing it in the target pane.
  WebworkViewTab openView({
    required String viewId,
    required String root,
    required String path,
    int? paneIndex,
  }) {
    final target = _targetPane(paneIndex);
    final wanted = WebworkViewTab(viewId: viewId, root: root, path: path);
    final existing = _inPane(
      target,
      (t) => t is WebworkViewTab && t.sameView(wanted),
    );
    if (existing != null) return _reveal(existing).tab as WebworkViewTab;
    _place(WebworkTabEditor(wanted), target);
    return wanted;
  }

  /// The editor for [tab], described and followed like one this opened, for
  /// the layout to place (a restore reopening a remembered tab).
  WebworkTabEditor adopt(WebworkPaneTab tab) {
    final editor = WebworkTabEditor(tab);
    _track(editor);
    return editor;
  }

  /// The layout's question before a tab closes from its tab row: a tab is
  /// asked through [closeGuard], a kit editor through [kitEditorCloseGuard],
  /// a placeholder closes unasked.
  Future<bool> confirmClose(ForgeEditor editor) async {
    if (_kitEditors.contains(editor)) {
      return await kitEditorCloseGuard?.call(editor) ?? true;
    }
    final ask = closeGuard;
    if (editor is! WebworkTabEditor || ask == null) return true;
    return ask(editor.tab);
  }

  // ── Changing ─────────────────────────────────────────────────────────────

  /// Shows [editor], a kit editor that is no Webwork tab — a host kit's
  /// office or PDF editor on a file section (Webforge: Forge's LibreOfficeKit
  /// editor) — in front of pane [paneIndex] (the active one when null), so
  /// the user stays in Webwork. One the panes show already comes to the
  /// front where it is.
  void showKitEditor(ForgeEditor editor, {int? paneIndex}) {
    if (_kitEditors.contains(editor) && _paneOf(editor) != null) {
      _showArea();
      layout.bringToFront(editor);
      return;
    }
    _kitEditors.add(editor);
    _place(editor, _targetPane(paneIndex));
    layout.bringToFront(editor);
  }

  /// Takes [editor], a kit editor [showKitEditor] placed, out of the panes
  /// at once, unasked (its owner closed it); [kitEditorClosed] is not told.
  void removeKitEditor(ForgeEditor editor) {
    if (!_kitEditors.remove(editor)) return;
    if (_paneOf(editor) != null) layout.removeEditor(editor);
  }

  int? _paneOf(ForgeEditor editor) {
    final panes = layout.panesOf(areaId);
    for (var p = 0; p < panes.length; p++) {
      if (panes[p].editors.contains(editor)) return p;
    }
    return null;
  }

  /// Puts [tab] in front of its pane and makes that pane active; false when
  /// it is not open.
  bool activateTab(WebworkPaneTab tab) {
    final editor = editorOf(tab);
    if (editor == null) return false;
    _reveal(editor);
    return true;
  }

  /// Puts tab [tabIndex] of pane [paneIndex] in front.
  void setActiveTab(int paneIndex, int tabIndex) {
    final tabs = panes;
    if (paneIndex < 0 || paneIndex >= tabs.length) return;
    final pane = tabs[paneIndex];
    if (tabIndex < 0 || tabIndex >= pane.tabs.length) return;
    activateTab(pane.tabs[tabIndex]);
  }

  /// Makes pane [paneIndex] the active one.
  void setActivePane(int paneIndex) {
    _showArea();
    layout.activatePane(paneIndex);
  }

  /// Closes [tab] as the tab row's close button does: asked through
  /// [closeGuard] first. Answers whether it closed.
  Future<bool> close(WebworkPaneTab tab) async {
    final editor = editorOf(tab);
    if (editor == null) return false;
    return layout.closeEditor(editor);
  }

  /// Takes [tab] out at once, unasked — for a caller that has settled its
  /// unsaved work already (the close flow after its question, a test).
  void remove(WebworkPaneTab tab) {
    final editor = editorOf(tab);
    if (editor != null) _remove(editor);
  }

  /// Moves [tab] to pane [toPaneIndex] at [toTabIndex] (the end when null).
  void moveTab(
    WebworkPaneTab tab, {
    required int toPaneIndex,
    int? toTabIndex,
  }) {
    final editor = editorOf(tab);
    if (editor == null) return;
    final index = toTabIndex == null
        ? null
        : _editorIndex(toPaneIndex, toTabIndex);
    layout.moveEditor(
      editor,
      areaId: areaId,
      paneIndex: toPaneIndex,
      index: index,
    );
  }

  /// Moves [tab] into a new pane beside pane [paneIndex] (left of it when
  /// [before]): a tab dropped on a pane's edge. A pane's only tab dropped on
  /// its own pane's edge stays where it is. False at four panes.
  bool moveTabToNewPane(
    WebworkPaneTab tab, {
    required int paneIndex,
    bool before = false,
  }) {
    final editor = editorOf(tab);
    if (editor == null) return false;
    final from = layout.placementOf(editor)?.pane;
    if (from == paneIndex &&
        layout.panesOf(areaId)[from!].editors.length == 1) {
      return true;
    }
    return layout.split(
      paneIndex,
      areaId: areaId,
      editor: editor,
      before: before,
    );
  }

  /// A new, empty pane right of [sourcePaneIndex] (default the active pane);
  /// its index, or -1 at four panes.
  int splitRight({int? sourcePaneIndex}) {
    final source = sourcePaneIndex ?? activePaneIndex;
    if (!layout.split(source, areaId: areaId)) return -1;
    return layout.activePaneIndexOf(areaId);
  }

  /// Moves the separator in front of pane [paneIndex] by [delta] pixels in a
  /// middle panel [width] wide.
  void resizePanes(int paneIndex, double delta, double width) =>
      layout.resizePanes(paneIndex, delta, width);

  /// Sets [tab]'s view mode (D4 §2.2), kept with the layout.
  void setViewMode(WebworkPaneTab tab, WebworkViewMode mode) {
    final changed = tab.viewMode != mode;
    tab.viewMode = mode;
    final editor = editorOf(tab);
    // The editor's saved state changed: the layout writes it again.
    if (changed && editor != null) layout.editorStateChanged(editor);
    // Notified either way: the shell's surfaces read the tab again.
    notifyListeners();
  }

  /// D4 §4.3: where the user is in [tab] — how far its body is scrolled and
  /// the block the selection is in — kept with the layout like the view
  /// mode, and written as it is: once per gesture, since a scroll is
  /// recorded when it ends and a selection when the user puts it somewhere.
  /// A selection that goes away (a click elsewhere, the body closing) keeps
  /// the block it was last in.
  void setPlace(WebworkPaneTab tab, {double? scroll, String? selection}) {
    var changed = false;
    if (scroll != null && (tab.scroll - scroll).abs() >= 1) {
      tab.scroll = scroll < 0 ? 0 : scroll;
      changed = true;
    }
    if (selection != null && tab.selection != selection) {
      tab.selection = selection;
      changed = true;
    }
    if (!changed || _disposed) return;
    final editor = editorOf(tab);
    if (editor != null) layout.editorStateChanged(editor);
  }

  /// D4 §5's Reset pane layout: one pane holding every tab once, the phone
  /// overlay cluster back to its corner. Nothing closes.
  void resetLayout() {
    // Everything that writes the layout runs first: the layout's own reset
    // is the last write, removing the stored layout.
    workspace
      ..setOverlayCorner(WebworkOverlayCorner.bottomRight)
      ..setOverlayArrangement(WebworkOverlayArrangement.column);
    final front = layout.activePaneOf(areaId)?.activeEditor;
    final kept = <Uri, ForgeEditor>{};
    for (final editor in [
      for (final pane in layout.panesOf(areaId)) ...pane.editors,
    ]) {
      final first = kept.putIfAbsent(editor.uri, () => editor);
      if (identical(first, editor)) continue;
      // A tab shown twice keeps its first; the front one stays in front.
      if (identical(editor, front)) layout.bringToFront(first);
      layout.removeEditor(editor);
    }
    layout.resetLayout();
  }

  // ── Internals ────────────────────────────────────────────────────────────

  static WebworkPaneTab? _tabOf(ForgeEditor? editor) => switch (editor) {
    final WebworkTabEditor e => e.tab,
    _ => null,
  };

  /// The index among a pane's tabs of the editor at [editorIndex]
  /// (placeholders are no tabs).
  static int _tabIndex(TomAreaPane pane, int editorIndex) {
    var tabs = 0;
    for (var i = 0; i < pane.editors.length; i++) {
      if (i == editorIndex) {
        return pane.editors[i] is WebworkTabEditor ? tabs : -1;
      }
      if (pane.editors[i] is WebworkTabEditor) tabs++;
    }
    return -1;
  }

  /// The editor index of tab [tabIndex] of pane [paneIndex].
  int _editorIndex(int paneIndex, int tabIndex) {
    final all = layout.panesOf(areaId);
    if (paneIndex < 0 || paneIndex >= all.length) return tabIndex;
    final editors = all[paneIndex].editors;
    var tabs = 0;
    for (var i = 0; i < editors.length; i++) {
      if (editors[i] is! WebworkTabEditor) continue;
      if (tabs == tabIndex) return i;
      tabs++;
    }
    return editors.length;
  }

  int _targetPane(int? paneIndex, {bool split = false, int? newPaneAt}) {
    final count = layout.panesOf(areaId).length;
    var target = (paneIndex ?? activePaneIndex).clamp(0, count - 1);
    if (newPaneAt != null) {
      // A new pane at [newPaneAt], beside the target pane when it is next to
      // it (an edge drop), taking half of that pane's width.
      final (pane, before) = switch (newPaneAt) {
        _ when newPaneAt == target => (target, true),
        _ when newPaneAt == target + 1 => (target, false),
        _ when newPaneAt < count => (newPaneAt.clamp(0, count - 1), true),
        _ => (count - 1, false),
      };
      if (layout.split(pane, areaId: areaId, before: before)) {
        target = layout.activePaneIndexOf(areaId);
      }
    } else if (split) {
      if (layout.split(target, areaId: areaId)) {
        target = layout.activePaneIndexOf(areaId);
      }
    }
    return target;
  }

  WebworkTabEditor? _inPane(int paneIndex, bool Function(WebworkPaneTab) test) {
    for (final e in layout.panesOf(areaId)[paneIndex].editors) {
      if (e is WebworkTabEditor && test(e.tab)) return e;
    }
    return null;
  }

  WebworkTabEditor _reveal(WebworkTabEditor editor) {
    _showArea();
    layout.bringToFront(editor);
    return editor;
  }

  void _track(WebworkTabEditor editor) {
    _describe(editor);
    editor.history = historyOf?.call(editor.tab);
    final tab = editor.tab;
    if (tab is WebworkTab) {
      final model = workspace.documentAt(tab.documentLocator);
      if (model != null) _models[editor] = model;
    }
  }

  void _place(ForgeEditor editor, int paneIndex) {
    if (editor is WebworkTabEditor) _track(editor);
    _showArea();
    layout.moveEditor(editor, areaId: areaId, paneIndex: paneIndex);
  }

  void _showArea() {
    if (layout.activeArea.id != areaId) layout.selectArea(areaId);
  }

  void _remove(ForgeEditor editor) {
    if (editor is WebworkTabEditor) _models.remove(editor);
    layout.removeEditor(editor);
  }

  /// What a tab's row shows: a section's headline, a file's name, a view's
  /// title, the Settings page's name; a document's dirty mark.
  void _describe(WebworkTabEditor editor) {
    final tab = editor.tab;
    switch (tab) {
      case WebworkTab():
        final section = workspace.sectionAt(tab.target);
        final dirty = workspace.isDirty(tab.documentLocator);
        editor.describe(
          title: section?.headline ?? tab.sectionId,
          // D4 §4.3: whether the unsaved work is kept on the device, beside
          // the dirty dot.
          extension: dirty ? unsavedNoteOf?.call(tab.documentLocator) : null,
          dirty: dirty,
        );
      case WebworkFileTab():
        editor.describe(title: tab.name);
      case WebworkViewTab():
        editor.describe(title: describeView?.call(tab) ?? tab.path);
    }
  }

  /// What a dirty document's tab says about its unsaved work — kept on this
  /// device or not (D4 §4.3) — or null to say nothing (set by the app).
  String? Function(String locator)? unsavedNoteOf;

  /// The title of a view tab, from its registered view (set by the app).
  String Function(WebworkViewTab tab)? describeView;

  /// The history a tab's undo and redo act on (set by the app).
  WebworkTabHistory? Function(WebworkPaneTab tab)? historyOf;

  /// A file tab's dirty mark, from the Workspace host (set by the app).
  bool Function(WebworkFileTab tab)? fileDirty;

  void _layoutChanged() {
    // A kit editor closed from its tab row has left the panes: its owner
    // closes it.
    for (final editor in [..._kitEditors]) {
      if (_paneOf(editor) != null) continue;
      _kitEditors.remove(editor);
      kitEditorClosed?.call(editor);
    }
    final tab = activeTab;
    if (tab != null) _latest[tab.documentLocator] = tab;
    if (!_disposed) notifyListeners();
  }

  void _workspaceChanged() {
    for (final editor in tabEditors.toList()) {
      final tab = editor.tab;
      if (tab is! WebworkTab) continue;
      if (workspace.handleFor(tab.documentLocator) != null) continue;
      // Save as moved the model to a new locator: the tab moves with it.
      final model = _models[editor];
      final moved = model == null ? null : workspace.locatorOf(model);
      if (moved != null) {
        tab.relocateTo(moved);
      } else {
        _latest.remove(tab.documentLocator);
        _remove(editor);
      }
    }
    _reopenPlaceholders();
    for (final locator in workspace.takeRevealRequests()) {
      final document = workspace.documentAt(locator);
      if (document != null) {
        openSection(locator: locator, sectionId: document.rootId);
      }
    }
    refresh();
  }

  /// A placeholder whose document is open now (the user located it) becomes
  /// its tab, where the placeholder was.
  void _reopenPlaceholders() {
    final all = layout.panesOf(areaId);
    for (var p = 0; p < all.length; p++) {
      for (final editor in [...all[p].editors]) {
        if (editor is! WebworkPlaceholderEditor) continue;
        final tab = webworkTabOf(editor.uri);
        if (tab is! WebworkTab) continue;
        final document = workspace.documentAt(tab.documentLocator);
        if (document == null) continue;
        notReopened.remove(tab.documentLocator);
        lockedDocuments.remove(tab.documentLocator);
        // The tab goes in first, so a pane holding only the placeholder
        // keeps its place.
        if (document.sections.containsKey(tab.sectionId)) {
          final index = all[p].editors.indexOf(editor);
          layout.moveEditor(
            adopt(tab),
            areaId: areaId,
            paneIndex: p,
            index: index,
          );
        }
        layout.removeEditor(editor);
      }
    }
  }

  /// Reads every tab's title and dirty mark again (a headline was edited, a
  /// document saved, a file changed).
  void refresh() {
    for (final editor in tabEditors) {
      _describe(editor);
      editor.stateChanged();
      final tab = editor.tab;
      if (tab is WebworkFileTab && fileDirty != null) {
        editor.describe(title: editor.title.value, dirty: fileDirty!(tab));
      }
    }
  }

  @override
  void dispose() {
    _disposed = true;
    layout.removeListener(_layoutChanged);
    workspace.removeListener(_workspaceChanged);
    super.dispose();
  }
}
