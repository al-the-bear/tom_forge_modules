/// Continue where you left off, and Start fresh (D4 §4.3).
///
/// A start restores what the device kept of the last session — the area
/// layout with every tab's place, the open documents with their unsaved
/// changes. When that session left unsaved changes on the device, it asks
/// first: *Continue where you left off* (the default) or *Start fresh*, which
/// lists the documents whose unsaved changes would be discarded and asks to
/// confirm. Otherwise it continues without asking. Start fresh is also a
/// command at any time (`webwork.startFresh`).
library;

import 'package:material_ui/material_ui.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart'
    show TomAuthState;
import 'package:tom_forge_kit/tom_forge_kit.dart' show ForgeTextScope;
import 'package:tom_forge_shared_ui/tom_forge_shared_ui.dart' show ForgeGraded;

import '../content/attachment.dart' show webworkUiScope;
import '../shell/app_state.dart';
import '../shell/status_line.dart' show webworkDocumentDisplayName;

ForgeTextScope _texts() => ForgeTextScope(webworkUiScope());

/// The documents whose unsaved changes Start fresh would discard: those open
/// with unsaved changes and those with a local copy (open or not), in a
/// stable order.
Future<List<String>> webworkUnsavedOnDevice(WebworkAppState app) async {
  final copies = await app.lifecycle.localCopies?.locators() ?? const [];
  return {...app.workspace.dirtyDocuments, ...copies}.toList()..sort();
}

/// Asks, at the start, whether to continue where the last session left off
/// (D4 §4.3) — only when it left unsaved changes on the device. True to
/// continue (also when nothing was left, or there is no navigator to ask
/// in); false when the user chose Start fresh and confirmed it, after which
/// the unsaved changes are gone from the device.
Future<bool> webworkAskToContinue(WebworkAppState app) async {
  final copies = app.lifecycle.localCopies;
  if (copies == null) return true;
  final locators = await copies.locators();
  if (locators.isEmpty) return true;
  final context = await _flowContextOf(app);
  if (context == null || !context.mounted) return true;
  locators.sort();
  final names = [for (final l in locators) webworkDocumentDisplayName(l)];
  while (true) {
    if (!context.mounted) return true;
    if (await showWebworkContinueDialog(context, documents: names)) return true;
    if (!context.mounted) return true;
    if (await showWebworkStartFreshConfirmDialog(context, documents: names)) {
      await _discardOnDevice(app, locators);
      return false;
    }
  }
}

/// Start fresh as a command (D4 §4.3, `webwork.startFresh`): asks to confirm
/// when unsaved changes would be discarded, listing their documents; then
/// discards them, closes every document and tab and shows the default
/// layout. Answers whether it went ahead.
Future<bool> runWebworkStartFresh(BuildContext context) async {
  final app = WebworkAppState.of(context);
  final unsaved = await webworkUnsavedOnDevice(app);
  if (unsaved.isNotEmpty) {
    if (!context.mounted) return false;
    final confirmed = await showWebworkStartFreshConfirmDialog(
      context,
      documents: [for (final l in unsaved) webworkDocumentDisplayName(l)],
    );
    if (!confirmed) return false;
  }
  await _discardOnDevice(app, unsaved);
  await webworkCloseEverything(app);
  return true;
}

/// Closes every document and every tab of every area, without asking, and
/// lays the shell out from its defaults: what Start fresh shows. The
/// documents' unsaved changes must already be discarded or saved.
Future<void> webworkCloseEverything(WebworkAppState app) async {
  for (final editor in app.areaLayout.editors.toList()) {
    app.areaLayout.removeEditor(editor);
  }
  for (final locator in app.workspace.documents.keys.toList()) {
    app.workspace.closeDocument(locator);
  }
  app.tabs
    ..notReopened.clear()
    ..lockedDocuments.clear();
  await app.layoutPersistence.reset();
}

/// Discards [locators]' unsaved changes from the device, and the copies set
/// aside as unreadable.
Future<void> _discardOnDevice(
  WebworkAppState app,
  List<String> locators,
) async {
  final copies = app.lifecycle.localCopies;
  for (final locator in locators) {
    final autosave = app.autosave;
    if (autosave != null) {
      await autosave.discard(locator);
    } else {
      await copies?.drop(locator);
    }
  }
  await copies?.dropSetAside();
}

/// The navigator the start asks in: the shell's, once it is built — a few
/// frames are waited for it. With no shell bound at all there is nobody to
/// ask, and the start continues: nothing is discarded unasked.
Future<BuildContext?> _flowContextOf(WebworkAppState app) async {
  for (var frame = 0; frame < 10; frame++) {
    final flow = app.flowContext;
    if (flow == null) return null;
    final context = flow();
    if (context != null) return context;
    await WidgetsBinding.instance.endOfFrame;
  }
  return null;
}

/// The start's question (D4 §4.3): *Continue where you left off* (the
/// default) or *Start fresh*. True to continue.
Future<bool> showWebworkContinueDialog(
  BuildContext context, {
  required List<String> documents,
}) async {
  final textScope = _texts();
  final answer = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (context) => AlertDialog(
      key: const Key('webwork-continue'),
      title: Text(textScope.text('continue.continueDialog.title')),
      content: _DocumentList(
        message: textScope.texts.count(
          'continue.continueMessage',
          documents.length,
          params: {'count': documents.length},
        ),
        documents: documents,
      ),
      actions: [
        _Button(
          label: textScope.text('continue.startFreshButton.label'),
          grade: textScope.auth('continue.startFreshButton'),
          keyName: 'webwork-continue-start-fresh',
          onPressed: () => Navigator.pop(context, false),
        ),
        _Button(
          label: textScope.text('continue.continueButton.label'),
          grade: textScope.auth('continue.continueButton'),
          keyName: 'webwork-continue-continue',
          filled: true,
          autofocus: true,
          onPressed: () => Navigator.pop(context, true),
        ),
      ],
    ),
  );
  return answer ?? true;
}

/// Start fresh's confirmation: the documents whose unsaved changes would be
/// discarded. True to discard them.
Future<bool> showWebworkStartFreshConfirmDialog(
  BuildContext context, {
  required List<String> documents,
}) async {
  final textScope = _texts();
  final answer = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      key: const Key('webwork-start-fresh'),
      title: Text(textScope.text('continue.startFreshDialog.title')),
      content: _DocumentList(
        message: textScope.texts.count(
          'continue.startFreshMessage',
          documents.length,
          params: {'count': documents.length},
        ),
        documents: documents,
      ),
      actions: [
        _Button(
          label: textScope.text('continue.cancelButton.label'),
          grade: textScope.auth('continue.cancelButton'),
          keyName: 'webwork-start-fresh-cancel',
          filled: true,
          autofocus: true,
          onPressed: () => Navigator.pop(context, false),
        ),
        _Button(
          label: textScope.text('continue.discardButton.label'),
          grade: textScope.auth('continue.discardButton'),
          keyName: 'webwork-start-fresh-discard',
          onPressed: () => Navigator.pop(context, true),
        ),
      ],
    ),
  );
  return answer ?? false;
}

/// [message] above the names of [documents].
class _DocumentList extends StatelessWidget {
  const _DocumentList({required this.message, required this.documents});

  final String message;
  final List<String> documents;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(message),
        const SizedBox(height: 8),
        for (final name in documents)
          Padding(
            padding: const EdgeInsets.only(left: 8, top: 2),
            child: Text(
              name,
              key: ValueKey('webwork-continue-document-$name'),
              style: Theme.of(context).textTheme.bodyMedium
                  ?.copyWith(fontWeight: FontWeight.w600),
            ),
          ),
      ],
    ),
  );
}

/// A dialog button, drawn as its element's [grade] says.
class _Button extends StatelessWidget {
  const _Button({
    required this.label,
    required this.grade,
    required this.keyName,
    required this.onPressed,
    this.filled = false,
    this.autofocus = false,
  });

  final String label;
  final TomAuthState grade;
  final String keyName;
  final VoidCallback onPressed;
  final bool filled;
  final bool autofocus;

  @override
  Widget build(BuildContext context) {
    final text = Text(label);
    return ForgeGraded(
      grade: grade,
      child: filled
          ? FilledButton(
              key: Key(keyName),
              autofocus: autofocus,
              onPressed: onPressed,
              child: text,
            )
          : TextButton(
              key: Key(keyName),
              autofocus: autofocus,
              onPressed: onPressed,
              child: text,
            ),
    );
  }
}
