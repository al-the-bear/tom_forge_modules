import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart'
    show
        SpecDocument,
        SpecReadableHeader,
        SpecReadableSource,
        SpecStripMergeResult,
        SpecStripOptions,
        SpecStripUsageError;

import '../structure/spec_model.dart';
import 'markdown_document.dart';
import 'root_navigator.dart';
import 'spec_document_controller.dart';

/// The markdown import/export dialogs (`tom_specs_editor_specification.md`
/// §15.2).
///
/// Export offers a **scope** — *single* (one root projection), *multiple* (a
/// subset of roots), or *global* (the Solution Blueprint master) — previews the
/// generated, schema-conformant markdown, and can **save it to a `*.md` file**.
/// Import either pastes markdown or **loads it from a `*.md` file**, then
/// applies it as a full overwrite of the covered scope, surfacing the
/// parse-rejection report so nothing is silently dropped (OE-19 per-file IO).
/// A stripped rendition (a readable header with a `drop` list) is not
/// overwritten blindly: the dialog offers to cancel (naming the command-line
/// merge), to merge it back onto the open document, or to import it as it
/// is after naming the kinds that deletes (DI-11).
///
/// The actual file open/save call is behind the [MarkdownFileIo] seam so the
/// dialogs are testable without the platform file-picker channel; the default
/// [FilePickerMarkdownFileIo] uses `file_picker`.

/// The file open/save seam the markdown dialogs use, so a test can supply a fake
/// instead of driving the real platform file-picker channel.
abstract class MarkdownFileIo {
  /// Prompts for a save location (suggesting [suggestedName]) under the
  /// picker's [title], writes [content] there, and returns the written
  /// location — or `null` if the user cancelled.
  Future<String?> saveText(
    String suggestedName,
    String content, {
    required String title,
  });

  /// Prompts for a `*.md` file to open under the picker's [title] and returns
  /// its text — or `null` if the user cancelled.
  Future<String?> openText({required String title});
}

/// Reads the document of record as it was when a stripped rendition was made
/// (its readable header's [SpecReadableSource]: the file and the commit), as
/// `*.docspecs.yaml` text — the base of a three-way merge back when the open
/// document changed since the export. Null when it cannot be read.
typedef SpecReadableBaseLoader =
    Future<String?> Function(SpecReadableSource source);

/// The default [MarkdownFileIo], backed by `file_picker`.
class FilePickerMarkdownFileIo implements MarkdownFileIo {
  const FilePickerMarkdownFileIo();

  @override
  Future<String?> saveText(
    String suggestedName,
    String content, {
    required String title,
  }) async {
    final uri = await FilePicker.saveFile(
      dialogTitle: title,
      fileName: suggestedName,
      bytes: utf8.encode(content),
      type: FileType.custom,
      allowedExtensions: const ['md'],
    );
    if (uri == null) return null;
    return uri.scheme == 'file' ? uri.toFilePath() : uri.toString();
  }

  @override
  Future<String?> openText({required String title}) async {
    final picked = await FilePicker.pickFile(
      dialogTitle: title,
      type: FileType.custom,
      allowedExtensions: const ['md'],
    );
    if (picked == null) return null;
    return utf8.decode(await picked.readAsBytes());
  }
}

/// Opens the export dialog for [controller]'s roots.
Future<void> showMarkdownExportDialog(
  BuildContext context,
  SpecDocumentController controller, {
  MarkdownFileIo fileIo = const FilePickerMarkdownFileIo(),
}) async {
  final roots = controller.model.roots;
  if (roots.isEmpty) return;
  if (!controller.texts.auth('markdownExport.exportDialog').isVisible) return;
  await showDialog<void>(
    context: context,
    builder: (_) => MarkdownExportDialog(
      controller: controller,
      roots: roots,
      fileIo: fileIo,
    ),
  );
}

/// Opens the import dialog for [controller].
Future<void> showMarkdownImportDialog(
  BuildContext context,
  SpecDocumentController controller, {
  MarkdownFileIo fileIo = const FilePickerMarkdownFileIo(),
  SpecReadableBaseLoader? readableBase,
}) async {
  if (!controller.texts.auth('markdownImport.importDialog').isVisible) return;
  await showDialog<void>(
    context: context,
    builder: (_) => MarkdownImportDialog(
      controller: controller,
      fileIo: fileIo,
      readableBase: readableBase,
    ),
  );
}

/// Scope + root selection with a live markdown preview.
class MarkdownExportDialog extends StatefulWidget {
  const MarkdownExportDialog({
    super.key,
    required this.controller,
    required this.roots,
    this.fileIo = const FilePickerMarkdownFileIo(),
  });

  final SpecDocumentController controller;
  final List<SpecRoot> roots;
  final MarkdownFileIo fileIo;

  @override
  State<MarkdownExportDialog> createState() => _MarkdownExportDialogState();
}

class _MarkdownExportDialogState extends State<MarkdownExportDialog> {
  MarkdownScope _scope = MarkdownScope.global;
  late final List<SpecRoot> _ordered = navigatorRootOrder(
    widget.controller.model,
  );
  late final SpecRoot _pdRoot = defaultNavigatorRoot(widget.controller.model)!;
  late SpecRoot _single = _pdRoot;
  final Set<String> _multiple = {};

  /// The path of the most recent successful save, surfaced inline.
  String? _savedPath;
  bool _saving = false;

  String _seg(SpecRoot r) => r.sectionId ?? r.type;

  List<SpecRoot> get _selectedRoots {
    switch (_scope) {
      case MarkdownScope.global:
        return [_pdRoot];
      case MarkdownScope.single:
        return [_single];
      case MarkdownScope.multiple:
        return _ordered.where((r) => _multiple.contains(_seg(r))).toList();
    }
  }

  String get _preview {
    final roots = _selectedRoots;
    if (roots.isEmpty) {
      return widget.controller.texts.text('markdownExport.noRootMessage.text');
    }
    return roots
        .map((r) => widget.controller.exportMarkdown(_seg(r)))
        .join('\n\n<!-- ─────────────── next document ─────────────── -->\n\n');
  }

  /// Suggests a file name from the selected scope: one root's rendition is
  /// `<root section id>.tomspecs.md`; a multi-root bundle is no single
  /// document's rendition and keeps a generic name.
  String get _suggestedName {
    final roots = _selectedRoots;
    return roots.length == 1
        ? '${_seg(roots.single)}.tomspecs.md'
        : 'spec_export.md';
  }

  Future<void> _saveToFile() async {
    if (_selectedRoots.isEmpty || _saving) return;
    setState(() => _saving = true);
    String? path;
    try {
      path = await widget.fileIo.saveText(
        _suggestedName,
        _preview,
        title: widget.controller.texts.text(
          'markdownExport.exportDialog.title',
        ),
      );
    } finally {
      if (mounted) {
        setState(() {
          _saving = false;
          if (path != null) _savedPath = path;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final texts = widget.controller.texts;
    final save = texts.auth('markdownExport.saveButton');
    final close = texts.auth('common.closeButton');
    return AlertDialog(
      title: Text(texts.text('markdownExport.exportDialog.title')),
      content: SizedBox(
        width: 560,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SegmentedButton<MarkdownScope>(
              segments: [
                ButtonSegment(
                  value: MarkdownScope.global,
                  label: Text(texts.text('markdownExport.globalOption.label')),
                ),
                ButtonSegment(
                  value: MarkdownScope.single,
                  label: Text(texts.text('markdownExport.singleOption.label')),
                ),
                ButtonSegment(
                  value: MarkdownScope.multiple,
                  label: Text(
                    texts.text('markdownExport.multipleOption.label'),
                  ),
                ),
              ],
              selected: {_scope},
              onSelectionChanged: (s) => setState(() => _scope = s.first),
            ),
            const SizedBox(height: 8),
            if (_scope == MarkdownScope.single)
              DropdownButton<String>(
                value: _seg(_single),
                isExpanded: true,
                items: [
                  for (final r in _ordered)
                    DropdownMenuItem(value: _seg(r), child: Text(r.title)),
                ],
                onChanged: (v) => setState(
                  () => _single = _ordered.firstWhere((r) => _seg(r) == v),
                ),
              ),
            if (_scope == MarkdownScope.multiple)
              SizedBox(
                height: 140,
                child: ListView(
                  children: [
                    for (final r in _ordered)
                      CheckboxListTile(
                        dense: true,
                        title: Text(r.title),
                        value: _multiple.contains(_seg(r)),
                        onChanged: (on) => setState(() {
                          if (on ?? false) {
                            _multiple.add(_seg(r));
                          } else {
                            _multiple.remove(_seg(r));
                          }
                        }),
                      ),
                  ],
                ),
              ),
            const SizedBox(height: 8),
            Text(
              texts.text('markdownExport.previewText.label'),
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 4),
            Expanded(
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  border: Border.all(color: Theme.of(context).dividerColor),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: SingleChildScrollView(
                  child: SelectableText(
                    _preview,
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 12,
                    ),
                  ),
                ),
              ),
            ),
            if (_savedPath != null) ...[
              const SizedBox(height: 8),
              Text(
                texts.text(
                  'markdownExport.savedMessage.text',
                  params: {'path': _savedPath},
                ),
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: Theme.of(context).colorScheme.primary,
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        if (close.isVisible)
          TextButton(
            onPressed: close.isInteractive
                ? () => Navigator.of(context).pop()
                : null,
            child: Text(texts.text('common.closeButton.label')),
          ),
        if (save.isVisible)
          FilledButton.icon(
            onPressed: _selectedRoots.isEmpty || _saving || !save.isInteractive
                ? null
                : _saveToFile,
            icon: const Icon(Icons.save_outlined, size: 16),
            label: Text(texts.text('markdownExport.saveButton.label')),
          ),
      ],
    );
  }
}

/// Pasted-markdown import with a rejection report.
class MarkdownImportDialog extends StatefulWidget {
  const MarkdownImportDialog({
    super.key,
    required this.controller,
    this.fileIo = const FilePickerMarkdownFileIo(),
    this.readableBase,
  });

  final SpecDocumentController controller;
  final MarkdownFileIo fileIo;

  /// Reads the document at a stripped rendition's commit, for the three-way
  /// merge back; null: a stale document cannot be merged here.
  final SpecReadableBaseLoader? readableBase;

  @override
  State<MarkdownImportDialog> createState() => _MarkdownImportDialogState();
}

class _MarkdownImportDialogState extends State<MarkdownImportDialog> {
  final TextEditingController _input = TextEditingController();
  MarkdownImportResult? _result;

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  /// The readable header of the text to import while it waits for one of
  /// the three ways (a stripped rendition), else null.
  SpecReadableHeader? _stripped;

  /// The result of a merge back, and why it could not run.
  SpecStripMergeResult? _merge;
  String? _mergeError;
  bool _merging = false;

  /// Imports the text, unless it is a stripped rendition: then the three ways
  /// are offered first.
  void _import() {
    final header = SpecDocumentController.readableHeaderOf(_input.text);
    if (header != null && header.options.drop.isNotEmpty) {
      setState(() {
        _stripped = header;
        _result = null;
        _merge = null;
        _mergeError = null;
      });
      return;
    }
    _importAsIs();
  }

  /// Imports the text as a full overwrite, a stripped rendition included.
  void _importAsIs() {
    setState(() {
      _stripped = null;
      _merge = null;
      _mergeError = null;
      _result = widget.controller.importMarkdown(_input.text);
    });
  }

  /// Leaves a stripped rendition unimported.
  void _cancelStripped() => setState(() => _stripped = null);

  /// Merges a stripped rendition back onto the open document: three ways
  /// from the document at the header's commit when the open document's
  /// revision is not the header's.
  Future<void> _mergeBack() async {
    final header = _stripped;
    if (header == null || _merging) return;
    setState(() => _merging = true);
    final controller = widget.controller;
    final text = _input.text;
    final base = await _baseFor(header);
    if (!mounted) return;
    setState(() {
      _merging = false;
      _stripped = null;
      _result = null;
      try {
        _merge = controller.mergeReadableMarkdown(text, base: base);
        _mergeError = null;
      } on SpecStripUsageError catch (e) {
        _merge = null;
        _mergeError = e.message;
      }
    });
  }

  /// The document as it was at [header]'s export, when the open document has
  /// moved since and the host can read it; else null (a current document
  /// needs none, and the merge names a missing one).
  Future<SpecDocument?> _baseFor(SpecReadableHeader header) async {
    final source = header.source;
    final loader = widget.readableBase;
    if (source == null ||
        source.revision == null ||
        source.revision == widget.controller.documentRevision() ||
        source.commit == null ||
        source.dirty ||
        loader == null) {
      return null;
    }
    final text = await loader(source);
    if (text == null) return null;
    try {
      return widget.controller.decodeDocSpecsDocument(text);
    } on Exception {
      return null;
    }
  }

  /// Loads a `*.md` file into the input field for review before importing. The
  /// user still presses **Import** so the overwrite + rejection report stay an
  /// explicit step.
  Future<void> _loadFromFile() async {
    final text = await widget.fileIo.openText(
      title: widget.controller.texts.text('markdownImport.importDialog.title'),
    );
    if (text == null || !mounted) return;
    setState(() {
      _input.text = text;
      _result = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final result = _result;
    final texts = widget.controller.texts;
    final load = texts.auth('markdownImport.loadButton');
    final import = texts.auth('markdownImport.importButton');
    final field = texts.auth('markdownImport.markdownField');
    final close = texts.auth('common.closeButton');
    return AlertDialog(
      title: Text(texts.text('markdownImport.importDialog.title')),
      content: SizedBox(
        width: 560,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              texts.text('markdownImport.overwriteMessage.text'),
              style: const TextStyle(fontSize: 12),
            ),
            const SizedBox(height: 8),
            if (field.isVisible)
              TextField(
                controller: _input,
                minLines: 6,
                maxLines: 10,
                style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
                readOnly: !field.isInteractive,
                decoration: InputDecoration(
                  border: const OutlineInputBorder(),
                  labelText: texts.text('markdownImport.markdownField.label'),
                  hintText: texts.text('markdownImport.markdownField.hint'),
                ),
              ),
            if (result != null) ...[
              const SizedBox(height: 8),
              Text(
                result.isClean
                    ? texts.text(
                        'markdownImport.importedMessage.text',
                        params: {'applied': result.appliedCount},
                      )
                    : texts.text(
                        'markdownImport.rejectedMessage.text',
                        params: {
                          'applied': result.appliedCount,
                          'rejected': result.rejections.length,
                        },
                      ),
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  color: result.isClean
                      ? Theme.of(context).colorScheme.primary
                      : Theme.of(context).colorScheme.error,
                ),
              ),
              for (final r in result.rejections)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text(
                    '• $r',
                    style: TextStyle(
                      fontSize: 12,
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ),
            ],
            if (_stripped != null) ...[
              const SizedBox(height: 8),
              _strippedChoice(context, _stripped!),
            ],
            if (_merge != null || _mergeError != null) ...[
              const SizedBox(height: 8),
              _mergeReport(context),
            ],
          ],
        ),
      ),
      actions: [
        if (close.isVisible)
          TextButton(
            onPressed: close.isInteractive
                ? () => Navigator.of(context).pop()
                : null,
            child: Text(texts.text('common.closeButton.label')),
          ),
        if (load.isVisible)
          TextButton.icon(
            onPressed: load.isInteractive ? _loadFromFile : null,
            icon: const Icon(Icons.folder_open_outlined, size: 16),
            label: Text(texts.text('markdownImport.loadButton.label')),
          ),
        if (import.isVisible)
          FilledButton(
            onPressed: import.isInteractive && _stripped == null
                ? _import
                : null,
            child: Text(texts.text('markdownImport.importButton.label')),
          ),
      ],
    );
  }

  /// The three ways for a stripped rendition (DI-11): what importing it as
  /// it is deletes, the command-line merge, and the three buttons.
  Widget _strippedChoice(BuildContext context, SpecReadableHeader header) {
    final texts = widget.controller.texts;
    final kinds = SpecStripOptions.ordered(header.options.drop).join(', ');
    final cancel = texts.auth('markdownImport.cancelButton');
    final merge = texts.auth('markdownImport.mergeButton');
    final asIs = texts.auth('markdownImport.importAsIsButton');
    return Column(
      key: const ValueKey('md-import-stripped'),
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          texts.text(
            'markdownImport.strippedMessage.text',
            params: {'kinds': kinds},
          ),
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: Theme.of(context).colorScheme.error,
          ),
        ),
        const SizedBox(height: 4),
        SelectableText(
          texts.text('markdownImport.mergeOntoMessage.text'),
          style: const TextStyle(fontSize: 12, fontFamily: 'monospace'),
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          children: [
            if (cancel.isVisible)
              TextButton(
                key: const ValueKey('md-import-cancel'),
                onPressed: cancel.isInteractive ? _cancelStripped : null,
                child: Text(texts.text('markdownImport.cancelButton.label')),
              ),
            if (merge.isVisible)
              FilledButton(
                key: const ValueKey('md-import-merge'),
                onPressed: merge.isInteractive && !_merging ? _mergeBack : null,
                child: Text(texts.text('markdownImport.mergeButton.label')),
              ),
            if (asIs.isVisible)
              OutlinedButton(
                key: const ValueKey('md-import-as-is'),
                onPressed: asIs.isInteractive ? _importAsIs : null,
                child: Text(
                  texts.text('markdownImport.importAsIsButton.label'),
                ),
              ),
          ],
        ),
      ],
    );
  }

  /// The merge back's outcome: the values merged (three ways when the
  /// document had moved), or why nothing was merged — every conflict with
  /// its excerpts and every refusal, as the runtime reports them.
  Widget _mergeReport(BuildContext context) {
    final texts = widget.controller.texts;
    final scheme = Theme.of(context).colorScheme;
    final merge = _merge;
    if (merge != null && merge.ok) {
      return Column(
        key: const ValueKey('md-import-merged'),
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            texts.text(
              'markdownImport.mergedMessage.text',
              params: {'merged': merge.merged.length},
            ),
            style: TextStyle(
              fontWeight: FontWeight.w600,
              color: scheme.primary,
            ),
          ),
          if (merge.stale)
            Text(
              texts.text('markdownImport.staleMessage.text'),
              style: const TextStyle(fontSize: 12),
            ),
        ],
      );
    }
    final lines = merge == null
        ? [_mergeError ?? '']
        : [
            for (final c in merge.conflicts) ...c.reportLines,
            for (final r in merge.refusals) r.reportLine,
          ];
    return Column(
      key: const ValueKey('md-import-merge-failed'),
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          texts.text('markdownImport.mergeFailedMessage.text'),
          style: TextStyle(fontWeight: FontWeight.w600, color: scheme.error),
        ),
        for (final line in lines)
          Text(
            line,
            style: TextStyle(
              fontSize: 12,
              fontFamily: 'monospace',
              color: scheme.error,
            ),
          ),
      ],
    );
  }
}
