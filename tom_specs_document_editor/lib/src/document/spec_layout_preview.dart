import 'package:material_ui/material_ui.dart';

import '../specs_document_editor_texts.dart';
import '../specs_document_editor_trail.dart';
import 'layout_render/layout_render.dart';

/// The live render of a Flutter-layout content value
/// (`tom_specs_editor_specification.md` §13 k): [source] is d4rt-flutter
/// source with a top-level `Widget build(BuildContext context)`, interpreted
/// by `FlutterD4rt` (tom_d4rt_flutter) and shown in a bounded box, with the
/// source read-only below it.
///
/// **Not on the web.** tom_d4rt_flutter's `dart:ui` bridges do not compile
/// with dart2js, so the interpreter is imported natively only
/// (`layout_render/`): on the web the field shows the source with a note
/// saying the live render is not available there.
///
/// **The host is material_ui.** The interpreter's Material and Cupertino
/// bridges are `package:material_ui` / `package:cupertino_ui`, so the
/// rendered widgets sit under a material_ui [Material] (and the application's
/// material_ui `Theme` and `MaterialApp` above it): under an in-SDK host
/// they would find no Material and no MaterialLocalizations.
///
/// **Sandboxed as the editor's other D4rt use.** The source is document
/// content, untrusted in exactly the way script content is. The interpreter
/// is created without any permission granted, so a layout that imports
/// `dart:io` or `dart:isolate`, or touches files, the network or processes, is
/// refused; the refusal is shown, and the source stays readable. What no
/// permission bounds is time: `build` runs synchronously, so a layout that
/// loops forever holds the frame, as a script does in the editor's other
/// D4rt use.
///
/// **A failing layout never takes down the field.** A layout that does not
/// parse, has no `build`, throws, or returns no widget shows why in place of
/// the render. A widget that fails later, while it builds or lays out, is
/// replaced by Flutter's error widget inside the bounded box only.
///
/// The render is kept per source: the interpreter runs again only when the
/// source changes.
class SpecLayoutPreview extends StatefulWidget {
  const SpecLayoutPreview({
    super.key,
    required this.texts,
    required this.source,
    this.maxHeight = 280,
  });

  /// The editor's texts.
  final SpecDocumentTexts texts;

  /// The layout's d4rt-flutter source.
  final String source;

  /// The most height the render takes; a layout that wants all the room it
  /// is given (a `Scaffold`) gets this much.
  final double maxHeight;

  @override
  State<SpecLayoutPreview> createState() => _SpecLayoutPreviewState();
}

class _SpecLayoutPreviewState extends State<SpecLayoutPreview> {
  /// The source [_rendered] / [_failure] belong to; null before the first
  /// render.
  String? _renderedSource;
  Widget? _rendered;
  Object? _failure;

  void _render(BuildContext context) {
    final source = widget.source;
    _renderedSource = source;
    _rendered = null;
    _failure = null;
    if (source.trim().isEmpty || !specLayoutRenderAvailable) return;
    try {
      _rendered = specRenderLayout(source, context);
      specsDocumentEditorTrail('layout rendered (${source.length} chars)');
    } on Object catch (error) {
      _failure = error;
      specsDocumentEditorTrail('layout not rendered: $error');
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_renderedSource != widget.source) _render(context);
    final theme = Theme.of(context);
    final texts = widget.texts;
    final rendered = _rendered;
    final failure = _failure;
    final note = failure != null
        ? texts.text(
            'tree.layoutRenderFailedMessage.text',
            params: {'reason': _reason(failure)},
          )
        : specLayoutRenderAvailable
        ? texts.text('tree.layoutPreviewMessage.text')
        : texts.text('tree.layoutSourceOnlyMessage.text');
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: theme.dividerColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                failure != null
                    ? Icons.error_outline
                    : Icons.dashboard_customize_outlined,
                size: 14,
                color: failure != null
                    ? theme.colorScheme.error
                    : theme.colorScheme.onSurfaceVariant,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  note,
                  key: const ValueKey('spec.layoutPreview.note'),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: failure != null
                        ? theme.colorScheme.error
                        : theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
          if (rendered != null) ...[
            const SizedBox(height: 6),
            ConstrainedBox(
              key: const ValueKey('spec.layoutPreview.render'),
              constraints: BoxConstraints(maxHeight: widget.maxHeight),
              child: ClipRect(
                // The material_ui host the interpreted widgets need.
                child: Material(
                  color: theme.colorScheme.surface,
                  child: rendered,
                ),
              ),
            ),
          ],
          const SizedBox(height: 6),
          SelectableText(
            widget.source.isEmpty
                ? texts.text('tree.emptyValueText.label')
                : widget.source,
            style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
          ),
        ],
      ),
    );
  }

  /// The failure in a line: the first line of its message, cut at 240
  /// characters.
  static String _reason(Object failure) {
    final text = failure.toString();
    final firstLine = text.split('\n').first;
    return firstLine.length > 240
        ? '${firstLine.substring(0, 240)}…'
        : firstLine;
  }
}
