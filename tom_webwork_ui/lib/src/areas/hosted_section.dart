/// A section drawn in an area's middle panel (D4 §2.1): the section frame
/// and its registered body over a tab of its own, held by this widget rather
/// than by the Documents panes — the tabs know it as a hosted tab
/// (`WebworkTabs.hostTab`), so its grade's read-only hold is kept. The
/// Boards, Passwords and Scripting areas show their sections through it,
/// and the shell names no content-type package: the body is the registry's.
library;

import 'package:material_ui/material_ui.dart';
import 'package:tom_area_layout/tom_area_layout.dart' show TomAreaCustomMiddle;
import 'package:tom_forge_kit/tom_forge_kit.dart' show ForgeEditor;

import '../shell/app_state.dart';
import '../tabs/tab_editor.dart';
import '../controller/workspace_controller.dart' show WebworkTab;

/// The section [sectionId] of the open document [locator], with its frame.
class WebworkHostedSection extends StatefulWidget {
  const WebworkHostedSection({
    super.key,
    required this.app,
    required this.locator,
    required this.sectionId,
    this.editor,
  });

  final WebworkAppState app;
  final String locator;
  final String sectionId;

  /// Where the section's editor is published while it is shown — the area's
  /// [TomAreaCustomMiddle.editor], so the frame's undo and redo act on the
  /// section's document.
  final ValueNotifier<ForgeEditor?>? editor;

  @override
  State<WebworkHostedSection> createState() => _WebworkHostedSectionState();
}

class _WebworkHostedSectionState extends State<WebworkHostedSection> {
  late WebworkTab _tab;
  late WebworkTabEditor _editor;

  void _host() {
    _tab = WebworkTab(
      documentLocator: widget.locator,
      sectionId: widget.sectionId,
    );
    _editor = WebworkTabEditor(_tab)..history = widget.app.historyOfTab(_tab);
    // The tabs tell their listeners; a section changed while the panel is
    // being built is hosted once the frame is done.
    final tab = _tab;
    final tabs = widget.app.tabs;
    final editor = _editor;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !identical(tab, _tab)) return;
      tabs.hostTab(tab);
      widget.editor?.value = editor;
    });
  }

  void _unhost(WebworkAppState app, WebworkTab tab) => WidgetsBinding.instance
      .addPostFrameCallback((_) => app.tabs.unhostTab(tab));

  @override
  void initState() {
    super.initState();
    _host();
  }

  @override
  void didUpdateWidget(WebworkHostedSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.locator != widget.locator ||
        oldWidget.sectionId != widget.sectionId ||
        !identical(oldWidget.app, widget.app)) {
      _unhost(oldWidget.app, _tab);
      _host();
    }
  }

  @override
  void dispose() {
    _unhost(widget.app, _tab);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.app.tabs,
    builder: (context, _) => KeyedSubtree(
      key: ValueKey('webwork-hosted-${widget.locator}#${widget.sectionId}'),
      child: _editor.buildMain(context),
    ),
  );
}
