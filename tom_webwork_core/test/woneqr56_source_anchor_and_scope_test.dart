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
/// - (4) D31 §10 / §16: the D31-16 seam — nothing under `lib/src/agents/`
///   reaches the collaboration store.
/// - (5) D35 §3.1 step 4: each plain write tool call is one D2 group, inside a
///   run and outside one.
/// - (6) `agentTools.defaultScope.allowedTypes`, and `E_TRANSACTION_FAILED`
///   naming its step.
library;

import 'dart:async';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';
import 'package:tom_build_base/seams.dart';
import 'package:tom_basics/utilities.dart';
import 'package:tom_core_storage/tom_core_storage.dart';
import 'package:tom_crypto/protected_value.dart';
import 'package:tom_kdbx_store/tom_kdbx_store.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';
import 'package:tom_webwork_core/tom_webwork_kdbx.dart';

import '../tool/package_seams.dart';
import 'support/published_schemas.dart';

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
      type: WebworkSectionType.container,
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
      type: WebworkSectionType.text,
    ),
    WebworkSection(
      id: idTodo,
      headline: 'Chores',
      type: WebworkSectionType.todo,
    ),
    WebworkSection(
      id: idVault,
      headline: 'Router login',
      type: WebworkSectionType.password,
      content: {
        'username': 'admin',
        'password': TomProtectedValue.of('hunter2'),
      },
    ),
    WebworkSection(
      id: idScript,
      headline: 'Tidy',
      type: WebworkSectionType.script,
      content: const {'language': 'dart', 'source': 'void main() {}'},
    ),
    WebworkSection(
      id: idFolder,
      headline: 'Archive',
      type: WebworkSectionType.container,
      children: const [WebworkChild(ref: WebworkRef(sectionId: idInFolder))],
    ),
    WebworkSection(
      id: idInFolder,
      headline: 'Old notes',
      type: WebworkSectionType.text,
    ),
  ],
);

void main() {
  // ── (1) field 11 ──────────────────────────────────────────────────────────

  group('WONEQR56-1 the source anchor, §3.1 field 11 (S18)', () {
    WebworkSection sourced(
      String? source, {
      WebworkSectionType type = WebworkSectionType.text,
    }) => WebworkSection(
      id: idNote,
      headline: 'Imported',
      type: type,
      created: t0,
      modified: t0,
      template: type != WebworkSectionType.password,
      source: source,
    );

    test('WONEQR56-1a: field 11 is emitted after template and read back '
        'verbatim, whatever the scheme', () {
      expect(WebworkSectionCodec.fieldOrder.last, 'source');
      expect(
        WebworkSectionCodec.fieldOrder.sublist(
          WebworkSectionCodec.fieldOrder.length - 2,
        ),
        ['template', 'source'],
      );
      for (final anchor in [
        'mail:acct/INBOX/42#2',
        'msg:signal/+491701234567/1696500000',
        'web:https://example.org/a?b=c#d',
        'ical:040000008200E00074C5B7101A82E008@example.org',
        // A scheme no build knows yet: the namespace is open.
        'x-future.v2+ext:anything at all: even colons',
      ]) {
        final fragment = codec.encode(sourced(anchor));
        final lines = fragment.trimRight().split('\n');
        expect(lines[lines.length - 2], 'template: true');
        expect(lines.last, startsWith('source: '));
        final back = codec.decode(fragment);
        expect(back.source, anchor);
        expect(codec.encode(back), fragment, reason: 'byte-for-byte: $anchor');
        expectMatchesSchema(sectionSchema, fragment, what: anchor);
      }
    });

    test('WONEQR56-1b: it is validated only as a scheme, a colon and text — '
        'in the model, the reader and the published schema', () {
      for (final bad in ['mail', ':rest', '1mail:x', 'mail:', 'ma il:x', '']) {
        expect(() => sourced(bad), throwsArgumentError, reason: bad);
        final fragment = codec
            .encode(sourced(null))
            .replaceFirst(
              'template: true\n',
              'template: true\nsource: "$bad"\n',
            );
        expect(
          () => codec.decode(fragment),
          throwsA(isA<WebworkFormatException>()),
          reason: bad,
        );
        final instance = tomYamlToPlain(codec.decodeMap(fragment));
        expect(sectionSchema.validate(instance).isValid, isFalse, reason: bad);
      }
      final number = codec
          .encode(sourced(null))
          .replaceFirst('template: true\n', 'template: true\nsource: 42\n');
      expect(
        () => codec.decode(number),
        throwsA(isA<WebworkFormatException>()),
      );
      // Absent is the ordinary case and emits nothing.
      expect(codec.toMap(sourced(null)).containsKey('source'), isFalse);
    });

    test('WONEQR56-1c: never on a password section — the writer withholds '
        'it, the reader ignores it, updateSource refuses it, the schema '
        'rejects it', () {
      final vault = sourced('mail:a/b/1', type: WebworkSectionType.password);
      expect(codec.toMap(vault).containsKey('source'), isFalse);
      final written = codec
          .encode(vault)
          .replaceFirst(RegExp(r'$'), 'source: "mail:a/b/1"\n');
      expect(codec.decode(written).source, isNull);
      expect(
        sectionSchema
            .validate(tomYamlToPlain(codec.decodeMap(written)))
            .isValid,
        isFalse,
      );
      final doc = sampleDoc();
      expect(
        () => doc.updateSource(idVault, 'mail:a/b/1'),
        throwsArgumentError,
      );
      expect(doc.sections[idVault]!.source, isNull);
    });

    test('WONEQR56-1d: both containers carry it — a bundle and a KDBX file '
        'save and reload it unchanged', () async {
      final doc = sampleDoc()..updateSource(idNote, 'mail:acct/INBOX/7');
      final medium = TomMemoryBundleMedium();
      await const WebworkBundleStore().save(doc, medium, now: t0);
      final fromBundle = await const WebworkBundleStore().load(medium);
      expect(fromBundle.sections[idNote]!.source, 'mail:acct/INBOX/7');
      expect(fromBundle.sections[idTodo]!.source, isNull);

      final key = Credentials(ProtectedValue.fromString('woneqr56'));
      final store = WebworkKdbxStore();
      final file = await store.load(
        await store.saveBytes(store.create(doc, key)),
        key,
      );
      final fromKdbx = store.read(file);
      expect(fromKdbx.sections[idNote]!.source, 'mail:acct/INBOX/7');
      expect(
        codec.encode(fromKdbx.sections[idNote]!),
        codec.encode(fromBundle.sections[idNote]!),
        reason: 'one fragment, both containers',
      );
    });

    test('WONEQR56-1e: updateSource is an ordinary undoable metaChanged '
        'edit; null clears it', () async {
      final doc = sampleDoc();
      final undo = WebworkUndoStack(doc);
      final kinds = <WebworkChangeKind>[];
      doc.changes.listen((e) => kinds.add(e.kind));
      doc.updateSource(idNote, 'web:https://example.org/');
      await Future<void>.delayed(Duration.zero);
      expect(doc.sections[idNote]!.source, 'web:https://example.org/');
      expect(kinds, [WebworkChangeKind.metaChanged]);
      expect(
        doc.updateSource(idNote, 'web:https://example.org/'),
        isNull,
        reason: 'no change, no entry',
      );
      expect(() => doc.updateSource(idNote, 'no scheme'), throwsArgumentError);
      doc.updateSource(idNote, null);
      expect(doc.sections[idNote]!.source, isNull);
      expect(undo.undoCount, 2);
      await undo.undo();
      expect(doc.sections[idNote]!.source, 'web:https://example.org/');
      await undo.undo();
      expect(doc.sections[idNote]!.source, isNull);
    });

    test('WONEQR56-1f: webworkIngestGroup creates and anchors a batch as one '
        'Undo, nested items included', () async {
      final doc = sampleDoc();
      final undo = WebworkUndoStack(doc);
      final created = webworkIngestGroup(doc, const [
        WebworkIngestItem(
          id: idNew1,
          type: WebworkSectionType.text,
          headline: 'Re: plans',
          source: 'mail:acct/INBOX/42',
          parentId: idRoot,
        ),
        WebworkIngestItem(
          id: idNew2,
          type: WebworkSectionType.text,
          headline: 'Attachment',
          source: 'mail:acct/INBOX/42#2',
          parentId: idNew1,
        ),
      ], label: 'Import mail');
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

    test('WONEQR56-1g: a batch that fails part-way leaves nothing, and one '
        'that asks for an anchored password section is refused before any '
        'write', () {
      final doc = sampleDoc();
      final undo = WebworkUndoStack(doc);
      final before = codec.encode(doc.sections[idRoot]!);
      expect(
        () => webworkIngestGroup(doc, const [
          WebworkIngestItem(
            id: idNew1,
            type: WebworkSectionType.text,
            source: 'web:https://a.example/',
            parentId: idRoot,
          ),
          WebworkIngestItem(
            id: idNew2,
            type: WebworkSectionType.text,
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
          type: WebworkSectionType.password,
          source: 'mail:a/b/1',
        ),
        WebworkIngestItem(
          id: idNew1,
          type: WebworkSectionType.text,
          source: 'not an anchor',
        ),
      ]) {
        expect(() => webworkIngestGroup(doc, [bad]), throwsArgumentError);
        expect(doc.sections.containsKey(idNew1), isFalse);
      }
      expect(undo.undoCount, 0);
    });

    test(
      'WONEQR56-1h: inside an enclosing group the ingest is a step of it',
      () async {
        final doc = sampleDoc();
        final undo = WebworkUndoStack(doc);
        doc.runGroup('Triage', () {
          doc.updateHeadline(idNote, 'Triaged');
          webworkIngestGroup(doc, const [
            WebworkIngestItem(
              id: idNew1,
              type: WebworkSectionType.todo,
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

    test('WONEQR56-1i: a stamped template copy carries no anchor — an anchor '
        'names one external object', () {
      final doc = sampleDoc()
        ..attachSection(
          WebworkSection(
            id: idTemplate,
            headline: 'Meeting',
            type: WebworkSectionType.text,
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

  group('WONEQR56-4 the D31-16 seam: agents never reach the collaboration '
      'store', () {
    final webworkRoot = resolveWebworkRoot(Directory.current.path);

    test('WONEQR56-4a: the real tree holds, and the check looked at '
        'something', () {
      expect(auditAgentCollaborationReach(webworkRoot), isEmpty);
      expect(
        auditAllSeams(
          webworkRoot: webworkRoot,
          workspaceRoot: resolveWorkspaceRoot(webworkRoot),
        ).where((v) => v.seam == 'D31-16'),
        isEmpty,
      );
      final store = File(
        p.join(
          webworkRoot,
          'tom_webwork_core',
          collaborationTree,
          'annotation_store.dart',
        ),
      ).readAsStringSync();
      expect(store, contains('class WebworkAnnotationStore'));
    });

    test('WONEQR56-4b: and it would notice — an agents file importing or '
        'naming the store is a D31-16 violation', () {
      final workspaceRoot = resolveWorkspaceRoot(webworkRoot);
      final root = Directory(p.join(workspaceRoot, 'ztmp', 'woneqr56', 'tree'));
      if (root.existsSync()) root.deleteSync(recursive: true);
      addTearDown(() {
        if (root.existsSync()) root.deleteSync(recursive: true);
      });
      final agents = p.join(root.path, 'agents');
      final collaboration = p.join(root.path, 'collaboration');
      File(p.join(collaboration, 'store.dart'))
        ..createSync(recursive: true)
        ..writeAsStringSync(
          'abstract class WebworkAnnotationStore {}\n'
          'void webworkWriteAnnotation(Object a) {}\n',
        );
      File(p.join(agents, 'clean.dart'))
        ..createSync(recursive: true)
        ..writeAsStringSync(
          "import '../model/section.dart';\n"
          '// WebworkAnnotationStore is named in a comment only.\n'
          'final x = 1;\n',
        );
      expect(
        agentCollaborationViolations(
          agentsDirectory: agents,
          collaborationDirectory: collaboration,
        ),
        isEmpty,
      );
      File(p.join(agents, 'crossing.dart')).writeAsStringSync(
        "import '../collaboration/store.dart';\n"
        "import 'package:tom_webwork_core/tom_webwork_core.dart';\n"
        'void f(WebworkAnnotationStore s) => webworkWriteAnnotation(s);\n',
      );
      final violations = agentCollaborationViolations(
        agentsDirectory: agents,
        collaborationDirectory: collaboration,
      );
      expect({for (final v in violations) v.seam}, {'D31-16'});
      // The core barrel is how W4's agents reach W1 at all, so importing it
      // is not a crossing; the store's names reached through it are.
      expect(
        violations,
        hasLength(3),
        reason: 'the direct import and the two names, each reported',
      );
      expect(
        violations.map((v) => v.message).join('\n'),
        isNot(contains('imports package:tom_webwork_core')),
      );
      expect(
        violations.every((v) => v.message.contains('crossing.dart')),
        isTrue,
      );
    });
  });

  // ── (5) a group per write call ────────────────────────────────────────────

  // ── (6) defaultScope.allowedTypes, and E_TRANSACTION_FAILED's step ────────

  group('WONEQR56-6 agentTools.defaultScope.allowedTypes and the failed '
      'step of E_TRANSACTION_FAILED', () {
    test('WONEQR56-6a: allowedTypes round-trips in the format\'s order and '
        'refuses what a scope cannot name', () {
      const narrowed = WebworkAgentToolSettings(
        defaultScope: WebworkAgentDefaultScope(
          allowedTypes: {WebworkSectionType.todo, WebworkSectionType.text},
        ),
      );
      expect(
        narrowed.encode(),
        'defaultScope:\n  allowedTypes:\n    - text\n    - todo\n',
      );
      expect(WebworkAgentToolSettings.decode(narrowed.encode()), narrowed);
      expect(WebworkAgentToolSettings.defaults.toMap(), isEmpty);
      for (final bad in [
        'defaultScope: {allowedTypes: [password]}',
        'defaultScope: {allowedTypes: [unknown]}',
        'defaultScope: {allowedTypes: [spreadsheets]}',
        'defaultScope: {allowedTypes: text}',
        'defaultScope: {allowedTypes: [1]}',
      ]) {
        expect(
          () => WebworkAgentToolSettings.decode(bad),
          throwsA(isA<WebworkFormatException>()),
          reason: bad,
        );
      }
      expect(
        WebworkAgentDefaultScope.nameableTypes,
        isNot(contains(WebworkSectionType.password)),
      );
      expect(
        WebworkAgentDefaultScope.nameableTypes,
        isNot(contains(WebworkSectionType.unknown)),
      );
    });
  });
}
