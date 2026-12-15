/// webwork 05a_woneb2 — the D2 §2.3 item operations through the D32 DOM.
///
/// The DOM is a façade over the mutation API (D2 §2.3): each item operation is
/// one command, applied by the operation of `WebworkItemOperations`, and so
/// one undo step. A scoped handle (D35 §4) answers an item inside a section it
/// hides as an unknown id. A child of a list that is a light item says so
/// rather than reading as a broken reference.
@Timeout(Duration(minutes: 6))
library;

import 'package:test/test.dart';
import 'package:tom_todo_model/tom_todo_model.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';
import 'package:tom_webwork_scripts/d4rt.dart';
import 'package:tom_webwork_scripts/tom_webwork_scripts.dart';

const idRoot = 'b4000000-0000-4000-8000-000000000001';
const idList = 'b4000000-0000-4000-8000-000000000002';
const idJournal = 'b4000000-0000-4000-8000-000000000003';
const idLogin = 'b4000000-0000-4000-8000-000000000004';

WebworkDocument fixture() => WebworkDocument(rootId: idRoot)
  ..attachSection(
    WebworkSection(
      id: idRoot,
      headline: 'Root',
      type: WebworkBodyKind.container,
      children: const [
        WebworkChild(ref: WebworkRef.section(idList)),
        WebworkChild(ref: WebworkRef.section(idJournal)),
        WebworkChild(ref: WebworkRef.section(idLogin)),
      ],
    ),
  )
  ..attachSection(
    WebworkSection(
      id: idList,
      headline: 'Errands',
      type: WebworkBodyKind.list,
      children: [
        ...webworkInlineItems([
          TomItem(id: 'a', headline: 'Stamps', description: 'From the post'),
        ]),
        const WebworkChild(ref: WebworkRef.section(idJournal)),
      ],
    ),
  )
  ..attachSection(
    WebworkSection(
      id: idJournal,
      headline: 'Diary',
      type: WebworkBodyKind.journal,
    ),
  )
  ..attachSection(
    WebworkSection(
      id: idLogin,
      headline: 'Bank',
      type: WebworkBodyKind.password,
    ),
  )
  ..markClean();

void main() {
  group('the document handle', () {
    test(
      'WONEBF2-D1: each item operation is one command and one undo step',
      () async {
        final d = fixture();
        final history = WebworkUndoStack(d);
        addTearDown(history.dispose);
        final handle = WebworkDom(d, WebworkLocalDomSink(d)).currentDocument;

        final id = handle.createItem(idList, index: 1, headline: 'Milk');
        handle.addItemType(id, 'reminder');
        handle.addExtension(id, 'people', {
          'people': {
            'to': [
              {'address': 'ann@example.org'},
            ],
          },
        });
        handle.addMembership(id, idJournal, order: '2026-12-15');
        handle.updateMembershipOrder(id, idJournal, '2026-12-16');
        expect(handle.item(id)!.memberships.single.order, '2026-12-16');
        handle.removeMembership(id, idJournal);
        handle.removeExtension(id, 'people');
        handle.removeItemType(id, 'reminder');
        handle.growItem(id);
        expect(d.sections[id]!.type, WebworkBodyKind.md);
        handle.shrinkItem(id);
        handle.deleteItem(id);
        expect(d.item(id), isNull);
        expect(history.undoCount, 11, reason: 'one step per operation');
        for (var i = 0; i < 11; i++) {
          await history.undo();
        }
        expect(d.item(id), isNull);
        await history.redo();
        expect(d.item(id)!.headline, 'Milk');
      },
    );

    test('WONEBF2-D2: a child of a list says whether it is a light item, and '
        'hands out the item', () {
      final d = fixture();
      final children = WebworkDom(
        d,
        WebworkLocalDomSink(d),
      ).currentDocument.require(idList).children;
      expect(children[0].isInline, isTrue);
      expect(children[0].item!.headline, 'Stamps');
      expect(children[0].target, isNull);
      expect(children[1].isInline, isFalse);
      expect(children[1].item, isNull);
      expect(children[1].target!.id, idJournal);
    });

    test('WONEBF2-D3: a scoped handle answers an item in a hidden section as '
        'an unknown id, and refuses to write it', () {
      final d = fixture();
      final scoped = WebworkScopedDom(
        d,
        WebworkLocalDomSink(d),
      ).currentDocument;
      expect(scoped.item(idLogin), isNull);
      expect(scoped.item('a')!.headline, 'Stamps');
      for (final write in <void Function()>[
        () => scoped.addItemType(idLogin, 'todo'),
        () => scoped.deleteItem(idLogin),
        () => scoped.createItem(idLogin),
      ]) {
        expect(
          write,
          throwsA(
            isA<WebworkDomException>().having(
              (e) => e.message,
              'message',
              contains('No item'),
            ),
          ),
        );
      }
    });
  });

  group('inside a script run', () {
    late WebworkD4rtScriptHost host;
    setUp(() => host = WebworkD4rtScriptHost());
    tearDown(() => host.dispose());

    test('WONEBF2-D4: a script reaches the item operations and the inline '
        'children through the bridges; the run is one undo step', () async {
      final d = fixture();
      final history = WebworkUndoStack(d);
      addTearDown(history.dispose);
      final result = await host.run(
        WebworkScriptRun(
          document: d,
          documentLocator: 'notes.webwork',
          source: WebworkScriptSource(
            source:
                '''
import 'package:webwork/webwork.dart';

List<Object?> main() {
  final id = document.createItem('$idList', id: 'n', headline: 'Milk');
  document.addItemType(id, 'reminder');
  document.addMembership(id, '$idJournal', order: '1');
  final first = document.require('$idList').children[0];
  return [
    first.isInline,
    first.item.headline,
    document.item(id).itemTypes,
    document.item(id).memberships.length,
  ];
}
''',
          ),
          profile: ScriptProfile.full,
        ),
      );
      expect(result.error?.message, isNull);
      expect(result.value, [
        true,
        'Stamps',
        ['reminder'],
        1,
      ]);
      expect(d.item('n')!.memberships.single.ref, '#$idJournal');
      expect(history.undoCount, 1);
      await history.undo();
      expect(d.item('n'), isNull);
    });
  });
}
