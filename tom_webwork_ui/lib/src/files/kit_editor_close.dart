/// The question before a kit editor shown in a Documents pane closes
/// (07_woneb21): a host kit's office or PDF editor on a file section
/// (`WebworkTabs.showKitEditor`) with unsaved changes asks save, don't save
/// or cancel, as Forge asks for its own editors.
library;

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:tom_forge_kit/editor_state.dart' show StandardEditingActions;
import 'package:tom_forge_kit/tom_forge_kit.dart' show ForgeEditor;
import 'package:tom_flutter_ui/tom_flutter_ui.dart';

import '../content/attachment.dart' show webworkUiScope;

enum _KitEditorCloseChoice { save, discard, cancel }

/// How long a save the question started is waited for before the editor is
/// kept open as unsaved.
const webworkKitEditorSaveWait = Duration(seconds: 60);

/// Whether [editor] may close: at once when it has no unsaved changes;
/// otherwise as the user answers — *Save* saves through the editor's own
/// save action and closes once it is saved (kept open when the save does
/// not end within [saveWait]), *Don't save* closes, *Cancel* keeps it.
Future<bool> webworkMayCloseKitEditor(
  BuildContext context,
  ForgeEditor editor, {
  Duration saveWait = webworkKitEditorSaveWait,
}) async {
  if (!editor.isDirty.value) return true;
  final scope = webworkUiScope();
  final choice = await showDialog<_KitEditorCloseChoice>(
    context: context,
    barrierDismissible: false,
    builder: (context) => scope.runInScope(
      () => TomAlertDialog(
        key: const Key('webwork-kit-editor-close'),
        tomId: 'kitEditorClosing.unsavedDialog',
        content: TomText(
          tomId: 'kitEditorClosing.questionText',
          params: {'name': editor.title.value},
        ),
        actions: [
          TomTextButton(
            key: const Key('webwork-kit-editor-close-cancel'),
            tomId: 'kitEditorClosing.cancelButton',
            onPressed: () =>
                Navigator.pop(context, _KitEditorCloseChoice.cancel),
          ),
          TomTextButton(
            key: const Key('webwork-kit-editor-close-discard'),
            tomId: 'kitEditorClosing.dontSaveButton',
            onPressed: () =>
                Navigator.pop(context, _KitEditorCloseChoice.discard),
          ),
          TomFilledButton(
            key: const Key('webwork-kit-editor-close-save'),
            tomId: 'kitEditorClosing.saveButton',
            onPressed: () => Navigator.pop(context, _KitEditorCloseChoice.save),
          ),
        ],
      ),
    ),
  );
  switch (choice) {
    case _KitEditorCloseChoice.discard:
      return true;
    case _KitEditorCloseChoice.save:
      if (!editor.executeAction(StandardEditingActions.saveActionId)) {
        return false;
      }
      return _savedWithin(editor, saveWait);
    case _KitEditorCloseChoice.cancel:
    case null:
      return false;
  }
}

/// Whether [editor] is clean within [wait].
Future<bool> _savedWithin(ForgeEditor editor, Duration wait) async {
  if (!editor.isDirty.value) return true;
  final saved = Completer<bool>();
  void listener() {
    if (!editor.isDirty.value && !saved.isCompleted) saved.complete(true);
  }

  editor.isDirty.addListener(listener);
  final timer = Timer(wait, () {
    if (!saved.isCompleted) saved.complete(false);
  });
  try {
    return await saved.future;
  } finally {
    timer.cancel();
    editor.isDirty.removeListener(listener);
  }
}
