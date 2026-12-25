/// One document's tabs in a host that gives every document an editor of its
/// own — Forge (D12 §2.2): its section tabs and the one last in front, over
/// the one session's tabs.
library;

import 'package:material_ui/material_ui.dart';

import '../controller/workspace_controller.dart';
import '../lifecycle/close_flow.dart';
import '../shell/app_state.dart';
import 'tab_editor.dart';

/// The section tabs of [documentLocator] as a row, and below it the tab of
/// them last in front (`WebworkTabs.latestTabFor`), drawn as the Documents
/// area draws it ([webworkPaneTabBody]). Splitting is the host's.
class WebworkDocumentView extends StatelessWidget {
  const WebworkDocumentView({super.key, required this.documentLocator});

  /// The document shown.
  final String documentLocator;

  @override
  Widget build(BuildContext context) {
    final app = WebworkAppState.of(context);
    final tabs = app.tabs;
    final front = tabs.latestTabFor(documentLocator);
    final own = [
      for (final tab in tabs.sectionTabs)
        if (tab.documentLocator == documentLocator) tab,
    ];
    return Column(
      children: [
        SingleChildScrollView(
          key: const Key('webwork-tab-row'),
          scrollDirection: Axis.horizontal,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 36),
            child: Row(
              children: [
                for (final tab in own)
                  _TabChip(tab: tab, selected: identical(tab, front)),
              ],
            ),
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: front == null
              ? const SizedBox.expand()
              : KeyedSubtree(
                  key: ObjectKey(front),
                  child: webworkPaneTabBody(context, app, front),
                ),
        ),
      ],
    );
  }
}

class _TabChip extends StatelessWidget {
  const _TabChip({required this.tab, required this.selected});

  final WebworkTab tab;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final app = WebworkAppState.of(context);
    final title = app.workspace.sectionFor(tab)?.headline ?? tab.sectionId;
    final dirty = app.workspace.isDirty(tab.documentLocator);
    return InkWell(
      onTap: () => app.tabs.activateTab(tab),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8),
        decoration: BoxDecoration(
          color: selected
              ? Theme.of(context).colorScheme.surfaceContainerHighest
              : null,
          border: const Border(right: BorderSide(width: 0.5)),
        ),
        child: Row(
          children: [
            if (dirty)
              const Padding(
                padding: EdgeInsets.only(right: 4),
                child: Icon(Icons.circle, size: 8),
              ),
            Text(title),
            const SizedBox(width: 4),
            InkWell(
              onTap: () => runWebworkCloseTab(context, tab),
              child: const Icon(Icons.close, size: 14),
            ),
          ],
        ),
      ),
    );
  }
}
