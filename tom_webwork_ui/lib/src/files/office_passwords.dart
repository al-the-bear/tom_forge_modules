/// The passwords of protected office file sections, remembered in their KDBX
/// Webwork document (webwork 07_woneb17; WF-5 / FQ-2 (a); format spec §6.8).
///
/// [WebworkOfficePasswordStore] is what an office editor's password host
/// asks: the password remembered for a file section, where the section is
/// kept (for the prompt's *Remember in this document*), and remembering a
/// password that opened it. Only a file section of a KDBX document has one —
/// a YAML bundle never holds a password (P7), so for its sections the store
/// answers nothing and the prompt offers nothing.
///
/// When a document holds several protected office files without a
/// remembered password, the first one opened asks for all of them in one
/// dialog ([webworkAskOfficePasswords]), a field each and *Skip* per file.
///
/// The store names no office editor type: the composition root adapts it to
/// the editor's `TomOfficePasswords` and `TomOfficePasswordKeeper`.
library;

import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:tom_crypto/protected_value.dart';
import 'package:tom_flutter_ui/tom_flutter_ui.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';

import '../actions/new_section_flow.dart' show webworkIsKdbxLocator;
import '../content/attachment.dart' show webworkUiScope;
import '../shell/app_state.dart';

/// A protected office file section of an open KDBX document.
typedef WebworkOfficeFile = ({
  String locator,
  WebworkDocument document,
  WebworkSection section,
});

/// The office file passwords of [app]'s open KDBX documents, by the URI an
/// office editor opens a file section under (`webwork-file:`, the
/// controller's document id).
class WebworkOfficePasswordStore {
  /// The store of [app]'s documents; [ask] shows the list dialog (default
  /// [webworkAskOfficePasswords]).
  WebworkOfficePasswordStore(this.app, {this.ask = webworkAskOfficePasswords});

  /// The application whose open documents hold the files.
  final WebworkAppState app;

  /// Shows the list dialog for [files] of [document]: the passwords entered,
  /// by section id (a skipped file has none), or null when the user did not
  /// answer.
  final Future<Map<String, String>?> Function(
    BuildContext context,
    String document,
    List<WebworkSection> files,
  )
  ask;

  /// The documents whose list dialog was shown in this session: it is asked
  /// once, the files skipped there are asked by the editor's prompt.
  final _asked = <String>{};

  /// The file section [documentId] names, when its document is a KDBX
  /// document (the only kind that keeps a password), else null.
  WebworkOfficeFile? fileOf(String documentId) {
    final Uri uri;
    try {
      uri = Uri.parse(documentId);
    } on FormatException {
      return null;
    }
    final found = app.sectionFiles.sectionOf(uri);
    if (found == null || !webworkIsKdbxLocator(found.locator)) return null;
    return found;
  }

  /// Where the file section [documentId] is kept, for the password prompt:
  /// its headline and its document's name; null when it cannot keep a
  /// password (no file section, or a YAML bundle's).
  ({String headline, String document})? placeOf(String documentId) {
    final file = fileOf(documentId);
    if (file == null) return null;
    return (
      headline: file.section.headline,
      document: webworkOfficeDocumentNameOf(file.locator),
    );
  }

  /// The password remembered for [documentId] — the password to modify when
  /// [toModify], else to open. Without one to open, and when the document
  /// holds two or more protected office files without one, the list dialog
  /// asks for all of them first (once per document and session); what is
  /// entered there is remembered.
  Future<String?> passwordFor(
    String documentId, {
    required bool toModify,
  }) async {
    final file = fileOf(documentId);
    if (file == null) return null;
    final stored = file.document.officePasswords[file.section.id]?.of(
      toModify: toModify,
    );
    if (stored != null) return stored.reveal();
    if (toModify) return null;
    final entered = await _askForAll(file);
    return entered?[file.section.id];
  }

  /// Remembers [password] for [documentId] in its document, one undoable
  /// step; nothing for a file that cannot keep one.
  Future<void> remember(
    String documentId, {
    required String password,
    required bool toModify,
  }) async {
    final file = fileOf(documentId);
    if (file == null) return;
    file.document.rememberOfficePassword(
      file.section.id,
      TomProtectedValue.of(password),
      toModify: toModify,
    );
  }

  /// The list dialog for [file]'s document, when it is due: the passwords
  /// entered by section id, already remembered.
  Future<Map<String, String>?> _askForAll(WebworkOfficeFile file) async {
    if (_asked.contains(file.locator)) return null;
    final missing = await webworkOfficeFilesWithoutPassword(file.document);
    if (missing.length < 2 || !missing.any((s) => s.id == file.section.id)) {
      return null;
    }
    final context = app.flowContext?.call();
    if (context == null || !context.mounted) return null;
    _asked.add(file.locator);
    // The file being opened first, the others in document order.
    final ordered = [
      file.section,
      for (final s in missing)
        if (s.id != file.section.id) s,
    ];
    final entered = await ask(
      context,
      webworkOfficeDocumentNameOf(file.locator),
      ordered,
    );
    if (entered == null) return null;
    for (final entry in entered.entries) {
      if (entry.value.isEmpty || file.document.sections[entry.key] == null) {
        continue;
      }
      file.document.rememberOfficePassword(
        entry.key,
        TomProtectedValue.of(entry.value),
        toModify: false,
      );
    }
    return entered;
  }
}

/// The name a password prompt gives the document at [locator]: its file
/// name, the last segment of the locator.
String webworkOfficeDocumentNameOf(String locator) {
  final segments = locator.split(RegExp(r'[/\\:]'));
  return segments.lastWhere((s) => s.isNotEmpty, orElse: () => locator);
}

/// The office file sections of [document] that need a password to open
/// (`webworkOfficeFileNeedsPassword`) and have none remembered, in document
/// order.
Future<List<WebworkSection>> webworkOfficeFilesWithoutPassword(
  WebworkDocument document,
) async {
  final found = <WebworkSection>[];
  for (final section in document.sections.values) {
    if (document.officePasswords[section.id]?.open != null) continue;
    final bytes = await _bytesOf(document, section);
    if (bytes == null) continue;
    if (webworkOfficeFileNeedsPassword(section.headline, bytes)) {
      found.add(section);
    }
  }
  return found;
}

/// The file bytes of [section], or null for a section that is no file
/// section, or whose file cannot be read.
Future<Uint8List?> _bytesOf(
  WebworkDocument document,
  WebworkSection section,
) async {
  try {
    final body = webworkFileBody(section);
    if (body == null) return null;
    return body.bytes ?? await document.assets.assets[body.assetId]?.bytes();
  } on FormatException {
    // A file body that cannot be read is no file to ask a password for.
    return null;
  }
}

/// The list dialog: [files] of [document], a password field each and *Skip*
/// per file. Answers the passwords entered by section id (a skipped or
/// empty file has none), or null for *Not now*.
Future<Map<String, String>?> webworkAskOfficePasswords(
  BuildContext context,
  String document,
  List<WebworkSection> files,
) {
  final scope = webworkUiScope();
  return showDialog<Map<String, String>>(
    context: context,
    barrierDismissible: false,
    builder: (context) => scope.runInScope(
      () => _OfficePasswordList(document: document, files: files),
    ),
  );
}

class _OfficePasswordList extends TomStatefulWidget {
  _OfficePasswordList({required this.document, required this.files})
    : super(key: const Key('webwork-office-passwords'));

  final String document;
  final List<WebworkSection> files;

  @override
  State<_OfficePasswordList> createState() => _OfficePasswordListState();
}

class _OfficePasswordListState extends TomState<_OfficePasswordList> {
  late final Map<String, TextEditingController> _fields = {
    for (final file in widget.files) file.id: TextEditingController(),
  };
  final _skipped = <String>{};

  @override
  void dispose() {
    for (final field in _fields.values) {
      field.dispose();
    }
    super.dispose();
  }

  Map<String, String> get _entered => {
    for (final file in widget.files)
      if (!_skipped.contains(file.id) && _fields[file.id]!.text.isNotEmpty)
        file.id: _fields[file.id]!.text,
  };

  @override
  Widget buildContent(BuildContext context) => TomAlertDialog(
    tomId: 'officePasswordList.passwordsDialog',
    content: SizedBox(
      width: 420,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TomText(
              tomId: 'officePasswordList.introText',
              params: {'document': widget.document},
            ),
            for (final file in widget.files) _row(file),
          ],
        ),
      ),
    ),
    actions: [
      TomTextButton(
        key: const Key('webwork-office-passwords-cancel'),
        tomId: 'officePasswordList.notNowButton',
        onPressed: () => Navigator.pop(context),
      ),
      TomFilledButton(
        key: const Key('webwork-office-passwords-ok'),
        tomId: 'officePasswordList.rememberButton',
        onPressed: () => Navigator.pop(context, _entered),
      ),
    ],
  );

  Widget _row(WebworkSection file) {
    final skipped = _skipped.contains(file.id);
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Row(
        children: [
          Expanded(
            child: TomTextField(
              key: Key('webwork-office-password-${file.id}'),
              tomId: 'officePasswordList.passwordField',
              params: {'name': file.headline},
              controller: _fields[file.id],
              enabled: !skipped,
              obscureText: true,
              enableSuggestions: false,
              autocorrect: false,
            ),
          ),
          const SizedBox(width: 8),
          skipped
              ? TomTextButton(
                  key: Key('webwork-office-password-skip-${file.id}'),
                  tomId: 'officePasswordList.dontSkipButton',
                  onPressed: () => setState(() => _skipped.remove(file.id)),
                )
              : TomTextButton(
                  key: Key('webwork-office-password-skip-${file.id}'),
                  tomId: 'officePasswordList.skipButton',
                  onPressed: () => setState(() => _skipped.add(file.id)),
                ),
        ],
      ),
    );
  }
}
