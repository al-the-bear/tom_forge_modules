/// woneprp9 — document-stored scripting permissions.
///
/// The capability set of a script run stops being a hard-coded constant and
/// becomes **resolved data carried by the document**. This suite proves the
/// whole path: symmetric storage in both serializations, the open settings
/// registry that supplies the ceiling, the narrowing-only resolver, the single
/// write path, and the one key that is rejected rather than stored.
///
/// The load-bearing claim is negative — *a document can never grant a
/// capability* — so most of these tests are about what cannot happen. Two of
/// them check the source text rather than the behaviour, because "there is no
/// widening mode" is a property of the code's shape: a behavioural test can
/// only show that the widening path was not taken on the inputs it tried.
library;

import 'dart:io';

import 'package:test/test.dart';
import 'package:tom_kdbx_store/tom_kdbx_store.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';

import 'package:tom_webwork_export/tom_webwork_export.dart';

const idRoot = '7f3c9e21-1111-4a5b-8c6d-000000000001';
const idNote = '7f3c9e21-2222-4a5b-8c6d-000000000002';

final t0 = DateTime.utc(2026, 7, 28, 9, 0, 0);

WebworkDocument sampleDoc() {
  final doc = WebworkDocument(rootId: idRoot);
  doc.attachSection(
    WebworkSection(
      id: idRoot,
      headline: 'Programmable Handbook',
      type: WebworkSectionType.container,
      created: t0,
      children: [WebworkChild(ref: WebworkRef(sectionId: idNote))],
    ),
  );
  doc.attachSection(
    WebworkSection(
      id: idNote,
      headline: 'Note',
      type: WebworkSectionType.text,
      created: t0,
      content: {'text': 'A note.'},
    ),
  );
  return doc;
}

/// A document whose scripting preferences withhold `dcliBridges` for `full`.
WebworkDocument docWithPreferences() {
  final doc = sampleDoc();
  doc.updatePreferences('scripting', {
    'full': {'dcliBridges': false},
  });
  return doc;
}

Credentials get credentials => Credentials(ProtectedValue.fromString('pw'));

Directory tempDir(String name) =>
    Directory.systemTemp.createTempSync('woneprp9_$name');

void main() async {
  // ───────────────────────────────────────────────────────────────────────

  // ───────────────────────────────────────────────────────────────────────

  // ───────────────────────────────────────────────────────────────────────

  // ───────────────────────────────────────────────────────────────────────
  group('R4 the write path and the event', () {
    test('W9-25: the section indexes ignore the event', () {
      final doc = sampleDoc();
      final beforeToc = const WebworkTocVisitor().headlines(doc).length;
      final search = WebworkSearch()..addDocument('doc', doc);
      final beforeHits = search
          .query(const WebworkSearchQuery(text: 'note'))
          .length;

      final events = <WebworkChangeEvent>[];
      doc.changes.listen((e) {
        events.add(e);
        // An incremental index reacts only to section-scoped events; this is
        // the guard every such consumer applies.
        if (!e.isSectionScoped) return;
        fail('a preferences change reached a section index');
      });
      doc.updatePreferences('scripting', {
        'full': {'allowSave': false},
      });

      expect(events, hasLength(1));
      expect(const WebworkTocVisitor().headlines(doc).length, beforeToc);
      expect(
        search.query(const WebworkSearchQuery(text: 'note')).length,
        beforeHits,
      );
    });
  });

  // ───────────────────────────────────────────────────────────────────────

  // ───────────────────────────────────────────────────────────────────────

  // ───────────────────────────────────────────────────────────────────────
}
