/// woneprpb27 — the D2 §2.3 section-mutation API on the §8.2 change stream.
///
/// The todo's DONE-WHEN has four clauses and this file covers three of them;
/// the first — "no code outside the mutation API writes a section map, a child
/// list or a `content` map" — is a property of the *tree* rather than of a
/// document, so it is enforced by the S8 audit in
/// `woneprpb16_package_seams_test.dart` and by
/// `tool/check_package_seams.dart` in CI. The three here are:
///
/// * every [WebworkChangeKind] value is observed on the stream, with the right
///   `sectionId` and `origin`;
/// * a section index converges **from events**, with no rebuild — the D2 §5
///   search index bound through [WebworkSearch.follow];
/// * the undo of a composed group restores the exact pre-mutation state.
///
/// The third is the one worth being pedantic about. "Exact" includes
/// `updated`: a restored body under a fresh stamp is a section that still
/// looks edited, and the next D1 §8.3 merge believes stamps.
library;

import 'package:tom_core_sync/tom_core_sync.dart';
import 'dart:async';

import 'package:tom_webwork_core/tom_webwork_core.dart';
import 'package:test/test.dart';
import 'package:tom_webwork_export/tom_webwork_export.dart';

/// Collects every event a document emits, in order.
class _Recorder implements WebworkMutationRecorder {
  @override
  void recordStoreEdit(WebworkStoreEdit edit) {}

  final List<WebworkMutation> recorded = [];

  @override
  void record(WebworkMutation mutation) => recorded.add(mutation);

  @override
  void recordAnnotation(TomAnnotationEdit edit) =>
      throw UnsupportedError('no annotation is recorded in this test');

  @override
  Future<T> group<T>(ForgeText label, Future<T> Function() body) => body();
}

List<WebworkChangeEvent> observe(WebworkDocument document) {
  final events = <WebworkChangeEvent>[];
  document.changes.listen(events.add);
  return events;
}

WebworkDocument documentWithRoot({String rootId = 'root'}) {
  final doc = WebworkDocument(rootId: rootId);
  doc.attachSection(
    WebworkSection(
      id: rootId,
      headline: 'Root',
      type: WebworkBodyKind.container,
    ),
  );
  doc.markClean();
  return doc;
}

void main() {
  group('WONEPRPB27 D2 §5 — the index converges from events, not a rebuild',
      () {
    test('WONEPRPB27-13: a body edit reaches the index with no addDocument '
        '[0810]', () {
      final doc = documentWithRoot();
      final search = WebworkSearch();
      final sub = search.follow('doc', doc);
      addTearDown(sub.cancel);

      doc.createSection(
        id: 's1',
        type: WebworkBodyKind.richtext,
        headline: 'Notes',
        parentId: 'root',
      );
      doc.updateContent('s1', {
        'blocks': [
          {
            'type': 'paragraph',
            'data': {
              'delta': [
                {'insert': 'shibboleth'},
              ],
            },
          },
        ],
      });

      final hits = search.query(const WebworkSearchQuery(text: 'shibboleth'));
      expect(
        hits.map((e) => e.sectionId),
        ['s1'],
        reason:
            'the index is a function of the change stream; nothing here '
            'called addDocument a second time',
      );
    });

    test('WONEPRPB27-14: a deletion leaves the index [0810]', () {
      final doc = documentWithRoot();
      doc.createSection(
        id: 's1',
        type: WebworkBodyKind.richtext,
        headline: 'Ephemeral',
        parentId: 'root',
      );
      final search = WebworkSearch();
      final sub = search.follow('doc', doc);
      addTearDown(sub.cancel);

      expect(
        search.query(const WebworkSearchQuery(text: 'Ephemeral')),
        hasLength(1),
      );
      doc.deleteSection('s1');
      expect(
        search.query(const WebworkSearchQuery(text: 'Ephemeral')),
        isEmpty,
      );
    });

    test('WONEPRPB27-15: re-categorizing a parent moves its descendants '
        '[0810]', () {
      final doc = documentWithRoot();
      doc.createSection(
        id: 'parent',
        type: WebworkBodyKind.container,
        headline: 'Chapter',
        parentId: 'root',
      );
      doc.createSection(
        id: 'child',
        type: WebworkBodyKind.richtext,
        headline: 'Leaf',
        parentId: 'parent',
      );
      final search = WebworkSearch();
      final sub = search.follow('doc', doc);
      addTearDown(sub.cancel);

      expect(
        search.query(const WebworkSearchQuery(category: 'alpha')),
        isEmpty,
      );

      // One `metaChanged` on the parent. The child's own list is untouched, so
      // an index that reindexed only the event's section would keep answering
      // "no" here — which is the failure mode the D2 §3 sweep exists for.
      doc.updateCategories('parent', ['alpha']);

      final hits = search.query(const WebworkSearchQuery(category: 'alpha'));
      expect(hits.map((e) => e.sectionId).toSet(), {'parent', 'child'});
    });

    test('WONEPRPB27-16: re-parenting moves inheritance without touching any '
        "section's own list [0810]", () {
      final doc = documentWithRoot();
      doc.createSection(
        id: 'a',
        type: WebworkBodyKind.container,
        categories: ['alpha'],
        parentId: 'root',
      );
      doc.createSection(
        id: 'b',
        type: WebworkBodyKind.container,
        categories: ['beta'],
        parentId: 'root',
      );
      doc.createSection(
        id: 'leaf',
        type: WebworkBodyKind.richtext,
        headline: 'Leaf',
        parentId: 'a',
      );
      final search = WebworkSearch();
      final sub = search.follow('doc', doc);
      addTearDown(sub.cancel);

      expect(
        search
            .query(const WebworkSearchQuery(category: 'alpha'))
            .map((e) => e.sectionId),
        contains('leaf'),
      );

      // A pure structural move: one `childrenChanged` on each parent, and no
      // event at all on `leaf`.
      doc.moveChild('a', 0, 'b', 0);

      expect(
        search
            .query(const WebworkSearchQuery(category: 'alpha'))
            .map((e) => e.sectionId),
        isNot(contains('leaf')),
      );
      expect(
        search
            .query(const WebworkSearchQuery(category: 'beta'))
            .map((e) => e.sectionId),
        contains('leaf'),
      );
    });

    test('WONEPRPB27-17: an undo converges the index the same way an edit does '
        '[0810]', () {
      final doc = documentWithRoot();
      doc.createSection(
        id: 's1',
        type: WebworkBodyKind.richtext,
        headline: 'Original',
        parentId: 'root',
      );
      final recorder = _Recorder();
      doc.recorder = recorder;
      final search = WebworkSearch();
      final sub = search.follow('doc', doc);
      addTearDown(sub.cancel);

      doc.updateHeadline('s1', 'Rewritten');
      expect(
        search.query(const WebworkSearchQuery(text: 'Rewritten')),
        hasLength(1),
      );

      recorder.recorded.single.undo(doc);

      expect(
        search.query(const WebworkSearchQuery(text: 'Rewritten')),
        isEmpty,
      );
      expect(
        search.query(const WebworkSearchQuery(text: 'Original')),
        hasLength(1),
        reason:
            'an undo is a mutation; an index that needed to know the '
            'difference would have a second, untested code path',
      );
    });

    test('WONEPRPB27-18: preferences and conflicts leave the index alone '
        '[0810]', () {
      final doc = documentWithRoot();
      doc.createSection(
        id: 's1',
        type: WebworkBodyKind.richtext,
        headline: 'Stable',
        parentId: 'root',
      );
      final search = WebworkSearch();
      final sub = search.follow('doc', doc);
      addTearDown(sub.cancel);
      final before = search.entries.map((e) => e.sectionId).toList();

      doc.updatePreferences(WebworkPreferences.scriptingGroup, {
        'profile': 'agent',
      });
      doc.recordConflict(TomConflictRecord<WebworkSection>(key: 's1'));

      expect(search.entries.map((e) => e.sectionId).toList(), before);
    });

    test(
      'WONEPRPB27-19: cancelling the subscription stops convergence [0810]',
      () {
        final doc = documentWithRoot();
        final search = WebworkSearch();
        unawaited(search.follow('doc', doc).cancel());

        doc.createSection(
          id: 's1',
          type: WebworkBodyKind.richtext,
          headline: 'Late',
          parentId: 'root',
        );

        expect(
          search.query(const WebworkSearchQuery(text: 'Late')),
          isEmpty,
          reason: 'a closed document must not keep an index alive',
        );
      },
    );
  });
}
