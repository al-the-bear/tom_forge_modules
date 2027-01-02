/// The create-document dialog (W10, D4 §4.1): name, what the document starts
/// with, format, location and, for KDBX, the key.
///
/// **Quick-start documents** (D4 §2.1): beside an empty document, New offers
/// a document holding a single section of one type — text, mindmap,
/// spreadsheet — which opens straight in that section's view.
library;

import 'package:material_ui/material_ui.dart';
import 'package:tom_credentials_ui/tom_credentials_ui.dart';
import 'package:tom_forge_kit/tom_forge_kit.dart' show ForgeTextScope;
import 'package:tom_webwork_core/tom_webwork_core.dart';

import '../content/attachment.dart' show webworkUiScope;
import '../keys/key_prompt.dart';
import '../texts/package_scope.dart';

/// What a new document starts with (D4 §2.1's quick-start documents).
enum WebworkQuickStart {
  /// An empty document: its root alone.
  empty(null),

  /// A single text section.
  text(WebworkBodyKind.richtext),

  /// A single mindmap section.
  mindmap(WebworkBodyKind.mindmap),

  /// A single spreadsheet section.
  spreadsheet(WebworkBodyKind.spreadsheet);

  const WebworkQuickStart(this.section);

  /// The type of the one section, null for an empty document.
  final WebworkBodyKind? section;
}

/// What a host's location picker is asked to place: the name and format the
/// W10 create dialog or the W14 Save-as dialog has so far (D4 §4.1, §4.4).
class WebworkCreateRequest {
  final String title;
  final WebworkDocumentFormat format;

  const WebworkCreateRequest({required this.title, required this.format});
}

/// What the W10 create dialog collected, in the D4 §4.1 order: name, what it
/// starts with, format, location, and for KDBX the key.
class WebworkCreateChoice {
  final String title;
  final WebworkDocumentFormat format;

  /// Where the document goes, as the host's picker answered it.
  final String locator;

  /// A KDBX document's own key, or null for the P8 default document key.
  /// Always null for a plaintext format.
  final TomKeyRequest? key;

  /// What the document starts with.
  final WebworkQuickStart start;

  const WebworkCreateChoice({
    required this.title,
    required this.format,
    required this.locator,
    this.key,
    this.start = WebworkQuickStart.empty,
  });
}

/// The create-document dialog (W10, D4 §4.1).
///
/// [formats] are the ones this build can write (`webworkWritableFormats`).
/// [pickLocation] is the host's location picker, opened from the Location
/// field with the name and format chosen so far; the place it answers is shown
/// in the field, and Create waits for one. Changing the format afterwards
/// clears it — a place carries its format's extension. [hasDefaultKey] decides
/// whether the P8 default document key can be chosen; [keyFiles] is the host's
/// key-file picker. [start] preselects what the document starts with.
///
/// Built [AlertDialog.scrollable], as every dialog of the shell (`dialogs.dart`).
Future<WebworkCreateChoice?> showWebworkCreateDialog(
  BuildContext context, {
  required Set<WebworkDocumentFormat> formats,
  required Future<String?> Function(WebworkCreateRequest request) pickLocation,
  bool hasDefaultKey = false,
  TomKeyFilePicker? keyFiles,
  WebworkQuickStart start = WebworkQuickStart.empty,
}) {
  final pickers = keyFiles ?? webworkKeyFilePickerOf(context);
  return showDialog<WebworkCreateChoice>(
    context: context,
    builder: (_) => _CreateDialog(
      formats: formats,
      pickLocation: pickLocation,
      hasDefaultKey: hasDefaultKey,
      keyFiles: pickers,
      pickerContext: context,
      start: start,
    ),
  );
}

class _CreateDialog extends StatefulWidget {
  final Set<WebworkDocumentFormat> formats;
  final Future<String?> Function(WebworkCreateRequest request) pickLocation;
  final bool hasDefaultKey;
  final TomKeyFilePicker? keyFiles;
  final BuildContext pickerContext;
  final WebworkQuickStart start;

  const _CreateDialog({
    required this.formats,
    required this.pickLocation,
    required this.hasDefaultKey,
    required this.keyFiles,
    required this.pickerContext,
    required this.start,
  });

  @override
  State<_CreateDialog> createState() => _CreateDialogState();
}

class _CreateDialogState extends State<_CreateDialog> {
  final textScope = ForgeTextScope(webworkUiScope());
  late final _title = TextEditingController(text: _untitled);
  late final _key = TomKeyStepController(hasDefaultKey: widget.hasDefaultKey)
    ..addListener(_changed);
  late WebworkDocumentFormat _format = _offered.first;
  late WebworkQuickStart _start = widget.start;
  String? _locator;
  bool _picking = false;

  String get _untitled => textScope.text('create.untitledText.label');

  List<WebworkDocumentFormat> get _offered => [
    for (final f in WebworkDocumentFormat.values)
      if (widget.formats.contains(f)) f,
  ];

  void _changed() => setState(() {});

  @override
  void dispose() {
    _title.dispose();
    _key.dispose();
    super.dispose();
  }

  String get _name =>
      _title.text.trim().isEmpty ? _untitled : _title.text.trim();

  bool get _ready =>
      _locator != null && !_picking && (!_format.isEncrypted || _key.ready);

  Future<void> _pick() async {
    setState(() => _picking = true);
    final locator = await widget.pickLocation(
      WebworkCreateRequest(title: _name, format: _format),
    );
    if (!mounted) return;
    setState(() {
      _picking = false;
      if (locator == null) return;
      _locator = locator;
      // The place decides: a locator the user edited to another format's
      // extension creates that format, so the key step follows it.
      try {
        final named = WebworkDocumentFormat.fromLocator(locator);
        if (widget.formats.contains(named)) _format = named;
      } on FormatException {
        // Left to the create step, which names what is wrong with it.
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final small = theme.textTheme.bodySmall;
    final startGrade = textScope.auth('create.startSelect');
    return AlertDialog(
      key: const Key('webwork-create-dialog'),
      scrollable: true,
      title: Text(textScope.text('create.createDialog.title')),
      content: SizedBox(
        width: 440,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              key: const Key('webwork-create-title'),
              controller: _title,
              decoration: InputDecoration(
                labelText: textScope.text('create.nameField.label'),
              ),
              autofocus: true,
            ),
            if (startGrade.isVisible) ...[
              const SizedBox(height: 12),
              Text(
                textScope.text('create.startSelect.label'),
                style: theme.textTheme.labelMedium,
              ),
              const SizedBox(height: 4),
              Wrap(
                spacing: 6,
                children: [
                  for (final start in WebworkQuickStart.values)
                    ChoiceChip(
                      key: Key('webwork-create-start-${start.name}'),
                      label: Text(_startLabel(start)),
                      selected: _start == start,
                      onSelected: startGrade.isInteractive
                          ? (_) => setState(() => _start = start)
                          : null,
                    ),
                ],
              ),
            ],
            const SizedBox(height: 12),
            Text(
              textScope.text('create.formatText.label'),
              style: theme.textTheme.labelMedium,
            ),
            RadioGroup<WebworkDocumentFormat>(
              groupValue: _format,
              onChanged: (f) => setState(() {
                if (f == _format) return;
                _format = f!;
                _locator = null;
              }),
              child: Column(
                children: [
                  for (final f in _offered)
                    RadioListTile<WebworkDocumentFormat>(
                      key: Key('webwork-create-format-${f.name}'),
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      value: f,
                      title: Text(_formatLabel(f)),
                      subtitle: Text(
                        f.isEncrypted
                            ? textScope.text(
                                'create.encryptedConsequenceText.label',
                              )
                            : textScope.text(
                                'create.plainConsequenceText.label',
                              ),
                        key: Key('webwork-create-consequence-${f.name}'),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Text(
              textScope.text('create.locationText.label'),
              style: theme.textTheme.labelMedium,
            ),
            Row(
              children: [
                Expanded(
                  child: Text(
                    _locator ?? textScope.text('create.notChosenText.label'),
                    key: const Key('webwork-create-location-value'),
                    style: small,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                TextButton(
                  key: const Key('webwork-create-location'),
                  onPressed: _picking ? null : _pick,
                  child: Text(
                    _locator == null
                        ? textScope.text('create.chooseButton.label')
                        : textScope.text('create.changeButton.label'),
                  ),
                ),
              ],
            ),
            if (_format.isEncrypted)
              // tom_credentials_ui's, made in its package's scope.
              webworkInPackageScope(
                'tom_credentials_ui',
                () => TomKeyStep(
                  defaultKeyLabel: textScope.text(
                    'create.defaultKeyText.label',
                  ),
                  noDefaultKeyLabel: textScope.text(
                    'create.noDefaultKeyText.label',
                  ),
                  controller: _key,
                  keyPrefix: 'webwork-create',
                  keyFiles: widget.keyFiles,
                  pickerContext: widget.pickerContext,
                ),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          key: const Key('webwork-create-cancel'),
          onPressed: () => Navigator.pop(context),
          child: Text(textScope.text('create.cancelButton.label')),
        ),
        FilledButton(
          key: const Key('webwork-create-confirm'),
          onPressed: _ready
              ? () => Navigator.pop(
                  context,
                  WebworkCreateChoice(
                    title: _name,
                    format: _format,
                    locator: _locator!,
                    key: _format.isEncrypted ? _key.request : null,
                    start: startGrade.isInteractive
                        ? _start
                        : WebworkQuickStart.empty,
                  ),
                )
              : null,
          child: Text(textScope.text('create.createButton.label')),
        ),
      ],
    );
  }

  String _formatLabel(WebworkDocumentFormat f) => switch (f) {
    WebworkDocumentFormat.folderBundle => textScope.text(
      'create.folderBundleText.label',
    ),
    WebworkDocumentFormat.zipBundle => textScope.text(
      'create.zipBundleText.label',
    ),
    WebworkDocumentFormat.kdbx => textScope.text('create.kdbxText.label'),
  };

  String _startLabel(WebworkQuickStart start) => switch (start) {
    WebworkQuickStart.empty => textScope.text('create.startEmptyText.label'),
    WebworkQuickStart.text => textScope.text('create.startTextText.label'),
    WebworkQuickStart.mindmap => textScope.text(
      'create.startMindmapText.label',
    ),
    WebworkQuickStart.spreadsheet => textScope.text(
      'create.startSpreadsheetText.label',
    ),
  };
}
