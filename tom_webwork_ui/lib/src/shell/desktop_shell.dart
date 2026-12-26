import 'package:material_ui/material_ui.dart';
import 'package:tom_ai_trail_ui/tom_ai_trail_ui.dart';
import 'package:tom_forge_kit/tom_forge_kit.dart' show ForgeTextScope;

import '../content/attachment.dart' show webworkUiScope;
import 'app_state.dart';
import 'areas.dart';
import 'icon_bar.dart';
import 'status_line.dart';
import '../texts/package_scope.dart';

/// The desktop/tablet shell (D4 §2): Webwork's frame on the area layout
/// (`tom_area_layout`) — the action bar with Webwork's areas
/// ([webworkAreaLayout]), each area's left, middle and bottom panels, the
/// right panel, the icon bar above and the status line below. The keys of
/// the frame's actions (D12 §3.3, [webworkFrameActions]) are the kit's,
/// routed by [WebworkShell].
///
/// The icon bar is the action table's groups on the shared action bar
/// ([webworkIconBarGroups]); the status line is the shared status bar with
/// Webwork's fields and indicators as its items ([webworkStatusItems]), in
/// Webwork's colours ([webworkFrameTheme]).
class WebworkDesktopShell extends StatelessWidget {
  const WebworkDesktopShell({super.key});

  @override
  Widget build(BuildContext context) {
    final app = WebworkAppState.of(context);
    return Theme(
      // The status line in Webwork's colours (webworkStatusBarTheme).
      data: webworkFrameTheme(Theme.of(context)),
      child: TomAreaLayout(
        controller: app.areaLayout,
        api: app.kitApi,
        // D4 §2.4: the icon bar is the action table's groups, drawn by the
        // shared action bar from the kit's actions.
        iconBarGroups: (_) => webworkIconBarGroups(app),
        // D4 §2.3: the status line is the shared status bar with Webwork's
        // fields and indicators as its items.
        statusItems: (_) => webworkStatusItems(app),
        statusRebuild: app,
      ),
    );
  }
}

/// The D13 §12.5 trail panel docked below the Documents area's panes,
/// across every pane (D4 §2.2). Absent on a root with no AI transport and
/// no docked run, and closed until opened — by its status-line chip, or by a
/// run starting.
class WebworkTrailDock extends StatelessWidget {
  const WebworkTrailDock({super.key, required this.available});

  /// The Documents area's middle panel height: the panel never takes more
  /// than it leaves the panes.
  final double available;

  @override
  Widget build(BuildContext context) {
    final trail = WebworkAppState.of(context).aiTrail;
    return ListenableBuilder(
      listenable: trail,
      builder: (context, _) => !(trail.isAvailable && trail.isOpen)
          ? const SizedBox.shrink()
          // tom_ai_trail_ui's, made in its package's scope.
          : webworkInPackageScope(
              'tom_ai_trail_ui',
              () => TomAiTrailPanel(controller: trail, available: available),
            ),
    );
  }
}

/// What the Documents area shows with nothing open — still a drop target
/// for an Explorer row (the layout's).
class WebworkWelcomePane extends StatelessWidget {
  const WebworkWelcomePane({super.key});

  @override
  Widget build(BuildContext context) {
    final textScope = ForgeTextScope(webworkUiScope());
    return Center(
      child: Text(
        textScope.text('areas.documents.welcomeText.label'),
        style: Theme.of(context).textTheme.bodyMedium
            ?.copyWith(fontStyle: FontStyle.italic),
      ),
    );
  }
}
