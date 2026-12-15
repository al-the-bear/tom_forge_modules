import 'package:flutter/material.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart' show TomScope;
import 'package:tom_rich_text_editor/toolbar.dart';

import 'app_state.dart';

/// D4 §2.4 group 3, and D6 §4's **single** rich-text toolbar.
///
/// It is `tom_rich_text_editor`'s tool bar ([TomRichTextToolbar]),
/// commanding the rich-text body of the active tab through the sink that body
/// registered. With none registered every control is **disabled, not
/// absent**: the group is permanent chrome, and a row that appears and
/// disappears as the caret moves is a row the other buttons shift under.
///
/// The controls are the closed command set of the module's `commands.dart`.
/// A content type adds nothing here and ships no formatting control of its
/// own. Its texts and grades are the module's (scope `tom_rich_text_editor`),
/// which every root mounts.
class WebworkFormattingGroup extends StatelessWidget {
  const WebworkFormattingGroup({super.key, this.wrap = false});

  /// Lays the controls out in rows that wrap rather than one row: the phone's
  /// sheet, where a single row would put most controls off-screen.
  final bool wrap;

  @override
  Widget build(BuildContext context) {
    final app = WebworkAppState.of(context);
    final tab = app.workspace.activeTab;
    final sink = tab == null
        ? null
        : app.richText.sinkFor(tab.documentLocator, tab.sectionId);
    return TomScope.withScope(
      'tom_rich_text_editor',
      () => TomRichTextToolbar(sink: sink, wrap: wrap),
    );
  }
}

/// The formatting group as a bottom sheet, for the §3.1 reduced phone row,
/// which has room for one button and not for seventeen.
Future<void> showWebworkFormattingSheet(BuildContext context) {
  final app = WebworkAppState.of(context);
  return showModalBottomSheet<void>(
    context: context,
    builder: (sheet) => WebworkAppScope(
      state: app,
      child: const SafeArea(
        child: Padding(
          key: Key('webwork-format-sheet'),
          padding: EdgeInsets.all(8),
          child: WebworkFormattingGroup(wrap: true),
        ),
      ),
    ),
  );
}
