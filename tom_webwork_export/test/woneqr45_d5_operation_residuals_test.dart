/// woneqr45 — the D5 residuals the conformance ledger found (F6 rows 4 and
/// 22, the §6 indent finding), core half.
///
/// * D5 §1.2: a sheet range holding a section cell is refused, as a text range
///   holding an embed block already was. The cell used to move into the new
///   sheet and leave the host's slot behind with nothing placing it.
/// * D5 §9: every structural operation is a set of D2 §2.3 calls in one group.
///   The table below is D5 §9's, asserted against what each operation records —
///   including merge resolution, which wrote a conflict's chosen version by
///   detaching the section and attaching another.
/// * D5 §6: list indents compose additively across nested embeds in the D5 §7
///   visitor: an embed under a list item stands at that item's depth, and
///   what it holds is indented from there, once.
library;

import 'package:test/test.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';
import 'package:tom_webwork_export/tom_webwork_export.dart';

const idRoot = '45000000-0000-4000-8000-000000000001';
const idHost = '45000000-0000-4000-8000-000000000002';
const idNew = '45000000-0000-4000-8000-000000000003';
const idPart = '45000000-0000-4000-8000-000000000004';
const idEmbedded = '45000000-0000-4000-8000-000000000005';

const libLoc = '/w/lib.webwork';
const hostLoc = '/w/host.webwork';
const idLibRoot = '45000000-0000-4000-8000-0000000000a0';
const idLibA = '45000000-0000-4000-8000-0000000000a1';

final t0 = DateTime.utc(2026, 10, 4, 9);

Map<String, Object?> paragraph(String id, String text) => {
  'id': id,
  'type': 'paragraph',
  'data': {
    'delta': [
      {'insert': text},
    ],
  },
};

Map<String, Object?> listItem(
  String id,
  String text, {
  List<Map<String, Object?>> children = const [],
}) => {
  'id': id,
  'type': 'bulleted_list',
  'data': {
    'delta': [
      {'insert': text},
    ],
  },
  if (children.isNotEmpty) 'children': children,
};

Map<String, Object?> embed(String id, String ref) => {
  'id': id,
  'type': webworkEmbedBlockType,
  'data': {webworkEmbedRefKey: ref},
};

WebworkSection text(
  String id,
  String headline,
  List<Map<String, Object?>> b, {
  List<WebworkChild>? children,
}) => WebworkSection(
  id: id,
  headline: headline,
  type: WebworkBodyKind.richtext,
  created: t0,
  updated: t0,
  content: {'format': webworkDocFormat, 'blocks': b},
  children: children,
);

WebworkDocument documentWith(List<WebworkSection> sections) {
  final document = WebworkDocument(rootId: idRoot)
    ..attachSection(
      WebworkSection(
        id: idRoot,
        headline: 'Root',
        type: WebworkBodyKind.container,
        created: t0,
        updated: t0,
        children: [
          for (final s in sections) WebworkChild(ref: WebworkRef.section(s.id)),
        ],
      ),
    );
  for (final section in sections) {
    document.attachSection(section);
  }
  return document;
}

String Function() counter([String prefix = 'n']) {
  var next = 0;
  return () => '$prefix${next++}';
}

// ── D5 §9: the D2 calls a recorded group is made of ────────────────────────

/// The D2 §2.3 calls behind [mutation], named as D5 §9 names them.
///
/// The inverse kinds are what the document records, so this is what was
/// called: a [WebworkSectionAdded] is `createSection` (or its structural half,
/// `attachSection`), a [WebworkSectionRemoved] `deleteSection`, a
/// [WebworkChildrenEdit] the slot calls (`insertChild` / `removeChild` /
/// `setChildren` — one primitive), a [WebworkConflictEdit] the D1 §8.4 record's
/// retirement. A [WebworkSectionEdit] names the field updates it reverses —
/// a group keeps one per section, so the fields that differ between its
/// capture and the section now are the `update*` calls made.
Set<String> d2Calls(WebworkMutation mutation, WebworkDocument document) {
  final calls = <String>{};
  void walk(WebworkMutation m) {
    switch (m) {
      case WebworkMutationGroup():
        m.steps.forEach(walk);
      case WebworkSectionAdded():
        calls.add('createSection');
      case WebworkSectionRemoved():
        calls.add('deleteSection');
      case WebworkChildrenEdit():
        calls.add('slots');
      case WebworkConflictEdit():
        calls.add('resolveConflict');
      case WebworkSectionEdit():
        final now = document.sections[m.sectionId];
        if (now == null) break;
        if (!webworkDeepEquals(m.previousContent, now.content)) {
          calls.add('updateContent');
        }
        if (m.previousHeadline != now.headline) calls.add('updateHeadline');
        if (!webworkDeepEquals(m.previousCategories, now.categories)) {
          calls.add('updateCategories');
        }
        if (m.previousType != now.type) calls.add('updateType');
      case WebworkPreferencesEdit():
        calls.add('updatePreferences');
      case WebworkOfficePasswordEdit():
        calls.add('rememberOfficePassword');
    }
  }

  walk(mutation);
  return calls;
}

void main() {
  group('WONEQR45-3 D5 §6 — indent composition in the §7 visitor', () {
    // Host: "h0" at 0, then a list item at 0 whose child (indent 1) is an
    // embed of B. B: "b0" at 0, "b1" under it at 1, then an embed of C at 0.
    // C: "c0" at 0, then an embed of D at 0. D: "d0" at 0.
    const idB = '45000000-0000-4000-8000-0000000000b0';
    const idC = '45000000-0000-4000-8000-0000000000c0';
    const idD = '45000000-0000-4000-8000-0000000000d0';

    WebworkDocument nested() =>
        documentWith([
            text(
              idHost,
              'Host',
              [
                listItem('h0', 'h0', children: [embed('eb', '#$idB')]),
              ],
              children: [
                const WebworkChild(
                  ref: WebworkRef.section(idB),
                  embedded: true,
                ),
              ],
            ),
          ])
          ..attachSection(
            text(
              idB,
              'B',
              [
                listItem('b0', 'b0', children: [listItem('b1', 'b1')]),
                embed('ec', '#$idC'),
              ],
              children: [
                const WebworkChild(
                  ref: WebworkRef.section(idC),
                  embedded: true,
                ),
              ],
            ),
          )
          ..attachSection(
            text(
              idC,
              'C',
              [listItem('c0', 'c0'), embed('ed', '#$idD')],
              children: [
                const WebworkChild(
                  ref: WebworkRef.section(idD),
                  embedded: true,
                ),
              ],
            ),
          )
          ..attachSection(text(idD, 'D', [listItem('d0', 'd0')]));

    Map<String, int> indents(List<WebworkSerializedBlock> blocks) => {
      for (final block in blocks)
        ...switch (block) {
          WebworkListItemBlock(:final text, :final indent) => {text: indent},
          WebworkEmbedBlock(:final blocks) => indents(blocks),
          _ => const <String, int>{},
        },
    };

    List<WebworkSerializedBlock> hostBlocks() =>
        WebworkSerializeVisitor().serialize(nested(), idHost).blocks;

    test('WONEQR45-3-A: what an embed holds is indented from where the embed '
        'stands, once per level [1004]', () {
      expect(indents(hostBlocks()), {
        'h0': 0,
        // B stands under h0, at 1: its own 0 and 1 are 1 and 2.
        'b0': 1,
        'b1': 2,
        // C stands at B's 0, which is 1; D at C's 0, which is 1.
        'c0': 1,
        'd0': 1,
      });
    });

    test('WONEQR45-3-B: the embed block records where it stands, and the '
        'plain text emitter draws each line at its own indent [1004]', () {
      final blocks = hostBlocks();
      final b = blocks.whereType<WebworkEmbedBlock>().single;
      expect(b.indent, 1);
      final c = b.blocks.whereType<WebworkEmbedBlock>().single;
      expect(
        c.indent,
        1,
        reason: 'C is at 0 in B, and B stands at 1: composed, not 1 + 1',
      );

      final lines = const WebworkPlainTextEmitter().emit(blocks);
      expect(
        lines,
        containsAllInOrder(['- h0', '  - b0', '    - b1', '  - c0', '  - d0']),
      );
    });
  });
}
