/// Webwork's areas on the area layout (D4 §2.1): the one registry every root
/// builds its frame from, so the roots cannot drift apart.
///
/// Wave 1b1 so far registers **Documents** — its left panel the Explorer,
/// Categories, Search, the Workspace browser (only where a root registered
/// one, D36 §3.1) and, until their own areas exist, Boards and Collaboration
/// as interim tabs; its middle panel Webwork's editing area — and the two
/// pinned entries: **Configuration** (the settings' contents; choosing it
/// opens the settings page beside what is open) and **Account** (sign-in and
/// tokens). The areas' texts and grades are this package's
/// (`lib/resources/tom_webwork_ui_en.json`, `tom_webwork_ui_auth.json`), the
/// layout's own are `tom_area_layout`'s.
library;

import 'dart:async';

import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tom_area_layout/tom_area_layout.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart'
    show TomAuthState;
import 'package:tom_forge_kit/tom_forge_kit.dart' show ForgeTextScope;

import '../content/attachment.dart' show webworkUiScope;

// The layout types a root and its tests name beside Webwork's registry.
export 'package:tom_area_layout/tom_area_layout.dart'
    show TomAreaLayout, TomAreaLayoutController, TomPinnedAreaKind;

import 'app_state.dart';
import '../lifecycle/restore_flow.dart';
import '../navigation/explorer_edits.dart' show WebworkExplorerSlot;
import 'desktop_shell.dart' show WebworkTrailDock, WebworkWelcomePane;
import 'panels/account_settings_sections.dart';
import 'panels/boards_panel.dart';
import 'panels/categories_panel.dart';
import 'panels/collaboration_panel.dart';
import 'panels/explorer_panel.dart';
import 'panels/search_panel.dart';
import 'panels/settings_panel.dart';

/// The ids of Webwork's areas and tabs in the layout (its keys and its
/// stored layout name them).
abstract final class WebworkAreaIds {
  static const documents = 'documents';
  static const explorerTab = 'explorer';
  static const categoriesTab = 'categories';
  static const searchTab = 'search';
  static const workspaceTab = 'workspace';
  static const boardsTab = 'boards';
  static const collaborationTab = 'collaboration';
  static const settingsTab = 'settings';
  static const tokensTab = 'tokens';
}

/// Where this package reads the areas' texts and grades.
ForgeTextScope _uiTextScope() => ForgeTextScope(webworkUiScope());

/// The area layout of [app]: Webwork's areas registered, the pinned
/// Configuration and Account entries, no global right tabs yet (the right
/// panel's tabs are `06_woneb5`'s). Its layout is restored by the root
/// (`TomAreaLayoutController.restore`).
TomAreaLayoutController webworkAreaLayout(WebworkAppState app) {
  final textScope = _uiTextScope();
  final controller = TomAreaLayoutController(
    areas: [
      TomAreaRegistration(
        id: WebworkAreaIds.documents,
        title: () => textScope.text('areas.documentsView.title'),
        icon: Icons.description_outlined,
        grade: () => textScope.auth('areas.documentsView'),
        leftTabs: [
          TomAreaTab(
            id: WebworkAreaIds.explorerTab,
            title: () => textScope.text('areas.documents.explorerTab.text'),
            icon: Icons.folder_outlined,
            grade: () => textScope.auth('areas.documents.explorerTab'),
            builder: (_) => const WebworkExplorerPanel(),
          ),
          TomAreaTab(
            id: WebworkAreaIds.categoriesTab,
            title: () => textScope.text('areas.documents.categoriesTab.text'),
            icon: Icons.label_outline,
            grade: () => textScope.auth('areas.documents.categoriesTab'),
            builder: (_) => const WebworkCategoriesPanel(),
          ),
          TomAreaTab(
            id: WebworkAreaIds.searchTab,
            title: () => textScope.text('areas.documents.searchTab.text'),
            icon: Icons.search,
            grade: () => textScope.auth('areas.documents.searchTab'),
            builder: (_) => const WebworkSearchPanel(),
          ),
          TomAreaTab(
            id: WebworkAreaIds.workspaceTab,
            title: () => textScope.text('areas.documents.workspaceTab.text'),
            icon: Icons.account_tree_outlined,
            grade: () => textScope.auth('areas.documents.workspaceTab'),
            // D36 §3.1: only where a root registered the Workspace browser.
            available: () => app.workspaceHost != null,
            builder: (context) =>
                Builder(builder: app.workspaceHost!.buildArea),
          ),
          TomAreaTab(
            id: WebworkAreaIds.boardsTab,
            title: () => textScope.text('areas.documents.boardsTab.text'),
            icon: Icons.view_kanban_outlined,
            grade: () => textScope.auth('areas.documents.boardsTab'),
            builder: (_) => const WebworkBoardsPanel(),
          ),
          TomAreaTab(
            id: WebworkAreaIds.collaborationTab,
            title: () =>
                textScope.text('areas.documents.collaborationTab.text'),
            icon: Icons.forum_outlined,
            grade: () => textScope.auth('areas.documents.collaborationTab'),
            builder: (_) => const WebworkCollaborationArea(),
          ),
        ],
        // D4 §2.2: the tabs are kit editors in the layout's panes; an
        // Explorer row dropped on them opens there, the D13 §12.5 trail is
        // docked below them.
        middle: TomAreaPanes(
          emptyState: (_) => const WebworkWelcomePane(),
          below: (_, available) => WebworkTrailDock(available: available),
          drops: TomAreaDropHandler(
            accepts: (data) => _holderOf(app, data) != null,
            drop: (data, at) {
              final holder = _holderOf(app, data);
              if (holder == null) return;
              app.tabs.openSection(
                locator: holder,
                sectionId: (data as WebworkExplorerSlot).sectionId,
                paneIndex: at.paneIndex,
                newPaneAt: switch (at.edge) {
                  null => null,
                  TomAreaPaneEdge.left => at.paneIndex,
                  TomAreaPaneEdge.right => at.paneIndex + 1,
                },
              );
            },
          ),
        ),
        state: webworkOpenDocumentsState(app),
      ),
    ],
    editorFor: (uri) => webworkTabEditorFor(app, uri),
    confirmClose: (editor) => app.tabs.confirmClose(editor),
    configuration: TomPinnedArea(
      grade: () => textScope.auth('areas.configurationPanel'),
      tabs: [
        TomAreaTab(
          id: WebworkAreaIds.settingsTab,
          title: () => textScope.text('areas.configuration.settingsTab.text'),
          icon: Icons.tune,
          grade: () => textScope.auth('areas.configuration.settingsTab'),
          builder: (_) => const WebworkSettingsContents(),
        ),
      ],
    ),
    account: TomPinnedArea(
      grade: () => textScope.auth('areas.accountPanel'),
      tabs: [
        TomAreaTab(
          id: WebworkAreaIds.tokensTab,
          title: () => textScope.text('areas.account.tokensTab.text'),
          icon: Icons.key_outlined,
          grade: () => textScope.auth('areas.account.tokensTab'),
          builder: (_) => const SingleChildScrollView(
            padding: EdgeInsets.all(8),
            child: WebworkTokensSettingsSection(),
          ),
        ),
      ],
    ),
  );
  // D4 §2.1: Configuration's left panel lists the settings, and choosing it
  // shows the settings page in the middle panel beside what was open (until
  // 06_woneb10 makes the settings tiles of the left panel itself).
  TomPinnedAreaKind? shown;
  controller.addListener(() {
    final now = controller.pinnedShown;
    if (now == shown) return;
    shown = now;
    if (now == TomPinnedAreaKind.configuration) app.tabs.openSettings();
  });
  return controller;
}

/// The open document holding the section an Explorer row stands for, or null
/// when no open document does (an unresolved or hidden-document row).
String? _holderOf(WebworkAppState app, Object? data) =>
    data is WebworkExplorerSlot
    ? app.holderOf(data.locator, data.sectionId)
    : null;

/// Shows the Documents area's left tab [tabId] (a Workspace file tab asks for
/// the Workspace browser, a search hit for the Explorer).
void webworkShowDocumentsTab(WebworkAppState app, String tabId) {
  final layout = app.areaLayout;
  if (layout.activeArea.id != WebworkAreaIds.documents ||
      layout.pinnedShown != null) {
    layout.selectArea(WebworkAreaIds.documents);
  }
  if (!layout.isLeftShown) layout.toggleLeftPanel();
  layout.selectLeftTab(tabId);
}

/// One of the frame's actions of D12 §3.3 in the standalone frame: its id in
/// the action table, its title and grade in the scope of the package that
/// declares its element, its default keys and what it runs.
@immutable
class WebworkFrameAction {
  const WebworkFrameAction({
    required this.id,
    required this.label,
    required this.grade,
    required this.icon,
    required this.run,
    this.shortcut,
  });

  /// `webwork.<name>`.
  final String id;
  final String Function() label;
  final TomAuthState Function() grade;
  final IconData icon;

  /// The default keys (Primary = Cmd on macOS, Ctrl elsewhere), or none.
  final SingleActivator? shortcut;

  /// Runs it — checked again against [grade] by [invoke].
  final void Function(BuildContext context, WebworkAppState app) run;

  /// Runs it when its grade lets it run (D4 §2.9: an action is checked where
  /// it is shown and again when it runs); answers whether it ran.
  bool invoke(BuildContext context, WebworkAppState app) {
    if (!grade().isInteractive) return false;
    run(context, app);
    return true;
  }
}

/// Primary (Cmd on macOS, Ctrl elsewhere) with [key].
SingleActivator _primary(
  LogicalKeyboardKey key, {
  bool alt = false,
  bool shift = false,
}) {
  final mac =
      defaultTargetPlatform == TargetPlatform.macOS ||
      defaultTargetPlatform == TargetPlatform.iOS;
  return SingleActivator(key, meta: mac, control: !mac, alt: alt, shift: shift);
}

const _digitKeys = [
  LogicalKeyboardKey.digit1,
  LogicalKeyboardKey.digit2,
  LogicalKeyboardKey.digit3,
  LogicalKeyboardKey.digit4,
  LogicalKeyboardKey.digit5,
  LogicalKeyboardKey.digit6,
  LogicalKeyboardKey.digit7,
  LogicalKeyboardKey.digit8,
  LogicalKeyboardKey.digit9,
];

/// The frame's actions of D12 §3.3 the standalone frame offers now: the
/// panel toggles (elements of `tom_area_layout`), one action per area and
/// per pinned entry (the first nine areas on Primary+Alt+1 … 9 in action-bar
/// order), and switching areas. The maximize modes are `06_woneb2`'s, Start
/// fresh `06_woneb4`'s and quick capture `08_woneb5`'s, each landing in the
/// table with what it does.
List<WebworkFrameAction> webworkFrameActions(WebworkAppState app) {
  final textScope = _uiTextScope();
  final layout = app.areaLayout;
  final texts = TomAreaLayoutTexts.textScope;
  WebworkFrameAction toggle(
    String id,
    TomAreaFrameAction action,
    SingleActivator shortcut,
  ) => WebworkFrameAction(
    id: id,
    label: () => texts.resolve(action.title),
    grade: () => action.grade,
    icon: action.icon,
    shortcut: shortcut,
    run: (_, _) => action.run(layout),
  );
  final visible = layout.visibleAreas;
  return [
    toggle(
      'webwork.toggleLeftPanel',
      TomAreaFrameActions.toggleLeftPanel,
      _primary(LogicalKeyboardKey.keyB, alt: true),
    ),
    toggle(
      'webwork.toggleRightPanel',
      TomAreaFrameActions.toggleRightPanel,
      _primary(LogicalKeyboardKey.keyB, alt: true, shift: true),
    ),
    toggle(
      'webwork.toggleBottomPanel',
      TomAreaFrameActions.toggleBottomPanel,
      _primary(LogicalKeyboardKey.keyJ),
    ),
    for (final area in layout.areas)
      if (area.id == WebworkAreaIds.documents)
        WebworkFrameAction(
          id: 'webwork.area.${area.id}',
          label: () => textScope.text('actions.showDocumentsAction.label'),
          grade: () => textScope.auth('actions.showDocumentsAction'),
          icon: area.icon,
          shortcut: _areaKey(visible.indexWhere((a) => a.id == area.id)),
          run: (_, _) => _show(layout, area.id),
        ),
    WebworkFrameAction(
      id: 'webwork.area.configuration',
      label: () => textScope.text('actions.showConfigurationAction.label'),
      grade: () => textScope.auth('actions.showConfigurationAction'),
      icon: Icons.settings_outlined,
      run: (_, _) {
        if (layout.pinnedShown != TomPinnedAreaKind.configuration) {
          layout.showPinned(TomPinnedAreaKind.configuration);
        }
      },
    ),
    WebworkFrameAction(
      id: 'webwork.area.account',
      label: () => textScope.text('actions.showAccountAction.label'),
      grade: () => textScope.auth('actions.showAccountAction'),
      icon: Icons.account_circle_outlined,
      run: (_, _) {
        if (layout.pinnedShown != TomPinnedAreaKind.account) {
          layout.showPinned(TomPinnedAreaKind.account);
        }
      },
    ),
    WebworkFrameAction(
      id: 'webwork.switchArea',
      label: () => textScope.text('actions.switchAreaAction.label'),
      grade: () => textScope.auth('actions.switchAreaAction'),
      icon: Icons.swap_horiz,
      shortcut: _primary(LogicalKeyboardKey.keyA, alt: true),
      run: (context, _) => unawaited(_pickArea(context, layout)),
    ),
    WebworkFrameAction(
      id: 'webwork.nextArea',
      label: () => textScope.text('actions.nextAreaAction.label'),
      grade: () => textScope.auth('actions.nextAreaAction'),
      icon: Icons.keyboard_arrow_down,
      shortcut: _primary(LogicalKeyboardKey.pageDown, alt: true),
      run: (_, _) => _step(layout, 1),
    ),
    WebworkFrameAction(
      id: 'webwork.previousArea',
      label: () => textScope.text('actions.previousAreaAction.label'),
      grade: () => textScope.auth('actions.previousAreaAction'),
      icon: Icons.keyboard_arrow_up,
      shortcut: _primary(LogicalKeyboardKey.pageUp, alt: true),
      run: (_, _) => _step(layout, -1),
    ),
  ];
}

SingleActivator? _areaKey(int index) => index >= 0 && index < _digitKeys.length
    ? _primary(_digitKeys[index], alt: true)
    : null;

/// Shows area [id] (also when it is the area on show: its left panel is not
/// toggled by a command).
void _show(TomAreaLayoutController layout, String id) {
  if (layout.activeArea.id == id && layout.pinnedShown == null) {
    if (!layout.isLeftShown) layout.toggleLeftPanel();
    return;
  }
  layout.selectArea(id);
}

/// The next ([delta] 1) or previous (-1) visible area, wrapping around.
void _step(TomAreaLayoutController layout, int delta) {
  final visible = layout.visibleAreas;
  if (visible.isEmpty) return;
  final at = visible.indexWhere((a) => a.id == layout.activeArea.id);
  final next = visible[(at + delta) % visible.length];
  _show(layout, next.id);
}

/// A pick of the visible areas in action-bar order.
Future<void> _pickArea(
  BuildContext context,
  TomAreaLayoutController layout,
) async {
  final textScope = _uiTextScope();
  final chosen = await showDialog<String>(
    context: context,
    builder: (context) => SimpleDialog(
      key: const Key('webwork-switch-area'),
      title: Text(textScope.text('areas.switchAreaDialog.title')),
      children: [
        for (final area in layout.visibleAreas)
          SimpleDialogOption(
            key: Key('webwork-switch-area-${area.id}'),
            onPressed: () => Navigator.of(context).pop(area.id),
            child: Row(
              children: [
                Icon(area.icon, size: 18),
                const SizedBox(width: 12),
                Text(area.title()),
              ],
            ),
          ),
      ],
    ),
  );
  if (chosen != null) _show(layout, chosen);
}
