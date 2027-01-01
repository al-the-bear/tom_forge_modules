/// webwork 05a_woneb13 — the item index (D2 §6a) over a document, a todo
/// file and a folder's sidecar together; the board's item cards and smart
/// lists through it; convergence; the write-through by store.
library;

import 'package:test/test.dart';
import 'package:tom_board/tom_board.dart';
import 'package:tom_query/tom_query.dart';
import 'package:tom_todo_model/tom_todo_model.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';


const _idRoot = '00000000-0000-4000-8000-000000000001';
const _idTodos = '11111111-1111-4111-8111-111111111111';
const _idJournal = '22222222-2222-4222-8222-222222222222';
const _idBoard = '33333333-3333-4333-8333-333333333333';
const _idText = '44444444-4444-4444-8444-444444444444';
const _idSmart = '55555555-5555-4555-8555-555555555555';

const String _todoFile = '''# Garden todos
quest: garden
todos:
  - id: gx1_ajka-plant
    title: Plant the beds
    status: in-progress
    priority: high
''';

final class _MemoryStore extends TomAnnotationStoreBase {
  _MemoryStore(this.scope);

  @override
  final TomAnnotationScope scope;

  @override
  Future<void> loadAll() async {}

  @override
  Future<void> persist(Set<String> sections) async {}

  @override
  Future<void> retireSource() async {}
}

WebworkDocument _document() {
  final d = WebworkDocument(rootId: _idRoot)
    ..attachSection(
      WebworkSection(
        id: _idRoot,
        headline: 'Root',
        type: WebworkBodyKind.container,
      ),
    );
  final sections = [
    WebworkSection(
      id: _idTodos,
      headline: 'Errands',
      type: WebworkBodyKind.list,
      children: webworkInlineItems([
        {
          'id': 'b1',
          'title': 'Buy stamps',
          'status': 'in-progress',
          'memberships': [
            {r'$ref': '#$_idJournal'},
          ],
        },
        {'id': 'b2', 'title': 'Post the letter', 'status': 'not-started'},
      ]),
    ),
    WebworkSection(
      id: _idJournal,
      headline: 'Journal',
      type: WebworkBodyKind.journal,
      children: webworkInlineItems([
        // A journal entry that is not a todo is no entry of the index.
        {'id': 'j1', 'title': 'Monday', 'item_types': <String>[]},
        {'id': 'j2', 'title': 'Call the plumber', 'status': 'in-progress'},
      ]),
    ),
    WebworkSection(
      id: _idText,
      headline: 'Notes',
      type: WebworkBodyKind.richtext,
    ),
    WebworkSection(
      id: _idBoard,
      headline: 'Board',
      type: WebworkBodyKind.kanban,
      content: {
        'columns': [
          {
            'name': 'Doing',
            'match': {'status': 'in-progress'},
          },
        ],
      },
    ),
    WebworkSection(
      id: _idSmart,
      headline: 'Urgent',
      type: WebworkBodyKind.smartlist,
      content: {
        'match': {'status': 'in-progress'},
        'filters': {
          'stores': ['section', 'collaboration'],
        },
        'sort': 'headline',
      },
    ),
  ];
  for (final s in sections) {
    d
      ..attachSection(s)
      ..insertChild(_idRoot, null, WebworkRef(sectionId: s.id));
  }
  return d;
}

Future<_MemoryStore> _sidecar() async {
  final store = _MemoryStore(
    const TomAnnotationScope(names: webworkCollaborationNames, '/docs'),
  );
  await store.load();
  await store.addTodo(
    _idText,
    TomAnnotatedTodo(
      item: TomItem(
        id: 'a1',
        headline: 'Review the notes',
        status: TomTodoStatus.inProgress,
        created: DateTime.utc(2026, 12, 1),
        author: 'ann',
      ),
    ),
  );
  return store;
}

Future<(WebworkDocument, _MemoryStore, TomTodoFileStore, WebworkItemIndex)>
_fixture() async {
  final document = _document();
  final sidecar = await _sidecar();
  final file = TomTodoFileStore(
    storeId: 'garden.todo.yaml',
    text: TomMemoryTodoFileText(_todoFile),
  );
  final index = await WebworkItemIndex.load(
    sections: document.sections.values.toList(),
    annotations: sidecar,
    stores: [WebworkIndexedStore(file, WebworkIndexSource.todoFile)],
    author: 'bob',
    clock: () => DateTime.utc(2026, 12, 16, 9),
  );
  addTearDown(index.dispose);
  addTearDown(file.dispose);
  return (document, sidecar, file, index);
}

void main() {
  group('the index over three stores', () {
    test('WONEBF13-1: one entry per todo of the document, the sidecar and the '
        'todo file, each with its owner and origin', () async {
      final (_, _, _, index) = await _fixture();
      expect(
        [for (final e in index.entries) (e.id, e.ownerId, e.origin)],
        [
          ('b1', _idTodos, WebworkIndexSource.section),
          ('b2', _idTodos, WebworkIndexSource.section),
          ('j2', _idJournal, WebworkIndexSource.section),
          ('a1', _idText, WebworkIndexSource.collaboration),
          ('gx1_ajka-plant', 'garden.todo.yaml', WebworkIndexSource.todoFile),
        ],
      );
    });

    test('WONEBF13-2: `type` is the item types in context — a todo that is a '
        'member of a journal is also a journal entry', () async {
      final (_, _, _, index) = await _fixture();
      expect(
        index.valueOf(index.byId('b1')!, 'type'),
        containsAll(['todo', 'journal-entry']),
      );
      expect(index.valueOf(index.byId('b2')!, 'type'), ['todo']);
      final doing = index.query(
        const TomPropertyQuery([
          TomQueryTerm('status', TomAnyOf(['in-progress'])),
        ]),
      );
      expect(
        [for (final e in doing) e.id],
        ['b1', 'j2', 'a1', 'gx1_ajka-plant'],
      );
    });
  });

  group('the boards and smart lists ask it', () {
    test('WONEBF13-3: a board column shows the index\'s item cards — the '
        'document\'s todos and the sidecar\'s', () async {
      final (document, sidecar, _, _) = await _fixture();
      final projection = webworkBoardProjection(
        document: document,
        boardSection: document.sections[_idBoard]!,
        annotations: sidecar,
      );
      expect([
        for (final card in projection.columns.single.cards)
          if (card.kind == BoardCardKind.item) card.item!.id,
      ], unorderedEquals(['b1', 'j2', 'a1']));
    });

    test('WONEBF13-4: a smart list selects by its condition and filters and '
        'sorts by its key; printed, it lists the document\'s items', () async {
      final (document, _, _, index) = await _fixture();
      final smart = document.sections[_idSmart]!;
      expect(
        [for (final e in webworkSmartListItems(index, smart)) e.id],
        ['b1', 'j2', 'a1'],
        reason: 'the todo file is filtered out by `stores`; sorted by headline',
      );
      final printed = webworkProjectSmartList(
        WebworkProjectionContext(section: smart, document: document),
      ).whereType<WebworkListItemBlock>().map((b) => b.text);
      expect(printed, hasLength(2));
      expect(printed.first, startsWith('Buy stamps'));
      expect(printed.join(), isNot(contains('Post the letter')));
    });
  });

  group('staying current', () {
    test(
      'WONEBF13-5: an edit converges — the document through its D2 §8.2 '
      'event, the sidecar on refresh, the todo file through its watch',
      () async {
        final (document, sidecar, file, index) = await _fixture();
        var moved = 0;
        index.changes.listen((_) => moved++);
        final sub = document.changes.listen(
          (event) => index.applyEvent(event, document),
        );
        addTearDown(sub.cancel);

        final list = document.sections[_idTodos]!;
        webworkWriteChildren(list, [
          ...list.children,
          ...webworkInlineItems([
            {'id': 'b3', 'title': 'New errand'},
          ]),
        ]);
        expect(index.byId('b3')?.ownerId, _idTodos);

        await sidecar.removeTodo(_idText, 'a1');
        expect(index.byId('a1'), isNotNull);
        index.refreshAnnotations();
        expect(index.byId('a1'), isNull);

        await file.write(
          (await file.read('gx1_ajka-plant'))!.item..headline = 'Plant tulips',
        );
        await Future<void>.delayed(Duration.zero);
        expect(index.byId('gx1_ajka-plant')!.payload.headline, 'Plant tulips');
        expect(moved, 1);
      },
    );
  });

  group('the write-through goes to the item\'s store', () {
    test('WONEBF13-6: a document todo through its section, undone by its '
        'inverse', () async {
      final (document, _, _, index) = await _fixture();
      final edit = await index.setStatus(
        'b2',
        TomTodoStatus.completed,
        on: DateTime.utc(2026, 12, 16),
      );
      expect(edit, isA<WebworkSectionTodoEdit>());
      final b2 = document.sections[_idTodos]!.children
          .firstWhere((c) => c.isInline && c.item!.id == 'b2')
          .item!;
      expect(b2.status, TomTodoStatus.completed);
      await edit!.undo();
      expect(
        document.sections[_idTodos]!.children
            .firstWhere((c) => c.isInline && c.item!.id == 'b2')
            .item!
            .status,
        TomTodoStatus.notStarted,
      );
    });

    test('WONEBF13-7: a collaboration todo through the sidecar store, stamped '
        'with the index\'s author', () async {
      final (_, sidecar, _, index) = await _fixture();
      final edit = await index.setStatus(
        'a1',
        TomTodoStatus.completed,
        on: DateTime.utc(2026, 12, 16),
      );
      expect(edit, isA<WebworkCollaborationTodoEdit>());
      final stored = sidecar.annotationsFor(_idText).todos.single.item;
      expect(stored.status, TomTodoStatus.completed);
      expect(stored.editedBy, 'bob');
      expect(stored.author, 'ann');
    });

    test('WONEBF13-8: a todo-file todo through its store; its undo writes the '
        'item back; a write that changes nothing is none', () async {
      final (_, _, file, index) = await _fixture();
      final edit = await index.apply(
        'gx1_ajka-plant',
        (draft) => draft.headline = 'Plant roses',
        label: const ForgeText.literal('Rename'),
      );
      expect(edit, isA<WebworkStoreTodoEdit>());
      expect((await file.read('gx1_ajka-plant'))!.item.headline, 'Plant roses');
      await edit!.undo();
      expect(
        (await file.read('gx1_ajka-plant'))!.item.headline,
        'Plant the beds',
      );
      expect(
        await index.apply(
          'gx1_ajka-plant',
          (_) {},
          label: const ForgeText.literal('Nothing'),
        ),
        isNull,
      );
    });
  });
}
