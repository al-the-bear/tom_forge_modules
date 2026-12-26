/// The predefined documents of the shortcut areas (D4 §2.1): the personal
/// journal, the contacts document and the idea inbox, one per user.
///
/// - **First use** creates an area's document in a place the user chooses
///   once: by default where the settings container syncs from, a place on
///   this device only when the user picks one, nothing silently.
/// - The **area documents** group of Configuration shows and changes each
///   area's document; the choice is kept in the synced settings
///   (`areaDocuments`), so a second device finds the documents.
/// - Adding a **repository** scans it for the well-known names and for
///   `.vcf` files, and asks whether to use what it found.
/// - A **missing** document is said, with Create it again and Choose
///   another.
library;

import 'dart:async';
import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:tom_core_storage/settings.dart' show TomStorageLocation;
import 'package:tom_core_storage/tom_core_storage.dart';
import 'package:tom_forge_kit/tom_forge_kit.dart' show ForgeTextScope;
import 'package:tom_forge_shared_ui/tom_forge_shared_ui.dart' show ForgeGraded;
import 'package:tom_storage_ui/tom_storage_ui.dart' show tomGitJoin;
import 'package:tom_ui_support/tom_ui_support.dart' show tomShowNotice;
import 'package:tom_webwork_core/tom_webwork_core.dart';
import 'package:uuid/uuid.dart';

import '../content/attachment.dart' show webworkUiScope;
import '../lifecycle/open_flow.dart';
import '../notifications/notification_sources.dart' show webworkPlaceName;
import '../shell/app_state.dart';
import '../shell/shell_actions.dart';

const _uuid = Uuid();

/// Each area's document as the session holds it: adopted from the synced
/// settings by the root, kept back there through [persist].
class WebworkAreaDocumentsController extends ChangeNotifier {
  WebworkAreaDocuments _value = WebworkAreaDocuments.defaults;

  /// The documents chosen.
  WebworkAreaDocuments get value => _value;

  /// Keeps the group where the root keeps the user settings, answering
  /// whether it landed; null on a root that keeps none (the choice holds for
  /// the session).
  Future<bool> Function(WebworkAreaDocuments documents)? persist;

  /// Takes [documents] as read, writing nothing back.
  void adopt(WebworkAreaDocuments documents) {
    if (documents == _value) return;
    _value = documents;
    notifyListeners();
  }

  /// [kind]'s document, or null when none is chosen.
  String? locatorOf(WebworkAreaDocumentKind kind) => _value.locatorOf(kind);

  /// Makes [locator] [kind]'s document (null: none) and keeps it; answers
  /// whether it landed.
  Future<bool> choose(WebworkAreaDocumentKind kind, String? locator) async {
    final next = _value.withLocator(kind, locator);
    if (next != _value) {
      _value = next;
      notifyListeners();
    }
    return await persist?.call(next) ?? true;
  }
}

/// Whether an area's document is there.
enum WebworkAreaDocumentState {
  /// None is chosen yet: first use.
  notChosen,

  /// It is open, or its storage holds it.
  present,

  /// Its storage holds nothing at the chosen place.
  missing,

  /// Its storage could not be asked (offline, no token): not called missing.
  unreachable,
}

/// The area's name, for every text that names it.
String webworkAreaDocumentName(WebworkAreaDocumentKind kind) {
  final textScope = ForgeTextScope(webworkUiScope());
  return switch (kind) {
    WebworkAreaDocumentKind.personalJournal => textScope.text(
      'areaDocuments.personalJournalText.label',
    ),
    WebworkAreaDocumentKind.contacts => textScope.text(
      'areaDocuments.contactsText.label',
    ),
    WebworkAreaDocumentKind.ideas => textScope.text(
      'areaDocuments.ideasText.label',
    ),
  };
}

/// The area's name as a title (Configuration's rows).
String webworkAreaDocumentTitle(WebworkAreaDocumentKind kind) {
  final textScope = ForgeTextScope(webworkUiScope());
  return switch (kind) {
    WebworkAreaDocumentKind.personalJournal => textScope.text(
      'areaDocuments.personalJournalTitleText.label',
    ),
    WebworkAreaDocumentKind.contacts => textScope.text(
      'areaDocuments.contactsTitleText.label',
    ),
    WebworkAreaDocumentKind.ideas => textScope.text(
      'areaDocuments.ideasTitleText.label',
    ),
  };
}

/// Whether [kind]'s document is there.
Future<WebworkAreaDocumentState> webworkAreaDocumentState(
  WebworkAppState app,
  WebworkAreaDocumentKind kind,
) async {
  final locator = app.areaDocuments.locatorOf(kind);
  if (locator == null) return WebworkAreaDocumentState.notChosen;
  if (app.workspace.documents.containsKey(locator)) {
    return WebworkAreaDocumentState.present;
  }
  try {
    // A bundle holds its parts and a single-file container lists itself: a
    // container with no entries is no container.
    final entries = await app.lifecycle.store.storageFor(locator).list(locator);
    return entries.isEmpty
        ? WebworkAreaDocumentState.missing
        : WebworkAreaDocumentState.present;
  } on TomContainerNotFoundException {
    return WebworkAreaDocumentState.missing;
  } on Object {
    return WebworkAreaDocumentState.unreachable;
  }
}

/// [name] inside the folder [folder] names.
String webworkLocatorWithin(String folder, String name) {
  if (folder.startsWith(TomGitLocator.scheme)) return tomGitJoin(folder, name);
  return folder.endsWith('/') || folder.endsWith(':')
      ? '$folder$name'
      : '$folder/$name';
}

/// The format a new area document is created in: KDBX where this build
/// writes it and a default document key is there to encrypt it with (it is
/// personal), else a folder bundle.
WebworkDocumentFormat _formatFor(WebworkAppState app) =>
    app.keys.provider.hasDefault &&
        webworkWritableFormats(app.lifecycle.store)
            .contains(WebworkDocumentFormat.kdbx)
    ? WebworkDocumentFormat.kdbx
    : WebworkDocumentFormat.folderBundle;

/// What the first-use dialog answered.
enum _FirstUseChoice { createAtDefault, otherPlace, addRepository, localFolder }

/// **First use** of [kind]'s area: asks where its document goes, creates it
/// there, records the choice and opens it. Answers its locator, or null when
/// the user chose nothing. [newId] mints the document's ids.
Future<String?> webworkCreateAreaDocument(
  BuildContext context,
  WebworkAppState app,
  WebworkAreaDocumentKind kind, {
  String Function()? newId,
}) async {
  final textScope = ForgeTextScope(webworkUiScope());
  if (!textScope.auth('areaDocuments.createButton').isInteractive) return null;
  final defaultFolder = app.settingsStorage?.remoteFolder;
  final choice = await showDialog<_FirstUseChoice>(
    context: context,
    builder: (_) => _FirstUseDialog(kind: kind, defaultFolder: defaultFolder),
  );
  if (choice == null || !context.mounted) return null;
  final String? folder;
  switch (choice) {
    case _FirstUseChoice.createAtDefault:
      folder = defaultFolder;
    case _FirstUseChoice.otherPlace || _FirstUseChoice.localFolder:
      folder = (await _pickPlace(context, app))?.locator;
    case _FirstUseChoice.addRepository:
      final location = await _pickPlace(context, app);
      if (location == null || !context.mounted) return null;
      await webworkRegisterLocation(context, app, location);
      // The scan may have found a document for this area in it.
      if (app.areaDocuments.locatorOf(kind) case final found?) return found;
      folder = location.locator;
  }
  if (folder == null || !context.mounted) return null;
  return _createIn(context, app, kind, folder, newId ?? _uuid.v4);
}

Future<TomStorageLocation?> _pickPlace(
  BuildContext context,
  WebworkAppState app,
) async {
  final actions = app.actions;
  if (actions is! WebworkLocationPicker) return null;
  return (actions as WebworkLocationPicker).pickLocation(context);
}

/// Creates [kind]'s document in [folder] under its well-known name, records
/// it and opens it in its one section.
Future<String?> _createIn(
  BuildContext context,
  WebworkAppState app,
  WebworkAreaDocumentKind kind,
  String folder,
  String Function() newId,
) async {
  final format = _formatFor(app);
  final locator = webworkLocatorWithin(folder, '${kind.id}${format.extension}');
  final sectionId = newId();
  final document = app.lifecycle.newDocument(
    title: webworkAreaDocumentTitle(kind),
    rootId: newId(),
    section: kind.section,
    sectionId: sectionId,
    categories: app.preferences.preferences.canonicalCategories,
  );
  final open = await runWebworkStorageStep(
    context,
    step: WebworkStorageStep.create,
    locator: locator,
    action: () => app.lifecycle.create(locator, document),
  );
  if (open == null) return null;
  await app.areaDocuments.choose(kind, locator);
  app.workspace.openDocument(open, reveal: false);
  app.tabs.openSection(locator: locator, sectionId: sectionId);
  return locator;
}

/// Opens [kind]'s document, running first use when none is chosen. Answers
/// its locator, or null when it is missing (the area says so, see
/// [WebworkAreaDocumentNotice]) or the user chose nothing.
Future<String?> webworkOpenAreaDocument(
  BuildContext context,
  WebworkAppState app,
  WebworkAreaDocumentKind kind, {
  String Function()? newId,
}) async {
  final locator = app.areaDocuments.locatorOf(kind);
  if (locator == null) {
    return webworkCreateAreaDocument(context, app, kind, newId: newId);
  }
  if (app.workspace.documents.containsKey(locator)) return locator;
  final state = await webworkAreaDocumentState(app, kind);
  if (state == WebworkAreaDocumentState.missing || !context.mounted) {
    return null;
  }
  await runWebworkOpen(
    context,
    pickLocator: (_) async => locator,
    reveal: false,
  );
  return app.workspace.documents.containsKey(locator) ? locator : null;
}

/// Registers [location] through the host and, once it landed, scans it for
/// the areas' documents ([webworkScanRepository]). Answers whether it
/// landed.
Future<bool> webworkRegisterLocation(
  BuildContext context,
  WebworkAppState app,
  TomStorageLocation location,
) async {
  final actions = app.actions;
  if (actions is! WebworkLocationBrowser) return false;
  final landed = await (actions as WebworkLocationBrowser).registerLocation(
    location,
  );
  if (landed && context.mounted) {
    await webworkScanRepository(context, app, location);
  }
  return landed;
}

/// What a scan of a place found: each area's candidates and the `.vcf`
/// files, as locators.
class WebworkRepositoryScan {
  const WebworkRepositoryScan({
    this.candidates = const {},
    this.vcards = const [],
  });

  final Map<WebworkAreaDocumentKind, List<String>> candidates;
  final List<String> vcards;

  bool get isEmpty => candidates.isEmpty && vcards.isEmpty;
}

/// How deep a scan looks below the place: the place's own entries and two
/// levels of folders.
const _scanDepth = 3;

/// Lists [folder] for the areas' well-known names in every container form
/// and for `.vcf` files. A Webwork bundle, a dot folder and `.history/` are
/// not looked into; a folder that cannot be listed is passed.
Future<WebworkRepositoryScan> webworkListAreaDocuments(
  TomStorage storage,
  String folder,
) async {
  final candidates = <WebworkAreaDocumentKind, List<String>>{};
  final vcards = <String>[];
  Future<void> walk(String place, int depth) async {
    final List<TomStorageEntry> entries;
    try {
      entries = await storage.list(place);
    } on Object {
      return;
    }
    for (final entry in entries) {
      final locator = webworkLocatorWithin(place, entry.name);
      final kind = _kindNamed(entry.name);
      if (kind != null) {
        (candidates[kind] ??= []).add(locator);
        continue;
      }
      if (entry.isFile && entry.name.toLowerCase().endsWith('.vcf')) {
        vcards.add(locator);
        continue;
      }
      if (entry.isDirectory &&
          depth + 1 < _scanDepth &&
          !entry.name.startsWith('.') &&
          !entry.name.toLowerCase().endsWith('.webwork')) {
        await walk(locator, depth + 1);
      }
    }
  }

  await walk(folder, 0);
  return WebworkRepositoryScan(candidates: candidates, vcards: vcards);
}

WebworkAreaDocumentKind? _kindNamed(String name) {
  for (final kind in WebworkAreaDocumentKind.values) {
    if (kind.isWellKnownName(name)) return kind;
  }
  return null;
}

/// The **repository scan**: when an area has no document yet, looks in
/// [location] for its well-known names and asks whether to use what it
/// found — with several, the user picks one or none; then offers each
/// `.vcf` file for import into the contacts document. Nothing is chosen
/// silently.
Future<void> webworkScanRepository(
  BuildContext context,
  WebworkAppState app,
  TomStorageLocation location, {
  String Function()? newId,
}) async {
  final unset = [
    for (final kind in WebworkAreaDocumentKind.values)
      if (app.areaDocuments.locatorOf(kind) == null) kind,
  ];
  final TomStorage storage;
  try {
    storage = app.lifecycle.store.storageFor(location.locator);
  } on TomStorageException {
    return;
  }
  final scan = await webworkListAreaDocuments(storage, location.locator);
  for (final kind in unset) {
    final found = scan.candidates[kind];
    if (found == null || found.isEmpty || !context.mounted) continue;
    final picked = await showDialog<String>(
      context: context,
      builder: (_) =>
          _CandidatesDialog(kind: kind, place: location, candidates: found),
    );
    if (picked != null) await app.areaDocuments.choose(kind, picked);
  }
  for (final vcard in scan.vcards) {
    if (!context.mounted) return;
    await webworkOfferContactsImport(
      context,
      app,
      vcard,
      storage: storage,
      newId: newId,
    );
  }
}

/// Offers [vcard] for import into the contacts document — created first
/// when there is none — and imports it when the user agrees, as one undo
/// step in that document. Answers whether anything was imported.
Future<bool> webworkOfferContactsImport(
  BuildContext context,
  WebworkAppState app,
  String vcard, {
  required TomStorage storage,
  String Function()? newId,
}) async {
  const kind = WebworkAreaDocumentKind.contacts;
  final hasDocument = app.areaDocuments.locatorOf(kind) != null;
  final agreed = await showDialog<bool>(
    context: context,
    builder: (_) => _ImportDialog(file: vcard, createsFirst: !hasDocument),
  );
  if (agreed != true || !context.mounted) return false;
  final textScope = ForgeTextScope(webworkUiScope());
  if (!textScope.auth('areaDocuments.importButton').isInteractive) {
    return false;
  }
  final String text;
  try {
    text = utf8.decode(await storage.readBytes(vcard), allowMalformed: true);
  } on Object {
    return false;
  }
  if (!context.mounted) return false;
  final locator = await webworkOpenAreaDocument(
    context,
    app,
    kind,
    newId: newId,
  );
  final document = locator == null ? null : app.workspace.documents[locator];
  if (document == null || app.isReadOnly(locator!)) return false;
  final section = _contactsSectionOf(document);
  if (section == null) return false;
  final import = webworkPlanContactsImport(section, text);
  import.apply();
  if (context.mounted) {
    tomShowNotice(
      ScaffoldMessenger.maybeOf(context),
      kind: 'contacts-imported',
      message: textScope.text(
        'areaDocuments.importedMessage.text',
        params: {
          'added': '${import.added}',
          'updated': '${import.updated}',
          'problems': '${import.problems}',
        },
      ),
      key: WebworkAreaDocumentKeys.importedNotice,
    );
  }
  return import.changesAnything;
}

WebworkSection? _contactsSectionOf(WebworkDocument document) {
  for (final section in document.sections.values) {
    if (section.type == WebworkBodyKind.contacts) return section;
  }
  return null;
}

/// **Choose another**: picks [kind]'s document among the open documents and
/// those opened recently (a team's document among them), or none. Answers
/// whether the choice changed.
Future<bool> webworkChooseAreaDocument(
  BuildContext context,
  WebworkAppState app,
  WebworkAreaDocumentKind kind,
) async {
  final textScope = ForgeTextScope(webworkUiScope());
  if (!textScope.auth('areaDocuments.chooseButton').isInteractive) {
    return false;
  }
  final offered = <String>{
    ...app.workspace.documents.keys,
    ...app.recentDocuments.locators,
  }.toList();
  final picked = await showDialog<_Picked>(
    context: context,
    builder: (_) => _ChooseDialog(
      kind: kind,
      offered: offered,
      current: app.areaDocuments.locatorOf(kind),
    ),
  );
  if (picked == null) return false;
  await app.areaDocuments.choose(kind, picked.locator);
  return true;
}

/// A choice of the choose dialog: a document, or none.
class _Picked {
  const _Picked(this.locator);
  final String? locator;
}

class _FirstUseDialog extends StatelessWidget {
  const _FirstUseDialog({required this.kind, required this.defaultFolder});

  final WebworkAreaDocumentKind kind;
  final String? defaultFolder;

  @override
  Widget build(BuildContext context) {
    final textScope = ForgeTextScope(webworkUiScope());
    final area = webworkAreaDocumentName(kind);
    final folder = defaultFolder;
    final otherGrade = textScope.auth('areaDocuments.otherPlaceButton');
    final repositoryGrade = textScope.auth('areaDocuments.addRepositoryButton');
    final localGrade = textScope.auth('areaDocuments.localFolderButton');
    return AlertDialog(
      key: WebworkAreaDocumentKeys.firstUseDialog,
      scrollable: true,
      title: Text(
        textScope.text(
          'areaDocuments.firstUseDialog.title',
          params: {'area': area},
        ),
      ),
      content: SizedBox(
        width: 440,
        child: Text(
          folder == null
              ? textScope.text(
                  'areaDocuments.noRemoteText.label',
                  params: {'area': area},
                )
              : textScope.text(
                  'areaDocuments.defaultPlaceText.label',
                  params: {'area': area, 'place': folder},
                ),
        ),
      ),
      actions: [
        TextButton(
          key: WebworkAreaDocumentKeys.cancel,
          onPressed: () => Navigator.pop(context),
          child: Text(textScope.text('areaDocuments.cancelButton.label')),
        ),
        if (folder == null) ...[
          if (localGrade.isVisible)
            ForgeGraded(
              grade: localGrade,
              child: TextButton(
                key: WebworkAreaDocumentKeys.localFolder,
                onPressed: localGrade.isInteractive
                    ? () => Navigator.pop(context, _FirstUseChoice.localFolder)
                    : null,
                child: Text(
                  textScope.text('areaDocuments.localFolderButton.label'),
                ),
              ),
            ),
          if (repositoryGrade.isVisible)
            ForgeGraded(
              grade: repositoryGrade,
              child: FilledButton(
                key: WebworkAreaDocumentKeys.addRepository,
                onPressed: repositoryGrade.isInteractive
                    ? () =>
                          Navigator.pop(context, _FirstUseChoice.addRepository)
                    : null,
                child: Text(
                  textScope.text('areaDocuments.addRepositoryButton.label'),
                ),
              ),
            ),
        ] else ...[
          if (otherGrade.isVisible)
            ForgeGraded(
              grade: otherGrade,
              child: TextButton(
                key: WebworkAreaDocumentKeys.otherPlace,
                onPressed: otherGrade.isInteractive
                    ? () => Navigator.pop(context, _FirstUseChoice.otherPlace)
                    : null,
                child: Text(
                  textScope.text('areaDocuments.otherPlaceButton.label'),
                ),
              ),
            ),
          FilledButton(
            key: WebworkAreaDocumentKeys.createAtDefault,
            onPressed: () =>
                Navigator.pop(context, _FirstUseChoice.createAtDefault),
            child: Text(textScope.text('areaDocuments.createButton.label')),
          ),
        ],
      ],
    );
  }
}

class _CandidatesDialog extends StatelessWidget {
  const _CandidatesDialog({
    required this.kind,
    required this.place,
    required this.candidates,
  });

  final WebworkAreaDocumentKind kind;
  final TomStorageLocation place;
  final List<String> candidates;

  @override
  Widget build(BuildContext context) {
    final textScope = ForgeTextScope(webworkUiScope());
    final grade = textScope.auth('areaDocuments.useCandidateButton');
    return AlertDialog(
      key: WebworkAreaDocumentKeys.candidatesDialog,
      scrollable: true,
      title: Text(
        textScope.text(
          'areaDocuments.candidatesDialog.title',
          params: {
            'area': webworkAreaDocumentName(kind),
            'place': place.displayName,
          },
        ),
      ),
      content: SizedBox(
        width: 440,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final candidate in candidates)
              ForgeGraded(
                grade: grade,
                child: ListTile(
                  key: WebworkAreaDocumentKeys.candidate(candidate),
                  dense: true,
                  leading: const Icon(Icons.description_outlined),
                  title: Text(webworkPlaceName(candidate)),
                  subtitle: Text(candidate),
                  trailing: Text(
                    textScope.text('areaDocuments.useCandidateButton.label'),
                  ),
                  enabled: grade.isInteractive,
                  onTap: () => Navigator.pop(context, candidate),
                ),
              ),
            const SizedBox(height: 8),
            Text(
              textScope.text('areaDocuments.candidatesText.label'),
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          key: WebworkAreaDocumentKeys.none,
          onPressed: () => Navigator.pop(context),
          child: Text(textScope.text('areaDocuments.noneButton.label')),
        ),
      ],
    );
  }
}

class _ImportDialog extends StatelessWidget {
  const _ImportDialog({required this.file, required this.createsFirst});

  final String file;
  final bool createsFirst;

  @override
  Widget build(BuildContext context) {
    final textScope = ForgeTextScope(webworkUiScope());
    final grade = textScope.auth('areaDocuments.importButton');
    return AlertDialog(
      key: WebworkAreaDocumentKeys.importDialog,
      scrollable: true,
      title: Text(
        textScope.text(
          'areaDocuments.importDialog.title',
          params: {'file': webworkPlaceName(file)},
        ),
      ),
      content: SizedBox(
        width: 440,
        child: Text(
          [
            textScope.text('areaDocuments.importText.label'),
            if (createsFirst)
              textScope.text('areaDocuments.importCreateText.label'),
          ].join('\n\n'),
        ),
      ),
      actions: [
        TextButton(
          key: WebworkAreaDocumentKeys.skipImport,
          onPressed: () => Navigator.pop(context, false),
          child: Text(textScope.text('areaDocuments.skipButton.label')),
        ),
        if (grade.isVisible)
          ForgeGraded(
            grade: grade,
            child: FilledButton(
              key: WebworkAreaDocumentKeys.import,
              onPressed: grade.isInteractive
                  ? () => Navigator.pop(context, true)
                  : null,
              child: Text(textScope.text('areaDocuments.importButton.label')),
            ),
          ),
      ],
    );
  }
}

class _ChooseDialog extends StatelessWidget {
  const _ChooseDialog({
    required this.kind,
    required this.offered,
    required this.current,
  });

  final WebworkAreaDocumentKind kind;
  final List<String> offered;
  final String? current;

  @override
  Widget build(BuildContext context) {
    final textScope = ForgeTextScope(webworkUiScope());
    return AlertDialog(
      key: WebworkAreaDocumentKeys.chooseDialog,
      scrollable: true,
      title: Text(
        textScope.text(
          'areaDocuments.chooseDialog.title',
          params: {'area': webworkAreaDocumentName(kind)},
        ),
      ),
      content: SizedBox(
        width: 440,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              offered.isEmpty
                  ? textScope.text('areaDocuments.noDocumentsText.label')
                  : textScope.text('areaDocuments.chooseText.label'),
              style: Theme.of(context).textTheme.bodySmall,
            ),
            for (final locator in offered)
              ListTile(
                key: WebworkAreaDocumentKeys.offered(locator),
                dense: true,
                selected: locator == current,
                leading: const Icon(Icons.description_outlined),
                title: Text(webworkPlaceName(locator)),
                subtitle: Text(locator),
                onTap: () => Navigator.pop(context, _Picked(locator)),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          key: WebworkAreaDocumentKeys.cancel,
          onPressed: () => Navigator.pop(context),
          child: Text(textScope.text('areaDocuments.cancelButton.label')),
        ),
        if (current != null)
          TextButton(
            key: WebworkAreaDocumentKeys.clear,
            onPressed: () => Navigator.pop(context, const _Picked(null)),
            child: Text(textScope.text('areaDocuments.clearButton.label')),
          ),
      ],
    );
  }
}

/// The keys of the area documents' dialogs and rows, for tests and the
/// goldens.
abstract final class WebworkAreaDocumentKeys {
  static const firstUseDialog = Key('webwork-area-documents-first-use');
  static const createAtDefault = Key('webwork-area-documents-create');
  static const otherPlace = Key('webwork-area-documents-other-place');
  static const addRepository = Key('webwork-area-documents-add-repository');
  static const localFolder = Key('webwork-area-documents-local-folder');
  static const cancel = Key('webwork-area-documents-cancel');
  static const candidatesDialog = Key('webwork-area-documents-candidates');
  static const none = Key('webwork-area-documents-none');
  static const importDialog = Key('webwork-area-documents-import-dialog');
  static const import = Key('webwork-area-documents-import');
  static const skipImport = Key('webwork-area-documents-skip-import');
  static const chooseDialog = Key('webwork-area-documents-choose');
  static const clear = Key('webwork-area-documents-clear');
  static const importedNotice = Key('webwork-area-documents-imported');

  static ValueKey<String> candidate(String locator) =>
      ValueKey('webwork-area-documents-candidate-$locator');
  static ValueKey<String> offered(String locator) =>
      ValueKey('webwork-area-documents-offered-$locator');
  static ValueKey<String> row(WebworkAreaDocumentKind kind) =>
      ValueKey('webwork-area-documents-row-${kind.id}');
  static ValueKey<String> createAgain(WebworkAreaDocumentKind kind) =>
      ValueKey('webwork-area-documents-create-again-${kind.id}');
  static ValueKey<String> chooseAnother(WebworkAreaDocumentKind kind) =>
      ValueKey('webwork-area-documents-choose-another-${kind.id}');
}

/// What an area shows in place of its document when there is none to show:
/// not chosen yet (Create), or missing (Create it again, Choose another).
class WebworkAreaDocumentNotice extends StatelessWidget {
  const WebworkAreaDocumentNotice({
    super.key,
    required this.kind,
    required this.state,
    this.newId,
    this.dense = false,
  });

  final WebworkAreaDocumentKind kind;
  final WebworkAreaDocumentState state;

  /// Mints the ids of a document created here.
  final String Function()? newId;

  /// A row of Configuration rather than an area's middle panel.
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final app = WebworkAppState.of(context);
    final textScope = ForgeTextScope(webworkUiScope());
    final area = webworkAreaDocumentName(kind);
    final locator = app.areaDocuments.locatorOf(kind);
    final createGrade = textScope.auth('areaDocuments.createAgainButton');
    final chooseGrade = textScope.auth('areaDocuments.chooseButton');
    final message = switch (state) {
      // Configuration's row names its document, or that there is none.
      WebworkAreaDocumentState.notChosen when dense => null,
      WebworkAreaDocumentState.missing => textScope.text(
        'areaDocuments.missingText.label',
        params: {'area': area, 'place': locator ?? ''},
      ),
      WebworkAreaDocumentState.notChosen => textScope.text(
        'areaDocuments.notChosenText.label',
      ),
      WebworkAreaDocumentState.present ||
      WebworkAreaDocumentState.unreachable => null,
    };
    return Padding(
      padding: dense ? EdgeInsets.zero : const EdgeInsets.all(16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (message != null)
            Text(
              message,
              style: dense
                  ? Theme.of(context).textTheme.bodySmall
                  : Theme.of(context).textTheme.bodyMedium,
            ),
          const SizedBox(height: 4),
          Wrap(
            spacing: 8,
            children: [
              if (state != WebworkAreaDocumentState.present &&
                  state != WebworkAreaDocumentState.unreachable &&
                  createGrade.isVisible)
                ForgeGraded(
                  grade: createGrade,
                  child: TextButton(
                    key: WebworkAreaDocumentKeys.createAgain(kind),
                    onPressed: createGrade.isInteractive
                        ? () => unawaited(
                            webworkCreateAreaDocument(
                              context,
                              app,
                              kind,
                              newId: newId,
                            ),
                          )
                        : null,
                    child: Text(
                      state == WebworkAreaDocumentState.missing
                          ? textScope.text(
                              'areaDocuments.createAgainButton.label',
                            )
                          : textScope.text('areaDocuments.createButton.label'),
                    ),
                  ),
                ),
              if (chooseGrade.isVisible)
                ForgeGraded(
                  grade: chooseGrade,
                  child: TextButton(
                    key: WebworkAreaDocumentKeys.chooseAnother(kind),
                    onPressed: chooseGrade.isInteractive
                        ? () => unawaited(
                            webworkChooseAreaDocument(context, app, kind),
                          )
                        : null,
                    child: Text(
                      textScope.text('areaDocuments.chooseButton.label'),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// An area's document gate: [builder] with the document's locator once it
/// is there, else the [WebworkAreaDocumentNotice] saying why not. Follows
/// the choice and the open documents.
class WebworkAreaDocumentGate extends StatefulWidget {
  const WebworkAreaDocumentGate({
    super.key,
    required this.kind,
    required this.builder,
    this.newId,
  });

  final WebworkAreaDocumentKind kind;
  final Widget Function(BuildContext context, String locator) builder;
  final String Function()? newId;

  @override
  State<WebworkAreaDocumentGate> createState() =>
      _WebworkAreaDocumentGateState();
}

class _WebworkAreaDocumentGateState extends State<WebworkAreaDocumentGate> {
  WebworkAppState? _app;
  WebworkAreaDocumentState? _state;
  String? _checked;
  var _generation = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final app = WebworkAppState.of(context);
    if (identical(app, _app)) return;
    _app?.areaDocuments.removeListener(_check);
    _app?.workspace.removeListener(_check);
    _app = app
      ..areaDocuments.addListener(_check)
      ..workspace.addListener(_check);
    _check();
  }

  @override
  void didUpdateWidget(WebworkAreaDocumentGate oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.kind != widget.kind) _check();
  }

  @override
  void dispose() {
    _app?.areaDocuments.removeListener(_check);
    _app?.workspace.removeListener(_check);
    super.dispose();
  }

  void _check() {
    final app = _app!;
    final locator = app.areaDocuments.locatorOf(widget.kind);
    final open =
        locator != null && app.workspace.documents.containsKey(locator);
    if (open && _state == WebworkAreaDocumentState.present) return;
    final generation = ++_generation;
    unawaited(
      webworkAreaDocumentState(app, widget.kind).then((state) {
        if (!mounted || generation != _generation) return;
        setState(() {
          _state = state;
          _checked = locator;
        });
      }),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = _state;
    final locator = _checked;
    if (state == null) return const SizedBox.shrink();
    if ((state == WebworkAreaDocumentState.present ||
            state == WebworkAreaDocumentState.unreachable) &&
        locator != null) {
      return widget.builder(context, locator);
    }
    return WebworkAreaDocumentNotice(
      kind: widget.kind,
      state: state,
      newId: widget.newId,
    );
  }
}

/// Configuration's **area documents** group: each area's document, its
/// state, and Create / Choose another.
class WebworkAreaDocumentsSettingsSection extends StatelessWidget {
  const WebworkAreaDocumentsSettingsSection({super.key});

  @override
  Widget build(BuildContext context) {
    final app = WebworkAppState.of(context);
    return ListenableBuilder(
      listenable: app.areaDocuments,
      builder: (context, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final kind in WebworkAreaDocumentKind.values)
            _AreaDocumentRow(
              key: WebworkAreaDocumentKeys.row(kind),
              kind: kind,
            ),
        ],
      ),
    );
  }
}

class _AreaDocumentRow extends StatefulWidget {
  const _AreaDocumentRow({super.key, required this.kind});

  final WebworkAreaDocumentKind kind;

  @override
  State<_AreaDocumentRow> createState() => _AreaDocumentRowState();
}

class _AreaDocumentRowState extends State<_AreaDocumentRow> {
  Future<WebworkAreaDocumentState>? _state;
  String? _for;

  @override
  Widget build(BuildContext context) {
    final app = WebworkAppState.of(context);
    final textScope = ForgeTextScope(webworkUiScope());
    final locator = app.areaDocuments.locatorOf(widget.kind);
    if (_state == null || _for != locator) {
      _for = locator;
      _state = webworkAreaDocumentState(app, widget.kind);
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            webworkAreaDocumentTitle(widget.kind),
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          Text(
            locator == null
                ? textScope.text('areaDocuments.notChosenText.label')
                : webworkPlaceName(locator),
            style: Theme.of(context).textTheme.bodySmall,
          ),
          FutureBuilder<WebworkAreaDocumentState>(
            future: _state,
            builder: (context, snapshot) => WebworkAreaDocumentNotice(
              kind: widget.kind,
              // A chosen document's notice says nothing until checked.
              state:
                  snapshot.data ??
                  (locator == null
                      ? WebworkAreaDocumentState.notChosen
                      : WebworkAreaDocumentState.present),
              dense: true,
            ),
          ),
        ],
      ),
    );
  }
}
