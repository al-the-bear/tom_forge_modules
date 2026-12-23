/// woneqr38 — D4 §4.4 Save as, the core half: D1 §9 conversion.
///
/// What these pin:
///
/// - a → b → a keeps every UUID and every fragment byte — directory ↔ ZIP as
///   a byte-for-byte repackaging of the stored container (manifest and
///   `.history/` too), and directory → KDBX → directory through the codecs;
/// - a model with unsaved changes is saved over the stored copy, so the
///   source's history is carried and only changed sections are rewritten;
/// - KDBX → bundle strips every password section, records the D1 §9.3
///   warnings, and — once the model is brought level — drops them from it as
///   part of the one Save-as history entry;
/// - a KDBX target is written with the key registered for it (P8);
/// - the document's own relative locators are re-relativized for a move, and
///   another open document's references follow the converted document as one
///   undo group;
/// - the refusals: same locator, an occupied target, a format nobody codes;
/// - `runProvisionalGroup`, the model primitive the Save as runs in.
library;

import 'dart:convert';
import 'package:test/test.dart';
import 'package:tom_core_storage/tom_core_storage.dart';
import 'package:tom_crypto/protected_value.dart';
import 'package:tom_kdbx_store/tom_kdbx_store.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';
import 'package:tom_webwork_core/tom_webwork_kdbx.dart';
import 'package:tom_core_storage/testing.dart';
import 'package:tom_webwork_structure/tom_webwork_structure.dart';

import 'support/texts.dart';

const idRoot = '38000000-0000-4000-8000-000000000001';
const idIntro = '38000000-0000-4000-8000-000000000002';
const idNotes = '38000000-0000-4000-8000-000000000003';
const idPw = '38000000-0000-4000-8000-000000000004';
const idOther = '38000000-0000-4000-8000-0000000000a1';
const idOtherText = '38000000-0000-4000-8000-0000000000a2';
const idRemote = '38000000-0000-4000-8000-0000000000b1';

final t0 = DateTime.utc(2026, 10, 3, 9);

WebworkSection container(
  String id,
  String headline, {
  List<WebworkChild> children = const [],
}) => WebworkSection(
  id: id,
  headline: headline,
  type: WebworkBodyKind.container,
  created: t0,
  updated: t0,
  children: children,
);

WebworkSection text(String id, String headline, {String? embed}) =>
    WebworkSection(
      id: id,
      headline: headline,
      type: WebworkBodyKind.richtext,
      created: t0,
      updated: t0,
      content: {
        'format': webworkDocFormat,
        'blocks': [
          {
            'id': 'p-$id',
            'type': 'paragraph',
            'data': {
              'delta': [
                {'insert': headline},
              ],
            },
          },
          if (embed != null)
            {
              'id': 'e-$id',
              'type': webworkEmbedBlockType,
              'data': {webworkEmbedRefKey: embed},
            },
        ],
      },
    );

WebworkChild slot(String ref) => WebworkChild(ref: WebworkRef.parse(ref));

WebworkDocument seed({bool withPassword = false, String? externalRef}) =>
    WebworkDocument.of(
      rootId: idRoot,
      sections: [
        container(
          idRoot,
          'Handbook',
          children: [
            slot('#$idIntro'),
            slot('#$idNotes'),
            if (withPassword) slot('#$idPw'),
            if (externalRef != null) slot(externalRef),
          ],
        ),
        text(idIntro, 'Intro'),
        text(idNotes, 'Notes'),
        if (withPassword)
          WebworkSection(
            id: idPw,
            headline: 'Server root',
            type: WebworkBodyKind.password,
            created: t0,
            updated: t0,
            content: {
              'username': 'root',
              'password': TomProtectedValue.of('hunter2'),
            },
          ),
      ],
    );

/// Every member of [locator]'s stored bundle as text.
Map<String, String> filesOf(TomMemoryRemote remote, String locator) {
  final snapshot = remote.snapshot(locator);
  final single = snapshot[TomChangeset.containerPath];
  final files = single == null
      ? snapshot
      : TomMemoryBundleMedium.fromZip(single).files;
  return {for (final e in files.entries) e.key: utf8.decode(e.value)};
}

/// The section fragments alone — what D1 §9.5's "every fragment byte" is.
Map<String, String> fragmentsOf(TomMemoryRemote remote, String locator) => {
  for (final e in filesOf(remote, locator).entries)
    if (!e.key.startsWith('.history/') && e.key != 'webwork.yaml')
      e.key: e.value,
};

class Harness {
  final remote = TomMemoryRemote();
  late final storage = TomMemoryStorage(remote);
  final keys = TomKdbxKeyProvider();
  late final store = WebworkDocumentStore(
    backends: [storage],
    codecs: [
      const WebworkBundleDocumentCodec(),
      WebworkKdbxDocumentCodec(keys: keys),
    ],
  );

  Future<WebworkOpenDocument> created(
    String locator,
    WebworkDocument doc,
  ) async {
    await store.create(locator, doc, now: t0);
    return store.open(locator);
  }

  /// Converts and brings the model level, as the shell does.
  Future<WebworkConversionResult> convert(
    WebworkOpenDocument source,
    String target,
  ) async {
    final result = await store.convert(source, target, now: t0);
    webworkConcludeConversion(result);
    return result;
  }
}

void main() {
  group('WONEQR38 locators', () {
    test('WONEQR38-7: a move re-relativizes the document\'s own locators', () {
      final doc = WebworkDocument.of(
        rootId: idRoot,
        sections: [
          container(
            idRoot,
            'Root',
            children: [
              slot('lib/other.webwork#$idOther'),
              slot('/abs/elsewhere.webwork#$idOther'),
              slot('handbook.webwork#$idIntro'),
              slot('github:o/r/x.webwork#$idRemote'),
              slot('#$idIntro'),
            ],
          ),
          text(idIntro, 'Intro', embed: 'lib/other.webwork#$idOtherText'),
        ],
      );
      final changed = webworkRelocateReferences(
        doc,
        from: '/w/handbook.webwork',
        to: '/w/archive/handbook.webwork.zip',
      );
      expect(changed, {idRoot, idIntro});
      expect(
        [for (final c in doc.root.children) c.ref.encode()],
        [
          '../lib/other.webwork#$idOther',
          '/abs/elsewhere.webwork#$idOther',
          // A locator naming the document itself names where it now is.
          'handbook.webwork.zip#$idIntro',
          // Another backend: left as written (D3 §2.2).
          'github:o/r/x.webwork#$idRemote',
          // Internal: never touched (D1 §9.1).
          '#$idIntro',
        ],
      );
      expect(
        webworkBodyRefs(doc.sections[idIntro]!).single.encode(),
        '../lib/other.webwork#$idOtherText',
      );

      // A conversion in place changes nothing.
      expect(
        webworkRelocateReferences(
          doc,
          from: '/w/a.webwork',
          to: '/w/a.webwork.zip',
        ),
        isEmpty,
      );
    });

    test('WONEQR38-8: another open document follows the converted one, as one '
        'undo group', () async {
      final other = WebworkDocument.of(
        rootId: idOther,
        sections: [
          container(
            idOther,
            'Other',
            children: [
              slot('../handbook.webwork#$idIntro'),
              slot('/w/handbook.webwork#$idNotes'),
              slot('../unrelated.webwork#$idNotes'),
            ],
          ),
          text(idOtherText, 'Text', embed: '../handbook.webwork#$idNotes'),
        ],
      );
      other.markClean();
      final undo = WebworkUndoStack(other, labelText: structureText);
      final changed = webworkRetargetReferences(
        other,
        holderLocator: '/w/sub/other.webwork',
        from: '/w/handbook.webwork',
        to: '/w/handbook.webwork.kdbx',
      );
      expect(changed, {idOther, idOtherText});
      expect(
        [for (final c in other.root.children) c.ref.encode()],
        [
          '../handbook.webwork.kdbx#$idIntro',
          '/w/handbook.webwork.kdbx#$idNotes',
          '../unrelated.webwork#$idNotes',
        ],
      );
      expect(
        webworkBodyRefs(other.sections[idOtherText]!).single.encode(),
        '../handbook.webwork.kdbx#$idNotes',
      );
      expect(other.dirty, isTrue);

      expect(undo.undoCount, 1);
      expect(undo.manager.nextUndoLabel, structureText(webworkRetargetLabel));
      await undo.undo();
      expect(
        [for (final c in other.root.children) c.ref.encode()],
        [
          '../handbook.webwork#$idIntro',
          '/w/handbook.webwork#$idNotes',
          '../unrelated.webwork#$idNotes',
        ],
      );
      expect(
        webworkBodyRefs(other.sections[idOtherText]!).single.encode(),
        '../handbook.webwork#$idNotes',
      );

      // A target on another backend is not followed.
      expect(
        webworkRetargetReferences(
          other,
          holderLocator: '/w/sub/other.webwork',
          from: '/w/handbook.webwork',
          to: 'github:o/r/handbook.webwork',
        ),
        isEmpty,
      );
    });
  });
}
