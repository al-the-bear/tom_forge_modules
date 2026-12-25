import 'package:material_ui/material_ui.dart';
import 'package:tom_md_editor/tom_md_editor.dart';
import 'package:tom_mermaid_view/tom_mermaid_view.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart' show TomTexts;

/// Regex to detect ` ```mermaid ` code blocks.
final mermaidBlockPattern = RegExp(
  r'```mermaid\s*\n([\s\S]*?)```',
  multiLine: true,
);

/// List of supported Mermaid diagram types.
const kMermaidDiagramTypes = [
  'flowchart',
  'sequenceDiagram',
  'classDiagram',
  'stateDiagram',
  'erDiagram',
  'journey',
  'gantt',
  'pie',
  'mindmap',
  'timeline',
  'quadrantChart',
  'gitGraph',
];

/// Renders Mermaid diagrams using a WebView with the official mermaid.js.
///
/// Renders the diagram visually via [MermaidWebView] and optionally
/// displays the source in a collapsible panel for editing.
class MdMermaidRenderer extends StatefulWidget {
  const MdMermaidRenderer({
    super.key,
    required this.source,
    required this.theme,
    this.onEdit,
  });

  final String source;
  final MdEditorTheme theme;
  final VoidCallback? onEdit;

  @override
  State<MdMermaidRenderer> createState() => _MdMermaidRendererState();
}

class _MdMermaidRendererState extends State<MdMermaidRenderer> {
  bool _showSource = false;
  final bool _hasError = false;

  @override
  Widget build(BuildContext context) {
    final basic = widget.theme.basic;
    final texts = MdEditorTexts.forPackage(context, 'tom_md_mermaid');
    try {
      return Container(
        width: double.infinity,
        decoration: BoxDecoration(
          color: basic.surfaceVariant,
          borderRadius: BorderRadius.circular(basic.borderRadius),
          border: Border.all(color: basic.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            _buildHeader(basic, texts),
            Padding(
              padding: const EdgeInsets.all(12),
              child: _hasError
                  ? _buildFallback(basic, texts)
                  : _buildDiagram(basic),
            ),
            if (_showSource) _buildSourcePanel(basic),
          ],
        ),
      );
    } catch (e, st) {
      MdEditorDebug.logger.error('Error rendering mermaid', e, st);
      return Text(
        texts.text('renderer.renderErrorText.label'),
        style: TextStyle(color: basic.error),
      );
    }
  }

  Widget _buildHeader(MdBasicTheme basic, TomTexts texts) {
    // The source toggle and the edit button are elements of their own.
    final toggle = _showSource
        ? texts.auth('renderer.hideSourceIconButton')
        : texts.auth('renderer.showSourceIconButton');
    final edit = texts.auth('renderer.editSourceIconButton');
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: basic.border, width: 0.5)),
      ),
      child: Row(
        children: [
          Icon(Icons.schema, size: 16, color: basic.accent),
          const SizedBox(width: 8),
          Text(
            texts.text('renderer.titleText.label'),
            style: TextStyle(
              color: basic.text,
              fontWeight: FontWeight.w600,
              fontSize: 13,
            ),
          ),
          const Spacer(),
          if (toggle.isVisible)
            InkWell(
              onTap: toggle.isInteractive
                  ? () => setState(() => _showSource = !_showSource)
                  : null,
              child: Tooltip(
                message: _showSource
                    ? texts.text('renderer.hideSourceIconButton.tooltip')
                    : texts.text('renderer.showSourceIconButton.tooltip'),
                child: Icon(
                  _showSource ? Icons.code_off : Icons.code,
                  size: 16,
                  color: basic.textMuted,
                ),
              ),
            ),
          if (widget.onEdit != null && edit.isVisible) ...[
            const SizedBox(width: 8),
            InkWell(
              onTap: edit.isInteractive ? widget.onEdit : null,
              child: Tooltip(
                message: edit.isInteractive
                    ? texts.text('renderer.editSourceIconButton.tooltip')
                    : MdEditorTexts.of(context).notPermitted,
                child: Icon(Icons.edit, size: 16, color: basic.textMuted),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildDiagram(MdBasicTheme basic) {
    final isDark = basic.background.computeLuminance() < 0.5;
    return MermaidWebView(
      source: widget.source,
      theme: isDark ? MermaidTheme.dark : MermaidTheme.light,
      backgroundColor: basic.surfaceVariant,
    );
  }

  Widget _buildFallback(MdBasicTheme basic, TomTexts texts) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.warning_amber_rounded, size: 20, color: basic.warning),
        const SizedBox(height: 8),
        Text(
          texts.text('renderer.fallbackText.label'),
          style: TextStyle(color: basic.textMuted, fontSize: 12),
        ),
        const SizedBox(height: 8),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: basic.codeBackground,
            borderRadius: BorderRadius.circular(4),
          ),
          child: SelectableText(
            widget.source,
            style: TextStyle(
              fontFamily: basic.monoFontFamily,
              fontSize: basic.baseFontSize * 0.85,
              color: basic.textSecondary,
              height: basic.lineHeight,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildSourcePanel(MdBasicTheme basic) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(8),
      margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
      decoration: BoxDecoration(
        color: basic.codeBackground,
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: basic.codeBorder),
      ),
      child: SelectableText(
        widget.source,
        style: TextStyle(
          fontFamily: basic.monoFontFamily,
          fontSize: basic.baseFontSize * 0.85,
          color: basic.textSecondary,
          height: basic.lineHeight,
        ),
      ),
    );
  }
}

/// Checks if text contains a Mermaid code block.
bool containsMermaid(String text) => mermaidBlockPattern.hasMatch(text);

/// Extracts Mermaid diagram source from code blocks.
List<String> extractMermaidSources(String text) {
  return mermaidBlockPattern
      .allMatches(text)
      .map((m) => m.group(1)!.trim())
      .toList();
}
