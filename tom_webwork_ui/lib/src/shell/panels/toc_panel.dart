/// The Documents area's Outline tab (D4 §6.3, W16).
library;

import 'package:material_ui/material_ui.dart';
import 'package:tom_forge_kit/tom_forge_kit.dart' show ForgeTextScope;
import 'package:tom_webwork_export/tom_webwork_export.dart';

import '../../content/attachment.dart' show webworkUiScope;
import '../../texts/resolve_text.dart';
import '../app_state.dart';

/// The Outline tab (D4 §6.3): the auto-generated headline table of contents
/// of the *active* document, over [WebworkTocVisitor]. Selecting an entry
/// opens that section in the active pane; the phone shows it as its
/// Contents tab.
class WebworkTocPanel extends StatelessWidget {
  const WebworkTocPanel({super.key});

  static const _visitor = WebworkTocVisitor();

  @override
  Widget build(BuildContext context) {
    final app = WebworkAppState.of(context);
    final textScope = ForgeTextScope(webworkUiScope());
    final tab = app.tabs.activeTab;
    final doc = tab == null ? null : app.workspace.documentFor(tab);
    if (tab == null || doc == null) {
      return Center(
        child: Text(
          textScope.text('areas.documents.outline.noDocumentText.label'),
          style: Theme.of(context).textTheme.bodySmall
              ?.copyWith(fontStyle: FontStyle.italic),
        ),
      );
    }
    // Resolved against the open documents: a D2 §6 TOC of a document with
    // cross-document children is as incomplete as a print of one, and for
    // the same reason — nobody was telling the walk where to look.
    final entries = _visitor.headlines(
      doc,
      resolver: app.resolver,
      text: webworkResolveText,
    );
    return ListView(
      key: const Key('webwork-toc'),
      children: [
        for (final entry in entries)
          ListTile(
            dense: true,
            contentPadding: EdgeInsets.only(
              left: 8.0 + entry.depth * 14,
              right: 8,
            ),
            title: Text(
              entry.headline,
              overflow: TextOverflow.ellipsis,
              style: entry.unresolved
                  ? const TextStyle(fontStyle: FontStyle.italic)
                  : null,
            ),
            onTap: entry.unresolved
                ? null
                : () => app.tabs.openSection(
                    locator: tab.documentLocator,
                    sectionId: entry.sectionId,
                  ),
          ),
      ],
    );
  }
}
