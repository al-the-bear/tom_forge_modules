/// D4 §4.4 Save as — the W14 format conversion, as the shell runs it.
///
/// In order: W14 (target format, name, and for KDBX the key) → the host's
/// location picker → the W13 strip warning for a plaintext target that would
/// lose password sections → the conversion (D1 §9) → the converted copy
/// becomes the open document → references in the other open documents follow
/// it (D5 §3.4).
///
/// What happens to the source's open state is decided here, once:
///
/// - **What is written is the document as it is in memory**, unsaved changes
///   included. The source container stays at its last saved state — Save as
///   never writes to it.
/// - **The tabs and the undo history move** to the converted document, which
///   is the same model under a new locator. Undo after a Save as reaches what
///   was typed before it.
/// - The rewrite of the document's own relative locators for the new place,
///   and for a plaintext target the removal of its password sections, are one
///   history entry labelled "Save as". It is applied only once the write has
///   landed; a refused or declined conversion leaves the document exactly as
///   it was.
/// - Each other open document whose references followed is changed by **one
///   undo group of its own**, in its own history. A history is per document
///   (D2 §7): an Undo pressed in one document never reaches into another.
library;

import 'package:tom_credentials_ui/tom_credentials_ui.dart';
import 'package:tom_ui_support/tom_ui_support.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tom_storage_ui/tom_storage_ui.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';

import '../texts/package_scope.dart';
import 'file_kinds.dart';

import '../keys/key_prompt.dart';
import '../shell/app_state.dart';
import '../shell/dialogs.dart';
import 'open_flow.dart';
import 'save_flow.dart';
import 'package:tom_webwork_structure/tom_webwork_structure.dart';

/// The undo label of the converted document's own Save-as entry.
const webworkSaveAsLabel = ForgeText(
  'tom_webwork_ui.undo.saveAsText.label',
  'Save as',
);

/// What the W14 dialog collected.
class WebworkSaveAsRequest {
  /// The new document's name; the host derives its file name from it.
  final String name;

  final WebworkDocumentFormat format;

  /// A KDBX target's own key, or null to use the default document key (P8).
  /// Always null for a plaintext target.
  final TomKeyRequest? key;

  const WebworkSaveAsRequest({
    required this.name,
    required this.format,
    this.key,
  });
}

/// Runs Save as for the open document at [locator] — the active tab's when
/// null.
///
/// [pickLocator] is the host's: given the name and format W14 chose, it says
/// where the converted copy goes, or null to stop. [onSaved] runs once the
/// copy has landed; a root registers its location there, as after a create.
///
/// Returns the conversion, or null when nothing was converted — the user
/// stopped at a dialog, the target was refused, or the backend refused the
/// write (reported as an open or a save is, through
/// [runWebworkStorageStep]).
Future<WebworkConversionResult?> runWebworkSaveAs(
  BuildContext context, {
  String? locator,
  required Future<String?> Function(
    BuildContext context,
    WebworkCreateRequest request,
  )
  pickLocator,
  Future<void> Function(String locator)? onSaved,
  WebworkFailureExplainer? explain,
}) async {
  // Read before the first `await`: a dialog's context sits above the scope.
  final app = WebworkAppState.of(context);
  final from = locator ?? app.workspace.activeTab?.documentLocator;
  if (from == null) return null;
  final open = app.workspace.handleFor(from);
  if (open == null) return null;

  final stripped = webworkStripPasswordSections(open.document).warnings;
  final flows = webworkStorageFlows(app, explain: explain);
  final key = TomKeyStepController(hasDefaultKey: app.keys.provider.hasDefault);
  final keyFiles = webworkKeyFilePickerOf(context);
  // What W13 asked, held so the post-write report does not repeat it.
  var reported = const <String>[];
  final outcome = await flows.saveAs<WebworkConversionResult>(
    context,
    source: from,
    offered: webworkStorageKindsOf(webworkWritableFormats(app.lifecycle.store)),
    initialKind: _initialKind(from, app),
    refresh: key,
    // Disposed once the dialog is gone: its key fields live until its
    // closing animation ends. Read afterwards — its fields outlive it.
    onDialogDisposed: key.dispose,
    ready: (kind) => !webworkFormatOfStorageKind(kind).isEncrypted || key.ready,
    details: (dialogContext, kind) => webworkSaveAsDetails(
      dialogContext,
      source: from,
      format: webworkFormatOfStorageKind(kind),
      passwordSections: stripped.length,
      unreadableParts: open.document.partLoadErrors.length,
      key: key,
      keyFiles: keyFiles,
      pickerContext: context,
    ),
    pickLocator: (context, request) => pickLocator(
      context,
      WebworkCreateRequest(
        title: request.name,
        format: webworkFormatOfStorageKind(request.kind),
      ),
    ),
    isOpen: (locator) => app.workspace.handleFor(locator) != null,
    prepare: (request, target) async {
      final targetFormat = webworkFormatOfStorageKind(request.kind);
      // W13 (D10 §4): asked before anything is written.
      if (!targetFormat.isEncrypted && stripped.isNotEmpty) {
        if (!context.mounted) return false;
        final proceed = await showWebworkStripWarning(
          context,
          webworkStrippedSections(open.document),
          target: target,
          originalKeepsThem: _formatOf(from)?.isEncrypted ?? false,
        );
        if (!proceed) return false;
        reported = stripped;
      }
      // The P8 key step. Registered for this session only until the write
      // lands: a key remembered for a file that never came to exist would
      // be a stored secret for nothing.
      final request0 = targetFormat.isEncrypted ? key.request : null;
      if (request0 != null) {
        await app.keys.registerOverride(
          target,
          request0.material,
          remember: false,
        );
      }
      return context.mounted;
    },
    write: (request, target) {
      final document = open.document;
      return document.runProvisionalGroup<WebworkConversionResult>(
        webworkSaveAsLabel,
        prepare: () =>
            webworkRelocateReferences(document, from: from, to: target),
        settle: () => flows.run<WebworkConversionResult>(
          context,
          step: TomStorageStep.convert,
          locator: target,
          action: () async {
            try {
              return await app.lifecycle.convert(
                open,
                target,
                onProgress: (progress) =>
                    app.sync.reportCommitProgress(target, progress),
              );
            } finally {
              app.sync.reportCommitProgress(target, null);
            }
          },
        ),
        conclude: webworkConcludeConversion,
      );
    },
  );
  if (outcome == null) return null;
  final target = outcome.target;
  final keyRequest =
      webworkFormatOfStorageKind(outcome.request.kind).isEncrypted
      ? key.request
      : null;
  final result = outcome.result;
  if (result == null) {
    if (keyRequest != null) webworkForgetSessionKey(app.keys, target);
    return null;
  }
  if (keyRequest != null && keyRequest.remember) {
    await app.keys.registerOverride(target, keyRequest.material);
  }

  // The converted copy becomes the open document; its tabs and history go
  // with it.
  app.relocateDocument(from, result.handle);

  // D5 §3.4: the other open documents follow it, each as one undo group of
  // its own.
  final followed = <String>[];
  for (final entry in app.workspace.openDocuments.entries) {
    if (entry.key == target) continue;
    final changed = webworkRetargetReferences(
      entry.value.document,
      holderLocator: entry.key,
      from: from,
      to: target,
    );
    if (changed.isNotEmpty) followed.add(entry.key);
  }
  await onSaved?.call(target);

  final unreported = webworkUnreportedSaveWarnings(
    reported: reported,
    produced: result.warnings,
  );
  if (unreported.isNotEmpty && context.mounted) {
    await showWebworkSaveWarnings(context, unreported);
  }
  if (followed.isNotEmpty && context.mounted) {
    final count = followed.length;
    tomShowNotice(
      ScaffoldMessenger.maybeOf(context),
      kind: 'save-as',
      key: const Key('webwork-save-as-followed'),
      message:
          '${count == 1 ? 'One other open document refers' : '$count other '
                    'open documents refer'} to "${webworkDocumentNameOf(target)}" '
          'now, and ${count == 1 ? 'is' : 'are'} unsaved. Undo in '
          '${count == 1 ? 'it' : 'each'} reverts the change.',
    );
  }
  return result;
}

WebworkDocumentFormat? _formatOf(String locator) {
  try {
    return WebworkDocumentFormat.fromLocator(locator);
  } on FormatException {
    return null;
  }
}

/// The kind W14 chooses first: another format than the source's when there
/// is one — a format conversion is what the command is for.
TomStorageFileKind? _initialKind(String from, WebworkAppState app) {
  final offered = webworkStorageKindsOf(
    webworkWritableFormats(app.lifecycle.store),
  );
  final source = _formatOf(from);
  return offered.firstWhere(
    (kind) => webworkFormatOfStorageKind(kind) != source,
    orElse: () => offered.first,
  );
}

/// What W14 shows below the format choice for [format] — Webwork's part of
/// `tom_storage_ui`'s save-as dialog.
///
/// [passwordSections] is how many a plaintext target would strip; the line
/// that says so is the W14 half of the warning, and W13 asks for the
/// confirmation once the place is known. [unreadableParts] is how many parts
/// of the source could not be read (D33 §2.5): the copy cannot carry them,
/// and the dialog says so — a statement, not a confirmation, because the
/// alternative to proceeding is leaving the document where it is, which the
/// Cancel button already offers. For a KDBX target the key step ([key],
/// [keyFiles] the host's key-file picker); last, what the copy is.
List<Widget> webworkSaveAsDetails(
  BuildContext context, {
  required String source,
  required WebworkDocumentFormat format,
  required int passwordSections,
  required int unreadableParts,
  required TomKeyStepController key,
  TomKeyFilePicker? keyFiles,
  required BuildContext pickerContext,
}) {
  final small = Theme.of(context).textTheme.bodySmall;
  final sourceFormat = _formatOf(source);
  final keepsHistory =
      sourceFormat != null && !sourceFormat.isEncrypted && !format.isEncrypted;
  return [
    if (!format.isEncrypted && passwordSections > 0)
      Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Text(
          '⚠ ${passwordSections == 1 ? 'One password section will' : '$passwordSections password sections will'} '
          'be stripped — you will be asked to confirm. The original keeps '
          '${passwordSections == 1 ? 'it' : 'them'}; converting back does not '
          'restore ${passwordSections == 1 ? 'it' : 'them'}.',
          key: const Key('webwork-save-as-strip'),
          style: small,
        ),
      ),
    if (unreadableParts > 0)
      Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Text(
          '⚠ ${unreadableParts == 1 ? 'One part of this document could not '
                    'be read, and the copy cannot carry it: its section will '
                    'not be in the copy. The original keeps the part' : '$unreadableParts parts of this document could not '
                    'be read, and the copy cannot carry them: their sections '
                    'will not be in the copy. The original keeps the parts'} '
          'as ${unreadableParts == 1 ? 'it is' : 'they are'}.',
          key: const Key('webwork-save-as-unreadable'),
          style: small,
        ),
      ),
    if (format.isEncrypted)
      // tom_credentials_ui's, made in its package's scope.
      webworkInPackageScope(
        'tom_credentials_ui',
        () => TomKeyStep(
          defaultKeyLabel: 'My default document key',
          noDefaultKeyLabel: 'No default document key is set.',
          controller: key,
          keyPrefix: 'webwork-save-as',
          keyFiles: keyFiles,
          pickerContext: pickerContext,
        ),
      ),
    const SizedBox(height: 8),
    Text(
      'Same sections, same UUIDs; references unchanged. '
      '${keepsHistory ? 'History carried over. ' : 'The new '
                'document\'s history starts here. '}'
      'The original stays where it is, as last saved; the copy holds your '
      'unsaved changes and replaces it in the editor.',
      key: const Key('webwork-save-as-info'),
      style: small,
    ),
  ];
}

/// The W14 dialog alone — `tom_storage_ui`'s save-as dialog with Webwork's
/// details ([webworkSaveAsDetails]): target format, name, and for a KDBX
/// target the key. [formats] are the ones this build can write
/// ([webworkWritableFormats]); [hasDefaultKey] decides whether the P8
/// default document key can be chosen; [keyFiles] is the host's key-file
/// picker. [runWebworkSaveAs] runs the same dialog inside the whole flow.
@visibleForTesting
Future<WebworkSaveAsRequest?> showWebworkSaveAsDialog(
  BuildContext context, {
  required String source,
  required Set<WebworkDocumentFormat> formats,
  required int passwordSections,
  required int unreadableParts,
  required bool hasDefaultKey,
  TomKeyFilePicker? keyFiles,
}) async {
  final key = TomKeyStepController(hasDefaultKey: hasDefaultKey);
  final offered = webworkStorageKindsOf(formats);
  final sourceFormat = _formatOf(source);
  final request = await webworkInPackageScope(
    'tom_storage_ui',
    () => showTomSaveAsDialog(
      context,
      source: source,
      kinds: offered,
      initialKind: offered.firstWhere(
        (kind) => webworkFormatOfStorageKind(kind) != sourceFormat,
        orElse: () => offered.first,
      ),
      refresh: key,
      onDisposed: key.dispose,
      ready: (kind) =>
          !webworkFormatOfStorageKind(kind).isEncrypted || key.ready,
      details: (dialogContext, kind) => webworkSaveAsDetails(
        dialogContext,
        source: source,
        format: webworkFormatOfStorageKind(kind),
        passwordSections: passwordSections,
        unreadableParts: unreadableParts,
        key: key,
        keyFiles: keyFiles,
        pickerContext: context,
      ),
    ),
  );
  if (request == null) return null;
  final format = webworkFormatOfStorageKind(request.kind);
  return WebworkSaveAsRequest(
    name: request.name,
    format: format,
    key: format.isEncrypted ? key.request : null,
  );
}
