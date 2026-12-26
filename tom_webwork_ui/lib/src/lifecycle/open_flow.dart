import 'package:tom_storage_ui/tom_storage_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tom_basics/diagnostics.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';

import '../texts/package_scope.dart';
import '../texts/resolve_text.dart';
import '../keys/key_controller.dart';
import '../keys/key_prompt.dart';
import '../shell/app_state.dart';
import '../shell/dialogs.dart';
import 'file_kinds.dart';

/// Explains a failure only the host can explain, or returns null to leave it
/// to the storage layer's own sentence.
typedef WebworkFailureExplainer = String? Function(Object error);

/// Opens a document the host has located.
///
/// The host supplies the one thing it alone can do — reach a picker or a
/// locator field — and the shell does the rest, so both composition roots
/// open a document the same way and a refusal is reported the same way.
///
/// [onOpened] runs once the document has landed and before it is shown; a root
/// registers the location there. [reveal] false opens it without showing its
/// root — a locked tab unlocked becomes the document's tab in its place.
Future<void> runWebworkOpen(
  BuildContext context, {
  required Future<String?> Function(BuildContext context) pickLocator,
  Future<void> Function(String locator)? onOpened,
  WebworkFailureExplainer? explain,
  bool reveal = true,
}) async {
  final app = WebworkAppState.of(context);
  final locator = await pickLocator(context);
  if (locator == null || !context.mounted) return;

  final open = await runWebworkStorageStep(
    context,
    step: WebworkStorageStep.open,
    locator: locator,
    action: () => app.lifecycle.open(locator),
    explain: explain,
  );
  if (open == null) return;
  await onOpened?.call(locator);
  app.workspace.openDocument(open, reveal: reveal);
}

/// Creates a document: the W10 dialog (D4 §4.1) — name, what it starts with,
/// format, location and, for KDBX, the key — then writes it and opens it; a
/// quick-start document (D4 §2.1) opens in its one section's view.
///
/// [pickLocator] is the host's location picker, opened from the dialog's
/// Location field with the name and format chosen so far, because where a
/// document goes depends on both. Returning null leaves the field empty, which
/// is also how a host declines a format it cannot carry. The dialog offers the
/// formats a codec is registered for ([webworkWritableFormats]).
///
/// A key chosen for the file alone is registered for this session before the
/// write and **remembered only once the document has landed**, as Save as
/// does: a key kept for a file that never came to exist would be a stored
/// secret for nothing.
Future<void> runWebworkCreate(
  BuildContext context, {
  required Future<String?> Function(
    BuildContext context,
    WebworkCreateRequest request,
  )
  pickLocator,
  required String Function() newId,
  Future<void> Function(String locator)? onCreated,
  WebworkFailureExplainer? explain,
}) async {
  final app = WebworkAppState.of(context);
  final choice = await showWebworkCreateDialog(
    context,
    formats: webworkWritableFormats(app.lifecycle.store),
    hasDefaultKey: app.keys.provider.hasDefault,
    pickLocation: (request) => pickLocator(context, request),
  );
  if (choice == null || !context.mounted) return;
  final locator = choice.locator;

  final key = choice.key;
  if (key != null) {
    await app.keys.registerOverride(locator, key.material, remember: false);
  }
  if (!context.mounted) return;

  final quickStart = choice.start.section;
  final sectionId = quickStart == null ? null : newId();
  final document = app.lifecycle.newDocument(
    title: choice.title,
    rootId: newId(),
    section: quickStart,
    sectionId: sectionId,
    // D1 §5.1 — the roaming `preferences` group's default categories. The
    // canonical form, because that group treats them as a set.
    categories: app.preferences.preferences.canonicalCategories,
  );
  final open = await runWebworkStorageStep(
    context,
    step: WebworkStorageStep.create,
    locator: locator,
    action: () => app.lifecycle.create(locator, document),
    explain: explain,
  );
  if (open == null) {
    if (key != null) webworkForgetSessionKey(app.keys, locator);
    return;
  }
  if (key != null && key.remember) {
    await app.keys.registerOverride(locator, key.material);
  }
  // Only once the document has landed. A locator that was picked and then
  // refused is not a place anybody keeps documents.
  await onCreated?.call(locator);
  // A quick-start document opens straight in its one section's view.
  app.workspace.openDocument(open, reveal: sectionId == null);
  if (sectionId != null) {
    app.tabs.openSection(locator: locator, sectionId: sectionId);
  }
}

/// Drops a key registered for [locator] for this session only, from both
/// registries, leaving any persisted override alone — what a create or a Save
/// as that did not land undoes.
void webworkForgetSessionKey(WebworkKeyController keys, String locator) {
  keys.provider.removeKeyFor(locator);
  keys.collaborationProvider.removeKeyFor(locator);
}

/// The formats a document can be written in through [store]: every format a
/// codec is registered for. KDBX is offered only by a root that links its
/// codec — the browser root does not (D3 §5). The W10 create dialog and the W14 Save-as dialog both offer these.
Set<WebworkDocumentFormat> webworkWritableFormats(WebworkDocumentStore store) =>
    {
      for (final format in WebworkDocumentFormat.values)
        if (store.codecs.any((codec) => codec.handles(format))) format,
    };

/// Runs [action] through the P8 key flow and `tom_storage_ui`'s storage step:
/// the access-token step inside the key step, and whatever else it meets
/// reported in the module's dialog, with "Try again" only where
/// [webworkStorageFailureIsRetryable] says it can help.
///
/// Returns null when there is no result: the user declined the key or token
/// prompt, or the step failed and was reported. Open, create and save all run
/// through it, so a refusal is reported the same way whichever command met
/// it. The report is shown and logged from one [TomDiagnosticNotice]
/// ([webworkStorageFailureNotice]); [explain] replaces its sentence for a
/// failure only the host can explain.
Future<T?> runWebworkStorageStep<T>(
  BuildContext context, {
  required WebworkStorageStep step,
  required String locator,
  required Future<T> Function() action,
  WebworkFailureExplainer? explain,
}) {
  final app = WebworkAppState.of(context);
  return webworkStorageFlows(app, explain: explain).run<T>(
    context,
    step: TomStorageStep.values.byName(step.name),
    locator: locator,
    action: action,
  );
}

/// `tom_storage_ui`'s flows as Webwork runs them: its document kinds, the
/// root's token keeper, the P8 key prompt around a step, and the report a
/// failure gets ([webworkStorageFailureNotice]) logged to the app's
/// diagnostics. The module's dialogs read their texts under the module's
/// name, where the roots mount it.
TomStorageFlows webworkStorageFlows(
  WebworkAppState app, {
  WebworkFailureExplainer? explain,
}) => TomStorageFlows(
  kinds: webworkStorageKindsOf(webworkWritableFormats(app.lifecycle.store)),
  tokens: app.tokens,
  prompts: const _WebworkKeyPrompts(),
  log: (notice) => app.diagnostics.log(notice.event),
  scope: webworkPackageScope('tom_storage_ui'),
  // The dialog reads the notice's sentence, so it gets the reader's words;
  // the log reads only its fields.
  failure: (error, {required locator, required step}) => TomStorageFailure(
    notice: webworkShownNotice(
      webworkStorageFailureNotice(
        step: WebworkStorageStep.values.byName(step.name),
        locator: locator,
        error: error,
        explained: switch (explain?.call(error)) {
          // The host resolved its own sentence: a literal from here on.
          final String sentence => ForgeText.literal(sentence),
          null => null,
        },
      ),
    ),
    retryable: webworkStorageFailureIsRetryable(error),
  ),
);

/// The P8 key prompt around a storage step: a container that needs a key
/// asks for it, outside the token step — a remote container must be fetched
/// before it can be found to need one.
class _WebworkKeyPrompts implements TomStoragePrompts {
  const _WebworkKeyPrompts();

  @override
  Future<T?> around<T>(
    BuildContext context,
    String locator,
    Future<T?> Function() step,
  ) => withWebworkKeyFlow<T?>(context, locator, step);
}
