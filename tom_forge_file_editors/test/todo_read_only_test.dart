/// Read-only by authorization: the todo-file editor takes no edit while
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
import 'package:tom_todo_ui/tom_todo_ui.dart' show TomTodoRow;

const _undo = StandardEditingActions.undoActionId;
const _redo = StandardEditingActions.redoActionId;
const _save = StandardEditingActions.saveActionId;

const _path = 'quest/todos.garden.todo.yaml';

const _saved = '''quest: garden
todos:
  - id: gx1_ajka-plant
    title: Plant the beds
    description: Tomatoes south.
    status: not-started
  - id: gx3_ajka-harvest
    title: Harvest
    description: In autumn.
    status: completed
    completed_date: "2026-10-01"
''';

final _edited = _saved.replaceFirst('Plant the beds', 'Plant the beds now');

Finder _tipped(Finder of, String tip) => find.ancestor(
  of: of,
  matching: find.byWidgetPredicate((w) => w is Tooltip && w.message == tip),
);

Finder _tipInside(String key, String tip) => find.descendant(
  of: find.byKey(Key(key)),
  matching: find.byWidgetPredicate((w) => w is Tooltip && w.message == tip),
);

Finder _titleOf(String id) => find.descendant(
  of: find.byWidgetPredicate((w) => w is TomTodoRow && w.item.id == id),
  matching: find.byType(TextField),
);

Finder _menuOf(String id) => find.descendant(
  of: find.byWidgetPredicate((w) => w is TomTodoRow && w.item.id == id),
  matching: find.byIcon(Icons.more_horiz),
);

/// Lets the session's file work and the validation finish.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump();
  }
}

Future<void> _keys(WidgetTester tester, LogicalKeyboardKey key) async {
  await tester.sendKeyDownEvent(LogicalKeyboardKey.control);
  await tester.sendKeyEvent(key);
  await tester.sendKeyUpEvent(LogicalKeyboardKey.control);
  await _settle(tester);
}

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
  testWidgets('FTE-RO-1: while authorizationReadOnly is set, editing a '
      'field, changing a status, adding, removing, archiving, moving, undo, '
      'redo and save leave the file as it is and the changing controls are '
      'greyed out as not permitted; filtering, the details, selecting and '
      'copying work, and editing works again once it is false', (tester) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String?;
        }
        if (call.method == 'Clipboard.getData') {
          return <String, Object?>{'text': 'PASTED'};
        }
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );

    final fs = TomMemoryFileSystem(
      root: Uri.directory('/work/'),
      seed: {'/work/$_path': _saved},
    );
    final session = ForgeFileSession(fileSystem: fs, path: _path);
    await tester.runAsync(session.load);
    addTearDown(session.dispose);
    final editor = ForgeTodoFileEditor(
      session: session,
      notifications: null,
      openTodo: (_, _) {},
    );
    addTearDown(editor.dispose);
    // An edit before the grade arrives: something to undo and to save.
    session.edit(_edited, 'Retitle');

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
    await _settle(tester);
    final tip = forgeNotPermittedTooltip();

    // What the editor reports.
    expect(editor.capabilities.isReadOnly, isTrue);
    expect(editor.stateSnapshot.isEditable, isFalse);
    expect(editor.stateSnapshot.canUndo, isFalse);
    for (final id in [_undo, _redo, _save]) {
      expect(editor.isActionEnabled(id), isFalse, reason: id);
      expect(editor.executeAction(id), isFalse, reason: id);
    }
    await _settle(tester);
    expect(session.text, _edited);
    expect(session.dirty, isTrue, reason: 'not saved');

    // A todo's title: read-only, not disabled (it can still be selected).
    final title = _under<TextField>(tester, _titleOf('gx1_ajka-plant'));
    expect(title.readOnly, isTrue);
    expect(title.enabled, isNot(false));
    await tester.enterText(_titleOf('gx1_ajka-plant'), 'Renamed');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.tapAt(const Offset(1390, 890));
    await _settle(tester);
    expect(session.text, _edited);

    // The status checkbox: greyed out as not permitted.
    const done = Key('todo-done-gx1_ajka-plant');
    expect(_under<Checkbox>(tester, find.byKey(done)).onChanged, isNull);
    expect(_tipped(find.byKey(done), tip), findsOneWidget);
    await tester.tap(find.byKey(done));
    await _settle(tester);
    expect(session.text, _edited);

    // Add todo: greyed out as not permitted.
    const add = Key('tom-todo-file-add');
    expect(
      _under<ButtonStyleButton>(tester, find.byKey(add)).onPressed,
      isNull,
    );
    expect(_tipped(find.byKey(add), tip), findsOneWidget);
    await tester.tap(find.byKey(add));
    await _settle(tester);
    expect(find.byKey(const Key('tom-todo-file-add-confirm')), findsNothing);

    // Moving: the handle greyed out, outside any drag listener.
    const handle = Key('todo-reorder-locked-gx1_ajka-plant');
    expect(_tipped(find.byKey(handle), tip), findsOneWidget);
    expect(find.byType(ReorderableDragStartListener), findsNothing);

    // The file's keys: read-only; scope and references greyed out.
    final quest = find.descendant(
      of: find.byKey(const Key('tom-todo-file-header-quest')),
      matching: find.byType(TextField),
    );
    expect(_under<TextField>(tester, quest).readOnly, isTrue);
    await tester.enterText(quest, 'other');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await _settle(tester);
    const scope = Key('tom-todo-file-header-more');
    expect(
      _under<ButtonStyleButton>(tester, find.byKey(scope)).onPressed,
      isNull,
    );
    expect(_tipped(find.byKey(scope), tip), findsOneWidget);
    expect(session.text, _edited);

    // The row menu: archiving (a completed todo) and deleting (an open one)
    // not permitted, the details read-only.
    for (final (id, kind) in [
      ('gx3_ajka-harvest', 'archive'),
      ('gx1_ajka-plant', 'delete'),
    ]) {
      await tester.tap(_menuOf(id));
      await tester.pumpAndSettle();
      final key = 'tom-todo-$kind';
      expect(
        _under<PopupMenuItem<void>>(tester, find.byKey(Key(key))).enabled,
        isFalse,
        reason: key,
      );
      expect(_tipInside(key, tip), findsOneWidget, reason: key);
      await tester.tap(find.byKey(Key(key)), warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(find.byKey(Key('tom-todo-file-confirm-$kind')), findsNothing);
      if (find.byKey(Key(key)).evaluate().isNotEmpty) {
        await tester.tapAt(const Offset(1390, 890));
        await tester.pumpAndSettle();
      }
    }
    await tester.tap(_menuOf('gx1_ajka-plant'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('tom-todo-details')));
    await tester.pumpAndSettle();
    final detailsTitle = find.byKey(const Key('tom-todo-details-title'));
    expect(_under<TextField>(tester, detailsTitle).readOnly, isTrue);
    expect(
      _under<DropdownMenu<Object?>>(
        tester,
        find.byKey(const Key('tom-todo-details-status')),
      ).enabled,
      isFalse,
    );
    expect(find.byKey(const Key('tom-todo-details-save')), findsNothing);
    await tester.enterText(detailsTitle, 'Changed in the details');
    expect(find.text('Close'), findsOneWidget);
    await tester.tap(find.byKey(const Key('tom-todo-details-cancel')));
    await tester.pumpAndSettle();
    await _settle(tester);
    expect(find.byKey(const Key('tom-todo-details-title')), findsNothing);
    expect(session.text, _edited);

    // Filtering works.
    await tester.enterText(
      find.byKey(const Key('tom-todo-file-search')),
      'harvest',
    );
    await tester.pump();
    expect(_titleOf('gx1_ajka-plant'), findsNothing);
    expect(_titleOf('gx3_ajka-harvest'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('tom-todo-file-search')), '');
    await tester.pump();
    expect(_titleOf('gx1_ajka-plant'), findsOneWidget);

    // The source: selected and copied; typing, paste and the undo key
    // change nothing.
    await tester.tap(find.text('Source'));
    await _settle(tester);
    final source = find.byKey(const Key('tom-text-source'));
    expect(_under<TextField>(tester, source).readOnly, isTrue);
    await tester.tap(source);
    await tester.pump();
    await _keys(tester, LogicalKeyboardKey.keyA);
    await _keys(tester, LogicalKeyboardKey.keyC);
    expect(copied, _edited);
    await _keys(tester, LogicalKeyboardKey.keyV);
    await _keys(tester, LogicalKeyboardKey.keyZ);
    await tester.enterText(source, 'x');
    await _settle(tester);
    expect(session.text, _edited);

    // Editable again.
    editor.authorizationReadOnly.value = false;
    await _settle(tester);
    expect(editor.capabilities.isReadOnly, isFalse);
    expect(editor.stateSnapshot.isEditable, isTrue);
    expect(_under<TextField>(tester, source).readOnly, isFalse);
    expect(editor.executeAction(_undo), isTrue);
    await _settle(tester);
    expect(session.text, _saved);
    expect(editor.executeAction(_redo), isTrue);
    await _settle(tester);
    expect(session.text, _edited);

    await tester.tap(find.text('List'));
    await _settle(tester);
    expect(_tipped(find.byKey(done), tip), findsNothing);
    expect(find.byType(ReorderableDragStartListener), findsWidgets);
    await tester.tap(find.byKey(done));
    await _settle(tester);
    expect(
      session.text,
      contains(
        'status: completed\n    completed_date: '
        '"20',
      ),
    );
    expect(
      session.text.split('status: completed').length,
      3,
      reason: 'both todos completed now',
    );
    await tester.enterText(_titleOf('gx3_ajka-harvest'), 'Harvest it');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await _settle(tester);
    expect(session.text, contains('title: Harvest it'));

    expect(editor.isActionEnabled(_save), isTrue);
    expect(editor.executeAction(_save), isTrue);
    await _settle(tester);
    expect(session.dirty, isFalse);
  });
}
