/// The two questions D4 §4.3 asks about unsaved work kept on the device —
/// whether to save it before quitting, and which documents Save all saves —
/// and the notice about a copy that cannot be read.
library;

import 'package:material_ui/material_ui.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart'
    show TomAuthState;
import 'package:tom_forge_kit/tom_forge_kit.dart' show ForgeTextScope;
import 'package:tom_forge_shared_ui/tom_forge_shared_ui.dart' show ForgeGraded;

import '../content/attachment.dart' show webworkUiScope;

/// What a tab and the status line say about a document's unsaved work:
/// "unsaved — kept on this device", or "unsaved — not kept on this device"
/// while its local copy cannot be written (D4 §4.3).
String webworkUnsavedNote({required bool kept}) {
  final textScope = _texts();
  return kept
      ? textScope.text('unsaved.keptOnDeviceText.label')
      : textScope.text('unsaved.notKeptOnDeviceText.label');
}

/// The notice that [document]'s local copy could not be read: it opened as
/// last saved, and the copy is set aside until Start fresh (D4 §4.3).
String webworkUnreadableCopyMessage(String document) {
  final textScope = _texts();
  return textScope.text(
    'unsaved.copyUnreadableMessage.text',
    params: {'document': document},
  );
}

/// What the user answered when quitting with unsaved work.
enum WebworkQuitChoice {
  /// Save the documents now, then quit.
  saveNow,

  /// Quit; the unsaved work stays on the device and comes back.
  keep,

  /// Do not quit.
  cancel,
}

/// The texts and grades of these dialogs.
ForgeTextScope _texts() => ForgeTextScope(webworkUiScope());

/// Asks, on quitting with [documents] unsaved, whether to save them now —
/// saying that they are kept on this device and come back, so quitting
/// loses nothing (D4 §4.3, §4.5): *Save all and quit*, *Quit* (the default)
/// or *Cancel*.
Future<WebworkQuitChoice> showWebworkQuitUnsavedDialog(
  BuildContext context, {
  required List<String> documents,
}) async {
  final textScope = _texts();
  final choice = await showDialog<WebworkQuitChoice>(
    context: context,
    builder: (context) => AlertDialog(
      key: const Key('webwork-quit-unsaved'),
      title: Text(textScope.text('unsaved.quitDialog.title')),
      content: _DocumentList(
        message: textScope.texts.count(
          'unsaved.quitMessage',
          documents.length,
          params: {'count': documents.length},
        ),
        documents: documents,
      ),
      actions: [
        _Button(
          label: textScope.text('unsaved.cancelButton.label'),
          grade: textScope.auth('unsaved.cancelButton'),
          keyName: 'webwork-quit-cancel',
          onPressed: () => Navigator.pop(context, WebworkQuitChoice.cancel),
        ),
        _Button(
          label: textScope.text('unsaved.saveNowButton.label'),
          grade: textScope.auth('unsaved.saveNowButton'),
          keyName: 'webwork-quit-save',
          onPressed: () => Navigator.pop(context, WebworkQuitChoice.saveNow),
        ),
        // The default: quitting loses nothing.
        _Button(
          label: textScope.text('unsaved.keepButton.label'),
          grade: textScope.auth('unsaved.keepButton'),
          keyName: 'webwork-quit-keep',
          filled: true,
          autofocus: true,
          onPressed: () => Navigator.pop(context, WebworkQuitChoice.keep),
        ),
      ],
    ),
  );
  return choice ?? WebworkQuitChoice.cancel;
}

/// Lists [documents], the unsaved work of every area, before Save all saves
/// them (D4 §4.3); true to save.
Future<bool> showWebworkSaveAllDialog(
  BuildContext context, {
  required List<String> documents,
}) async {
  final textScope = _texts();
  final save = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      key: const Key('webwork-save-all'),
      title: Text(textScope.text('unsaved.saveAllDialog.title')),
      content: _DocumentList(
        message: textScope.texts.count(
          'unsaved.saveAllMessage',
          documents.length,
          params: {'count': documents.length},
        ),
        documents: documents,
      ),
      actions: [
        _Button(
          label: textScope.text('unsaved.cancelButton.label'),
          grade: textScope.auth('unsaved.cancelButton'),
          keyName: 'webwork-save-all-cancel',
          onPressed: () => Navigator.pop(context, false),
        ),
        _Button(
          label: textScope.text('unsaved.saveAllButton.label'),
          grade: textScope.auth('unsaved.saveAllButton'),
          keyName: 'webwork-save-all-confirm',
          filled: true,
          onPressed: () => Navigator.pop(context, true),
        ),
      ],
    ),
  );
  return save ?? false;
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
              key: ValueKey('webwork-unsaved-document-$name'),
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
