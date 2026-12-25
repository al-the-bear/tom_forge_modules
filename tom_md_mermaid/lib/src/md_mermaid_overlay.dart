import 'package:material_ui/material_ui.dart';
import 'package:tom_md_editor/tom_md_editor.dart';

import 'md_mermaid_renderer.dart';

/// Overlay dialog for editing Mermaid diagram source.
class MdMermaidOverlay extends StatefulWidget {
  const MdMermaidOverlay({
    super.key,
    required this.initialSource,
    required this.theme,
  });

  final String initialSource;
  final MdEditorTheme theme;

  /// Shows the Mermaid overlay as a dialog and returns the edited
  /// source string, or null if cancelled.
  static Future<String?> show({
    required BuildContext context,
    required MdEditorTheme theme,
    String initialSource = '',
  }) {
    // A dialog is a new route: the editor's texts go along.
    final texts = MdEditorTexts.of(context);
    return showDialog<String>(
      context: context,
      builder: (_) => MdEditorTexts(
        texts: texts,
        child: MdMermaidOverlay(initialSource: initialSource, theme: theme),
      ),
    );
  }

  @override
  State<MdMermaidOverlay> createState() => _MdMermaidOverlayState();
}

class _MdMermaidOverlayState extends State<MdMermaidOverlay> {
  late TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialSource);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    try {
      final basic = widget.theme.basic;
      final texts = MdEditorTexts.forPackage(context, 'tom_md_mermaid');
      final save = texts.auth('overlay.saveButton');
      return Dialog(
        backgroundColor: basic.surface,
        child: Container(
          width: 600,
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(Icons.schema, size: 18, color: basic.accent),
                  const SizedBox(width: 8),
                  Text(
                    texts.text('overlay.editDiagramDialog.title'),
                    style: TextStyle(
                      color: basic.text,
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _controller,
                maxLines: 12,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  hintText: texts.text('overlay.sourceField.hint'),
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
                  height: basic.lineHeight,
                ),
              ),
              const SizedBox(height: 12),
              // Hint about supported types
              Text(
                texts.text(
                  'overlay.supportedText.label',
                  params: {'types': kMermaidDiagramTypes.join(', ')},
                ),
                style: TextStyle(color: basic.textMuted, fontSize: 11),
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
    } catch (e, st) {
      MdEditorDebug.logger.error('Error building Mermaid overlay', e, st);
      return const SizedBox.shrink();
    }
  }
}
