import 'package:material_ui/material_ui.dart';
import 'package:code_text_field/code_text_field.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart'
    show TomAuthState, TomTexts;
import 'package:tom_text_highlight/tom_text_highlight.dart';

import '../../debug/md_editor_debug.dart';
import '../../text/md_editor_texts.dart';
import '../../theme/md_editor_theme.dart';
import '../../utils/md_code_highlighting.dart';

import 'package:tom_ui_support/tom_ui_support.dart';

/// Overlay dialog for editing code blocks with syntax-aware controls.
class MdCodeBlockOverlay extends StatefulWidget {
  const MdCodeBlockOverlay({
    super.key,
    required this.code,
    this.language,
    required this.theme,
    required this.onSave,
    this.onCancel,
  });

  final String code;
  final String? language;
  final MdEditorTheme theme;
  final void Function(String code, String? language) onSave;
  final VoidCallback? onCancel;

  @override
  State<MdCodeBlockOverlay> createState() => _MdCodeBlockOverlayState();
}

class _MdCodeBlockOverlayState extends State<MdCodeBlockOverlay> {
  late _MdCodeController _codeController;
  late TextEditingController _langController;

  @override
  void initState() {
    super.initState();
    _codeController = _MdCodeController(
      text: widget.code,
      language: MdCodeHighlighting.normalizeLanguage(widget.language),
    );
    _langController = TextEditingController(text: widget.language ?? '');
    _langController.addListener(_onChanged);
  }

  @override
  void dispose() {
    _langController.removeListener(_onChanged);
    _codeController.dispose();
    _langController.dispose();
    super.dispose();
  }

  void _onChanged() {
    _codeController.highlightLanguage = MdCodeHighlighting.normalizeLanguage(
      _langController.text,
    );
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final basic = widget.theme.basic;
    final texts = MdEditorTexts.of(context);

    return Dialog(
      insetPadding: const EdgeInsets.all(32),
      child: Container(
        constraints: const BoxConstraints(maxWidth: 800, maxHeight: 600),
        decoration: BoxDecoration(
          color: basic.surface,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: basic.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildHeader(texts, basic),
            Expanded(child: _buildCodeArea(basic)),
            _buildFooter(texts, basic),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader(TomTexts texts, MdBasicTheme basic) {
    final languageGrade = texts.auth('codeBlock.languageField');
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: basic.surfaceVariant,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(8)),
      ),
      child: Row(
        children: [
          Icon(Icons.code, size: 18, color: basic.accent),
          const SizedBox(width: 8),
          Text(texts.text('codeBlock.editCodeBlockDialog.title')),
          const Spacer(),
          if (languageGrade.isVisible)
            SizedBox(
              width: 160,
              child: _gated(
                texts,
                languageGrade,
                TextField(
                  controller: _langController,
                  enabled: languageGrade.isInteractive,
                  decoration: InputDecoration(
                    labelText: texts.text('codeBlock.languageField.label'),
                    border: const OutlineInputBorder(),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    labelStyle: TextStyle(
                      color: basic.textSecondary,
                      fontSize: 12,
                    ),
                  ),
                  style: TextStyle(fontSize: 13, color: basic.text),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildCodeArea(MdBasicTheme basic) {
    return Padding(
      padding: const EdgeInsets.all(12),
      child: Container(
        decoration: BoxDecoration(
          color: basic.codeBackground,
          borderRadius: BorderRadius.circular(basic.borderRadius),
          border: Border.all(color: basic.codeBorder),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(basic.borderRadius),
          child: SingleChildScrollView(
            child: CodeTheme(
              data: CodeThemeData(styles: MdCodeHighlighting.buildTheme(basic)),
              child: TomLegacyMaterialHost(
                child: CodeField(
                  controller: _codeController,
                  maxLines: null,
                  expands: false,
                  textStyle: basic.codeStyle,
                  background: basic.codeBackground,
                  lineNumberStyle: LineNumberStyle(
                    textStyle: TextStyle(
                      color: basic.textMuted,
                      fontSize: basic.baseFontSize * 0.8,
                    ),
                    width: 44,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildFooter(TomTexts texts, MdBasicTheme basic) {
    final saveGrade = texts.auth('codeBlock.saveButton');
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: basic.border, width: 0.5)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          TextButton(
            onPressed: widget.onCancel ?? () => Navigator.of(context).pop(),
            child: Text(texts.text('common.cancelButton.label')),
          ),
          if (saveGrade.isVisible) ...[
            const SizedBox(width: 8),
            _gated(
              texts,
              saveGrade,
              FilledButton(
                onPressed: saveGrade.isInteractive ? _save : null,
                child: Text(texts.text('common.saveButton.label')),
              ),
            ),
          ],
        ],
      ),
    );
  }

  void _save() {
    try {
      final lang = _langController.text.trim().isEmpty
          ? null
          : _langController.text.trim();
      widget.onSave(_codeController.text, lang);
      Navigator.of(context).pop();
    } catch (e, st) {
      MdEditorDebug.logger.error('Error saving code block', e, st);
    }
  }
}

/// [child] as an element graded [grade]: with the not-permitted tooltip
/// while it may not be used.
Widget _gated(TomTexts texts, TomAuthState grade, Widget child) =>
    grade.isInteractive
    ? child
    : Tooltip(message: texts.notPermitted, child: child);

/// The overlay's code controller: `code_text_field`'s editing behaviour,
/// with the highlighting of `tom_text_highlight` styled by the enclosing
/// [CodeTheme] in place of a `highlight` language mode (the controller's own
/// `language` stays null).
class _MdCodeController extends CodeController {
  _MdCodeController({super.text, String? language})
    : highlightLanguage = language;

  /// The language the code is highlighted as; null or one
  /// `tom_text_highlight` does not highlight shows it plain.
  String? highlightLanguage;

  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    TextStyle? style,
    bool? withComposing,
  }) {
    final highlighter = highlighterForLanguage(
      highlightLanguage,
      theme: HighlightTheme(CodeTheme.of(context)?.styles ?? const {}),
    );
    if (highlighter == null) {
      return super.buildTextSpan(
        context: context,
        style: style,
        withComposing: withComposing,
      );
    }
    return TextSpan(
      style: style,
      children: highlightedInlineSpans(text, highlighter.highlight(text)),
    );
  }
}
