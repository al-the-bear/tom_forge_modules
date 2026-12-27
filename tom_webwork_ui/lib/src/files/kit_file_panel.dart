/// A file the kit's editors open (07_woneb19; WF-1, WF-2): an office file or
/// a PDF of a Workspace root, offered as *Open* in the default editor and
/// *Open with…* for the others. The file system holding it is mounted in the
/// kit's file system first, so an editor works on the file on its own terms
/// — a local file on its own path, saved there.
library;

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:tom_file_system/tom_file_system.dart' show TomFileSystem;
import 'package:tom_flutter_ui/tom_flutter_ui.dart';

import '../content/attachment.dart' show WebworkFileEditor, webworkUiScope;
import '../shell/app_state.dart';

/// Shows the editors of a file for the user to choose one, in the dialog
/// [dialog] builds around their rows (the caller's, with its own title), and
/// opens the one chosen.
Future<void> webworkShowOpenWith(
  BuildContext context,
  List<WebworkFileEditor> editors, {
  required Widget Function(List<Widget> rows) dialog,
}) async {
  final picked = await showDialog<WebworkFileEditor>(
    context: context,
    builder: (context) => dialog([
      for (final editor in editors)
        ListTile(
          key: Key('webwork-open-with-${editor.id}'),
          title: Text(editor.label),
          onTap: () => Navigator.of(context).pop(editor),
        ),
    ]),
  );
  picked?.open();
}

/// [uri] (a file of [fileSystem], called [name]) with the kit's editors for
/// it; [fallback] where none takes it, or while they are looked up.
class WebworkKitFilePanel extends StatefulWidget {
  const WebworkKitFilePanel({
    super.key,
    required this.uri,
    required this.name,
    required this.fileSystem,
    required this.fallback,
  });

  final Uri uri;
  final String name;
  final TomFileSystem fileSystem;
  final Widget fallback;

  static const panelKey = Key('webwork-kit-file');
  static const openKey = Key('webwork-kit-file-open');
  static const openWithKey = Key('webwork-kit-file-open-with');

  @override
  State<WebworkKitFilePanel> createState() => _WebworkKitFilePanelState();
}

class _WebworkKitFilePanelState extends State<WebworkKitFilePanel> {
  late final TomScope _scope = webworkUiScope();
  Future<List<WebworkFileEditor>>? _editors;
  WebworkAppState? _app;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final app = WebworkAppState.of(context);
    if (identical(app, _app)) return;
    _app = app;
    _editors = _look(app);
  }

  @override
  void didUpdateWidget(WebworkKitFilePanel old) {
    super.didUpdateWidget(old);
    if (old.uri != widget.uri ||
        !identical(old.fileSystem, widget.fileSystem)) {
      _editors = _look(_app!);
    }
  }

  Future<List<WebworkFileEditor>> _look(WebworkAppState app) {
    app.mountFiles(widget.fileSystem);
    return app.kitEditorsFor(widget.uri);
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<List<WebworkFileEditor>>(
    future: _editors,
    builder: (context, snapshot) => _scope.runInScope(() {
      final editors = snapshot.data ?? const <WebworkFileEditor>[];
      if (editors.isEmpty) return widget.fallback;
      final theme = Theme.of(context);
      return Center(
        child: Container(
          key: WebworkKitFilePanel.panelKey,
          constraints: const BoxConstraints(maxWidth: 520),
          margin: const EdgeInsets.all(24),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            border: Border.all(color: theme.colorScheme.outlineVariant),
            borderRadius: BorderRadius.circular(6),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.insert_drive_file_outlined, size: 20),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(widget.name, style: theme.textTheme.titleSmall),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              TomText(
                tomId: 'kitFile.editorsText',
                params: {'editor': editors.first.label},
                style: theme.textTheme.bodySmall,
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  TomFilledButton(
                    key: WebworkKitFilePanel.openKey,
                    tomId: 'kitFile.openButton',
                    onPressed: editors.first.open,
                  ),
                  if (editors.length > 1)
                    TomOutlinedButton(
                      key: WebworkKitFilePanel.openWithKey,
                      tomId: 'kitFile.openWithButton',
                      onPressed: () => unawaited(
                        webworkShowOpenWith(
                          context,
                          editors,
                          dialog: (rows) => _scope.runInScope(
                            () => TomSimpleDialog(
                              key: const Key(
                                'webwork-kit-file-open-with-dialog',
                              ),
                              tomId: 'kitFile.openWithDialog',
                              children: rows,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      );
    }),
  );
}
