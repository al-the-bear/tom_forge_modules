/// Read-only by authorization: the `.env` editor takes no edit while
/// `authorizationReadOnly` is set (Forge's `ui_authorization.md`, "Read-only
/// editors"), and edits again once it is false.
library;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_editors_shared/tom_editors_shared.dart'
    show StandardEditingActions;
import 'package:tom_file_session/tom_file_session.dart';
import 'package:tom_file_system/tom_file_system.dart';
import 'package:tom_forge_file_editors/tom_forge_file_editors.dart';
import 'package:tom_forge_kit/tom_forge_kit.dart' show forgeNotPermittedTooltip;

const _undo = StandardEditingActions.undoActionId;
const _redo = StandardEditingActions.redoActionId;
const _save = StandardEditingActions.saveActionId;

const _saved = 'A=1\nKEY=secret\n';
const _edited = 'A=1\nKEY=secret\nB=2\n';

/// Records what the editor copies.
class _Clipboard implements ForgeProtectedClipboard {
  final List<String> copied = [];

  @override
  Future<void> copy(String value) async => copied.add(value);
}

Finder _tipped(String key, String tip) => find.ancestor(
  of: find.byKey(Key(key)),
  matching: find.byWidgetPredicate((w) => w is Tooltip && w.message == tip),
);

Finder _fieldOf(String key) =>
    find.descendant(of: find.byKey(Key(key)), matching: find.byType(TextField));

/// The [T] at or below [finder]: a key on a Tom component names the
/// component, the Flutter widget it draws is below it.
T _under<T extends Widget>(WidgetTester tester, Finder finder) =>
    tester.widget<T>(
      find
          .descendant(
            of: finder,
            matching: find.byWidgetPredicate((w) => w is T),
            matchRoot: true,
          )
          .first,
    );

void main() {
  testWidgets('FE-RO-1: while authorizationReadOnly is set, typing, adding, '
      'removing, commenting out, undo, redo and save leave the file as it '
      'is and the changing controls are greyed out as not permitted; copy '
      'and the raw view work, and editing works again once it is false', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final fs = TomMemoryFileSystem(seed: {'.env': _saved});
    final session = ForgeFileSession(fileSystem: fs, path: '.env');
    await tester.runAsync(session.load);
    final clipboard = _Clipboard();
    final editor = ForgeEnvFileEditor(
      session: session,
      notifications: null,
      clipboard: clipboard,
    );
    addTearDown(editor.dispose);
    // An edit before the grade arrives: something to undo and to save.
    session.edit(_edited, 'Add B');

    final states = <void>[];
    final sub = editor.onStateChanged.listen(states.add);
    addTearDown(sub.cancel);
    editor.authorizationReadOnly.value = true;
    await tester.pump();
    expect(states, isNotEmpty, reason: 'the grade is a state change');

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: Builder(builder: editor.buildMain)),
      ),
    );
    await tester.pumpAndSettle();
    final tip = forgeNotPermittedTooltip();

    // What the editor reports.
    expect(editor.capabilities.isReadOnly, isTrue);
    expect(editor.stateSnapshot.isEditable, isFalse);
    expect(editor.stateSnapshot.canUndo, isFalse);
    for (final id in [_undo, _redo, _save]) {
      expect(editor.isActionEnabled(id), isFalse, reason: id);
      expect(editor.executeAction(id), isFalse, reason: id);
    }
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    expect(session.text, _edited);
    expect(session.dirty, isTrue, reason: 'not saved');

    // Typing a key: read-only, not disabled (it can still be selected).
    final keyField = _under<TextField>(tester, _fieldOf('tom-env-key-A'));
    expect(keyField.readOnly, isTrue);
    expect(keyField.enabled, isNot(false));
    await tester.enterText(_fieldOf('tom-env-key-A'), 'RENAMED');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();

    // Add, delete, comment out: greyed out as not permitted.
    expect(_tipped('tom-env-add', tip), findsOneWidget);
    expect(
      _under<ButtonStyleButton>(
        tester,
        find.byKey(const Key('tom-env-add')),
      ).onPressed,
      isNull,
    );
    final delete = _under<IconButton>(
      tester,
      find.byKey(const Key('tom-env-delete-A')),
    );
    expect(delete.onPressed, isNull);
    expect(delete.tooltip, tip);
    expect(_tipped('tom-env-active-A', tip), findsOneWidget);
    await tester.tap(find.byKey(const Key('tom-env-add')));
    await tester.tap(find.byKey(const Key('tom-env-delete-A')));
    await tester.tap(find.byKey(const Key('tom-env-active-A')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('tom-env-add-key')), findsNothing);
    expect(session.text, _edited);

    // A hidden value's menu: Edit… not permitted, Copy goes through.
    await tester.tap(find.byKey(const Key('tom-env-hidden-KEY')));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<PopupMenuItem<int>>(find.byKey(const Key('tom-env-edit-KEY')))
          .enabled,
      isFalse,
    );
    expect(
      find.descendant(
        of: find.byKey(const Key('tom-env-edit-KEY')),
        matching: find.byWidgetPredicate(
          (w) => w is Tooltip && w.message == tip,
        ),
      ),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const Key('tom-env-copy-KEY')));
    await tester.pumpAndSettle();
    expect(clipboard.copied, ['secret']);

    // The raw view with the values shown: read-only, the undo key refused.
    await tester.tap(find.text('Raw'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('tom-env-show-values')));
    await tester.pumpAndSettle();
    final source = find.byKey(const Key('tom-text-source'));
    expect(_under<TextField>(tester, source).readOnly, isTrue);
    expect(_under<TextField>(tester, source).controller!.text, _edited);
    await tester.enterText(source, 'x');
    await tester.tap(source);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.control);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyZ);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.control);
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pump();
    expect(session.text, _edited);

    // Editable again.
    editor.authorizationReadOnly.value = false;
    await tester.pumpAndSettle();
    expect(editor.capabilities.isReadOnly, isFalse);
    expect(editor.stateSnapshot.isEditable, isTrue);
    expect(_under<TextField>(tester, source).readOnly, isFalse);
    expect(editor.executeAction(_undo), isTrue);
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pumpAndSettle();
    expect(session.text, _saved);
    expect(editor.executeAction(_redo), isTrue);
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pumpAndSettle();
    expect(session.text, _edited);

    await tester.tap(find.text('Table'));
    await tester.pumpAndSettle();
    expect(
      _under<IconButton>(
        tester,
        find.byKey(const Key('tom-env-delete-A')),
      ).tooltip,
      isNot(tip),
    );
    await tester.tap(find.byKey(const Key('tom-env-delete-A')));
    await tester.pump();
    expect(session.text, 'KEY=secret\nB=2\n');
    await tester.enterText(_fieldOf('tom-env-key-B'), 'C');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    expect(session.text, 'KEY=secret\nC=2\n');

    expect(editor.isActionEnabled(_save), isTrue);
    expect(editor.executeAction(_save), isTrue);
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pump();
    expect(session.dirty, isFalse);
  });
}
