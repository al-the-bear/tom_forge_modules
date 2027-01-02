/// woneqr56 — arc S18 and the D31 scope and guard.
///
/// - (1) S18 / D1 §3.1: the section's common field 11, `source` — one
///   external anchor in an open `<scheme>:<rest>` namespace, validated only as
///   a scheme and text, never on a password section, emitted after
///   `template`, round-tripped verbatim, published in the schema — and the
///   reusable ingest group, `webworkIngestGroup`.
/// - (2) D31 §2.1: `AgentScope {allowedIds?, allowedTypes, allowWrite}` on
///   the invocation.
/// - (3) D31 §2.2: one guard, gates 1 → 5 in the fixed order on reads and
///   writes alike, each denial naming its gate in the audit; gates 3 and 4
///   raise `E_OUT_OF_SCOPE`.
/// - (4) D31 §10 / D31 §2.3: the D31-16 seam — nothing under `lib/src/agents/`
///   reaches the collaboration store.
/// - (5) D35 §3.1 step 4: each plain write tool call is one D2 group, inside a
///   run and outside one.
/// - (6) `agentTools.defaultScope.allowedTypes`, and `E_TRANSACTION_FAILED`
///   naming its step.
library;

import 'package:test/test.dart';
import 'package:tom_crypto/protected_value.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';

import 'package:tom_webwork_structure/tom_webwork_structure.dart';

const idRoot = '00000000-0000-4000-8000-0000000056a0';
const idNote = '00000000-0000-4000-8000-0000000056a1';
const idTodo = '00000000-0000-4000-8000-0000000056a2';
const idVault = '00000000-0000-4000-8000-0000000056a3';
const idScript = '00000000-0000-4000-8000-0000000056a4';
const idFolder = '00000000-0000-4000-8000-0000000056a5';
const idInFolder = '00000000-0000-4000-8000-0000000056a6';
const idTemplate = '00000000-0000-4000-8000-0000000056a7';
const idNew1 = '00000000-0000-4000-8000-0000000056b1';
const idNew2 = '00000000-0000-4000-8000-0000000056b2';
const idMissing = '00000000-0000-4000-8000-0000000056ff';
const locator = 'handbook.webwork';
final t0 = DateTime.utc(2026, 10, 5, 9);

const codec = WebworkSectionCodec();

WebworkDocument sampleDoc() => WebworkDocument.of(
  rootId: idRoot,
  sections: [
    WebworkSection(
      id: idRoot,
      headline: 'Handbook',
      type: WebworkBodyKind.container,
      children: const [
        WebworkChild(ref: WebworkRef(sectionId: idNote)),
        WebworkChild(ref: WebworkRef(sectionId: idTodo)),
        WebworkChild(ref: WebworkRef(sectionId: idVault)),
        WebworkChild(ref: WebworkRef(sectionId: idScript)),
        WebworkChild(ref: WebworkRef(sectionId: idFolder)),
      ],
    ),
    WebworkSection(
      id: idNote,
      headline: 'Release notes',
      type: WebworkBodyKind.richtext,
    ),
    WebworkSection(id: idTodo, headline: 'Chores', type: WebworkBodyKind.list),
    WebworkSection(
      id: idVault,
      headline: 'Router login',
      type: WebworkBodyKind.password,
      content: {
        'username': 'admin',
        'password': TomProtectedValue.of('hunter2'),
      },
    ),
    WebworkSection(
      id: idScript,
      headline: 'Tidy',
      type: WebworkBodyKind.script,
      content: const {'language': 'dart', 'source': 'void main() {}'},
    ),
    WebworkSection(
      id: idFolder,
      headline: 'Archive',
      type: WebworkBodyKind.container,
      children: const [WebworkChild(ref: WebworkRef(sectionId: idInFolder))],
    ),
    WebworkSection(
      id: idInFolder,
      headline: 'Old notes',
      type: WebworkBodyKind.richtext,
    ),
  ],
);

void main() {
  // ── (1) field 11 ──────────────────────────────────────────────────────────

  group('WONEQR56-1 the source anchor, D1 §3.1 field 11 (S18)', () {
    test('WONEQR56-1-F: webworkIngestGroup creates and anchors a batch as one '
        'Undo, nested items included', () async {
      final doc = sampleDoc();
      final undo = WebworkUndoStack(doc);
      final created = webworkIngestGroup(doc, const [
        WebworkIngestItem(
          id: idNew1,
          type: WebworkBodyKind.richtext,
          headline: 'Re: plans',
          source: 'mail:acct/INBOX/42',
          parentId: idRoot,
        ),
        WebworkIngestItem(
          id: idNew2,
          type: WebworkBodyKind.richtext,
          headline: 'Attachment',
          source: 'mail:acct/INBOX/42#2',
          parentId: idNew1,
        ),
      ], label: const ForgeText.literal('Import mail'));
      expect([for (final s in created) s.id], [idNew1, idNew2]);
      expect(doc.sections[idNew1]!.source, 'mail:acct/INBOX/42');
      expect(doc.sections[idNew2]!.source, 'mail:acct/INBOX/42#2');
      expect(doc.sections[idNew1]!.children.single.ref.sectionId, idNew2);
      expect(undo.undoCount, 1);
      expect(undo.manager.nextUndoLabel, 'Import mail');
      await undo.undo();
      expect(doc.sections.containsKey(idNew1), isFalse);
      expect(doc.sections.containsKey(idNew2), isFalse);
      expect(doc.sections[idRoot]!.children, hasLength(5));
    });

    test('WONEQR56-1-G: a batch that fails part-way leaves nothing, and one '
        'that asks for an anchored password section is refused before any '
        'write', () {
      final doc = sampleDoc();
      final undo = WebworkUndoStack(doc);
      final before = codec.encode(doc.sections[idRoot]!);
      expect(
        () => webworkIngestGroup(doc, const [
          WebworkIngestItem(
            id: idNew1,
            type: WebworkBodyKind.richtext,
            source: 'web:https://a.example/',
            parentId: idRoot,
          ),
          WebworkIngestItem(
            id: idNew2,
            type: WebworkBodyKind.richtext,
            source: 'web:https://b.example/',
            parentId: idMissing,
          ),
        ]),
        throwsA(anything),
      );
      expect(doc.sections.containsKey(idNew1), isFalse);
      expect(codec.encode(doc.sections[idRoot]!), before);
      expect(undo.undoCount, 0);

      for (final bad in const [
        WebworkIngestItem(
          id: idNew1,
          type: WebworkBodyKind.password,
          source: 'mail:a/b/1',
        ),
        WebworkIngestItem(
          id: idNew1,
          type: WebworkBodyKind.richtext,
          source: 'not an anchor',
        ),
      ]) {
        expect(() => webworkIngestGroup(doc, [bad]), throwsArgumentError);
        expect(doc.sections.containsKey(idNew1), isFalse);
      }
      expect(undo.undoCount, 0);
    });

    test(
      'WONEQR56-1-H: inside an enclosing group the ingest is a step of it',
      () async {
        final doc = sampleDoc();
        final undo = WebworkUndoStack(doc);
        doc.runGroup(const ForgeText.literal('Triage'), () {
          doc.updateHeadline(idNote, 'Triaged');
          webworkIngestGroup(doc, const [
            WebworkIngestItem(
              id: idNew1,
              type: WebworkBodyKind.list,
              source: 'mail:acct/INBOX/9',
              parentId: idRoot,
            ),
          ]);
        });
        expect(undo.undoCount, 1);
        await undo.undo();
        expect(doc.sections[idNote]!.headline, 'Release notes');
        expect(doc.sections.containsKey(idNew1), isFalse);
      },
    );

    test('WONEQR56-1-I: a stamped template copy carries no anchor — an anchor '
        'names one external object', () {
      final doc = sampleDoc()
        ..attachSection(
          WebworkSection(
            id: idTemplate,
            headline: 'Meeting',
            type: WebworkBodyKind.richtext,
            template: true,
            source: 'ical:meeting-uid@example.org',
          ),
        );
      final copy = webworkInstantiateTemplate(
        document: doc,
        templateId: idTemplate,
        parentId: idRoot,
        newId: () => idNew1,
      );
      expect(doc.sections[copy]!.source, isNull);
      expect(doc.sections[idTemplate]!.source, 'ical:meeting-uid@example.org');
    });
  });

  // ── (2) the scope ─────────────────────────────────────────────────────────

  // ── (3) the guard ─────────────────────────────────────────────────────────

  // ── (4) the D31-16 seam ───────────────────────────────────────────────────

  // ── (5) a group per write call ────────────────────────────────────────────

  // ── (6) defaultScope.allowedTypes, and E_TRANSACTION_FAILED's step ────────
}
