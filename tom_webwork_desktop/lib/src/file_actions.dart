/// The file actions of the native roots (the desktop and the mobile root):
/// the location picker and the tier steps behind it, the open, new and
/// save-as flows, the key file, imports and exports, over a host's own way of
/// reaching files ([WebworkHostFiles]).
library;

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:file_selector/file_selector.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tom_core_storage/settings.dart';
import 'package:tom_credentials_ui/tom_credentials_ui.dart';
import 'package:tom_host_ui/desktop.dart';
import 'package:tom_webwork_ui/tom_webwork_ui.dart';
import 'package:uuid/uuid.dart';

import 'attachments.dart';
import 'clipboard_channel.dart';

/// How a host reaches files: its pickers, reading and writing a file the
/// user chose, handing a file to another app, printing and the rich
/// clipboard. The desktop's is [WebworkNativeFilePickers] (the platform's
/// file dialogs); the mobile root's browses the app's own folder.
abstract interface class WebworkHostFiles {
  /// A single-file container (`.webwork.zip`, `.webwork.kdbx`), or null.
  Future<String?> openContainerFile({String? initialDirectory});

  /// A directory — a folder bundle to open, or one to create a document in.
  Future<String?> directory({String? initialDirectory});

  /// Where to write a new single-file container, or null.
  Future<String?> saveLocation({
    required String suggestedName,
    String? initialDirectory,
  });

  /// An executable (the Node.js the AI settings point at), or null; a host
  /// that runs no executables answers null.
  Future<String?> executable();

  /// A KDBX key file, read (D4 §4.2), or null.
  Future<TomKeyFile?> keyFile();

  /// A file of [extensions] the user picks, read; null when cancelled.
  Future<WebworkAttachmentFile?> readFile({
    required String label,
    required List<String> extensions,
    List<String> mimeTypes = const [],
  });

  /// Writes [bytes] where the user picks, starting from [suggestedName];
  /// answers where it went, or null when cancelled.
  Future<String?> writeFile({
    required String suggestedName,
    required Uint8List bytes,
    String? label,
    List<String> extensions = const [],
    List<String> mimeTypes = const [],
  });

  /// Hands [file] to the platform's handler for its type.
  Future<void> openExternally(WebworkAttachmentFile file);

  /// Prints a self-contained HTML document, or null on a host without a
  /// print pipeline (print then offers the file only).
  TomPrintHtml? get printHtml;

  /// Places a copy with formatting on the clipboard.
  TomPlaceOnClipboard get placeOnClipboard;
}

/// The platform's own file dialogs, behind [WebworkHostFiles] so a test can
/// stand in for them — `file_selector` is a platform channel, which a widget
/// test cannot answer.
class WebworkNativeFilePickers implements WebworkHostFiles {
  const WebworkNativeFilePickers();

  @override
  Future<String?> openContainerFile({String? initialDirectory}) async =>
      (await openFile(
        acceptedTypeGroups: const [
          XTypeGroup(label: 'Webwork', extensions: ['zip', 'kdbx']),
        ],
        initialDirectory: initialDirectory,
      ))?.path;

  @override
  Future<String?> directory({String? initialDirectory}) =>
      getDirectoryPath(initialDirectory: initialDirectory);

  @override
  Future<String?> saveLocation({
    required String suggestedName,
    String? initialDirectory,
  }) async => (await getSaveLocation(
    suggestedName: suggestedName,
    initialDirectory: initialDirectory,
  ))?.path;

  /// Any file: an executable has no extension on macOS and Linux, and a
  /// filter would hide exactly the file wanted.
  @override
  Future<String?> executable() async => (await openFile())?.path;

  /// Any file, since KeePass accepts any file as a key.
  @override
  Future<TomKeyFile?> keyFile() async {
    final file = await openFile();
    if (file == null) return null;
    return TomKeyFile(locator: file.path, bytes: await file.readAsBytes());
  }

  @override
  Future<WebworkAttachmentFile?> readFile({
    required String label,
    required List<String> extensions,
    List<String> mimeTypes = const [],
  }) async {
    final file = await openFile(
      acceptedTypeGroups: [
        XTypeGroup(label: label, extensions: extensions, mimeTypes: mimeTypes),
      ],
    );
    if (file == null) return null;
    return WebworkAttachmentFile(
      name: file.name,
      mimeType: file.mimeType ?? 'application/octet-stream',
      bytes: await file.readAsBytes(),
    );
  }

  /// UTF-8 text is written as given, without a BOM: RFC 5545 §6 fixes
  /// `text/calendar`'s charset, and a BOM is a byte sequence several readers
  /// hand back as part of the first property name.
  @override
  Future<String?> writeFile({
    required String suggestedName,
    required Uint8List bytes,
    String? label,
    List<String> extensions = const [],
    List<String> mimeTypes = const [],
  }) async {
    final location = await getSaveLocation(
      suggestedName: suggestedName,
      acceptedTypeGroups: [
        if (label != null)
          XTypeGroup(
            label: label,
            extensions: extensions,
            mimeTypes: mimeTypes,
          ),
      ],
    );
    if (location == null) return null;
    await File(location.path).writeAsBytes(bytes, flush: true);
    return location.path;
  }

  @override
  Future<void> openExternally(WebworkAttachmentFile file) =>
      webworkDesktopOpenExternally(file);

  @override
  TomPrintHtml? get printHtml => tomPrintHtmlWithPlatform;

  @override
  TomPlaceOnClipboard get placeOnClipboard => webworkRichClipboard.place;
}

/// A native root's [WebworkShellActions] (the desktop and the mobile root),
/// over every storage tier the device reaches (D3 §2): a folder of its file
/// system, through the host's [WebworkHostFiles] (the platform's file dialogs
/// on a desktop, the app's own folder browsed in the app on a phone or
/// tablet); a GitHub repository, through a `github:` locator (D3 §2.3); and a
/// git repository, on a server or in a folder of the device, through a `git:`
/// locator (D3 §2.5).
///
/// The choice between them is made **once**, in the `locations` picker: it
/// lists every registered location as one list, then one "somewhere else"
/// row per tier ([TomLocationSteps]). A GitHub repository is offered
/// twice on purpose — through GitHub's API, and as a git repository on a
/// server — and the user picks per location.
///
/// A filesystem locator is a path whose extension picks the format
/// (`…/doc.webwork/`, `…/doc.webwork.zip`, `…/doc.webwork.kdbx`); a GitHub one
/// is `github:owner/repo[@branch]/path` and a git one
/// `git:<repository>[#<branch>]::<path>`, with the same extensions. This class
/// performs no IO itself: it picks locators, runs the dialogs, and hands the
/// work to the lifecycle controller, so a save is one compare-and-swap commit
/// here exactly as it is on any other backend.
class WebworkFileActions
    implements
        WebworkShellActions,
        WebworkLocationBrowser,
        WebworkLocationPicker,
        TomKeyFilePicker,
        WebworkExecutablePicker,
        WebworkAttachmentActions,
        WebworkFilePickActions {
  final WebworkAppState app;
  final Uuid _uuid;

  /// The D3 §1.2 `locations` group, once the settings container is open.
  ///
  /// **Mutable and null until then.** The actions are built in `initState` and
  /// the container is read after the first frame, so a constructor argument
  /// would always be null; a build that has not hydrated yet offers no
  /// registered locations and registers none, which is the truthful state
  /// rather than a queue nobody drains.
  ///
  /// It lives here rather than on the shell because registering a location is
  /// part of a **lifecycle command** — `WebworkShellActions`' membership rule
  /// is "everything here reaches a file the shell cannot reach on its own",
  /// and the settings container is exactly that.
  TomLocationRegistry? locations;

  /// Builds D3 §6's "Forget this repo/location" over [locations] and whatever
  /// else the root holds at that moment — the `keys` group, the session's key
  /// registries, the cache, the journal, the backends.
  ///
  /// A factory rather than a value because the key store is late-bound: it
  /// lives inside the settings container. Null forgets the `locations` entry
  /// and nothing else, which is everything a build holding no other trace has.
  final TomLocationForgetting Function(TomLocationRegistry locations)?
  forgetting;

  /// How this host reaches its files; a test passes its own.
  final WebworkHostFiles pickers;

  /// The new-document dialog's title, in the root's texts.
  final String Function() newDocumentTitle;

  /// The Save-as dialog's title, in the root's texts.
  final String Function() saveAsTitle;

  WebworkFileActions(
    this.app, {
    required this.pickers,
    required this.newDocumentTitle,
    required this.saveAsTitle,
    Uuid? uuid,
    this.locations,
    this.forgetting,
  }) : _uuid = uuid ?? const Uuid();

  /// Every tier, and this host's files behind the two local ones.
  late final TomLocationSteps steps = TomLocationSteps(
    tiers: TomStorageTier.values,
    kinds: webworkStorageKinds,
    local: TomLocalPickers(
      directory: pickers.directory,
      containerFile: pickers.openContainerFile,
      saveFile: pickers.saveLocation,
      folderLocation: _folderLocation,
      parentFolder: (path) => File(path).parent.path,
    ),
  );

  @override
  Future<void> newDocument(BuildContext context) => runWebworkCreate(
    context,
    pickLocator: (context, request) =>
        _pickSaveLocation(context, request, dialogTitle: newDocumentTitle()),
    newId: _uuid.v4,
    onCreated: remember,
  );

  /// D4 §4.4 Save as. The conversion, its dialogs and what happens to the
  /// open document are the shell's; this host says where the copy goes, with
  /// the same picker a new document uses, and registers the place.
  @override
  Future<void> saveDocumentAs(BuildContext context, {String? locator}) async {
    await runWebworkSaveAs(
      context,
      locator: locator,
      pickLocator: (context, request) =>
          _pickSaveLocation(context, request, dialogTitle: saveAsTitle()),
      onSaved: remember,
    );
  }

  /// D4 §4.1, §4.2 — the key file a KDBX key dialog offers beside the
  /// passphrase, through the host's file picker.
  @override
  Future<TomKeyFile?> pickKeyFile(BuildContext context) => pickers.keyFile();

  /// D13 §9 `ai.nodePath` — the node executable, through the host's file
  /// picker; null on a host without one.
  @override
  Future<String?> pickExecutable(BuildContext context) => pickers.executable();

  @override
  Future<void> openDocument(BuildContext context) => runWebworkOpen(
    context,
    // The flow — the P8 key prompt, and the report when the backend
    // refuses — is the shell's. This host supplies the picker.
    pickLocator: _pickOpenLocation,
    onOpened: remember,
  );

  /// D4 §6.1 — the Explorer's LOCATIONS rows: the `locations` group, empty
  /// until the settings container has been read.
  @override
  List<TomStorageLocation> get registeredLocations =>
      locations?.locations ?? const [];

  /// D4 §6.1 — a LOCATIONS row: the open flow with the place already chosen,
  /// so the picker sheet is skipped and the tier's own step starts there.
  @override
  Future<void> openFrom(BuildContext context, String locator) => runWebworkOpen(
    context,
    pickLocator: (context) =>
        steps.openWithin(context, TomPickedLocation(locator)),
    onOpened: remember,
  );

  /// Registers the folder [locator] sits in as a D3 §1.2 location — the
  /// repository folder for a GitHub or git document, the directory for a
  /// local one. Every command that lands a document calls it, and so does the
  /// root for a document opened by `--open` at launch, which is
  /// why it is public.
  ///
  /// The **containing folder**, not the document: the group is a list of
  /// places to look, and a list of every document ever opened is the recent-
  /// files list the platform already keeps. The display name is the folder's
  /// own, because that is what the user calls it.
  Future<void> remember(String locator) async {
    final registry = locations;
    if (registry == null) return;
    final location = steps.folderOf(locator);
    if (location != null) await registry.register(location);
  }

  /// D4 §5 — the Settings area's Add: the same sheet New and Open start
  /// from, asking only which tier — the registered rows are left off it,
  /// since a place already registered is not one to add — then the tier's own
  /// way of naming a place.
  @override
  Future<TomStorageLocation?> pickLocation(BuildContext context) =>
      steps.place(context, onForget: forgetLocation);

  /// D4 §5 — a location the Settings area added or renamed. Before the
  /// settings container has been read there is nothing to write to, and
  /// "not saved" is the truthful answer.
  @override
  Future<bool> registerLocation(TomStorageLocation location) async {
    final registry = locations;
    if (registry == null) return false;
    return registry.register(location);
  }

  /// A folder as a location, named by its own name — what the user calls it.
  static TomStorageLocation _folderLocation(String folder) {
    // On Windows `/` separates as well as `\`, and a folder can be written
    // with either (`C:/Users/me/Notes` is a folder there too).
    final name = folder
        .split(Platform.isWindows ? RegExp(r'[\\/]') : RegExp('/'))
        .last;
    return TomStorageLocation(
      displayName: name.isEmpty ? folder : name,
      locator: folder,
    );
  }

  // There is deliberately no `saveActiveDocument` here. A save writes to a
  // locator the document already carries, through backends the lifecycle
  // controller already holds, so no part of it needs this host — it is
  // `runWebworkSave` in the shell, invoked by the shell's own save affordances.

  @override
  Future<void> importICalendar(BuildContext context) async {
    // The whole flow — review before apply included — lives in the shell,
    // because the only part of it that needs this host is reaching the file.
    //
    // Nothing is returned to push. The import writes through the D2 §2.3
    // mutation API, so the document's recorder — the shell's
    // `WebworkUndoStack` — already holds it as a single entry, and undo
    // reaches it like any other edit.
    await runWebworkICalendarImport(context, pickFile: _pickICalendarFile);
  }

  @override
  Future<void> exportICalendar(BuildContext context) async {
    // Same split as the import: the scope choice and the encode are the
    // shell's, and the only part this host owns is reaching a destination the
    // open document does not name.
    await runWebworkICalendarExport(context, saveFile: _writeICalendarFile);
  }

  @override
  Future<void> printSection(BuildContext context, {String? sectionId}) async {
    // A printer through the host's print pipeline where it has one (on a
    // desktop also where a PDF comes from), and a file through the same save
    // step every other export uses.
    await runWebworkPrint(
      context,
      sectionId: sectionId,
      printHtml: pickers.printHtml,
      saveFile: _writeHtmlFile,
    );
  }

  @override
  Future<void> copyWithFormatting(
    BuildContext context, {
    String? sectionId,
  }) async {
    await runWebworkCopyWithFormatting(
      context,
      sectionId: sectionId,
      placeOnClipboard: pickers.placeOnClipboard,
    );
  }

  /// D3 §6 "Forget this repo/location", for the picker and both Settings
  /// tabs alike: asks, then scrubs every trace this root keeps for [locator].
  /// Nothing to forget before the settings container has been read.
  @override
  Future<bool> forgetLocation(BuildContext context, String locator) async {
    final registry = locations;
    if (registry == null) return false;
    return runWebworkForgetLocation(
      context,
      forgetting:
          forgetting?.call(registry) ??
          TomLocationForgetting(locations: registry),
      location: locator,
      displayName: _displayNameOf(registry, locator),
    );
  }

  // ── Internals ─────────────────────────────────────────────────────────────

  /// Where a document is: one location picker, then the tier's own way of
  /// naming the place.
  ///
  /// The picker is shown even with nothing registered — unlike a root with
  /// one tier — because here it is also the question "which tier?", which
  /// has to be asked somewhere.
  Future<TomLocationPick?> _pickLocation(BuildContext context) => steps.pick(
    context,
    locations: locations?.locations ?? const [],
    onForget: forgetLocation,
    onChanged: WebworkAppState.maybeOf(context)?.locationsChanged,
  );

  static String? _displayNameOf(TomLocationRegistry registry, String locator) {
    for (final location in registry.locations) {
      if (location.locator == locator) return location.displayName;
    }
    return null;
  }

  Future<String?> _pickOpenLocation(BuildContext context) async {
    final pick = await _pickLocation(context);
    if (pick == null || !context.mounted) return null;
    return steps.openWithin(context, pick);
  }

  /// Reads a picked `.ics` as text. `text/calendar` files are UTF-8 by
  /// convention and the codec parses a string, so the host's job ends at
  /// turning a picked file into one.
  Future<String?> _pickICalendarFile() async {
    final file = await pickers.readFile(
      label: 'iCalendar',
      extensions: const ['ics'],
      mimeTypes: const ['text/calendar'],
    );
    return file == null ? null : utf8.decode(file.bytes);
  }

  /// Runs the native save panel and writes [ics] there, returning the path.
  ///
  /// UTF-8 without a BOM: RFC 5545 §6 fixes `text/calendar`'s charset
  /// parameter, and a BOM is a byte sequence several readers hand back as part
  /// of the first property name.
  Future<String?> _writeICalendarFile(String suggestedFileName, String ics) =>
      pickers.writeFile(
        suggestedName: suggestedFileName,
        bytes: utf8.encode(ics),
        label: 'iCalendar',
        extensions: const ['ics'],
        mimeTypes: const ['text/calendar'],
      );

  @override
  Future<void> openExternally(WebworkAttachmentFile file) =>
      pickers.openExternally(file);

  /// The host's file picker for a file of [extensions] (a `.vcf` import,
  /// D41 §4), read.
  @override
  Future<WebworkAttachmentFile?> pickFile({
    required String label,
    required List<String> extensions,
  }) => pickers.readFile(label: label, extensions: extensions);

  /// The host's save step, writing the attachment's exact bytes there (D2
  /// §2.5).
  @override
  Future<String?> saveAs(WebworkAttachmentFile file) =>
      pickers.writeFile(suggestedName: file.name, bytes: file.bytes);

  /// The host's save step, writing one self-contained `.html` there.
  Future<String?> _writeHtmlFile(String suggestedFileName, String html) =>
      pickers.writeFile(
        suggestedName: suggestedFileName,
        bytes: utf8.encode(html),
        label: 'HTML',
        extensions: const ['html', 'htm'],
        mimeTypes: const ['text/html'],
      );

  Future<String?> _pickSaveLocation(
    BuildContext context,
    WebworkCreateRequest request, {
    required String dialogTitle,
  }) async {
    final pick = await _pickLocation(context);
    if (pick == null || !context.mounted) return null;
    return steps.newWithin(
      context,
      pick,
      kind: webworkStorageKindOf(request.format),
      title: request.title,
      dialogTitle: dialogTitle,
    );
  }
}
