import 'package:material_ui/material_ui.dart';
import 'package:tom_ai_trail_ui/tom_ai_trail_ui.dart';
import 'package:tom_area_layout/tom_area_layout.dart';
import 'package:tom_forge_kit/tom_forge_kit.dart' show ForgeTextScope;
import 'package:tom_forge_shared_ui/tom_forge_shared_ui.dart'
    show ForgeDimensions;

import '../content/attachment.dart' show webworkUiScope;
import 'app_state.dart';
import 'areas.dart';
import 'editor_pane.dart';
import 'icon_bar.dart';
import 'status_line.dart';
import '../texts/package_scope.dart';

/// The desktop/tablet shell (D4 §2): Webwork's frame on the area layout
/// (`tom_area_layout`) — the action bar with Webwork's areas
/// ([webworkAreaLayout]), each area's left, middle and bottom panels, the
/// right panel, the icon bar above and the status line below. The frame's
/// keys of D12 §3.3 ([webworkFrameActions]) are bound by [WebworkShell] with
/// the shell's other keys.
///
/// The icon bar and the status line are Webwork's own widgets in the
/// layout's slots until they move onto the shared action and status bars.
class WebworkDesktopShell extends StatelessWidget {
  const WebworkDesktopShell({super.key});

  @override
  Widget build(BuildContext context) {
    final app = WebworkAppState.of(context);
    return TomAreaLayout(
      controller: app.areaLayout,
      iconBar: const WebworkIconBar(),
      statusBar: const WebworkStatusLine(),
    );
  }
}

/// The Documents area's middle panel (D4 §2.1): the editing area with the
/// D13 §12.5 trail panel docked below it, across every pane (D4 §2.2). The
/// panel is absent on a root with no AI transport and no docked run, and
/// closed until opened — by its status-line chip, or by a run starting.
class WebworkDocumentsMiddle extends StatelessWidget {
  const WebworkDocumentsMiddle({super.key});

  @override
  Widget build(BuildContext context) {
    final trail = WebworkAppState.of(context).aiTrail;
    // One shape whether or not the panel shows, so the editing area keeps
    // its state when a build with no trails gains the panel because a run
    // started from the shell was docked (§12.5).
    return ListenableBuilder(
      listenable: trail,
      builder: (context, _) => LayoutBuilder(
        builder: (context, constraints) => Column(
          children: [
            const Expanded(child: _EditingArea()),
            if (trail.isAvailable && trail.isOpen)
              // tom_ai_trail_ui's, made in its package's scope.
              webworkInPackageScope(
                'tom_ai_trail_ui',
                () => TomAiTrailPanel(
                  controller: trail,
                  available: constraints.maxHeight,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// The editing area: the open panes laid out horizontally, each as wide as
/// its share of the panes' weights, with a draggable separator between each
/// two (§2.2).
class _EditingArea extends StatelessWidget {
  const _EditingArea();

  @override
  Widget build(BuildContext context) {
    final app = WebworkAppState.of(context);
    final panes = app.workspace.panes;
    if (panes.every((p) => p.isEmpty)) {
      // Still a drop target: an Explorer node dragged onto an empty editing
      // area opens there (§2.2).
      return const WebworkEmptyPaneTarget(child: _WelcomePane());
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final width =
            constraints.maxWidth -
            ForgeDimensions.dividerHitTarget * (panes.length - 1);
        return Row(
          children: [
            for (var i = 0; i < panes.length; i++) ...[
              if (i > 0)
                TomAreaSeparator(
                  key: Key('webwork-pane-separator-$i'),
                  direction: Axis.vertical,
                  onDrag: (dx) => app.workspace.resizePanes(i, dx, width),
                ),
              Expanded(
                // Flex is an integer; a thousand steps per unit of weight is
                // finer than a pixel at any window size.
                flex: (panes[i].weight * 1000).round().clamp(1, 1 << 30),
                child: WebworkEditorPane(paneIndex: i),
              ),
            ],
          ],
        );
      },
    );
  }
}

class _WelcomePane extends StatelessWidget {
  const _WelcomePane();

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
