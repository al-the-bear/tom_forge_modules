/// The Webwork full-screen application (D37 §2): Webwork's frame on the area
/// layout as one view filling Forge's content area, its icon bar directly
/// under Forge's title bar, its status fields in Forge's one status bar and
/// its frame's commands in Forge's command search while it is shown, and the
/// notifications that need the user mirrored to Forge's.
library;

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tom_forge_ui/tom_forge_ui.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart'
    show WebworkNotificationSeverity, WebworkThemeMode;
import 'package:tom_webwork_ui/tom_webwork_ui.dart';

/// The id of the Webwork full-screen application in Forge's registry.
const webworkApplicationId = 'webwork';

/// The view of the Webwork full-screen application: **the same shell the
/// standalone app shows** (`WebworkShell` — Webwork's frame on the area
/// layout: its areas and their left, middle, right and bottom panels, the
/// icon bar, the same kit editors) over the module's one session state, so
/// no feature exists in only one of the two (D37 §2.1, §2.2 as amended).
/// The status line is left out: its fields are the application's item in
/// Forge's status bar ([webworkApplicationStatusFields], D-D37-3).
///
/// It draws in Webwork's own themes — light or dark as the roaming
/// `preferences` group (and a device theme, when this device states one) say,
/// `system` following the brightness Forge is drawn in — so the shell looks
/// as it does standalone. Forge keeps its title bar and status bar around it
/// (D37); keys the shell does not handle reach Forge's global shortcuts. The
/// application draws its own action bar (`FullScreenLayout
/// .drawsOwnActionBar`), so Forge's title bar shows none while it is shown.
class WebworkApplicationView extends ForgeView {
  WebworkApplicationView(this.state, {ForgeTextScope? textScope})
    : textScope = textScope ?? ForgeTextScope.library('tom_webwork_forge') {
    title = ValueNotifier<String>(this.textScope.text('module.nameText.label'));
  }

  /// The scope the view's texts are read under: the module's.
  final ForgeTextScope textScope;

  /// The session state the shell renders; null while the module is not
  /// active.
  final ValueListenable<WebworkAppState?> state;

  @override
  late final ValueListenable<String> title;

  @override
  final ValueListenable<String?> titleExtension = ValueNotifier<String?>(null);

  @override
  IconData get icon => Icons.account_tree_outlined;

  @override
  ForgeComponentSizeHints get sizeHints => const ForgeComponentSizeHints();

  @override
  Widget buildMain(BuildContext context) =>
      ValueListenableBuilder<WebworkAppState?>(
        valueListenable: state,
        builder: (context, app, _) => app == null
            ? Center(
                child: Text(textScope.text('application.notActiveText.label')),
              )
            : _WebworkApplicationShell(app: app),
      );

  /// The shell once: a second copy would be a second set of panes over one
  /// workspace.
  @override
  Widget buildCopy(BuildContext context) => buildMain(context);
}

/// The lifecycle of the Webwork full-screen application: asked to close —
/// and so asked when Forge quits — it writes the local copies of the unsaved
/// documents (D4 §4.3) and objects with what [webworkWorkAtRiskReason] finds
/// (unsaved documents and file tabs, changes not yet sent, annotations not
/// yet delivered). The shell inside Forge does not guard the exit itself
/// ([WebworkShell.guardsExit] false), so Forge's one quit dialog is the only
/// question.
class WebworkApplicationLifecycle extends ForgeApplicationLifecycle {
  WebworkApplicationLifecycle(this.state);

  /// The session state; null while the module is not active.
  final ValueListenable<WebworkAppState?> state;

  @override
  Future<String?> closing(ForgeApplication application) async {
    final app = state.value;
    if (app == null) return null;
    // D4 §4.3: the unsaved work is on the device before Forge may quit.
    await webworkKeepUnsavedOnDevice(app);
    return webworkWorkAtRiskReason(app);
  }
}

class _WebworkApplicationShell extends StatelessWidget {
  const _WebworkApplicationShell({required this.app});

  final WebworkAppState app;

  @override
  Widget build(BuildContext context) => WebworkInItsTheme(
    app: app,
    child: const Scaffold(
      key: Key('webwork-application'),
      // One status row (D-D37-3): Forge's, with the fields as this
      // application's item.
      body: WebworkShell(guardsExit: false, drawsStatusLine: false),
    ),
  );
}

/// [child] in Webwork's own theme — light or dark as the roaming
/// `preferences` group and a device theme say, `system` following the
/// brightness Forge is drawn in — below [app]'s scope.
class WebworkInItsTheme extends StatelessWidget {
  const WebworkInItsTheme({super.key, required this.app, required this.child});

  /// The session whose theme choice applies.
  final WebworkAppState app;

  /// What is drawn in the theme.
  final Widget child;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([app.preferences, app.device]),
    builder: (context, _) {
      final mode = app.device.effectiveTheme(
        app.preferences.preferences.themeMode,
      );
      final dark = switch (mode) {
        WebworkThemeMode.light => false,
        WebworkThemeMode.dark => true,
        WebworkThemeMode.system =>
          Theme.of(context).brightness == Brightness.dark,
      };
      return Theme(
        data: dark ? webworkDarkTheme() : webworkLightTheme(),
        child: WebworkAppScope(state: app, child: child),
      );
    },
  );
}

/// The key of the Webwork application's item in Forge's status bar.
const webworkApplicationStatusKey = Key('webwork-application-status');

/// The Webwork application's item in Forge's status bar (D-D37-3): the
/// status line's D4 §2.3 fields — the document's storage and merge state,
/// document, key state, section, dirty state, view mode, the AI trail chip
/// and the clipboard countdown ([WebworkStatusFields]) — in Webwork's theme
/// and status-bar colours, shown while the application is (an application's
/// contributions), flexible so a long field shrinks. The three background
/// indicators are the module's items, in every application.
StatusBarItem webworkApplicationStatusFields(
  ValueListenable<WebworkAppState?> state,
) => StatusBarItem(
  text: const ForgeFixedListenable<String>(''),
  flex: 1,
  isActive: (_) => true,
  builder: (context, _) => ValueListenableBuilder<WebworkAppState?>(
    valueListenable: state,
    builder: (context, app, _) => app == null
        ? const SizedBox.shrink()
        : WebworkInItsTheme(
            app: app,
            child: WebworkStatusFields(
              key: webworkApplicationStatusKey,
              app: app,
            ),
          ),
  ),
);

/// The Webwork application's actions in Forge's command search and native
/// menu while it is shown (D37 §2.2 as amended, item 6): every Webwork
/// action of the session's kit that is not one of the module's own
/// ([moduleActionIds], offered in every application) — the frame's actions
/// (panel toggles, areas, maximize modes, Start fresh, quick capture), Sync
/// now and the formatting sheet. Each runs the session's own action of its
/// id, so it is graded and enabled as there; its key is bound in the
/// application's focus scope, where the shell handles it.
List<ForgeAction> webworkApplicationActions(
  ValueListenable<WebworkAppState?> state, {
  required Set<String> moduleActionIds,
}) {
  final app = state.value;
  if (app == null) return const [];
  ForgeAction? current(String id) =>
      state.value?.kitApi.actionRegistry.getAction(id);
  return [
    for (final action in app.kitApi.actionRegistry.allActions)
      if (action.id.startsWith('webwork.') &&
          !moduleActionIds.contains(action.id))
        ForgeAction(
          id: action.id,
          title: action.title,
          textResolver: action.textResolver,
          authId: action.authId,
          icon: action.icon,
          menu: action.menu,
          group: action.group,
          priority: action.priority,
          defaultShortcut: action.defaultShortcut,
          isEnabled: () => current(action.id)?.isEnabled() ?? false,
          isVisible: () => current(action.id)?.isVisible() ?? false,
          execute: (parameters) async =>
              current(action.id)?.execute(parameters),
        ),
  ];
}

/// Mirrors the right panel's entries that need the user (D4 §2.10's "Needs
/// you": unread and important or urgent, or waiting for a decision) to
/// Forge's `ForgeNotificationManager`, once each, with a *Show* action that
/// activates the Webwork application and opens the entry — so it is seen
/// while another Forge application is shown (D-D37-3 as amended). The
/// entries stay Webwork's model and view.
class WebworkForgeNotificationMirror {
  WebworkForgeNotificationMirror({
    required this.app,
    required this.notifications,
    required this.showApplication,
    required this.textScope,
  }) {
    _feed = app.notifications.changes.listen((_) => _mirror());
    _mirror();
  }

  /// The session whose entries are mirrored.
  final WebworkAppState app;

  /// Forge's notifications.
  final ForgeNotificationManager notifications;

  /// Brings the Webwork application to the front.
  final VoidCallback showApplication;

  /// The module's scope, for the *Show* label.
  final ForgeTextScope textScope;

  final Set<String> _mirrored = {};
  late final StreamSubscription<Object?> _feed;

  void _mirror() {
    for (final entry in app.notifications.entries) {
      if (!entry.needsYou || !_mirrored.add(entry.dedupeKey)) continue;
      // An entry anchored in an encrypted document says only its summary,
      // which never carries the document's content (D4 §2.10).
      final show = textScope.text('application.showNotificationText.label');
      final shown = entry.severity == WebworkNotificationSeverity.info
          ? notifications.showInformation(entry.summary, actions: [show])
          : notifications.showWarning(entry.summary, actions: [show]);
      unawaited(
        shown.then((chosen) {
          if (chosen == show) _open(entry.dedupeKey);
        }),
      );
    }
  }

  void _open(String dedupeKey) {
    showApplication();
    final entry = app.notifications.entryFor(dedupeKey);
    final anchor = entry?.anchors.firstOrNull;
    if (anchor == null || !webworkOpenAnchorNow(app, anchor)) {
      app.revealActivity(notifications: true);
    }
  }

  void dispose() => unawaited(_feed.cancel());
}
