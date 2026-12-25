import 'package:material_ui/material_ui.dart';
import 'package:flutter_markdown/flutter_markdown.dart'
    show MarkdownElementBuilder;
import 'package:flutter_math_fork/flutter_math.dart';
import 'package:markdown/markdown.dart' as md;
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart' show TomTexts;
import 'package:tom_md_editor/tom_md_editor.dart';

import 'md_inline_math.dart';
import 'md_math_overlay.dart';

import 'package:tom_ui_support/tom_ui_support.dart';

/// The plugin for rendering and editing LaTeX math ([mdMathPlugin] creates
/// it).
///
/// Display math is detected via preprocessing (`$$..$$` → `math-display-N`
/// fenced blocks). Inline math (`$...$`) is the plugin's inline syntax
/// ([MdInlineMathSyntax]), which the preview parses paragraphs with.
class MdMathPlugin extends MdContentPlugin {
  @override
  String get id => 'math';

  /// The plugin's words are `tom_md_math`'s, read below the editor's scope.
  @override
  String get textPackage => 'tom_md_math';

  @override
  String displayName(TomTexts texts) => texts.text('plugin.nameText.label');

  @override
  IconData get icon => Icons.functions;

  @override
  String get insertTemplate => '\$\$\nE = mc^2\n\$\$';

  @override
  List<String> get languages => ['math-display'];

  @override
  bool matchesLanguage(String language) =>
      language == 'math-display' || language.startsWith('math-display-');

  @override
  MdPreprocessor get preprocessor => MdPreprocessor(
    pattern: RegExp(r'\$\$([\s\S]*?)\$\$'),
    tagPrefix: 'math-display',
    contentExtractor: (m) => m.group(1)!.trim(),
  );

  @override
  Widget? buildPreview(
    String content,
    MdBasicTheme theme, {
    VoidCallback? onEdit,
  }) {
    return _MathPreviewWidget(
      expression: content,
      theme: theme,
      onEdit: onEdit,
    );
  }

  @override
  Future<String?> openEditor(
    BuildContext context,
    String currentContent,
    MdEditorTheme theme,
  ) {
    return MdMathOverlay.show(
      context: context,
      theme: theme,
      initialLatex: currentContent,
      isBlock: true,
    );
  }

  @override
  String wrapForMarkdown(String content) => '\$\$\n${content.trim()}\n\$\$';

  /// Used while the editor settings enable math
  /// ([MdEditorSettings.enableMath]).
  @override
  bool isEnabledBy(MdEditorSettings settings) => settings.enableMath;

  /// Inline math, `$…$`, rendered inside paragraphs.
  @override
  List<md.InlineSyntax> get inlineSyntaxes => [MdInlineMathSyntax()];

  @override
  Map<String, MarkdownElementBuilder> inlineBuilders(MdBasicTheme theme) => {
    MdInlineMathSyntax.tag: MdInlineMathBuilder(theme: theme),
  };
}

// ── Math preview widget with hover edit button ──

class _MathPreviewWidget extends StatefulWidget {
  const _MathPreviewWidget({
    required this.expression,
    required this.theme,
    this.onEdit,
  });

  final String expression;
  final MdBasicTheme theme;

  /// Opens the editor; `null` while the editor is read-only, when no edit
  /// button is drawn.
  final VoidCallback? onEdit;

  @override
  State<_MathPreviewWidget> createState() => _MathPreviewWidgetState();
}

class _MathPreviewWidgetState extends State<_MathPreviewWidget> {
  bool _hovering = false;

  @override
  Widget build(BuildContext context) {
    final texts = MdEditorTexts.forPackage(context, 'tom_md_math');
    // Editing the expression is an element of its own, which changes the
    // document.
    final edit = texts.auth('plugin.editIconButton');
    return MouseRegion(
      onEnter: (_) => setState(() => _hovering = true),
      onExit: (_) => setState(() => _hovering = false),
      child: Stack(
        children: [
          Container(
            width: double.infinity,
            padding: EdgeInsets.symmetric(
              vertical: widget.theme.paragraphSpacing,
              horizontal: widget.theme.blockPadding,
            ),
            alignment: Alignment.center,
            child: TomLegacyMaterialHost(
              child: Math.tex(
                widget.expression.trim(),
                mathStyle: MathStyle.display,
                textStyle: TextStyle(
                  fontSize: widget.theme.baseFontSize * 1.2,
                  color: widget.theme.text,
                ),
                onErrorFallback: (err) => Text(
                  widget.expression.trim(),
                  style: TextStyle(
                    color: widget.theme.error,
                    fontFamily: widget.theme.monoFontFamily,
                    fontSize: widget.theme.baseFontSize,
                  ),
                ),
              ),
            ),
          ),
          if (_hovering && widget.onEdit != null && edit.isVisible)
            Positioned(
              top: 4,
              right: 4,
              child: MdOverlayButton(
                icon: Icons.edit,
                tooltip: edit.isInteractive
                    ? texts.text('plugin.editIconButton.tooltip')
                    : MdEditorTexts.of(context).notPermitted,
                onTap: edit.isInteractive ? widget.onEdit : null,
                theme: widget.theme,
              ),
            ),
        ],
      ),
    );
  }
}
