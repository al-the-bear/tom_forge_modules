/// D4 §2.4, D12 §3.3: the standalone shell's actions as kit actions — one
/// registry the icon bar, the keys and command search read, as Forge's
/// module does for its host.
///
/// Every entry of the table is here: the host actions the standalone shell
/// offers ([webworkHostActions]), the shared vocabulary ([webworkActions]),
/// the formatting commands ([webworkFormattingActions]) and the frame's
/// actions ([webworkFrameActions]); undo and redo are the kit's standard
/// editing actions, routed to the active tab's history (`WebworkTabEditor`).
/// Titles are `ForgeText` ids under the scope of the package that declares
/// the element ([webworkActionTitle], the layout's for its panel toggles),
/// so an action is graded where it is shown and again when it runs.
library;

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tom_forge_kit/editor_state.dart' show StandardEditingActions;
import 'package:tom_forge_kit/tom_forge_kit.dart';
import 'package:tom_rich_text_editor/toolbar.dart' show TomRichTextCommandSink;
import 'package:tom_webwork_core/tom_webwork_core.dart';

import '../controller/workspace_controller.dart';
import '../ical/export_flow.dart';
import '../lifecycle/close_flow.dart';
import '../lifecycle/save_flow.dart';
import '../shell/app_state.dart';
import '../shell/areas.dart';
import '../shell/formatting_actions.dart';
import '../shell/formatting_group.dart';
import '../shell/shell_actions.dart';
import 'action_focus.dart';
import 'action_table.dart';
import 'action_titles.dart';

/// The ids of the standalone shell's own commands that are no table entry.
abstract final class WebworkKitActionIds {
  /// Sync now (D28 §8): while a document of the workspace syncs.
  static const syncNow = 'webwork.syncNow';

  /// The formatting group as a sheet: the phone's reduced row (D4 §3.1).
  static const showFormatting = 'webwork.showFormatting';
}

/// Registers [app]'s actions in [api] ([webworkKitActions]) with the kit's
/// standard editing actions, and binds every default key not bound yet. An
/// area's key follows the action bar's order as it changes.
void registerWebworkKitActions(ForgeKitApi api, WebworkAppState app) {
  installForgeStandardEditingActions(api);
  for (final action in webworkKitActions(app)) {
    api.actionRegistry.registerAction(action);
    final key = action.defaultShortcut;
    if (key != null && api.shortcuts.getBinding(action.id) == null) {
      api.shortcuts.rebind(action, key);
    }
  }
  // D12 §3.3: an area's key is its place in the action bar (Primary+Alt+1
  // … 9), which the user changes.
  void bindAreaKeys() {
    for (final frame in webworkFrameActions(app)) {
      if (!frame.id.startsWith('webwork.area.')) continue;
      final action = api.actionRegistry.getAction(frame.id);
      final key = frame.shortcut;
      if (action == null || key == null) continue;
      if (api.shortcuts.getBinding(frame.id)?.key != key) {
        api.shortcuts.rebind(action, key);
      }
    }
  }

  app.areaLayout.addListener(bindAreaKeys);
}

/// Every action of the standalone shell for [app], as the kit holds it.
List<ForgeAction> webworkKitActions(WebworkAppState app) => [
  ..._hostActions(app),
  for (final action in webworkActions) _shared(app, action),
  for (final format in webworkFormattingActions) _formatting(app, format),
  for (final frame in webworkFrameActions(app)) _frame(app, frame),
  _kit(
    app,
    WebworkKitActionIds.syncNow,
    icon: Icons.sync,
    isVisible: () => app.sync.isSyncing,
    isEnabled: () => app.sync.manualSync().allowed,
    act: () => app.sync.syncNow(),
  ),
  _kit(
    app,
    WebworkKitActionIds.showFormatting,
    icon: Icons.text_format,
    isEnabled: () => _sink(app) != null,
    run: (context) => showWebworkFormattingSheet(context),
  ),
];

/// The rich-text body of the active tab, when one registered.
TomRichTextCommandSink? _sink(WebworkAppState app) {
  final tab = app.tabs.activeTab;
  return tab == null
      ? null
      : app.richText.sinkFor(tab.documentLocator, tab.sectionId);
}

/// The section of the active tab, when it is open.
WebworkSection? _activeSection(WebworkAppState app) {
  final tab = app.tabs.activeTab;
  return tab == null ? null : app.workspace.sectionFor(tab);
}

/// A kit action of the standalone shell titled by [webworkActionTitle]: it
/// runs [run] on the shell's context ([WebworkAppState.flowContext]) and
/// does nothing while no shell shows, or runs [act], which needs no context
/// (exactly one of the two).
ForgeAction _kit(
  WebworkAppState app,
  String id, {
  required IconData icon,
  FutureOr<void> Function(BuildContext context)? run,
  FutureOr<void> Function()? act,
  bool Function()? isEnabled,
  bool Function()? isVisible,
  ForgeShortcutKey? shortcut,
  ForgeMenuLocation menu = ForgeMenuLocation.commandPalette,
  String group = 'webwork',
}) => ForgeAction(
  id: id,
  title: webworkActionTitle(id),
  textResolver: webworkActionTextScope(),
  icon: icon,
  menu: menu,
  group: group,
  defaultShortcut: shortcut,
  isEnabled: isEnabled ?? () => true,
  isVisible: isVisible ?? () => true,
  execute: (_) async {
    assert((run == null) != (act == null), id);
    if (act != null) {
      await act();
      return null;
    }
    final context = app.flowContext?.call();
    if (context != null) await run!(context);
    return null;
  },
);

List<ForgeAction> _hostActions(WebworkAppState app) {
  bool hasTab() => app.tabs.activeTab != null;
  WebworkShellActions? actions() => app.actions;
  WebworkHostAction entry(String id) {
    final entry = webworkHostAction(id);
    assert(entry.hosts.contains(WebworkActionHost.standalone), id);
    return entry;
  }

  ForgeAction host(
    String id,
    FutureOr<void> Function(BuildContext context)? run, {
    FutureOr<void> Function()? act,
    bool Function()? isEnabled,
    bool Function()? isVisible,
    ForgeShortcutKey? shortcut,
    ForgeMenuLocation menu = ForgeMenuLocation.file,
  }) => _kit(
    app,
    id,
    icon: entry(id).icon,
    run: run,
    act: act,
    isEnabled: isEnabled,
    isVisible: isVisible,
    shortcut: shortcut,
    menu: menu,
  );

  return [
    host(
      'webwork.newDocument',
      (context) => actions()!.newDocument(context),
      isEnabled: () => actions() != null,
    ),
    host(
      'webwork.openDocument',
      (context) => actions()!.openDocument(context),
      isEnabled: () => actions() != null,
    ),
    // Enabled on an active tab alone: saving needs no host, so a shell with
    // no `WebworkShellActions` can still save what it has open; a file tab's
    // save is its host's (D36 §6.2), a kit editor's its own.
    host(
      'webwork.save',
      runWebworkSave,
      isEnabled: () =>
          hasTab() ||
          app.tabs.activeItem is WebworkFileTab ||
          (app.tabs.activeKitEditor?.supportedActionIds.contains(
                StandardEditingActions.saveActionId,
              ) ??
              false),
      shortcut: const ForgeShortcutKey(
        key: LogicalKeyboardKey.keyS,
        primaryModifier: true,
      ),
    ),
    host(
      'webwork.saveAs',
      (context) => actions()!.saveDocumentAs(context),
      isEnabled: () => actions() != null && hasTab(),
    ),
    host(
      'webwork.saveAll',
      (context) => runWebworkSaveAll(context),
      isEnabled: () =>
          app.workspace.hasDirtyDocuments ||
          (app.workspaceHost?.dirtyFiles.isNotEmpty ?? false),
    ),
    host(
      'webwork.print',
      (context) => actions()!.printSection(context),
      isEnabled: () => actions() != null && hasTab(),
    ),
    host(
      'webwork.copyFormatted',
      (context) => actions()!.copyWithFormatting(context),
      isEnabled: () => actions() != null && hasTab(),
      menu: ForgeMenuLocation.edit,
    ),
    // D4 §2.4 group 6, the per-type file actions: a member appears with the
    // type that can mean it and is absent elsewhere.
    host(
      'webwork.importICalendar',
      (context) => actions()!.importICalendar(context),
      isVisible: () =>
          actions() != null &&
          _activeSection(app)?.type == WebworkBodyKind.calendar,
    ),
    host(
      'webwork.exportICalendar',
      (context) => actions()!.exportICalendar(context),
      isVisible: () {
        final section = _activeSection(app);
        return actions() != null &&
            section != null &&
            webworkICalExportScopesFor(section).isNotEmpty;
      },
    ),
    host(
      'webwork.splitRight',
      null,
      act: () => app.tabs.splitRight(),
      menu: ForgeMenuLocation.view,
    ),
    // D4 §2.4 group 5: opens the source beside the rendered view; from
    // either source form it returns the tab to rendered. Disabled, with the
    // reason, on a password section.
    host(
      'webwork.toggleSource',
      null,
      act: () {
        final tab = app.tabs.activeTab;
        if (tab == null) return;
        app.tabs.setViewMode(
          tab,
          webworkSourceShown(app)
              ? WebworkViewMode.rendered
              : WebworkViewMode.split,
        );
      },
      isEnabled: () {
        final section = _activeSection(app);
        return section != null && section.type != WebworkBodyKind.password;
      },
      menu: ForgeMenuLocation.view,
    ),
  ];
}

/// Whether the active tab shows its source (beside the rendered view or
/// alone): the View group's toggle is on.
bool webworkSourceShown(WebworkAppState app) {
  final tab = app.tabs.activeTab;
  final section = _activeSection(app);
  return tab != null &&
      section != null &&
      webworkEffectiveViewMode(
        tab.viewMode,
        section.type,
        WebworkLayoutMode.desktop,
      ).showsSource;
}

/// A shared action, judged and run at the action focus — the Explorer row
/// last pointed at, or the active tab and its body's unit. The Structure
/// group is listed everywhere (present and disabled where it does not
/// apply); the others only where they apply.
ForgeAction _shared(WebworkAppState app, WebworkAction action) => ForgeAction(
  id: action.id,
  title: webworkActionTitle(action.id),
  textResolver: webworkActionTextScope(),
  icon: action.icon,
  menu: switch (action.group) {
    WebworkActionGroup.create => ForgeMenuLocation.file,
    WebworkActionGroup.fold => ForgeMenuLocation.view,
    _ => ForgeMenuLocation.edit,
  },
  group: 'webwork',
  defaultShortcut: switch (action.shortcut) {
    null => null,
    final key => ForgeShortcutKey(
      key: key.key,
      primaryModifier: true,
      alt: key.alt,
      shift: key.shift,
    ),
  },
  isVisible: () =>
      action.group == WebworkActionGroup.structure ||
      action.appliesTo(WebworkActionFocus.of(app)),
  isEnabled: () => action.offeredAt(app, WebworkActionFocus.of(app)),
  execute: (_) async {
    final context = app.flowContext?.call();
    if (context == null) return null;
    await action.invoke(context, app, WebworkActionFocus.of(app));
    return null;
  },
);

/// A formatting command on the active tab's rich-text body (D6 §4): enabled
/// while the body can take it.
ForgeAction _formatting(WebworkAppState app, WebworkFormattingAction format) =>
    ForgeAction(
      id: format.id,
      title: webworkActionTitle(format.id),
      textResolver: webworkActionTextScope(),
      icon: format.icon,
      menu: ForgeMenuLocation.edit,
      group: 'webwork.format',
      isVisible: () => true,
      isEnabled: () {
        final sink = _sink(app);
        return sink != null && format.offeredBy(sink);
      },
      execute: (_) async {
        final context = app.flowContext?.call();
        final sink = _sink(app);
        if (context != null && sink != null) await format.run(context, sink);
        return null;
      },
    );

/// A frame action, titled and graded in its declaring package's scope.
ForgeAction _frame(WebworkAppState app, WebworkFrameAction frame) =>
    ForgeAction(
      id: frame.id,
      title: frame.title,
      textResolver: frame.textScope,
      icon: frame.icon,
      menu: ForgeMenuLocation.view,
      group: 'webwork.frame',
      defaultShortcut: frame.shortcut,
      isVisible: () => true,
      isEnabled: () => true,
      execute: (_) async {
        final context = app.flowContext?.call();
        if (context != null) frame.run(context, app);
        return null;
      },
    );

/// For a test: the kit action [id] of [app], as registered.
@visibleForTesting
ForgeAction? webworkKitAction(WebworkAppState app, String id) =>
    app.kitApi.actionRegistry.getAction(id);
