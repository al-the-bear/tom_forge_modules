/// Every dialog here is built [AlertDialog.scrollable].
///
/// D4 §2.4 makes a phone a supported configuration, and a phone in landscape
/// gives a dialog about 260 px of content height. None of these contents is
/// bounded by anything the dialog controls — a locator is as long as the user's
/// repository path, the strip warning lists one line per password section, a
/// text field grows with the platform's text scale. `scrollable` is what makes
/// "taller than the viewport" a scroll instead of an overflow, and it is set on
/// all of them rather than on the ones that happened to fail, because which one
/// overflows next is a property of the user's data, not of this file.
library;

import 'package:material_ui/material_ui.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';

import 'status_line.dart';

export 'create_dialog.dart';

/// How the user resolved a close/quit with unsaved changes.
enum WebworkDirtyChoice { save, discard, cancel }

/// What a format means for what the document can hold — the consequence W10
/// states beside each choice (D4 §4.1).
String webworkFormatConsequence(WebworkDocumentFormat format) =>
    format.isEncrypted
    ? 'Encrypted with a key; can hold password sections'
    : 'Readable files; no password sections';

/// Lists what the serializer reported **after** a save that has already
/// happened (`woneprpc50`).
///
/// Not a choice, unlike [showWebworkStripWarning] — the write is done, so the
/// only honest actions are "I have read this". It is still a dialog rather than
/// a snack bar: what it reports is data the saved copy does not contain, and a
/// transient the user may not be looking at is the wrong weight for that.
///
/// It is shown only for warnings the pre-save dialog did NOT already make — see
/// `webworkUnreportedSaveWarnings`. Repeating a list the user has just agreed
/// to is how a dialog becomes one that is dismissed unread, which would cost
/// exactly the warning this exists to deliver.
Future<void> showWebworkSaveWarnings(
  BuildContext context,
  List<String> warnings,
) => showDialog<void>(
  context: context,
  builder: (context) => AlertDialog(
    key: const Key('webwork-save-warnings'),
    scrollable: true,
    title: const Text('Saved, with changes to the saved copy'),
    content: SizedBox(
      width: 420,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'The document was written, but the serializer could not take '
            'everything it was given:',
          ),
          const SizedBox(height: 8),
          for (final w in warnings)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text('• $w', style: Theme.of(context).textTheme.bodySmall),
            ),
        ],
      ),
    ),
    actions: [
      FilledButton(
        key: const Key('webwork-save-warnings-ok'),
        onPressed: () => Navigator.pop(context),
        child: const Text('OK'),
      ),
    ],
  ),
);

/// A password section a plaintext write would drop — what W13 lists.
class WebworkStrippedSection {
  final String id;
  final String headline;

  const WebworkStrippedSection({required this.id, required this.headline});
}

/// The sections of [document] a plaintext write strips (D1 §9.3), in the
/// document's order — by the one predicate the serializer strips by.
List<WebworkStrippedSection> webworkStrippedSections(
  WebworkDocument document,
) => [
  for (final section in document.sections.values)
    if (webworkWithholdsPasswordContent(section))
      WebworkStrippedSection(id: section.id, headline: section.headline),
];

/// The password-strip warning (W13, D4 §4.3, D10 §4), shown before a write to
/// a plaintext [target] that drops password sections. Answers whether to go
/// on; anything but the primary action — Cancel, Escape, a tap outside — is
/// no.
///
/// It lists every section by headline and short id, says they and every
/// reference to them will be absent from the plaintext copy, that the manifest
/// records a warning, and that converting back does not restore them.
/// [originalKeepsThem] is true when the document is being written from a KDBX
/// container that stays as it is (a Save as); the dialog then says that the
/// original keeps them.
///
/// **Cancel is the default action**: it has the focus, so Enter cancels. The
/// primary action reads "Export without passwords".
Future<bool> showWebworkStripWarning(
  BuildContext context,
  List<WebworkStrippedSection> sections, {
  required String target,
  bool originalKeepsThem = false,
}) async {
  final proceed = await showDialog<bool>(
    context: context,
    builder: (context) {
      final theme = Theme.of(context);
      final small = theme.textTheme.bodySmall;
      return AlertDialog(
        key: const Key('webwork-strip-warning'),
        scrollable: true,
        title: const Text('Passwords cannot be saved in plaintext'),
        content: SizedBox(
          width: 440,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Saving to $target will remove '
                '${sections.length == 1 ? 'this password section' : 'these '
                          '${sections.length} password sections'}:',
              ),
              const SizedBox(height: 8),
              for (final section in sections)
                Padding(
                  key: Key('webwork-strip-section-${section.id}'),
                  padding: const EdgeInsets.only(left: 8, bottom: 4),
                  child: Row(
                    children: [
                      Expanded(
                        flex: 3,
                        child: Text(
                          '• ${section.headline.isEmpty ? '(untitled)' : section.headline}',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 12),
                      // Flexible, a quarter of the row at most: at double
                      // text scale on a phone the id alone was wider than
                      // the dialog. The headline is what the
                      // user recognises; the id is the tie-breaker.
                      Flexible(
                        child: Text(
                          webworkStatusShortId(section.id),
                          maxLines: 1,
                          softWrap: false,
                          overflow: TextOverflow.ellipsis,
                          style: small?.copyWith(fontFamily: 'monospace'),
                        ),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 8),
              const Text(
                'They and every reference to them will be absent from the '
                'plaintext copy.',
              ),
              if (originalKeepsThem) ...[
                const SizedBox(height: 4),
                const Text(
                  'The KDBX original keeps them.',
                  key: Key('webwork-strip-warning-original'),
                ),
              ],
              const SizedBox(height: 4),
              const Text(
                'A warning entry is recorded in the manifest.',
                key: Key('webwork-strip-warning-manifest'),
              ),
              const SizedBox(height: 4),
              const Text(
                'This cannot be undone by converting back: converting the '
                'copy to KDBX does not recover them.',
                key: Key('webwork-strip-warning-irreversible'),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            key: const Key('webwork-strip-cancel'),
            autofocus: true,
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            key: const Key('webwork-strip-confirm'),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Export without passwords'),
          ),
        ],
      );
    },
  );
  return proceed ?? false;
}

/// The close-with-unsaved-changes dialog.
///
/// Given the document's [history] it says when a **conflict resolution** is
/// among the unsaved changes, because discarding one is not like discarding
/// typing. A conflicting save stores the merge's own answer, and resolving
/// retires the conflict's record. So what a discard leaves stored is a
/// version the user overrode, which nothing will ever ask about again.
///
/// Discard keeps the weight it has for any other change, on purpose. A dialog
/// that makes one kind of discard harder teaches that the other kind is safe.
/// The sentence is what differs.
///
/// [unsavedSections] are the display names of the sections with unsaved
/// changes (D4 §4.5 "listing its dirty sections"); see
/// `webworkUnsavedSectionNames`. Empty for a document whose only unsaved
/// change is to its properties, which the dialog then says.
Future<WebworkDirtyChoice> showWebworkDirtyDialog(
  BuildContext context,
  String locator, {
  WebworkUndoStack? history,
  List<String> unsavedSections = const [],
}) async {
  final resolved = history?.hasUnsaved(webworkResolveConflictLabel) ?? false;
  final choice = await showDialog<WebworkDirtyChoice>(
    context: context,
    builder: (context) => AlertDialog(
      scrollable: true,
      title: const Text('Unsaved changes'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            resolved
                ? '"$locator" has unsaved changes, including a conflict you '
                      'resolved. If you discard them, the stored document keeps '
                      'the merged version and not the one you chose, and the '
                      'conflict will not be shown again.'
                : '"$locator" has unsaved changes.',
            key: Key(
              resolved
                  ? 'webwork-dirty-with-resolution'
                  : 'webwork-dirty-plain',
            ),
          ),
          const SizedBox(height: 8),
          if (unsavedSections.isEmpty)
            const Text('The changes are to the document\'s properties.')
          else ...[
            Text(
              unsavedSections.length == 1
                  ? 'Changed section:'
                  : 'Changed sections:',
            ),
            for (final name in unsavedSections)
              Padding(
                padding: const EdgeInsets.only(left: 8, top: 2),
                child: Text(
                  '• $name',
                  key: const Key('webwork-dirty-section'),
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
          ],
          const SizedBox(height: 8),
          const Text(
            'Discarding closes the document without saving; the version last '
            'saved is what opens next time.',
          ),
        ],
      ),
      actions: [
        TextButton(
          key: const Key('webwork-dirty-cancel'),
          onPressed: () => Navigator.pop(context, WebworkDirtyChoice.cancel),
          child: const Text('Cancel'),
        ),
        TextButton(
          key: const Key('webwork-dirty-discard'),
          onPressed: () => Navigator.pop(context, WebworkDirtyChoice.discard),
          child: const Text('Discard'),
        ),
        FilledButton(
          key: const Key('webwork-dirty-save'),
          onPressed: () => Navigator.pop(context, WebworkDirtyChoice.save),
          child: const Text('Save'),
        ),
      ],
    ),
  );
  return choice ?? WebworkDirtyChoice.cancel;
}

/// The D4 §4.5 question for a file tab (D36 §6.2): the same three answers
/// as a document's, worded for a file, with the file's own history as the
/// list of what changed.
Future<WebworkDirtyChoice> showWebworkDirtyFileDialog(
  BuildContext context,
  String name, {
  List<String> changes = const [],
}) async {
  final choice = await showDialog<WebworkDirtyChoice>(
    context: context,
    builder: (context) => AlertDialog(
      key: const Key('webwork-dirty-file'),
      scrollable: true,
      title: const Text('Unsaved changes'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('"$name" has unsaved changes.'),
          if (changes.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(changes.length == 1 ? 'Change:' : 'Changes:'),
            for (final change in changes)
              Padding(
                padding: const EdgeInsets.only(left: 8, top: 2),
                child: Text(
                  '• $change',
                  key: const Key('webwork-dirty-file-change'),
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
          ],
          const SizedBox(height: 8),
          const Text(
            'Discarding closes the file without saving; the file on disk is '
            'left as it is.',
          ),
        ],
      ),
      actions: [
        TextButton(
          key: const Key('webwork-dirty-cancel'),
          onPressed: () => Navigator.pop(context, WebworkDirtyChoice.cancel),
          child: const Text('Cancel'),
        ),
        TextButton(
          key: const Key('webwork-dirty-discard'),
          onPressed: () => Navigator.pop(context, WebworkDirtyChoice.discard),
          child: const Text('Discard'),
        ),
        FilledButton(
          key: const Key('webwork-dirty-save'),
          onPressed: () => Navigator.pop(context, WebworkDirtyChoice.save),
          child: const Text('Save'),
        ),
      ],
    ),
  );
  return choice ?? WebworkDirtyChoice.cancel;
}

/// The exit warning for work that is saved but not yet delivered (D4 §4.5).
///
/// Deliberately not [showWebworkDirtyDialog]: nothing here is lost. The D3 §4
/// commit journal and the D11 §7.3 annotation queue both survive a restart and
/// are delivered by the next session's sync, so the user MAY leave and the
/// dialog says so — "this will finish later", where the dirty prompt says
/// "you will lose this". Returns whether to exit; dismissing it stays.
Future<bool> showWebworkPendingOnExitDialog(
  BuildContext context, {
  required int pendingCommits,
  required int undeliveredAnnotations,
}) async {
  String plural(int n, String one, String many) => n == 1 ? one : '$n $many';
  final lines = [
    if (pendingCommits > 0)
      '${plural(pendingCommits, 'One saved change', 'saved changes')} '
          'not yet sent to the remote.',
    if (undeliveredAnnotations > 0)
      '${plural(undeliveredAnnotations, 'One section', 'sections')} with '
          'comments or tasks not yet delivered.',
  ];
  final leave = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      key: const Key('webwork-pending-on-exit'),
      scrollable: true,
      title: const Text('Not everything has been sent yet'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final line in lines) Text(line),
          const SizedBox(height: 8),
          const Text(
            'Nothing is lost if you quit now: it is kept on this device and '
            'sent the next time Webwork runs with a connection.',
          ),
        ],
      ),
      actions: [
        TextButton(
          key: const Key('webwork-pending-stay'),
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Stay'),
        ),
        FilledButton(
          key: const Key('webwork-pending-quit'),
          onPressed: () => Navigator.pop(context, true),
          child: const Text('Quit anyway'),
        ),
      ],
    ),
  );
  return leave ?? false;
}
