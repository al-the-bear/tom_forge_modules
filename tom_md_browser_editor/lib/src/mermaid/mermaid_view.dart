// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

import 'package:material_ui/material_ui.dart';

import '../md_browser_texts.dart';
import '../md_browser_trail.dart';
import 'mermaid_box_painters.dart';
import 'mermaid_layout.dart';
import 'mermaid_model.dart';
import 'mermaid_painters.dart';
import 'mermaid_parser.dart';

/// A ` ```mermaid ` fence drawn natively: the diagram, scrollable when wider
/// than the view, with a button that shows its source instead. A diagram
/// type this package does not draw, and a source it cannot read, show the
/// source with a note.
class MdMermaidDiagram extends StatefulWidget {
  /// The diagram of [source].
  const MdMermaidDiagram({
    super.key,
    required this.source,
    required this.texts,
  });

  /// The fence's text.
  final String source;

  /// The component's texts.
  final MdBrowserTexts texts;

  @override
  State<MdMermaidDiagram> createState() => _MdMermaidDiagramState();
}

class _MdMermaidDiagramState extends State<MdMermaidDiagram> {
  late MermaidDiagram _diagram;
  var _showSource = false;

  @override
  void initState() {
    super.initState();
    _parse();
  }

  @override
  void didUpdateWidget(MdMermaidDiagram oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.source != widget.source) _parse();
  }

  void _parse() {
    try {
      _diagram = parseMermaid(widget.source);
    } catch (e, s) {
      mdBrowserReport(e, s, 'reading a mermaid diagram');
      _diagram = MermaidInvalid(0, MermaidProblem.unreadable, '$e');
    }
    mdBrowserTrail('mermaid: ${_diagram.runtimeType}');
  }

  MermaidStyle _style(ThemeData theme) {
    final s = theme.colorScheme;
    return MermaidStyle(
      text: theme.textTheme.bodySmall!.copyWith(
        color: s.onSurface,
        height: 1.25,
      ),
      line: s.onSurfaceVariant,
      fill: s.surfaceContainerHighest,
      groupFill: s.surfaceContainerLow,
      noteFill: s.tertiaryContainer,
      palette: [
        s.primary,
        s.tertiary,
        s.secondary,
        s.error,
        s.primaryContainer,
        s.tertiaryContainer,
        s.secondaryContainer,
        s.inversePrimary,
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final texts = widget.texts;
    final note = switch (_diagram) {
      MermaidUnsupported(:final type) => texts.text(
        'diagrams.unsupportedMessage.text',
        params: {'type': type},
      ),
      MermaidInvalid(problem: MermaidProblem.empty) => texts.text(
        'diagrams.emptyMessage.text',
      ),
      MermaidInvalid(
        problem: MermaidProblem.nodeExpected,
        :final line,
        :final detail,
      ) =>
        texts.text(
          'diagrams.nodeExpectedMessage.text',
          params: {'line': line + 1, 'detail': detail},
        ),
      MermaidInvalid(:final line, :final detail) => texts.text(
        'diagrams.unreadableMessage.text',
        params: {'line': line + 1, 'detail': detail},
      ),
      _ => null,
    };
    final drawable = note == null;
    final showSource = !drawable || _showSource;
    final toggleGrade = showSource
        ? texts.auth('diagrams.diagramIconButton')
        : texts.auth('diagrams.sourceIconButton');
    return Container(
      key: const ValueKey('md-mermaid'),
      margin: const EdgeInsets.symmetric(vertical: 6),
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        border: Border.all(color: theme.dividerColor),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Stack(
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (note != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6, right: 36),
                  child: Text(
                    note,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.error,
                    ),
                  ),
                ),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: showSource
                    ? Padding(
                        padding: const EdgeInsets.only(right: 36),
                        child: Text(
                          widget.source,
                          style: const TextStyle(fontFamily: 'monospace'),
                        ),
                      )
                    : _drawing(_style(theme)),
              ),
            ],
          ),
          if (drawable && toggleGrade.isVisible)
            Positioned(
              top: 0,
              right: 0,
              child: IconButton(
                key: const ValueKey('md-mermaid-toggle'),
                iconSize: 18,
                visualDensity: VisualDensity.compact,
                tooltip: showSource
                    ? texts.text('diagrams.diagramIconButton.tooltip')
                    : texts.text('diagrams.sourceIconButton.tooltip'),
                onPressed: toggleGrade.isInteractive
                    ? () => setState(() => _showSource = !_showSource)
                    : null,
                icon: Icon(
                  showSource ? Icons.account_tree_outlined : Icons.code,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _drawing(MermaidStyle style) {
    switch (_diagram) {
      case MermaidFlowchart chart:
        final layout = MermaidFlowLayout.of(chart, mermaidMeasure(style.text));
        return CustomPaint(
          key: const ValueKey('md-mermaid-flowchart'),
          size: layout.size,
          painter: MermaidFlowPainter(chart, layout, style),
        );
      case MermaidSequenceDiagram d:
        final painter = MermaidSequencePainter(d, style);
        return CustomPaint(
          key: const ValueKey('md-mermaid-sequence'),
          size: painter.size,
          painter: painter,
        );
      case MermaidPieChart pie:
        final painter = MermaidPiePainter(pie, style);
        return CustomPaint(
          key: const ValueKey('md-mermaid-pie'),
          size: painter.size,
          painter: painter,
        );
      case MermaidClassDiagram d:
        final painter = MermaidClassPainter(d, style);
        return CustomPaint(
          key: const ValueKey('md-mermaid-class'),
          size: painter.size,
          painter: painter,
        );
      case MermaidErDiagram d:
        final painter = MermaidErPainter(d, style);
        return CustomPaint(
          key: const ValueKey('md-mermaid-er'),
          size: painter.size,
          painter: painter,
        );
      case MermaidGantt gantt:
        final painter = MermaidGanttPainter(gantt, style);
        return CustomPaint(
          key: const ValueKey('md-mermaid-gantt'),
          size: painter.size,
          painter: painter,
        );
      case MermaidUnsupported() || MermaidInvalid():
        return const SizedBox.shrink();
    }
  }
}
