import 'package:material_ui/material_ui.dart';

import 'app_state.dart';
import 'areas.dart';
import 'icon_bar.dart';
import 'status_line.dart';

export 'welcome_pane.dart' show WebworkWelcomePane;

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
  const WebworkDesktopShell({super.key, this.drawsStatusLine = true});

  /// Whether the status line is drawn ([WebworkShell.drawsStatusLine]).
  final bool drawsStatusLine;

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
        statusItems: drawsStatusLine ? (_) => webworkStatusItems(app) : null,
        statusRebuild: app,
      ),
    );
  }
}
