import 'package:material_ui/material_ui.dart';

import 'package:tom_core_kernel_base/tom_core_kernel_base.dart'
    show TomTexts, TomAuthState;

import '../../controller/md_editor_controller.dart';
import '../../debug/md_editor_debug.dart';
import '../../settings/md_editor_settings.dart';
import '../../text/md_editor_texts.dart';
import '../../theme/md_editor_theme.dart';

/// Toolbar widget providing markdown formatting actions.
///
/// Displays buttons for common markdown operations: text formatting,
/// structural elements, undo/redo, and save.
///
/// While the editor is read-only ([MdEditorSettings.readOnly]) the buttons
/// that change the document are hidden, or, with a [readOnlyTooltip], shown
/// greyed out with that tooltip; search stays.
class MdEditorToolbar extends StatelessWidget {
  const MdEditorToolbar({
    super.key,
    required this.controller,
    required this.theme,
    required this.settings,
    this.onSave,
    this.onToggleSearch,
    this.showSearch = false,
    this.readOnlyTooltip,
  });

  final MdEditorController controller;
  final MdEditorTheme theme;
  final MdEditorSettings settings;
  final VoidCallback? onSave;
  final VoidCallback? onToggleSearch;
  final bool showSearch;

  /// The tooltip of the buttons that change the document while the editor
  /// is read-only; they are then shown greyed out instead of hidden.
  final String? readOnlyTooltip;

  /// Whether the buttons that change the document are shown.
  bool get _showsEditing => !settings.readOnly || readOnlyTooltip != null;

  @override
  Widget build(BuildContext context) {
    final basic = theme.basic;
    final texts = MdEditorTexts.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: basic.surfaceVariant,
        border: Border(bottom: BorderSide(color: basic.border, width: 0.5)),
      ),
      child: Row(
        children: [
          if (_showsEditing) ...[
            ?_editButton(
              basic,
              texts,
              texts.auth('toolbar.undoIconButton'),
              Icons.undo,
              texts.text('toolbar.undoIconButton.tooltip'),
              controller.canUndo ? controller.undo : null,
            ),
            ?_editButton(
              basic,
              texts,
              texts.auth('toolbar.redoIconButton'),
              Icons.redo,
              texts.text('toolbar.redoIconButton.tooltip'),
              controller.canRedo ? controller.redo : null,
            ),
            _divider(basic),
            ?_editButton(
              basic,
              texts,
              texts.auth('toolbar.boldIconButton'),
              Icons.format_bold,
              texts.text('toolbar.boldIconButton.tooltip'),
              () => _wrapSelection('**', texts),
            ),
            ?_editButton(
              basic,
              texts,
              texts.auth('toolbar.italicIconButton'),
              Icons.format_italic,
              texts.text('toolbar.italicIconButton.tooltip'),
              () => _wrapSelection('*', texts),
            ),
            ?_editButton(
              basic,
              texts,
              texts.auth('toolbar.strikethroughIconButton'),
              Icons.format_strikethrough,
              texts.text('toolbar.strikethroughIconButton.tooltip'),
              () => _wrapSelection('~~', texts),
            ),
            ?_editButton(
              basic,
              texts,
              texts.auth('toolbar.inlineCodeIconButton'),
              Icons.code,
              texts.text('toolbar.inlineCodeIconButton.tooltip'),
              () => _wrapSelection('`', texts),
            ),
            _divider(basic),
            ?_editButton(
              basic,
              texts,
              texts.auth('toolbar.linkIconButton'),
              Icons.link,
              texts.text('toolbar.linkIconButton.tooltip'),
              () => _insertLink(texts),
            ),
            ?_editButton(
              basic,
              texts,
              texts.auth('toolbar.imageIconButton'),
              Icons.image,
              texts.text('toolbar.imageIconButton.tooltip'),
              () => _insertImage(texts),
            ),
            _divider(basic),
            ?_headingDropdown(context, basic, texts),
            _divider(basic),
            ?_editButton(
              basic,
              texts,
              texts.auth('toolbar.bulletListIconButton'),
              Icons.format_list_bulleted,
              texts.text('toolbar.bulletListIconButton.tooltip'),
              () => _insertPrefix('- ', texts),
            ),
            ?_editButton(
              basic,
              texts,
              texts.auth('toolbar.numberedListIconButton'),
              Icons.format_list_numbered,
              texts.text('toolbar.numberedListIconButton.tooltip'),
              () => _insertPrefix('1. ', texts),
            ),
            ?_editButton(
              basic,
              texts,
              texts.auth('toolbar.taskListIconButton'),
              Icons.check_box_outlined,
              texts.text('toolbar.taskListIconButton.tooltip'),
              () => _insertPrefix('- [ ] ', texts),
            ),
            _divider(basic),
            ?_editButton(
              basic,
              texts,
              texts.auth('toolbar.codeBlockIconButton'),
              Icons.data_object,
              texts.text('toolbar.codeBlockIconButton.tooltip'),
              () => _insertCodeBlock(texts),
            ),
            ?_editButton(
              basic,
              texts,
              texts.auth('toolbar.tableIconButton'),
              Icons.table_chart,
              texts.text('toolbar.tableIconButton.tooltip'),
              () => _insertTable(texts),
            ),
            ?_editButton(
              basic,
              texts,
              texts.auth('toolbar.horizontalRuleIconButton'),
              Icons.horizontal_rule,
              texts.text('toolbar.horizontalRuleIconButton.tooltip'),
              _insertHorizontalRule,
            ),
            _divider(basic),
            ?_editButton(
              basic,
              texts,
              texts.auth('toolbar.addSectionIconButton'),
              Icons.add,
              texts.text('toolbar.addSectionIconButton.tooltip'),
              () => _addSection(texts),
            ),
          ],
          ?_gradedButton(
            basic,
            texts,
            texts.auth('toolbar.searchIconButton'),
            Icons.search,
            texts.text('toolbar.searchIconButton.tooltip'),
            onToggleSearch,
            active: showSearch,
          ),
          const Spacer(),
          if (onSave != null && _showsEditing)
            ?_editButton(
              basic,
              texts,
              texts.auth('toolbar.saveIconButton'),
              Icons.save,
              texts.text('toolbar.saveIconButton.tooltip'),
              onSave,
            ),
        ],
      ),
    );
  }

  /// A button that changes the document, by its [grade]: left out when the
  /// grade hides it; greyed out with [readOnlyTooltip] while the editor is
  /// read-only, or with the not-permitted text when the grade does not let
  /// the user use it.
  Widget? _editButton(
    MdBasicTheme basic,
    TomTexts texts,
    TomAuthState grade,
    IconData icon,
    String tooltip,
    VoidCallback? onTap,
  ) {
    if (!grade.isVisible) return null;
    if (settings.readOnly) {
      return _button(basic, icon, readOnlyTooltip ?? tooltip, null);
    }
    if (!grade.isInteractive) {
      return _button(basic, icon, texts.notPermitted, null);
    }
    return _button(basic, icon, tooltip, onTap);
  }

  /// A button that does not change the document, by its [grade]: left out
  /// when the grade hides it, greyed out with the not-permitted text when
  /// the grade does not let the user use it.
  Widget? _gradedButton(
    MdBasicTheme basic,
    TomTexts texts,
    TomAuthState grade,
    IconData icon,
    String tooltip,
    VoidCallback? onTap, {
    bool active = false,
  }) {
    if (!grade.isVisible) return null;
    if (!grade.isInteractive) {
      return _button(basic, icon, texts.notPermitted, null, active: active);
    }
    return _button(basic, icon, tooltip, onTap, active: active);
  }

  Widget _button(
    MdBasicTheme basic,
    IconData icon,
    String tooltip,
    VoidCallback? onTap, {
    bool active = false,
  }) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(4),
        child: Container(
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            color: active ? basic.accent.withValues(alpha: 0.15) : null,
            borderRadius: BorderRadius.circular(4),
          ),
          child: Icon(
            icon,
            size: 18,
            color: onTap != null ? basic.text : basic.textMuted,
          ),
        ),
      ),
    );
  }

  Widget _divider(MdBasicTheme basic) {
    return Container(
      width: 1,
      height: 20,
      margin: const EdgeInsets.symmetric(horizontal: 4),
      color: basic.border,
    );
  }

  Widget? _headingDropdown(
    BuildContext context,
    MdBasicTheme basic,
    TomTexts texts,
  ) {
    final grade = texts.auth('toolbar.headingLevelSelect');
    if (!grade.isVisible) return null;
    final label = texts.text('toolbar.headingLevelSelect.tooltip');
    final locked = settings.readOnly || !grade.isInteractive;
    final tooltip = settings.readOnly
        ? (readOnlyTooltip ?? label)
        : (grade.isInteractive ? label : texts.notPermitted);
    return PopupMenuButton<int>(
      tooltip: tooltip,
      enabled: !locked,
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints(),
      child: Container(
        padding: const EdgeInsets.all(6),
        child: Icon(
          Icons.title,
          size: 18,
          color: locked ? basic.textMuted : basic.text,
        ),
      ),
      onSelected: (level) => _insertHeading(level, texts),
      itemBuilder: (_) => List.generate(6, (i) {
        final level = i + 1;
        return PopupMenuItem(
          value: level,
          child: Text('H$level — ${'#' * level}'),
        );
      }),
    );
  }

  // ── Formatting actions ──

  void _wrapSelection(String marker, TomTexts texts) {
    try {
      final section = controller.selectedSection;
      if (section == null) return;
      final text = section.text;
      final selected = texts.text('toolbar.selectedTextText.label');
      final wrapped = '$marker $selected $marker';
      controller.updateSectionText(section, '$text\n$wrapped');
    } catch (e, st) {
      MdEditorDebug.logger.error('Error wrapping selection', e, st);
    }
  }

  void _insertLink(TomTexts texts) {
    try {
      final section = controller.selectedSection;
      if (section == null) return;
      final label = texts.text('toolbar.linkTextText.label');
      final url = texts.text('toolbar.linkUrlText.label');
      controller.updateSectionText(section, '${section.text}\n[$label]($url)');
    } catch (e, st) {
      MdEditorDebug.logger.error('Error inserting link', e, st);
    }
  }

  void _insertImage(TomTexts texts) {
    try {
      final section = controller.selectedSection;
      if (section == null) return;
      final alt = texts.text('toolbar.imageAltText.label');
      final url = texts.text('toolbar.imageUrlText.label');
      controller.updateSectionText(section, '${section.text}\n![$alt]($url)');
    } catch (e, st) {
      MdEditorDebug.logger.error('Error inserting image', e, st);
    }
  }

  void _insertHeading(int level, TomTexts texts) {
    try {
      final prefix = '#' * level;
      final headline = texts.text('toolbar.newHeadingText.label');
      controller.insertSection(
        parent: null,
        index: controller.document.sections.length,
        level: level,
        headline: '$prefix $headline',
      );
    } catch (e, st) {
      MdEditorDebug.logger.error('Error inserting heading', e, st);
    }
  }

  void _insertPrefix(String prefix, TomTexts texts) {
    try {
      final section = controller.selectedSection;
      if (section == null) return;
      final item = texts.text('toolbar.listItemText.label');
      controller.updateSectionText(section, '${section.text}\n$prefix$item');
    } catch (e, st) {
      MdEditorDebug.logger.error('Error inserting prefix', e, st);
    }
  }

  void _insertCodeBlock(TomTexts texts) {
    try {
      final section = controller.selectedSection;
      if (section == null) return;
      final placeholder = texts.text('toolbar.codePlaceholderText.label');
      controller.updateSectionText(
        section,
        '${section.text}\n\n```\n$placeholder\n```',
      );
    } catch (e, st) {
      MdEditorDebug.logger.error('Error inserting code block', e, st);
    }
  }

  void _insertTable(TomTexts texts) {
    try {
      final section = controller.selectedSection;
      if (section == null) return;
      final header1 = texts.text(
        'toolbar.tableHeaderText.label',
        params: {'number': 1},
      );
      final header2 = texts.text(
        'toolbar.tableHeaderText.label',
        params: {'number': 2},
      );
      final cell1 = texts.text(
        'toolbar.tableCellText.label',
        params: {'number': 1},
      );
      final cell2 = texts.text(
        'toolbar.tableCellText.label',
        params: {'number': 2},
      );
      final table =
          '\n| $header1 | $header2 |\n| --- | --- |\n| $cell1 | $cell2 |';
      controller.updateSectionText(section, '${section.text}$table');
    } catch (e, st) {
      MdEditorDebug.logger.error('Error inserting table', e, st);
    }
  }

  void _insertHorizontalRule() {
    try {
      final section = controller.selectedSection;
      if (section == null) return;
      controller.updateSectionText(section, '${section.text}\n\n---');
    } catch (e, st) {
      MdEditorDebug.logger.error('Error inserting rule', e, st);
    }
  }

  void _addSection(TomTexts texts) {
    try {
      controller.insertSection(
        parent: null,
        index: controller.document.sections.length,
        level: 1,
        headline: texts.text('toolbar.newSectionText.label'),
      );
    } catch (e, st) {
      MdEditorDebug.logger.error('Error adding section', e, st);
    }
  }
}
