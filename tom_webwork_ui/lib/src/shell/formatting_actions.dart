/// The D6 §4 formatting group as a table of commands, for a host that offers
/// formatting through its own menus and shortcuts rather than the shell's
/// toolbar — Forge, which turns each entry into a `ForgeAction`.
///
/// Each entry commands the body registered with `WebworkAppState.richText`,
/// through the same [TomRichTextCommand]s [WebworkFormattingGroup] sends,
/// so a command means the same thing whichever host sends it.
library;

import 'package:material_ui/material_ui.dart';
import 'package:tom_rich_text_editor/toolbar.dart';

import 'formatting_group.dart';

/// One formatting command a host can offer.
@immutable
class WebworkFormattingAction {
  const WebworkFormattingAction({
    required this.id,
    required this.label,
    required this.icon,
    required this.command,
    this.needsRange = false,
  });

  /// A stable id, `webwork.format.<name>`.
  final String id;
  final String label;
  final IconData icon;

  /// The command for [sink]'s state, or null when the user declined (a
  /// dialog asked for a link address or a colour). Asked on the context of
  /// the host's rendering, which dialogs are raised from.
  final Future<TomRichTextCommand?> Function(
    BuildContext context,
    TomRichTextState state,
  )
  command;

  /// Whether the command acts on selected text, so is offered only with a
  /// range — a link and the two colours, as on the toolbar.
  final bool needsRange;

  /// Whether [sink] can take this command now.
  bool offeredBy(TomRichTextCommandSink sink) {
    if (needsRange && !sink.state.hasRange) return false;
    return sink.supports(_probe);
  }

  /// The command [offeredBy] asks about, without a dialog.
  TomRichTextCommand get _probe => switch (id) {
    _linkId => const TomSetLink(''),
    _textColorId => const TomSetTextColor(null),
    _backgroundColorId => const TomSetBackgroundColor(null),
    _ => _fixed[id]!,
  };

  /// Whether the command is on in [state] — a mark of the selection, the
  /// block type the caret is in — for a toggle on the icon bar; null for a
  /// command that is no toggle (a link, a colour, indent, an insertion).
  bool? selectedIn(TomRichTextState state) => switch (_fixed[id]) {
    TomToggleMark(:final mark) => state.marks.contains(mark),
    TomSetBlock(:final block, :final level) =>
      state.block == block &&
          (block != TomRichTextBlock.heading || state.headingLevel == level),
    _ => null,
  };

  /// Whether the command is a toggle on the icon bar ([selectedIn] answers
  /// for it).
  bool get isToggle => _fixed[id] is TomToggleMark || _fixed[id] is TomSetBlock;

  /// Runs the command on [sink].
  Future<void> run(BuildContext context, TomRichTextCommandSink sink) async {
    if (!offeredBy(sink)) return;
    final command = await this.command(context, sink.state);
    if (command != null) await sink.apply(command);
  }
}

const _linkId = 'webwork.format.link';
const _textColorId = 'webwork.format.textColor';
const _backgroundColorId = 'webwork.format.backgroundColor';

/// The commands that need no dialog, by id: what [_probe] asks about.
final Map<String, TomRichTextCommand> _fixed = {
  for (final mark in TomRichTextMark.values)
    'webwork.format.${mark.name}': TomToggleMark(mark),
  'webwork.format.paragraph': const TomSetBlock(TomRichTextBlock.paragraph),
  for (final level in [1, 2, 3])
    'webwork.format.heading$level': TomSetBlock(
      TomRichTextBlock.heading,
      level: level,
    ),
  'webwork.format.quote': const TomSetBlock(TomRichTextBlock.quote),
  'webwork.format.bulletedList': const TomSetBlock(
    TomRichTextBlock.bulletedList,
  ),
  'webwork.format.numberedList': const TomSetBlock(
    TomRichTextBlock.numberedList,
  ),
  'webwork.format.todoList': const TomSetBlock(TomRichTextBlock.todoList),
  'webwork.format.codeBlock': const TomSetBlock(TomRichTextBlock.code),
  'webwork.format.indent': const TomIndent(),
  'webwork.format.outdent': const TomOutdent(),
  'webwork.format.divider': const TomInsertDivider(),
  'webwork.format.pageBreak': const TomInsertPageBreak(),
};

/// A block command that toggles back to a paragraph when the block already
/// is [block] — what the toolbar's list and code buttons do.
Future<TomRichTextCommand?> Function(BuildContext, TomRichTextState)
_toggleBlock(TomRichTextBlock block) =>
    (_, state) async =>
        TomSetBlock(state.block == block ? TomRichTextBlock.paragraph : block);

/// Every formatting command, in the toolbar's order.
final List<WebworkFormattingAction> webworkFormattingActions = [
  for (final mark in TomRichTextMark.values)
    WebworkFormattingAction(
      id: 'webwork.format.${mark.name}',
      label: switch (mark) {
        TomRichTextMark.bold => 'Bold',
        TomRichTextMark.italic => 'Italic',
        TomRichTextMark.underline => 'Underline',
        TomRichTextMark.strikethrough => 'Strikethrough',
        TomRichTextMark.code => 'Inline code',
      },
      icon: switch (mark) {
        TomRichTextMark.bold => Icons.format_bold,
        TomRichTextMark.italic => Icons.format_italic,
        TomRichTextMark.underline => Icons.format_underlined,
        TomRichTextMark.strikethrough => Icons.format_strikethrough,
        TomRichTextMark.code => Icons.code,
      },
      command: (_, _) async => TomToggleMark(mark),
    ),
  WebworkFormattingAction(
    id: _linkId,
    label: 'Link',
    icon: Icons.link,
    needsRange: true,
    command: (context, _) async =>
        switch (await showTomRichTextLinkDialog(context)) {
          null => null,
          (final String? href,) => TomSetLink(href),
        },
  ),
  WebworkFormattingAction(
    id: _textColorId,
    label: 'Text colour',
    icon: Icons.format_color_text,
    needsRange: true,
    command: (context, _) async =>
        switch (await showWebworkColorDialog(context, title: 'Text colour')) {
          null => null,
          (final String? color,) => TomSetTextColor(color),
        },
  ),
  WebworkFormattingAction(
    id: _backgroundColorId,
    label: 'Background colour',
    icon: Icons.format_color_fill,
    needsRange: true,
    command: (context, _) async => switch (await showWebworkColorDialog(
      context,
      title: 'Background colour',
    )) {
      null => null,
      (final String? color,) => TomSetBackgroundColor(color),
    },
  ),
  WebworkFormattingAction(
    id: 'webwork.format.paragraph',
    label: 'Paragraph',
    icon: Icons.notes,
    command: (_, _) async => const TomSetBlock(TomRichTextBlock.paragraph),
  ),
  for (final level in [1, 2, 3])
    WebworkFormattingAction(
      id: 'webwork.format.heading$level',
      label: 'Heading $level',
      // One icon per level: three alike would read as one button repeated.
      icon: switch (level) {
        1 => Icons.looks_one_outlined,
        2 => Icons.looks_two_outlined,
        _ => Icons.looks_3_outlined,
      },
      command: (_, _) async =>
          TomSetBlock(TomRichTextBlock.heading, level: level),
    ),
  WebworkFormattingAction(
    id: 'webwork.format.quote',
    label: 'Quote',
    icon: Icons.format_quote,
    command: _toggleBlock(TomRichTextBlock.quote),
  ),
  WebworkFormattingAction(
    id: 'webwork.format.bulletedList',
    label: 'Bulleted list',
    icon: Icons.format_list_bulleted,
    command: _toggleBlock(TomRichTextBlock.bulletedList),
  ),
  WebworkFormattingAction(
    id: 'webwork.format.numberedList',
    label: 'Numbered list',
    icon: Icons.format_list_numbered,
    command: _toggleBlock(TomRichTextBlock.numberedList),
  ),
  WebworkFormattingAction(
    id: 'webwork.format.todoList',
    label: 'Checklist',
    icon: Icons.checklist,
    command: _toggleBlock(TomRichTextBlock.todoList),
  ),
  WebworkFormattingAction(
    id: 'webwork.format.outdent',
    label: 'Decrease indent',
    icon: Icons.format_indent_decrease,
    command: (_, _) async => const TomOutdent(),
  ),
  WebworkFormattingAction(
    id: 'webwork.format.indent',
    label: 'Increase indent',
    icon: Icons.format_indent_increase,
    command: (_, _) async => const TomIndent(),
  ),
  WebworkFormattingAction(
    id: 'webwork.format.codeBlock',
    label: 'Code block',
    icon: Icons.terminal,
    command: _toggleBlock(TomRichTextBlock.code),
  ),
  WebworkFormattingAction(
    id: 'webwork.format.divider',
    label: 'Divider',
    icon: Icons.horizontal_rule,
    command: (_, _) async => const TomInsertDivider(),
  ),
  WebworkFormattingAction(
    id: 'webwork.format.pageBreak',
    label: 'Page break',
    icon: Icons.insert_page_break,
    command: (_, _) async => const TomInsertPageBreak(),
  ),
];

/// Asks for a colour from [tomRichTextPalette], or none: a record
/// holding the colour (null for none), or null when dismissed.
Future<(String?,)?> showWebworkColorDialog(
  BuildContext context, {
  required String title,
}) => showDialog<(String?,)>(
  context: context,
  // Scrollable as a whole, title included: at double text on a phone the
  // palette is taller than the screen.
  builder: (context) => AlertDialog(
    key: const Key('webwork-format-color-dialog'),
    scrollable: true,
    title: Text(title),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SimpleDialogOption(
          key: const Key('webwork-format-color-none'),
          onPressed: () => Navigator.pop(context, (null,)),
          child: const Text('None'),
        ),
        for (final entry in tomRichTextPalette.entries)
          SimpleDialogOption(
            key: Key('webwork-format-color-${entry.key}'),
            onPressed: () => Navigator.pop(context, (entry.value,)),
            child: Row(
              children: [
                Container(
                  width: 14,
                  height: 14,
                  color: Color(
                    0xFF000000 | int.parse(entry.value.substring(1), radix: 16),
                  ),
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    '${entry.key[0].toUpperCase()}${entry.key.substring(1)}',
                  ),
                ),
              ],
            ),
          ),
      ],
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
    ],
  ),
);
