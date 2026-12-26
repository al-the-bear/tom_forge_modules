/// The Webwork full-screen application (D37 §2): Webwork's shell as one view
/// filling Forge's content area.
library;

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tom_forge_ui/tom_forge_ui.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart' show WebworkThemeMode;
import 'package:tom_webwork_ui/tom_webwork_ui.dart';

/// The id of the Webwork full-screen application in Forge's registry.
const webworkApplicationId = 'webwork';

/// The view of the Webwork full-screen application: **the same shell the
/// standalone app shows** (`WebworkShell` — Explorer and the activity areas,
/// panes and tabs, the icon bar, the status line, Settings, the AI trail
/// panel) over the module's one session state, so no feature exists in only
/// one of the two (D37 §2.1).
///
/// It draws in Webwork's own themes — light or dark as the roaming
/// `preferences` group (and a device theme, when this device states one) say,
/// `system` following the brightness Forge is drawn in — so the shell looks
/// as it does standalone. Forge keeps its title bar and status bar around it
/// (D37); keys the shell does not handle reach Forge's global shortcuts.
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
        child: WebworkAppScope(
          state: app,
          child: const Scaffold(
            key: Key('webwork-application'),
            body: WebworkShell(guardsExit: false),
          ),
        ),
      );
    },
  );
}
