/// The quest view in a pane tab: Forge's [ForgeQuestView] over a quest
/// folder of the Workspace (D36 §11).
library;

import 'package:flutter/widgets.dart';
import 'package:path/path.dart' as p;
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart';
import 'package:tom_forge_quest_view/tom_forge_quest_view.dart';
import 'package:tom_webwork_ui/tom_webwork_ui.dart';

import 'workspace_host.dart';

/// The id the quest view registers under; the folder menu offers it for a
/// quest-shaped folder.
const String webworkQuestViewId = 'quest';

/// The quest folder [tab] shows, absolute (a root may be registered with a
/// relative path).
String webworkQuestFolderOf(WebworkViewTab tab) => p.normalize(
  p.absolute(
    tab.path.isEmpty ? tab.root : p.joinAll([tab.root, ...tab.path.split('/')]),
  ),
);

/// A pane tab showing [ForgeQuestView] over the quest folder [tab] names.
///
/// The view is built once, in `tom_forge_quest_view`'s scope, where the roots
/// mount its texts and declarations. It reads through the Workspace root's
/// file system (its addresses are absolute) and opens a file the way the
/// tree does: inside the root as a tab of the root, else over its own folder.
class WebworkQuestTab extends StatefulWidget {
  const WebworkQuestTab({
    super.key,
    required this.host,
    required this.tab,
    this.pollInterval = const Duration(seconds: 2),
  });

  final WebworkLocalWorkspaceHost host;
  final WebworkViewTab tab;
  final Duration pollInterval;

  @override
  State<WebworkQuestTab> createState() => _WebworkQuestTabState();
}

class _WebworkQuestTabState extends State<WebworkQuestTab> {
  late final ForgeQuestView _view = TomScope.withScope(
    forgeQuestViewScope,
    () => ForgeQuestView(
      fileSystem: widget.host.treeFor(widget.tab.root),
      openFile: _openFile,
      quest: webworkQuestFolderOf(widget.tab),
      pollInterval: widget.pollInterval,
    ),
  );

  void _openFile(Uri uri, {int? line, int? column}) {
    if (!mounted) return;
    final path = p.normalize(uri.toFilePath());
    final root = widget.tab.root;
    final absoluteRoot = p.normalize(p.absolute(root));
    final workspace = WebworkAppState.of(context).workspace;
    if (p.isWithin(absoluteRoot, path)) {
      workspace.openFile(
        root: root,
        path: p.split(p.relative(path, from: absoluteRoot)).join('/'),
      );
    } else {
      workspace.openFile(root: p.dirname(path), path: p.basename(path));
    }
  }

  @override
  Widget build(BuildContext context) => _view.buildMain(context);
}
