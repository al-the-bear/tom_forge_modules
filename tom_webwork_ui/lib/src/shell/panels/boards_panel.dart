import 'package:material_ui/material_ui.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';

import '../app_state.dart';

/// The Boards activity area (D8 §9): every kanban section in the **open
/// set**, independent of which section is showing, and the calendar
/// aggregation until the Calendar area takes it. Its todo list is the Todos
/// area's now (D8 §9 as amended by 03a_woneb11, §11.6), where the rows are
/// the §4 row over items and edit there.
///
/// A board is otherwise reachable only by navigating to the section that
/// defines it, which makes the cross-document half of the D8 §3 aggregation
/// invisible — the index has spanned documents since `woneprpb6` and had no
/// surface. Selecting any row opens its section in the active pane, through the
/// same `openSection` every other panel uses.
///
/// The aggregation itself is [WebworkBoardsOverview] — in `tom_webwork_core`,
/// so what this file contains is the rendering and nothing else.
class WebworkBoardsPanel extends StatefulWidget {
  const WebworkBoardsPanel({super.key});

  @override
  State<WebworkBoardsPanel> createState() => _WebworkBoardsPanelState();
}

class _WebworkBoardsPanelState extends State<WebworkBoardsPanel> {
  @override
  Widget build(BuildContext context) {
    final app = WebworkAppState.of(context);
    final index = WebworkBoardsOverview.build(
      documents: app.workspace.documents,
      annotationsFor: app.annotationsFor,
      // The converged indexes, not freshly built ones. This panel rebuilds on
      // every change event, and building one re-parses every body in every
      // open document — per keystroke, on the frame the user is typing into.
      itemIndexFor: app.itemIndexFor,
      eventIndexFor: app.eventIndexFor,
      documentDefaults: app.categoryDefaults,
    );
    final theme = Theme.of(context);

    if (index.boards.isEmpty && index.events.isEmpty) {
      return const Padding(
        padding: EdgeInsets.all(16),
        child: Text(
          'No boards in the open documents.',
          key: Key('webwork-boards-empty'),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
          child: Text('Boards', style: theme.textTheme.titleSmall),
        ),
        Expanded(
          child: ListView(
            key: const Key('webwork-boards-list'),
            children: [
              for (final board in index.boards)
                ListTile(
                  key: Key('webwork-boards-board-${board.sectionId}'),
                  dense: true,
                  leading: const Icon(Icons.view_kanban_outlined, size: 18),
                  title: Text(board.headline, overflow: TextOverflow.ellipsis),
                  subtitle: Text(
                    '${board.documentLocator} · ${board.columnCount} column'
                    '${board.columnCount == 1 ? '' : 's'}',
                    overflow: TextOverflow.ellipsis,
                  ),
                  onTap: () => app.tabs.openSection(
                    locator: board.documentLocator,
                    sectionId: board.sectionId,
                  ),
                ),
              if (index.events.isNotEmpty) ...[
                const Divider(height: 1),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                  child: Text('Events', style: theme.textTheme.titleSmall),
                ),
                for (final event in index.events)
                  ListTile(
                    key: Key('webwork-boards-event-${event.event.payload.id}'),
                    dense: true,
                    leading: Icon(
                      event.source == WebworkIndexSource.collaboration
                          ? Icons.people_outline
                          : Icons.event,
                      size: 18,
                    ),
                    title: Text(
                      event.event.payload.title,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: Text(
                      '${event.documentLocator} · ${event.source.name}',
                      overflow: TextOverflow.ellipsis,
                    ),
                    // A sidecar event opens the section it is *anchored on*,
                    // which is the §5 "open-section pattern" and not a calendar
                    // section at all — the same rule the day list follows.
                    onTap: () => app.tabs.openSection(
                      locator: event.documentLocator,
                      sectionId: event.sectionId,
                    ),
                  ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}
