/// webwork 05a_woneb3 — the document and the folder sidecar as item stores
/// (D2 §2.4).
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:tom_core_storage/tom_core_storage.dart';
import 'package:tom_todo_model/tom_todo_model.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';
import 'package:tom_webwork_documents/tom_webwork_documents.dart';

const idRoot = 'b5000000-0000-4000-8000-000000000001';
const idList = 'b5000000-0000-4000-8000-000000000002';
const idNote = 'b5000000-0000-4000-8000-000000000003';

WebworkDocument fixture() => WebworkDocument(rootId: idRoot)
  ..attachSection(
    WebworkSection(
      id: idRoot,
      headline: 'Root',
      type: WebworkBodyKind.container,
      children: const [
        WebworkChild(ref: WebworkRef.section(idList)),
        WebworkChild(ref: WebworkRef.section(idNote)),
      ],
    ),
  )
  ..attachSection(
    WebworkSection(
      id: idList,
      headline: 'Errands',
      type: WebworkBodyKind.list,
      children: webworkInlineItems([TomItem(id: 'a', headline: 'Stamps')]),
    ),
  )
  ..attachSection(
    WebworkSection(
      id: idNote,
      headline: 'Note',
      type: WebworkBodyKind.md,
      content: WebworkTextBody.of('Hello\n'),
    ),
  )
  ..markClean();

Future<void> settle() => Future<void>.delayed(Duration.zero);

void main() {
  group('WebworkDocumentItemStore', () {
    test('WONEBF3-D1: reads every item with its home container, holding '
        'every field', () async {
      final store = WebworkDocumentItemStore(
        fixture(),
        storeId: 'notes.webwork',
      );
      addTearDown(store.dispose);
      expect(store.heldFields, TomFieldSet.all);
      expect(await store.readAll().map((i) => i.id).toList(), [
        idRoot,
        idList,
        'a',
        idNote,
      ]);
      expect((await store.read('a'))!.home.container, idList);
      expect((await store.read(idNote))!.home.container, idRoot);
      expect((await store.read(idRoot))!.home.container, isNull);
      expect((await store.read(idNote))!.item.body, 'Hello\n');
      expect(await store.read('nope'), isNull);
    });

    test('WONEBF3-D2: a write is an undoable edit of the document — in '
        'place for a held item, into its container for a new one', () async {
      final d = fixture();
      final history = WebworkUndoStack(d);
      addTearDown(history.dispose);
      final store = WebworkDocumentItemStore(d, storeId: 'notes.webwork');
      addTearDown(store.dispose);

      await store.write(
        TomItem(
          id: 'a',
          headline: 'Stamps x10',
          priority: TomTodoPriority.high,
        ),
      );
      expect(d.item('a')!.priority, TomTodoPriority.high);
      final note = (await store.read(idNote))!.item..headline = 'Note (edited)';
      await store.write(note);
      expect(d.sections[idNote]!.headline, 'Note (edited)');
      await store.write(
        TomItem(id: 'b', headline: 'Bread'),
        container: idList,
      );
      expect((await store.read('b'))!.home.container, idList);
      expect(d.dirty, isTrue);
      expect(history.undoCount, 3);
      await history.undo();
      expect(d.item('b'), isNull);
      await history.undo();
      expect(d.sections[idNote]!.headline, 'Note');
    });

    test('WONEBF3-D3: delete removes an item; watch reports every change '
        'once, whatever made it', () async {
      final d = fixture();
      final store = WebworkDocumentItemStore(d, storeId: 'notes.webwork');
      addTearDown(store.dispose);
      final seen = <String>[];
      store.watch().listen((c) => seen.add('${c.kind.name} ${c.id}'));
      await store.write(
        TomItem(id: 'b', headline: 'Bread'),
        container: idList,
      );
      d.updateHeadline(idNote, 'Renamed outside the store');
      expect(await store.delete('a'), isTrue);
      expect(await store.delete('a'), isFalse);
      await settle();
      expect(seen, [
        // In document order within one change: the list holds its new item.
        'changed $idList',
        'added b',
        'changed $idNote',
        'changed $idList',
        'removed a',
      ]);
    });

    test(
      'WONEBF3-D4: a read-only document store refuses every write',
      () async {
        final store = WebworkDocumentItemStore(
          fixture(),
          storeId: 'notes.webwork',
          readOnly: true,
        );
        addTearDown(store.dispose);
        await expectLater(
          store.write(TomItem(id: 'x', headline: 'X')),
          throwsA(isA<TomStoreReadOnlyException>()),
        );
        await expectLater(
          store.delete('a'),
          throwsA(isA<TomStoreReadOnlyException>()),
        );
      },
    );

    test('WONEBF3-D5: a move between the document and a generic store keeps '
        'the id and empties the source', () async {
      final d = fixture();
      final store = WebworkDocumentItemStore(d, storeId: 'notes.webwork');
      addTearDown(store.dispose);
      final scratch = TomInMemoryMailStore(storeId: 'mail');
      await TomItemMove(source: store, target: scratch, id: 'a').run();
      expect(d.item('a'), isNull);
      expect((await scratch.read('a'))!.item.headline, 'Stamps');
    });
  });

  group('WebworkSidecarItemStore', () {
    late TomSidecarAnnotationStore annotations;
    late List<TomAnnotationEdit> edits;
    late WebworkSidecarItemStore store;
    final now = DateTime.utc(2026, 12, 15, 9);

    setUp(() async {
      annotations = TomSidecarAnnotationStore(
        medium: TomMemoryBundleMedium(),
        scope: const TomAnnotationScope(
          names: webworkCollaborationNames,
          'memory://folder',
        ),
      );
      await annotations.load();
      edits = [];
      store = WebworkSidecarItemStore(
        annotations,
        author: 'ann',
        clock: () => now,
        onEdit: edits.add,
      );
    });
    tearDown(() => annotations.dispose());

    test('WONEBF3-S1: a new todo goes into its section\'s bucket, its '
        'envelope stamped; the item carries the provenance', () async {
      final stored = await store.write(
        TomItem(id: 't1', headline: 'Review the intro'),
        container: idNote,
      );
      expect(
        stored.home,
        const TomItemHome(store: 'memory://folder', container: idNote),
      );
      expect(stored.item.author, 'ann');
      expect(stored.item.created, now);
      expect(
        annotations.annotationsFor(idNote).todos.single.todo.headline,
        'Review the intro',
      );
      expect(edits.single, isA<TomTodoAnnotationEdit>());
      await expectLater(
        store.write(TomItem(id: 't2', headline: 'No anchor')),
        throwsArgumentError,
      );
    });

    test('WONEBF3-S2: an edit stays in its bucket and records the editor; '
        'its edit reverses it', () async {
      await store.write(
        TomItem(id: 't1', headline: 'Draft'),
        container: idNote,
      );
      final current = (await store.read('t1'))!.item..headline = 'Final';
      final stored = await store.write(current);
      expect(stored.home.container, idNote);
      expect(stored.item.headline, 'Final');
      expect(stored.item.editedBy, 'ann');
      expect(edits, hasLength(2));
      await edits.last.undo();
      expect((await store.read('t1'))!.item.headline, 'Draft');
    });

    test('WONEBF3-S3: readAll lists every bucket\'s todos, delete removes '
        'one, watch reports them by id', () async {
      final seen = <String>[];
      store.watch().listen((c) => seen.add('${c.kind.name} ${c.id}'));
      await store.write(
        TomItem(id: 't1', headline: 'One'),
        container: idNote,
      );
      await store.write(
        TomItem(id: 't2', headline: 'Two'),
        container: idList,
      );
      expect(
        await store.readAll().map((i) => i.id).toList(),
        unorderedEquals(['t1', 't2']),
      );
      expect(await store.delete('t1'), isTrue);
      expect(await store.delete('t1'), isFalse);
      await settle();
      expect(seen, ['added t1', 'added t2', 'removed t1']);
      expect(store.heldFields, TomFieldSet.base);
    });
  });
}
