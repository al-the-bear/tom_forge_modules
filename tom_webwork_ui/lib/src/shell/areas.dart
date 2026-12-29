/// Webwork's areas on the area layout (D4 §2.1): the one registry every root
/// builds its frame from, so the roots cannot drift apart.
///
/// Wave 1b1 so far registers **Documents** — its left panel the Explorer,
/// the Outline (the active document's table of contents), Categories, Search, the Workspace browser (only where a root registered
/// one, D36 §3.1), the Links tab of the selected item and, until their own
/// areas exist, Boards and Collaboration as interim tabs; its middle panel
/// Webwork's editing area; its item view in the area view contract — and the two
/// pinned entries: **Configuration** (the settings' contents; choosing it
/// opens the settings page beside what is open) and **Account** (sign-in and
/// tokens). The areas' texts and grades are this package's
/// (`lib/resources/tom_webwork_ui_en.json`, `tom_webwork_ui_auth.json`), the
/// layout's own are `tom_area_layout`'s.
library;

import 'dart:async';

import '../areas/calendar/calendar_area.dart';
import '../areas/contacts/contacts_area.dart';
import '../areas/journal/journal_area.dart';
import '../areas/reminders/reminders_area.dart';
import '../areas/section_areas.dart';
import '../areas/todos/todos_area.dart';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tom_area_layout/tom_area_layout.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart'
    show TomAuthState;
import 'package:tom_forge_kit/tom_forge_kit.dart'
    show ForgeShortcutKey, ForgeText, ForgeTextScope;
import 'package:tom_forge_shared_ui/tom_forge_shared_ui.dart'
    show ForgeCommandList;

import '../content/attachment.dart' show webworkUiScope;

// The layout types a root and its tests name beside Webwork's registry.
export 'package:tom_area_layout/tom_area_layout.dart'
    show
        TomAreaLayout,
        TomAreaLayoutController,
        TomAreaMaximizable,
        TomAreaMaximizeMode,
        TomPinnedAreaKind;

import 'app_state.dart';
import '../lifecycle/continue_flow.dart' show runWebworkStartFresh;
import '../notifications/activity_panel.dart' show webworkRightTabs;
import '../output/output_channels.dart' show webworkOutputTabId;
import '../scripting/scripts_panel.dart'
    show WebworkScriptsPanel, webworkScriptsTabId;
import '../ai/ai_tab.dart' show WebworkAiTabBody, webworkAiTabId;
import '../configuration/configuration_panel.dart'
    show WebworkAccountPanel, WebworkConfigurationPanel;
import '../problems/problems_tab.dart' show webworkProblemsTabId;
import '../items/item_views.dart' show WebworkItemRef, webworkDocumentsItemView;
import '../items/links_panel.dart' show WebworkLinksPanel;
import '../lifecycle/restore_flow.dart';
import '../tabs/tab_editor.dart' show WebworkTabEditor;
import '../controller/workspace_controller.dart' show WebworkTab;
import '../navigation/explorer_edits.dart' show WebworkExplorerSlot;
import 'welcome_pane.dart' show WebworkWelcomePane;
import 'panels/categories_panel.dart';
import 'panels/collaboration_panel.dart';
import 'panels/explorer_panel.dart';
import 'panels/search_panel.dart';
import 'panels/toc_panel.dart';

/// The ids of Webwork's areas and tabs in the layout (its keys and its
/// stored layout name them).
abstract final class WebworkAreaIds {
  static const documents = 'documents';
  static const explorerTab = 'explorer';
  static const outlineTab = 'outline';
  static const categoriesTab = 'categories';
  static const searchTab = 'search';
  static const workspaceTab = 'workspace';
  static const collaborationTab = 'collaboration';
  static const settingsTab = 'settings';
  static const accountTab = 'account';
  static const linksTab = 'links';
}

/// Where this package reads the areas' texts and grades.
ForgeTextScope _uiTextScope() => ForgeTextScope(webworkUiScope());

/// The area layout of [app]: Webwork's areas registered, the pinned
/// Configuration and Account entries, the right panel's Activity tab. Its layout is restored by the root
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
            id: WebworkAreaIds.outlineTab,
            title: () => textScope.text('areas.documents.outlineTab.text'),
            icon: Icons.toc,
            grade: () => textScope.auth('areas.documents.outlineTab'),
            builder: (_) => const WebworkTocPanel(),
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
          webworkLinksTab(app),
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
        // Explorer row dropped on them opens there.
        middle: TomAreaPanes(
          emptyState: (_) => const WebworkWelcomePane(),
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
        // D4 §2.11: the bottom panel's tabs.
        bottomTabs: [
          webworkProblemsTab(app, WebworkAreaIds.documents),
          webworkOutputTab(app),
          webworkScriptsTab(app),
          webworkAiTab(app),
        ],
      ),
      // D8 §11.6: the Todos area over the items the area gathers.
      webworkTodosArea(app),
      // D8 §11.1–§11.3: the Reminders area and its smart lists.
      webworkRemindersArea(app),
      // D8 §11.4: the Journal area.
      webworkJournalArea(app),
      // D9 §5's workspace view and the D2 §6a dated items.
      webworkCalendarArea(app),
      // D8 §7, §11.6: every board of the loaded stores.
      webworkBoardsArea(app),
      // D41 §7: the contacts document and the other contacts sections.
      webworkContactsArea(app),
      // D10: the KDBX documents' password entries, read-only.
      webworkPasswordsArea(app),
      // D32, D33: the script sections and the run history.
      webworkScriptingArea(app),
    ],
    // D4 §2.10: the global right panel, its one tab Activity (Annotations
    // and Notifications) in a wave-1b1 build.
    rightTabs: webworkRightTabs(app),
    editorFor: (uri) => webworkTabEditorFor(app, uri),
    // D4 §2.2: an item's editor open in another area carries the button
    // that moves it to the area it is at home in.
    homeAreaOf: (editor) => switch (editor) {
      WebworkTabEditor(tab: final WebworkTab tab) => app.itemViews.homeAreaOf(
        WebworkItemRef(locator: tab.documentLocator, itemId: tab.sectionId),
      ),
      _ => null,
    },
    confirmClose: (editor) => app.tabs.confirmClose(editor),
    configuration: TomPinnedArea(
      grade: () => textScope.auth('areas.configurationPanel'),
      tabs: [
        TomAreaTab(
          id: WebworkAreaIds.settingsTab,
          title: () => textScope.text('areas.configuration.settingsTab.text'),
          icon: Icons.tune,
          grade: () => textScope.auth('areas.configuration.settingsTab'),
          builder: (_) => _BuiltOnceShown(
            layout: app.areaLayout,
            kind: TomPinnedAreaKind.configuration,
            child: const WebworkConfigurationPanel(),
          ),
        ),
      ],
    ),
    account: TomPinnedArea(
      grade: () => textScope.auth('areas.accountPanel'),
      tabs: [
        TomAreaTab(
          id: WebworkAreaIds.accountTab,
          title: () => textScope.text('areas.account.accountTab.text'),
          icon: Icons.person_outline,
          grade: () => textScope.auth('areas.account.accountTab'),
          builder: (_) => _BuiltOnceShown(
            layout: app.areaLayout,
            kind: TomPinnedAreaKind.account,
            child: const WebworkAccountPanel(),
          ),
        ),
      ],
    ),
  );
  // D2 §2.6: the item areas' views in the area view contract, before
  // Documents', which claims every item of an open document the item areas
  // leave: a todo is at home in Todos.
  app.itemViews.register(webworkTodosItemView(app));
  // D2 §2.6: Documents' view of an item in the area view contract.
  app.itemViews.register(
    webworkDocumentsItemView(app, areaId: WebworkAreaIds.documents),
  );
  // D4 §2.1: Configuration and Account show in the left panel only; the
  // middle panel keeps what it showed.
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
/// the action table, its title in the scope of the package that declares its
/// element (its grade is that element's), its default keys and what it runs.
/// The kit holds it as an action (`webworkKitActions`), which is how its key
/// and command search reach it.
@immutable
class WebworkFrameAction {
  const WebworkFrameAction({
    required this.id,
    required this.title,
    required this.textScope,
    required this.icon,
    required this.run,
    this.shortcut,
  });

  /// `webwork.<name>`.
  final String id;

  /// Its title, an element id under [textScope] (`actions.<x>Action.label`).
  final ForgeText title;

  /// The scope of the package that declares its element.
  final ForgeTextScope textScope;

  final IconData icon;

  /// The default key (Primary = Cmd on macOS, Ctrl elsewhere), or none.
  final ForgeShortcutKey? shortcut;

  /// Runs it — checked again against [grade] by [invoke].
  final void Function(BuildContext context, WebworkAppState app) run;

  /// Its title in the reader's words.
  String label() => textScope.resolve(title);

  /// How the user may use it now: its element's grade (a library's title
  /// at the root, where its key already names the library).
  TomAuthState grade() {
    final key = title.key;
    final scope = title.isLibrary ? ForgeTextScope.root : textScope;
    return scope.auth(key.substring(0, key.lastIndexOf('.')));
  }

  /// Runs it when its grade lets it run (D4 §2.9: an action is checked where
  /// it is shown and again when it runs); answers whether it ran.
  bool invoke(BuildContext context, WebworkAppState app) {
    if (!grade().isInteractive) return false;
    run(context, app);
    return true;
  }
}

/// Primary (Cmd on macOS, Ctrl elsewhere) with [key].
ForgeShortcutKey _primary(
  LogicalKeyboardKey key, {
  bool alt = false,
  bool shift = false,
}) => ForgeShortcutKey(key: key, primaryModifier: true, alt: alt, shift: shift);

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
/// panel toggles, the two maximize modes and the focus moving region to
/// region (elements of `tom_area_layout`), one action per area and per
/// pinned entry (the first nine areas on Primary+Alt+1 … 9 in action-bar
/// order), switching areas, and command search. Start fresh is
/// `06_woneb4`'s and quick capture `08_woneb5`'s, each landing in the table
/// with what it does.
List<WebworkFrameAction> webworkFrameActions(WebworkAppState app) {
  final textScope = _uiTextScope();
  final layout = app.areaLayout;
  final texts = TomAreaLayoutTexts.textScope;
  WebworkFrameAction toggle(
    String id,
    TomAreaFrameAction action,
    ForgeShortcutKey shortcut,
  ) => WebworkFrameAction(
    id: id,
    title: action.title,
    textScope: texts,
    icon: action.icon,
    shortcut: shortcut,
    run: (_, _) => action.run(layout),
  );
  WebworkFrameAction own(
    String id,
    ForgeText title,
    IconData icon,
    void Function(BuildContext context, WebworkAppState app) run, {
    ForgeShortcutKey? shortcut,
  }) => WebworkFrameAction(
    id: id,
    title: title,
    textScope: textScope,
    icon: icon,
    shortcut: shortcut,
    run: run,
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
    // D4 §2.11: each bottom tab hidden and shown by its own command.
    own(
      'webwork.toggleProblems',
      const ForgeText.id('actions.toggleProblemsAction.label'),
      Icons.error_outline,
      (_, _) => layout.toggleBottomTab(webworkProblemsTabId),
      shortcut: _primary(LogicalKeyboardKey.keyM, alt: true),
    ),
    own(
      'webwork.toggleOutput',
      const ForgeText.id('actions.toggleOutputAction.label'),
      Icons.terminal,
      (_, _) => layout.toggleBottomTab(webworkOutputTabId),
      shortcut: _primary(LogicalKeyboardKey.keyU, alt: true),
    ),
    // Only where scripting exists (D32 §1.2): the tab is absent otherwise.
    if (app.scripts.isAvailable)
      own(
        'webwork.toggleScripts',
        const ForgeText.id('actions.toggleScriptsAction.label'),
        Icons.play_circle_outline,
        (_, _) => layout.toggleBottomTab(webworkScriptsTabId),
        shortcut: _primary(LogicalKeyboardKey.keyT, alt: true),
      ),
    // Only where the root has an AI transport (D13 §12.5): the tab is absent
    // otherwise. The trail's own open state follows the tab (ai_tab.dart).
    if (app.aiTrail.isAvailable)
      own(
        'webwork.toggleAi',
        const ForgeText.id('actions.toggleAiAction.label'),
        Icons.auto_awesome_outlined,
        (_, _) => layout.toggleBottomTab(webworkAiTabId),
        shortcut: _primary(LogicalKeyboardKey.keyL, alt: true),
      ),
    // D4 §2.6: the two maximize modes of the part holding the focus.
    toggle(
      'webwork.maximizeMiddle',
      TomAreaFrameActions.maximizeMiddle,
      _primary(LogicalKeyboardKey.keyM, shift: true),
    ),
    toggle(
      'webwork.maximizeAll',
      TomAreaFrameActions.maximizeAll,
      _primary(LogicalKeyboardKey.keyM, alt: true, shift: true),
    ),
    // D4 §2.8: the focus region to region, as F6 does in VS Code.
    toggle(
      'webwork.focusNextRegion',
      TomAreaFrameActions.focusNextRegion,
      const ForgeShortcutKey(key: LogicalKeyboardKey.f6),
    ),
    toggle(
      'webwork.focusPreviousRegion',
      TomAreaFrameActions.focusPreviousRegion,
      const ForgeShortcutKey(key: LogicalKeyboardKey.f6, shift: true),
    ),
    for (final area in layout.areas)
      if (area.id == WebworkAreaIds.documents)
        own(
          'webwork.area.${area.id}',
          const ForgeText.id('actions.showDocumentsAction.label'),
          area.icon,
          (_, _) => _show(layout, area.id),
          shortcut: _areaKey(visible.indexWhere((a) => a.id == area.id)),
        ),
    own(
      'webwork.area.configuration',
      const ForgeText.id('actions.showConfigurationAction.label'),
      Icons.settings_outlined,
      (_, _) {
        if (layout.pinnedShown != TomPinnedAreaKind.configuration) {
          layout.showPinned(TomPinnedAreaKind.configuration);
        }
      },
    ),
    own(
      'webwork.area.account',
      const ForgeText.id('actions.showAccountAction.label'),
      Icons.account_circle_outlined,
      (_, _) {
        if (layout.pinnedShown != TomPinnedAreaKind.account) {
          layout.showPinned(TomPinnedAreaKind.account);
        }
      },
    ),
    own(
      'webwork.switchArea',
      const ForgeText.id('actions.switchAreaAction.label'),
      Icons.swap_horiz,
      (context, _) => unawaited(_pickArea(context, layout)),
      shortcut: _primary(LogicalKeyboardKey.keyA, alt: true),
    ),
    own(
      'webwork.nextArea',
      const ForgeText.id('actions.nextAreaAction.label'),
      Icons.keyboard_arrow_down,
      (_, _) => _step(layout, 1),
      shortcut: _primary(LogicalKeyboardKey.pageDown, alt: true),
    ),
    own(
      'webwork.previousArea',
      const ForgeText.id('actions.previousAreaAction.label'),
      Icons.keyboard_arrow_up,
      (_, _) => _step(layout, -1),
      shortcut: _primary(LogicalKeyboardKey.pageUp, alt: true),
    ),
    // D4 §4.3: everything closed, the unsaved changes discarded after a
    // confirmation, the default layout. No default keys (D12 §3.3).
    own(
      'webwork.startFresh',
      const ForgeText.id('actions.startFreshAction.label'),
      Icons.restart_alt,
      (context, _) => unawaited(runWebworkStartFresh(context)),
    ),
    own(
      'webwork.commandSearch',
      const ForgeText.id('actions.commandSearchAction.label'),
      Icons.search,
      (context, app) => unawaited(showWebworkCommandSearch(context, app)),
      shortcut: _primary(LogicalKeyboardKey.keyP, shift: true),
    ),
  ];
}

ForgeShortcutKey? _areaKey(int index) => index >= 0 && index < _digitKeys.length
    ? _primary(_digitKeys[index], alt: true)
    : null;

/// D12 §3.3's command search in the standalone frame: every action of the
/// kit, filtered as the user types, run with Enter or a click
/// (`ForgeCommandList`); the dialog closes once one ran.
Future<void> showWebworkCommandSearch(
  BuildContext context,
  WebworkAppState app,
) => showDialog<void>(
  context: context,
  builder: (dialog) => Dialog(
    key: const Key('webwork-command-search'),
    alignment: Alignment.topCenter,
    insetPadding: const EdgeInsets.fromLTRB(24, 64, 24, 24),
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 560),
      child: Padding(
        padding: const EdgeInsets.all(8),
        // The list takes the height the window leaves under the filter
        // field, so a short window (a phone on its side) scrolls the list
        // instead of overflowing.
        child: LayoutBuilder(
          builder: (context, constraints) => ForgeCommandList(
            api: app.kitApi,
            maxHeight: (constraints.maxHeight - _commandFilterHeight).clamp(
              48.0,
              400.0,
            ),
            onRun: (_) => Navigator.of(dialog).pop(),
          ),
        ),
      ),
    ),
  ),
);

/// The height of the command list's filter field with its padding.
const double _commandFilterHeight = 64;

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

/// The bottom panel's Problems tab of area [areaId] (D4 §2.11), its badge
/// the errors and warnings.
TomAreaTab webworkProblemsTab(WebworkAppState app, String areaId) {
  final textScope = _uiTextScope();
  return TomAreaTab(
    id: webworkProblemsTabId,
    title: () => textScope.text('bottomPanel.problemsTab.text'),
    icon: Icons.error_outline,
    // Narrowed by the bottom panel's own grade: a panel graded none shows
    // none of its tabs.
    grade: () {
      final panel = textScope.auth('bottomPanel');
      final tab = textScope.auth('bottomPanel.problemsTab');
      return panel.index < tab.index ? panel : tab;
    },
    badge: app.problemCount,
    builder: (_) => Semantics(
      label: textScope.text('bottomPanel.title'),
      container: true,
      child: Builder(
        builder: (context) => app.problemsViewOf(areaId).buildMain(context),
      ),
    ),
  );
}

/// The Links tab of the selected item (D4 §2.1), in the left panel of every
/// area that shows items.
TomAreaTab webworkLinksTab(WebworkAppState app) {
  final textScope = _uiTextScope();
  return TomAreaTab(
    id: WebworkAreaIds.linksTab,
    title: () => textScope.text('areas.documents.linksTab.text'),
    icon: Icons.link,
    grade: () => textScope.auth('areas.documents.linksTab'),
    builder: (_) => WebworkLinksPanel(app: app),
  );
}

/// The bottom panel's Output tab (D4 §2.11).
TomAreaTab webworkOutputTab(WebworkAppState app) {
  final textScope = _uiTextScope();
  return TomAreaTab(
    id: webworkOutputTabId,
    title: () => textScope.text('bottomPanel.outputTab.text'),
    icon: Icons.terminal,
    grade: () {
      final panel = textScope.auth('bottomPanel');
      final tab = textScope.auth('bottomPanel.outputTab');
      return panel.index < tab.index ? panel : tab;
    },
    builder: (context) => app.outputView.buildMain(context),
  );
}

/// The bottom panel's Scripts tab (D4 §2.11), there only where scripting is
/// (D32 §1.2).
TomAreaTab webworkScriptsTab(WebworkAppState app) {
  final textScope = _uiTextScope();
  return TomAreaTab(
    id: webworkScriptsTabId,
    title: () => textScope.text('bottomPanel.scriptsTab.text'),
    icon: Icons.play_circle_outline,
    available: () => app.scripts.isAvailable,
    grade: () {
      final panel = textScope.auth('bottomPanel');
      final tab = textScope.auth('bottomPanel.scriptsTab');
      return panel.index < tab.index ? panel : tab;
    },
    builder: (_) => const WebworkScriptsPanel(),
  );
}

/// The bottom panel's AI tab (D4 §2.11): today's AI, the D13 §12.5 trail,
/// there only where the root has an AI transport.
TomAreaTab webworkAiTab(WebworkAppState app) {
  final textScope = _uiTextScope();
  return TomAreaTab(
    id: webworkAiTabId,
    title: () => textScope.text('bottomPanel.aiTab.text'),
    icon: Icons.auto_awesome_outlined,
    available: () => app.aiTrail.isAvailable,
    grade: () {
      final panel = textScope.auth('bottomPanel');
      final tab = textScope.auth('bottomPanel.aiTab');
      return panel.index < tab.index ? panel : tab;
    },
    builder: (_) => WebworkAiTabBody(trail: app.aiTrail),
  );
}

/// Builds [child] once the pinned area [kind] is first shown, and keeps it
/// from then on. The layout keeps every left panel built; the settings
/// panels would otherwise start their work — a search for AI windows, the
/// values' load — before anyone opened them.
class _BuiltOnceShown extends StatefulWidget {
  const _BuiltOnceShown({
    required this.layout,
    required this.kind,
    required this.child,
  });

  final TomAreaLayoutController layout;
  final TomPinnedAreaKind kind;
  final Widget child;

  @override
  State<_BuiltOnceShown> createState() => _BuiltOnceShownState();
}

class _BuiltOnceShownState extends State<_BuiltOnceShown> {
  bool _shown = false;

  @override
  void initState() {
    super.initState();
    _shown = widget.layout.pinnedShown == widget.kind;
    if (!_shown) widget.layout.addListener(_follow);
  }

  void _follow() {
    if (widget.layout.pinnedShown != widget.kind) return;
    widget.layout.removeListener(_follow);
    setState(() => _shown = true);
  }

  @override
  void dispose() {
    widget.layout.removeListener(_follow);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      _shown ? widget.child : const SizedBox.shrink();
}
