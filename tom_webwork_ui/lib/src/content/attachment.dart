/// D2 §2.5: a body no editor registers is an **attachment** — shown with what
/// it is and two actions, *Open externally* and *Save as* — and a file dropped
/// onto a document becomes an item of its own MIME type.
///
/// The texts and grades are this package's own, read under the scope
/// `tom_webwork_ui` ([webworkUiScope]), where every root mounts them.
library;

import '../texts/package_scope.dart';

import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart'
    show TomScope, TomTexts;
import 'package:tom_flutter_ui/tom_flutter_ui.dart';
import 'package:tom_core_storage/tom_core_storage.dart'
    show TomObjectCeiling, tomDefaultObjectCeilingBytes;
import 'package:tom_ui_support/tom_ui_support.dart' show tomShowNotice;
import 'package:tom_webwork_core/tom_webwork_core.dart';
import 'package:uuid/uuid.dart';

import '../files/kit_file_panel.dart' show webworkShowOpenWith;
import '../shell/created_section_notice.dart';
import 'content_view_registry.dart';
import 'section_editor_hosting.dart';

/// The scope this package's texts and grades are read under.
TomScope webworkUiScope() => webworkPackageScope('tom_webwork_ui');

/// A file as the host opens or saves it: its name, MIME type and bytes.
class WebworkAttachmentFile {
  const WebworkAttachmentFile({
    required this.name,
    required this.mimeType,
    required this.bytes,
  });

  final String name;
  final String mimeType;
  final Uint8List bytes;
}

/// An editor the application offers for a file section (an office file, a
/// PDF; D2 §2.5), from its kit's modules (07_woneb11).
class WebworkFileEditor {
  const WebworkFileEditor({
    required this.id,
    required this.label,
    required this.open,
    this.isDefault = false,
  });

  /// The editor choice's id (`office.lok`, `pdf.pdfium`, …).
  final String id;

  /// Its name, in the offering module's words.
  final String label;

  /// Opens the file section in it.
  final void Function() open;

  /// Whether it is the default for the file.
  final bool isDefault;
}

/// What a host offers to read a file the user picks — a host capability,
/// like [WebworkAttachmentActions]: the shell cannot reach the platform's
/// file dialogs on its own. A `.vcf` import (D41 §4) takes the file through
/// it; a host without it is offered pasted text instead.
abstract interface class WebworkFilePickActions {
  /// Asks the user for a file of [extensions] (without dot), described as
  /// [label]; answers its name, type and bytes, or null when the user
  /// cancelled.
  Future<WebworkAttachmentFile?> pickFile({
    required String label,
    required List<String> extensions,
  });
}

/// What a host does with an attachment (D2 §2.5) — a host capability, by
/// `WebworkShellActions`' membership rule: the shell cannot reach the
/// platform's handlers or a save location on its own. A host that cannot do
/// either implements neither, and the attachment view offers no action.
abstract interface class WebworkAttachmentActions {
  /// Opens [file] with the platform's handler for its type, through a scratch
  /// copy; throws when it could not.
  Future<void> openExternally(WebworkAttachmentFile file);

  /// Saves [file] where the user chooses, answering where it went, or null
  /// when nothing was written (the user cancelled).
  Future<String?> saveAs(WebworkAttachmentFile file);
}

/// What a host without an editor for a file does instead (OR-12: a phone has
/// no office editor): it hands the file to another app on the device and
/// takes a changed copy back — a host capability beside
/// [WebworkAttachmentActions], offered by the same host object. The
/// attachment view then offers *Open in another app* in place of *Open
/// externally*, and *Take back a changed copy*; a copy that comes back is
/// saved into its section like an edit (`webworkReplaceFileBytes`).
abstract interface class WebworkAnotherAppActions {
  /// Hands [file] to another app through the platform's open-with sheet,
  /// over a copy the other app may write to; [changed] is called with that
  /// copy's bytes whenever the user comes back to this application and the
  /// copy has changed. Throws when no app could take it.
  Future<void> openInAnotherApp(
    WebworkAttachmentFile file, {
    required void Function(Uint8List bytes) changed,
  });

  /// Asks the user for a changed copy of [file] another app saved elsewhere
  /// (the platform's document picker); its bytes, or null when the user
  /// cancelled.
  Future<Uint8List?> takeBackChangedCopy(WebworkAttachmentFile file);
}

/// Saves [bytes], a changed copy of the file section [sectionId] of
/// [document] that came back from another app, into the section as one
/// undoable edit (`webworkReplaceFileBytes`, as an office editor's save);
/// answers the notice to show, or null when the section is gone or already
/// holds those bytes. A read-only document is not written.
String? webworkTakeBackFileBytes({
  required WebworkDocument document,
  required String sectionId,
  required Uint8List bytes,
  WebworkSectionEditorHost? host,
}) {
  final texts = TomTexts(webworkUiScope());
  final section = document.sections[sectionId];
  if (section == null) return null;
  final name = webworkAttachmentFileName(
    section.headline,
    webworkFileBody(section)?.mimeType ?? '',
  );
  if (host != null && host.isReadOnly(host.locatorOf(document))) {
    return texts.text(
      'attachment.returnedReadOnlyText.label',
      params: {'name': name},
    );
  }
  try {
    final edit = webworkReplaceFileBytes(
      section,
      bytes,
      ceiling:
          host?.objectCeilingFor(document) ??
          const TomObjectCeiling(configured: tomDefaultObjectCeilingBytes),
    );
    if (edit == null) return null;
  } on Object catch (error) {
    return texts.text(
      'attachment.returnedFailedText.label',
      params: {'name': name, 'reason': '$error'},
    );
  }
  return texts.text(
    'attachment.returnedSavedText.label',
    params: {'name': name},
  );
}

/// [section]'s body as a file, or null when it holds none this build can read
/// (a Webwork type it does not know keeps a YAML mapping, not a file). An
/// `{asset}` body is read from [document]'s asset store.
Future<WebworkAttachmentFile?> webworkAttachmentFileOf(
  WebworkDocument document,
  WebworkSection section,
) async {
  final WebworkFileBody? body;
  try {
    body = webworkFileBody(section);
  } on FormatException {
    return null;
  }
  if (body == null) return null;
  final bytes =
      body.bytes ?? await document.assets.assets[body.assetId]?.bytes();
  if (bytes == null) return null;
  return WebworkAttachmentFile(
    name: webworkAttachmentFileName(section.headline, body.mimeType),
    mimeType: body.mimeType,
    bytes: bytes,
  );
}

/// The name a section's file is saved under: its headline when it carries an
/// extension, else the headline with the extension of [mimeType].
String webworkAttachmentFileName(String headline, String mimeType) {
  final name = headline.trim();
  if (name.contains('.') || name.isEmpty) return name;
  final extension = webworkExtensionOf(mimeType);
  return extension == null ? name : '$name.$extension';
}

/// The attachment view (D2 §2.5): a section whose body type no editor
/// registers — a foreign file, or a Webwork type this build does not know —
/// with its headline, its type's short name, its size, and *Open externally*
/// and *Save as*. It never edits the body itself (format spec §3.6); for a
/// file an editor of the application takes (an office file, a PDF;
/// 07_woneb11) it offers *Open* in the default one and *Open with…*, which
/// edit the file through the host's kit and save it back into the section.
class WebworkAttachmentView extends StatefulWidget {
  const WebworkAttachmentView({super.key, required this.data});

  final WebworkContentViewContext data;

  @override
  State<WebworkAttachmentView> createState() => _WebworkAttachmentViewState();
}

class _WebworkAttachmentViewState extends State<WebworkAttachmentView> {
  late final TomScope _scope = webworkUiScope();
  late final TomTexts _texts = TomTexts(_scope);
  late Future<WebworkAttachmentFile?> _file;
  late Future<List<WebworkFileEditor>> _editors;

  @override
  void initState() {
    super.initState();
    _file = _read();
    _editors = _editorsOf();
  }

  @override
  void didUpdateWidget(WebworkAttachmentView old) {
    super.didUpdateWidget(old);
    if (!identical(old.data.section, widget.data.section)) {
      _file = _read();
      _editors = _editorsOf();
    }
  }

  /// The editors the host offers for the file, none for a section that is
  /// not a file of a document it holds.
  Future<List<WebworkFileEditor>> _editorsOf() async {
    final host = widget.data.scope.host;
    final locator = host?.locatorOf(widget.data.document);
    if (host == null || locator == null || !widget.data.section.isOpaque) {
      return const [];
    }
    return host.fileEditorsFor(
      WebworkSectionTarget(locator, widget.data.section.id),
    );
  }

  Future<void> _openWith(List<WebworkFileEditor> editors) =>
      webworkShowOpenWith(
        context,
        editors,
        dialog: (rows) => _scope.runInScope(
          () => TomSimpleDialog(
            key: const Key('webwork-attachment-open-with'),
            tomId: 'attachment.openWithDialog',
            children: rows,
          ),
        ),
      );

  Future<WebworkAttachmentFile?> _read() =>
      webworkAttachmentFileOf(widget.data.document, widget.data.section);

  WebworkAttachmentActions? get _actions =>
      widget.data.scope.host?.attachmentActions;

  String _size(int bytes) {
    if (bytes < 1024) {
      return _texts.count(
        'attachment.bytesMessage',
        bytes,
        params: {'count': bytes},
      );
    }
    if (bytes < 1024 * 1024) {
      return _texts.text(
        'attachment.kilobytesText.label',
        params: {'count': (bytes / 1024).round()},
      );
    }
    return _texts.text(
      'attachment.megabytesText.label',
      params: {'count': (bytes / (1024 * 1024)).toStringAsFixed(1)},
    );
  }

  /// The host's round trip through another app, when it offers one for a
  /// file section (a body of a type no editor registers is no file to give
  /// away and take back).
  WebworkAnotherAppActions? get _anotherApp => switch (_actions) {
    final WebworkAnotherAppActions a when widget.data.section.isOpaque => a,
    _ => null,
  };

  /// Saves a changed copy that came back into the section, and says so
  /// while the view is shown; the copy is saved also when it is not.
  void _takeIn(Uint8List bytes) => _shown(_saveReturned(bytes));

  /// Saves [bytes] into the section (reading nothing of the context, so it
  /// may run after an await); answers the notice to show.
  String? _saveReturned(Uint8List bytes) => webworkTakeBackFileBytes(
    document: widget.data.document,
    sectionId: widget.data.section.id,
    bytes: bytes,
    host: widget.data.scope.host,
  );

  /// Shows the saved file and [message], when the view is still shown.
  void _shown(String? message) {
    if (!mounted) return;
    _file = _read();
    setState(() {});
    if (message != null) {
      widget.data.scope.host?.notice(context, message, kind: 'attachment');
    }
  }

  Future<void> _takeBack(WebworkAttachmentFile file) async {
    // Resolved before the await: the view may be gone when the picker
    // answers, and the copy is saved all the same.
    final anotherApp = _anotherApp!;
    final document = widget.data.document;
    final sectionId = widget.data.section.id;
    final host = widget.data.scope.host;
    final String? message;
    try {
      final bytes = await anotherApp.takeBackChangedCopy(file);
      if (bytes == null) return;
      message = webworkTakeBackFileBytes(
        document: document,
        sectionId: sectionId,
        bytes: bytes,
        host: host,
      );
    } catch (error) {
      if (!mounted) return;
      widget.data.scope.host?.notice(
        context,
        _texts.text(
          'attachment.returnedFailedText.label',
          params: {'name': file.name, 'reason': '$error'},
        ),
        kind: 'attachment',
      );
      return;
    }
    if (!mounted) return;
    _shown(message);
  }

  Future<void> _open(WebworkAttachmentFile file) async {
    final host = widget.data.scope.host;
    try {
      final anotherApp = _anotherApp;
      if (anotherApp != null) {
        await anotherApp.openInAnotherApp(file, changed: _takeIn);
      } else {
        await _actions!.openExternally(file);
      }
    } catch (error) {
      if (!mounted) return;
      host?.notice(
        context,
        _texts.text(
          'attachment.openFailedText.label',
          params: {'reason': '$error'},
        ),
        kind: 'attachment',
      );
    }
  }

  Future<void> _save(WebworkAttachmentFile file) async {
    final host = widget.data.scope.host;
    try {
      final where = await _actions!.saveAs(file);
      if (where == null || !mounted) return;
      host?.notice(
        context,
        _texts.text('attachment.savedText.label', params: {'where': where}),
        kind: 'attachment',
      );
    } catch (error) {
      if (!mounted) return;
      host?.notice(
        context,
        _texts.text(
          'attachment.saveFailedText.label',
          params: {'reason': '$error'},
        ),
        kind: 'attachment',
      );
    }
  }

  @override
  Widget build(BuildContext context) => _scope.runInScope(() {
    final theme = Theme.of(context);
    final section = widget.data.section;
    final type = section.typeName;
    final shortName = widget.data.scope.registry.shortNameOf(type);
    final vendor = type.endsWith('+yaml') && type.contains('.tom.webwork.');
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: FutureBuilder<WebworkAttachmentFile?>(
        future: _file,
        // The builder runs after this build returned, outside its scope, so
        // it enters the scope itself: a component reads its texts and grades
        // under the scope it is constructed in.
        builder: (context, snapshot) => FutureBuilder<List<WebworkFileEditor>>(
          future: _editors,
          builder: (context, editorsSnapshot) => _scope.runInScope(() {
            final file = snapshot.data;
            final actions = _actions;
            final anotherApp = _anotherApp;
            final ready = file != null && actions != null;
            final editors = editorsSnapshot.data ?? const <WebworkFileEditor>[];
            return Container(
              key: const Key('webwork-attachment'),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                border: Border.all(color: theme.colorScheme.outlineVariant),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.attach_file,
                        size: 20,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          section.headline,
                          style: theme.textTheme.titleSmall,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  if (file == null)
                    TomText(
                      key: const Key('webwork-attachment-facts'),
                      tomId: 'attachment.typeText',
                      params: {'type': shortName},
                      style: theme.textTheme.bodySmall,
                    )
                  else
                    TomText(
                      key: const Key('webwork-attachment-facts'),
                      tomId: 'attachment.factsText',
                      params: {
                        'type': shortName,
                        'size': _size(file.bytes.length),
                      },
                      style: theme.textTheme.bodySmall,
                    ),
                  const SizedBox(height: 8),
                  if (editors.isNotEmpty)
                    TomText(
                      key: const Key('webwork-attachment-editors'),
                      tomId: 'attachment.editorsText',
                      params: {'editor': editors.first.label},
                      style: theme.textTheme.bodySmall,
                    )
                  else if (vendor)
                    TomText(
                      tomId: 'attachment.unknownTypeText',
                      params: {'type': type},
                      style: theme.textTheme.bodySmall,
                    )
                  else
                    TomText(
                      tomId: 'attachment.noEditorText',
                      params: {'type': type},
                      style: theme.textTheme.bodySmall,
                    ),
                  if (anotherApp != null && editors.isEmpty) ...[
                    const SizedBox(height: 4),
                    TomText(
                      key: const Key('webwork-attachment-another-app'),
                      tomId: 'attachment.anotherAppText',
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                  if (actions == null) ...[
                    const SizedBox(height: 4),
                    TomText(
                      tomId: 'attachment.noActionsText',
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      if (editors.isNotEmpty)
                        TomFilledButton(
                          key: const Key('webwork-attachment-edit'),
                          tomId: 'attachment.openInEditorButton',
                          onPressed: editors.first.open,
                        ),
                      if (editors.length > 1)
                        TomOutlinedButton(
                          key: const Key('webwork-attachment-open-with-button'),
                          tomId: 'attachment.openWithButton',
                          onPressed: () => _openWith(editors),
                        ),
                      if (anotherApp == null)
                        TomFilledButton(
                          key: const Key('webwork-attachment-open'),
                          tomId: 'attachment.openExternallyButton',
                          onPressed: ready ? () => _open(file) : null,
                        )
                      else ...[
                        TomFilledButton(
                          key: const Key('webwork-attachment-open'),
                          tomId: 'attachment.openInAnotherAppButton',
                          onPressed: ready ? () => _open(file) : null,
                        ),
                        TomOutlinedButton(
                          key: const Key('webwork-attachment-take-back'),
                          tomId: 'attachment.takeBackButton',
                          onPressed: ready ? () => _takeBack(file) : null,
                        ),
                      ],
                      TomOutlinedButton(
                        key: const Key('webwork-attachment-save'),
                        tomId: 'attachment.saveAsButton',
                        onPressed: ready ? () => _save(file) : null,
                      ),
                    ],
                  ),
                ],
              ),
            );
          }),
        ),
      ),
    );
  });
}

/// Why *Add a file…* cannot run in [host], or null: the host has no file
/// picker. (A read-only document is refused by the action table, as for
/// every action that writes.)
String? webworkAddFileUnavailable(WebworkSectionEditorHost host) {
  if (host.filePick != null) return null;
  final texts = TomTexts(webworkUiScope());
  return texts.text('attachment.addFileNoPickerText.label');
}

/// *Add a file…* (D2 §2.5): a file the user picks through the host's picker
/// ([WebworkSectionEditorHost.filePick]) becomes a section of its MIME type
/// beside or in [section], as a dropped file does ([runWebworkAddFiles]) —
/// the way a phone, which takes no drop, adds a PDF or an office file.
/// Answers the new sections; none when the user cancelled.
Future<List<WebworkSection>> runWebworkAddPickedFile(
  BuildContext context, {
  required WebworkSectionEditorHost host,
  required WebworkDocument document,
  required WebworkSection section,
}) async {
  final pick = host.filePick;
  if (pick == null) return const [];
  final texts = TomTexts(webworkUiScope());
  final file = await pick.pickFile(
    label: texts.text('attachment.addFilePickText.label'),
    extensions: const [],
  );
  if (file == null || !context.mounted) return const [];
  return runWebworkAddFiles(
    context,
    document: document,
    section: section,
    files: [
      WebworkDroppedFile(
        name: file.name,
        bytes: file.bytes,
        // A picker that cannot tell the type leaves it to the file's name.
        mimeType: file.mimeType == 'application/octet-stream'
            ? null
            : file.mimeType,
      ),
    ],
    host: host,
    author: host.authorId,
  );
}

/// A file dropped onto a document (D2 §2.5).
class WebworkDroppedFile {
  const WebworkDroppedFile({
    required this.name,
    required this.bytes,
    this.mimeType,
  });

  final String name;
  final Uint8List bytes;

  /// The type the drop source names, when it names one; else the file
  /// name's ([webworkMimeTypeOf]).
  final String? mimeType;
}

/// Adds [files], dropped onto [section] of [document], as sections of their
/// own MIME types — one undo step for the whole drop — and names the first in
/// a notice with *Open* (D4 §6.1): the view stays where it is.
///
/// Where they go: into [section] when it is a container, else after it in
/// its parent; into the root for the root itself. Answers the new sections.
///
/// A file stored in the asset store (format spec §7.13) above the document's
/// per-object ceiling (D21 §4.3, [WebworkSectionEditorHost.objectCeilingFor])
/// is left out before anything is written, and named in a notice of its own;
/// the other files are added.
List<WebworkSection> runWebworkAddFiles(
  BuildContext context, {
  required WebworkDocument document,
  required WebworkSection section,
  required List<WebworkDroppedFile> files,
  WebworkSectionEditorHost? host,
  String? author,
}) {
  if (files.isEmpty) return const [];
  final texts = TomTexts(webworkUiScope());
  final ceiling =
      host?.objectCeilingFor(document) ??
      const TomObjectCeiling(configured: tomDefaultObjectCeilingBytes);
  final limit = ceiling.effective;
  bool fits(WebworkDroppedFile file) =>
      limit == null ||
      file.bytes.length <= limit ||
      !webworkFileBecomesAsset(
        file.mimeType ?? webworkMimeTypeOf(file.name),
        file.bytes.length,
      );
  final refused = [
    for (final file in files)
      if (!fits(file)) file,
  ];
  if (refused.isNotEmpty) {
    tomShowNotice(
      ScaffoldMessenger.maybeOf(context),
      kind: 'drop-refused',
      key: const Key('webwork-drop-refused'),
      message: texts.count(
        'drop.tooLargeMessage',
        refused.length,
        params: {'name': refused.first.name, 'count': refused.length},
      ),
    );
  }
  final accepted = [
    for (final file in files)
      if (fits(file)) file,
  ];
  if (accepted.isEmpty) return const [];
  final slot = document.slotOf(section.id);
  final (parentId, index) = section.type == WebworkBodyKind.container
      ? (section.id, null)
      : slot == null
      ? (document.rootId, null)
      : (slot.parentId, slot.index + 1);
  final added = <WebworkSection>[];
  document.runGroup(
    ForgeText.literal(texts.text('drop.addFilesText.label')),
    () {
      for (final (i, file) in accepted.indexed) {
        added.add(
          webworkAddFileSection(
            document,
            id: const Uuid().v4(),
            fileName: file.name,
            bytes: file.bytes,
            mimeType: file.mimeType,
            parentId: parentId,
            index: index == null ? null : index + i,
            author: author,
            ceiling: ceiling,
          ),
        );
      }
    },
  );
  final message = texts.count(
    'drop.addedMessage',
    added.length,
    params: {'name': added.first.headline, 'count': added.length},
  );
  if (host != null) {
    host.sectionCreated(context, added.first, message: message);
  } else {
    showWebworkCreatedSectionNotice(
      context,
      null,
      section: added.first,
      message: message,
    );
  }
  return added;
}

/// What receives files dragged in from the operating system: wraps [child]
/// in the platform's drop target and calls [onFiles] with what was dropped.
///
/// A seam, filled by a composition root: the native drop plugin is a root's
/// dependency, not the shell's, because it cannot be resolved in every
/// application the shell is part of (D2 §2.5).
typedef WebworkFileDropSource = Widget Function(
  BuildContext context, {
  required void Function(List<WebworkDroppedFile> files) onFiles,
  required Widget child,
});

/// The drop target over a section's tab: files dragged in from the operating
/// system become items ([runWebworkAddFiles]), through the host's
/// [WebworkSectionEditorHost.fileDrop]. Without one the tab takes no drop.
class WebworkFileDropRegion extends StatelessWidget {
  const WebworkFileDropRegion({
    super.key,
    required this.document,
    required this.section,
    required this.child,
  });

  final WebworkDocument document;
  final WebworkSection section;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final host = WebworkSectionEditorHost.maybeOf(context);
    final drop = host?.fileDrop;
    if (drop == null) return child;
    // The `read` grade: a document the user may only read takes no file.
    if (host!.isReadOnly(host.locatorOf(document))) return child;
    return drop(
      context,
      onFiles: (files) {
        if (files.isEmpty || !context.mounted) return;
        runWebworkAddFiles(
          context,
          document: document,
          section: section,
          files: files,
          host: host,
          author: host.authorId,
        );
      },
      child: child,
    );
  }
}
