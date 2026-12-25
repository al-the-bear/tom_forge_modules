import 'package:material_ui/material_ui.dart';
import 'package:flutter_math_fork/flutter_math.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart' show TomTexts;
import 'package:tom_md_editor/tom_md_editor.dart';

/// Overlay dialog for editing LaTeX math expressions with live preview.
class MdMathOverlay extends StatefulWidget {
  const MdMathOverlay({
    super.key,
    required this.initialLatex,
    required this.theme,
    this.isBlock = false,
  });

  final String initialLatex;
  final MdEditorTheme theme;
  final bool isBlock;

  /// Shows the math overlay as a dialog and returns the edited LaTeX
  /// string, or null if cancelled.
  static Future<String?> show({
    required BuildContext context,
    required MdEditorTheme theme,
    String initialLatex = '',
    bool isBlock = false,
  }) {
    return showDialog<String>(
      context: context,
      builder: (_) => MdEditorTexts.wrap(
        context,
        MdMathOverlay(
          initialLatex: initialLatex,
          theme: theme,
          isBlock: isBlock,
        ),
      ),
    );
  }

  @override
  State<MdMathOverlay> createState() => _MdMathOverlayState();
}

class _MdMathOverlayState extends State<MdMathOverlay> {
  late TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialLatex);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final basic = widget.theme.basic;
    final texts = MdEditorTexts.forPackage(context, 'tom_md_math');
    final save = texts.auth('overlay.saveButton');
    return Dialog(
      backgroundColor: basic.surface,
      child: Container(
        width: 500,
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              widget.isBlock
                  ? texts.text('overlay.editBlockMathDialog.title')
                  : texts.text('overlay.editInlineMathDialog.title'),
              style: TextStyle(
                color: basic.text,
                fontSize: 16,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _controller,
              maxLines: widget.isBlock ? 5 : 1,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                hintText: texts.text('overlay.latexField.hint'),
                hintStyle: TextStyle(color: basic.textMuted),
                border: OutlineInputBorder(
                  borderSide: BorderSide(color: basic.border),
                ),
                enabledBorder: OutlineInputBorder(
                  borderSide: BorderSide(color: basic.border),
                ),
              ),
              style: TextStyle(
                fontFamily: basic.monoFontFamily,
                fontSize: basic.baseFontSize,
                color: basic.text,
              ),
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: basic.surfaceVariant,
                borderRadius: BorderRadius.circular(4),
                border: Border.all(color: basic.border),
              ),
              constraints: const BoxConstraints(minHeight: 48),
              alignment: Alignment.center,
              child: _buildPreview(basic, texts),
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: Text(
                    texts.text('overlay.cancelButton.label'),
                    style: TextStyle(color: basic.textMuted),
                  ),
                ),
                const SizedBox(width: 8),
                if (save.isVisible)
                  FilledButton(
                    onPressed: save.isInteractive
                        ? () => Navigator.pop(context, _controller.text)
                        : null,
                    style: FilledButton.styleFrom(
                      backgroundColor: basic.accent,
                    ),
                    child: Text(texts.text('overlay.saveButton.label')),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPreview(MdBasicTheme basic, TomTexts texts) {
    try {
      final text = _controller.text;
      if (text.isEmpty) {
        return Text(
          texts.text('overlay.previewPlaceholderText.label'),
          style: TextStyle(color: basic.textMuted, fontStyle: FontStyle.italic),
        );
      }
      return Math.tex(
        text,
        textStyle: TextStyle(color: basic.text, fontSize: basic.baseFontSize),
        onErrorFallback: (err) => Text(
          err.message,
          style: TextStyle(color: basic.error, fontSize: 12),
        ),
      );
    } catch (e, st) {
      MdEditorDebug.logger.error('Error in math preview', e, st);
      return Text(
        texts.text('overlay.previewErrorText.label'),
        style: TextStyle(color: basic.error),
      );
    }
  }
}
