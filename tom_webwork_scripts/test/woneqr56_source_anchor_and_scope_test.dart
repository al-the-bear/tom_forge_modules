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
/// - (4) D31 §10 / §2.3: the D31-16 seam — nothing under `lib/src/agents/`
///   reaches the collaboration store.
/// - (5) D35 §3.1 step 4: each plain write tool call is one D2 group, inside a
///   run and outside one.
/// - (6) `agentTools.defaultScope.allowedTypes`, and `E_TRANSACTION_FAILED`
///   naming its step.
library;

import 'dart:async';

import 'package:test/test.dart';
import 'package:tom_core_agentic/agent_tools.dart';
import 'package:tom_crypto/protected_value.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';

import 'package:tom_webwork_scripts/tom_webwork_scripts.dart';

import 'support/texts.dart';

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

/// A DOM sink that refuses its [failAt]th command (1-based), as a model
/// refusal mid-call would.
class _FailingSink implements WebworkDomSink {
  _FailingSink(this.inner, this.failAt);

  final WebworkDomSink inner;
  final int failAt;
  int _seen = 0;

  @override
  int get mutationCount => inner.mutationCount;

  @override
  void apply(WebworkDomCommand command) {
    if (++_seen == failAt) {
      throw const WebworkDomException(
        'refused by the test sink',
        ForgeText.literal('refused by the test sink'),
      );
    }
    inner.apply(command);
  }
}

({
  WebworkAgentToolContext context,
  WebworkDocument document,
  AgentMemoryAuditLog audit,
})
harness({AgentScope? scope, int? failAt, bool scripts = false}) {
  final document = sampleDoc();
  final audit = AgentMemoryAuditLog();
  final WebworkDomSink local = WebworkLocalDomSink(document);
  final sink = failAt == null ? local : _FailingSink(local, failAt);
  return (
    context: WebworkAgentToolContext(
      audit: audit,
      invocation: scripts
          ? webworkAgentInvocationWithScriptExecution(
              residualRiskShown: scriptsText(webworkAgentResidualRiskStatement),
              text: scriptsText,
              scope: scope,
            )
          : webworkAgentInvocation(scope: scope),
      documents: [
        WebworkAgentDocument(
          locator: locator,
          dom: WebworkScopedDom(document, sink),
          document: document,
        ),
      ],
    ),
    document: document,
    audit: audit,
  );
}

Future<AgentToolException> refusal(
  WebworkAgentToolContext context,
  String tool,
  Map<String, Object?> arguments,
) async {
  try {
    await webworkAgentTools.invoke(context, tool, arguments);
  } on AgentToolException catch (e) {
    return e;
  }
  fail('$tool was expected to be refused');
}

AgentAuditEntry lastEntry(AgentMemoryAuditLog audit) => audit.entries.last;

void main() {
  // ── (1) field 11 ──────────────────────────────────────────────────────────

  // ── (2) the scope ─────────────────────────────────────────────────────────

  group('WONEQR56-2 AgentScope on the invocation (D31 §2.1)', () {
    test('WONEQR56-2-A: immutable, unbounded by default, password '
        'inexpressible', () {
      final scope = webworkScope();
      expect(scope.allowedIds, isNull);
      expect(webworkScopeTypesOf(scope), webworkScopeTypes);
      expect(scope.allowWrite, isTrue);
      expect(webworkScopeCoversWholeHandle(scope), isTrue);
      expect(webworkScopeTypes, isNot(contains(WebworkBodyKind.password)));
      expect(webworkScopeTypes, contains(WebworkBodyKind.foreign));
      expect(
        () => webworkScope(allowedTypes: {WebworkBodyKind.password}),
        throwsArgumentError,
      );
      final ids = {idNote};
      final narrowed = webworkScope(allowedIds: ids);
      ids.add(idTodo);
      expect(narrowed.allowedIds, {idNote}, reason: 'copied when minted');
      expect(() => narrowed.allowedIds!.add(idTodo), throwsUnsupportedError);
      expect(() => narrowed.allowedKinds!.clear(), throwsUnsupportedError);
      expect(webworkScopeCoversWholeHandle(narrowed), isFalse);
    });

    test('WONEQR56-2-B: the invocation carries the scope it was minted with, '
        'or the default scope with any id', () {
      final explicit = webworkScope(allowedIds: {idNote}, allowWrite: false);
      expect(webworkAgentInvocation(scope: explicit).scope, same(explicit));
      const settings = WebworkAgentToolSettings(
        defaultScope: WebworkAgentDefaultScope(
          allowWrite: false,
          allowedTypes: {WebworkBodyKind.richtext},
        ),
      );
      final minted = webworkAgentInvocation(settings: settings).scope;
      expect(minted.allowWrite, isFalse);
      expect(webworkScopeTypesOf(minted), {WebworkBodyKind.richtext});
      expect(minted.allowedIds, isNull);
      final granted = webworkAgentInvocationWithScriptExecution(
        residualRiskShown: scriptsText(webworkAgentResidualRiskStatement),
        text: scriptsText,
        settings: settings,
      ).scope;
      expect(webworkScopeTypesOf(granted), {WebworkBodyKind.richtext});
    });
  });

  // ── (3) the guard ─────────────────────────────────────────────────────────

  group('WONEQR56-3 one guard, gates 1 → 5 in the fixed order (D31 §2.2)', () {
    WebworkSection section(String id) => sampleDoc().sections[id]!;

    test('WONEQR56-3-A: the pure guard — each gate in its place', () {
      final vault = webworkGuardTarget(section(idVault));
      final note = webworkGuardTarget(section(idNote));
      final todo = webworkGuardTarget(section(idTodo));
      final everything = webworkScope(
        allowedIds: {idVault, idNote},
        allowWrite: false,
      );
      // Gate 1 before any grant, even one that names the id; reads too.
      expect(
        agentGuard(everything, vault, write: false),
        AgentScopeGate.excluded,
      );
      expect(
        agentGuard(everything, vault, write: true),
        AgentScopeGate.excluded,
      );
      // Gate 2 for writes only.
      expect(agentGuard(everything, note, write: true), AgentScopeGate.write);
      expect(agentGuard(everything, note, write: false), isNull);
      // Gate 3 before gate 4: a target outside both reports the type.
      final textOnly = webworkScope(
        allowedIds: {idNote},
        allowedTypes: {WebworkBodyKind.richtext},
      );
      expect(agentGuard(textOnly, todo, write: false), AgentScopeGate.kind);
      // Gate 2 before gate 3.
      final readTextOnly = webworkScope(
        allowedTypes: {WebworkBodyKind.richtext},
        allowWrite: false,
      );
      expect(agentGuard(readTextOnly, todo, write: true), AgentScopeGate.write);
      // Gate 4.
      final noteOnly = webworkScope(allowedIds: {idNote});
      expect(
        agentGuard(
          noteOnly,
          webworkGuardTarget(section(idInFolder)),
          write: false,
        ),
        AgentScopeGate.id,
      );
      // Gate 5.
      expect(agentGuard(noteOnly, note, write: true), isNull);
      // A new section is admitted through its parent.
      expect(
        agentGuard(
          noteOnly,
          webworkCreatingTarget(WebworkBodyKind.richtext, parentId: idNote),
          write: true,
        ),
        isNull,
      );
      expect(
        agentGuard(
          noteOnly,
          webworkCreatingTarget(WebworkBodyKind.richtext),
          write: true,
        ),
        AgentScopeGate.id,
      );
      expect([for (final g in AgentScopeGate.values) g.number], [1, 2, 3, 4]);
    });

    test('WONEQR56-3-B: gate 1 before gate 2 — a read-only write naming a '
        'password section is refused as absent, not as read-only', () async {
      final h = harness(scope: webworkScope(allowWrite: false));
      final e = await refusal(h.context, 'webwork_delete_section', {
        'sectionId': idVault,
      });
      expect(e.code, AgentToolErrorCode.notFound);
      expect(e.toMap(), {
        'code': 'E_NOT_FOUND',
        'message': 'No such section.',
      }, reason: 'identical to an unknown id (D35 §4.3)');
      expect(lastEntry(h.audit).gate, 1);
      expect(lastEntry(h.audit).denyReason, webworkAuditPasswordExcluded);
      expect(h.document.sections.containsKey(idVault), isTrue);

      final unknown = await refusal(h.context, 'webwork_delete_section', {
        'sectionId': idMissing,
      });
      expect(unknown.toMap(), e.toMap());
      expect(
        lastEntry(h.audit).gate,
        isNull,
        reason: 'an unknown id is no gate\'s refusal',
      );
    });

    test('WONEQR56-3-C: gate 1 holds for a read even when the scope names the '
        'id', () async {
      final h = harness(scope: webworkScope(allowedIds: {idVault, idRoot}));
      final e = await refusal(h.context, 'webwork_get_section', {
        'sectionId': idVault,
      });
      expect(e.code, AgentToolErrorCode.notFound);
      expect(lastEntry(h.audit).gate, 1);
    });

    test('WONEQR56-3-D: gate 2 — every write tool refuses under a read-only '
        'scope, reads do not', () async {
      final h = harness(scope: webworkScope(allowWrite: false));
      for (final (tool, args) in [
        ('webwork_update_section', {'sectionId': idNote, 'headline': 'x'}),
        ('webwork_delete_section', {'sectionId': idNote}),
        (
          'webwork_create_section',
          {'type': 'richtext', 'headline': 'x', 'parentId': idRoot},
        ),
        ('webwork_create_section', {'type': 'richtext', 'headline': 'x'}),
        (
          'webwork_move_section',
          {
            'sectionId': idInFolder,
            'fromParentId': idFolder,
            'toParentId': idRoot,
            'toIndex': 0,
          },
        ),
        (
          'webwork_create_script_section',
          {'headline': 'x', 'source': 'void main() {}'},
        ),
      ]) {
        final e = await refusal(h.context, tool, args);
        expect(e.code, AgentToolErrorCode.readOnly, reason: tool);
        expect(lastEntry(h.audit).gate, 2, reason: tool);
        expect(lastEntry(h.audit).denyReason, 'read-only');
      }
      expect(h.document.sections[idNote]!.headline, 'Release notes');
      final read = await webworkAgentTools.invoke(
        h.context,
        'webwork_get_section',
        {'sectionId': idNote},
      );
      expect((read! as Map)['title'], 'Release notes');
    });

    test('WONEQR56-3-E: gate 3 — a type outside the scope is E_OUT_OF_SCOPE '
        'naming the gate and never the type, on reads and writes', () async {
      final h = harness(
        scope: webworkScope(
          allowedTypes: {WebworkBodyKind.container, WebworkBodyKind.richtext},
        ),
      );
      for (final (tool, args) in [
        ('webwork_get_section', {'sectionId': idTodo}),
        ('webwork_update_section', {'sectionId': idTodo, 'headline': 'x'}),
        ('webwork_delete_section', {'sectionId': idTodo}),
        (
          'webwork_create_section',
          {'type': 'kanban', 'headline': 'x', 'parentId': idRoot},
        ),
      ]) {
        final e = await refusal(h.context, tool, args);
        expect(e.code, AgentToolErrorCode.outOfScope, reason: tool);
        expect(e.message, contains('gate 3'));
        for (final type in WebworkBodyKind.values) {
          expect(
            e.message,
            isNot(contains(type.name)),
            reason: '$tool D35 §3.6',
          );
        }
        expect(lastEntry(h.audit).gate, 3, reason: tool);
        expect(lastEntry(h.audit).denyReason, 'type-out-of-scope');
      }
      expect(h.document.sections[idTodo]!.headline, 'Chores');
      await webworkAgentTools.invoke(h.context, 'webwork_update_section', {
        'sectionId': idNote,
        'headline': 'In scope',
      });
      expect(h.document.sections[idNote]!.headline, 'In scope');
    });

    test('WONEQR56-3-F: gate 4 — an id outside the scope is E_OUT_OF_SCOPE; a '
        'new section is admitted through an admitted parent only', () async {
      final h = harness(scope: webworkScope(allowedIds: {idNote, idFolder}));
      for (final (tool, args) in [
        ('webwork_get_section', {'sectionId': idTodo}),
        ('webwork_update_section', {'sectionId': idTodo, 'headline': 'x'}),
        ('webwork_create_section', {'type': 'richtext', 'headline': 'x'}),
        (
          'webwork_create_section',
          {'type': 'richtext', 'headline': 'x', 'parentId': idRoot},
        ),
        // A move writes three targets: the section and both child lists.
        (
          'webwork_move_section',
          {
            'sectionId': idInFolder,
            'fromParentId': idFolder,
            'toParentId': idNote,
            'toIndex': 0,
          },
        ),
      ]) {
        final e = await refusal(h.context, tool, args);
        expect(e.code, AgentToolErrorCode.outOfScope, reason: tool);
        expect(e.message, contains('gate 4'));
        expect(lastEntry(h.audit).gate, 4, reason: tool);
        expect(lastEntry(h.audit).denyReason, 'id-out-of-scope');
      }
      final made = await webworkAgentTools.invoke(
        h.context,
        'webwork_create_section',
        {
          'type': 'richtext',
          'headline': 'Under the folder',
          'parentId': idFolder,
        },
      );
      final id = (made! as Map)['sectionId'] as String;
      expect(h.document.sections[idFolder]!.children.last.ref.sectionId, id);
    });

    test('WONEQR56-3-G: enumerating reads leave out what the guard refuses — '
        'search and the table of contents', () async {
      final h = harness(
        scope: webworkScope(allowedIds: {idRoot, idFolder, idInFolder}),
      );
      final found = await webworkAgentTools.invoke(
        h.context,
        'webwork_find_sections',
        {'query': 'notes'},
      );
      expect(
        [for (final e in found! as List) (e as Map)['sectionId']],
        [idInFolder],
        reason: '"Release notes" is out of scope; "Old notes" is not',
      );
      final toc = await webworkAgentTools.invoke(
        h.context,
        'webwork_get_toc',
        const <String, Object?>{},
      );
      expect(
        {for (final e in toc! as List) (e as Map)['sectionId']},
        {idRoot, idFolder, idInFolder},
      );
      final e = await refusal(h.context, 'webwork_get_toc', {'rootId': idNote});
      expect(e.code, AgentToolErrorCode.outOfScope);
      expect(lastEntry(h.audit).gate, 4);

      final typed = harness(
        scope: webworkScope(allowedTypes: {WebworkBodyKind.container}),
      );
      final none = await webworkAgentTools.invoke(
        typed.context,
        'webwork_find_sections',
        {'query': 'notes'},
      );
      expect(none, isEmpty);
    });

    test('WONEQR56-3-H: a script run reaches the whole handle, so a narrowed '
        'scope refuses it at the gate it narrows — before consent', () async {
      final byType = harness(
        scope: webworkScope(allowedTypes: {WebworkBodyKind.script}),
      );
      var e = await refusal(byType.context, 'webwork_run_script', {
        'sectionId': idScript,
      });
      expect(e.code, AgentToolErrorCode.outOfScope);
      expect(lastEntry(byType.audit).gate, 3);
      e = await refusal(byType.context, 'webwork_create_script_section', {
        'headline': 'x',
        'source': 'void main() {}',
        'run': true,
      });
      expect(
        e.code,
        AgentToolErrorCode.outOfScope,
        reason: 'not E_SCRIPT_EXECUTION_DISABLED: the scope is asked first',
      );
      expect(lastEntry(byType.audit).gate, 3);

      final byId = harness(
        scope: webworkScope(allowedIds: {idScript}),
        scripts: true,
      );
      e = await refusal(byId.context, 'webwork_run_script', {
        'sectionId': idScript,
      });
      expect(e.code, AgentToolErrorCode.outOfScope);
      expect(lastEntry(byId.audit).gate, 4);
      expect(byId.document.sections.length, sampleDoc().sections.length);
    });
  });

  // ── (4) the D31-16 seam ───────────────────────────────────────────────────

  // ── (5) a group per write call ────────────────────────────────────────────

  group('WONEQR56-5 each plain write tool call is one D2 group (D35 §3.1 '
      'step 4)', () {
    test('WONEQR56-5-A: outside a run, a call that writes three fields is one '
        'undo entry', () async {
      final h = harness();
      final undo = WebworkUndoStack(h.document, labelText: scriptsText);
      await webworkAgentTools.invoke(h.context, 'webwork_update_section', {
        'sectionId': idNote,
        'headline': 'New',
        'content': {'format': 'appflowy-doc/1', 'blocks': <Object?>[]},
        'categories': ['+release'],
      });
      expect(undo.undoCount, 1);
      expect(undo.manager.nextUndoLabel, 'Agent: update section');
      await undo.undo();
      final note = h.document.sections[idNote]!;
      expect(note.headline, 'Release notes');
      expect(note.content, isEmpty);
      expect(note.categories, isEmpty);
    });

    test('WONEQR56-5-B: inside a run the calls\' groups nest into the run\'s '
        'one entry', () async {
      final h = harness();
      final undo = WebworkUndoStack(h.document);
      await h.context.runAtomically('Agent run', () async {
        await webworkAgentTools.invoke(h.context, 'webwork_update_section', {
          'sectionId': idNote,
          'headline': 'A',
          'categories': ['+a'],
        });
        await webworkAgentTools.invoke(h.context, 'webwork_create_section', {
          'type': 'list',
          'headline': 'B',
          'parentId': idRoot,
        });
      });
      expect(undo.undoCount, 1);
      expect(undo.manager.nextUndoLabel, 'Agent run');
      await undo.undo();
      expect(h.document.sections[idNote]!.headline, 'Release notes');
      expect(h.document.sections.length, sampleDoc().sections.length);
    });

    test('WONEQR56-5-C: a call over a replica opens no group — its writes are '
        'the owner\'s run group\'s to roll back', () async {
      final replica = sampleDoc();
      final forwarded = <WebworkDomCommand>[];
      final context = WebworkAgentToolContext(
        audit: AgentMemoryAuditLog(),
        invocation: webworkAgentInvocation(),
        documents: [
          WebworkAgentDocument(
            locator: locator,
            dom: WebworkScopedDom(
              replica,
              WebworkReplicaDomSink(replica, forwarded.add),
            ),
            document: replica,
            replica: true,
          ),
        ],
      );
      final undo = WebworkUndoStack(replica);
      await webworkAgentTools.invoke(context, 'webwork_update_section', {
        'sectionId': idNote,
        'headline': 'A',
        'categories': ['+a'],
      });
      expect(forwarded, hasLength(2));
      expect(
        undo.undoCount,
        2,
        reason: 'no call group on a replica: each write stands alone there',
      );
    });
  });

  // ── (6) defaultScope.allowedTypes, and E_TRANSACTION_FAILED's step ────────

  group('WONEQR56-6 agentTools.defaultScope.allowedTypes and the failed '
      'step of E_TRANSACTION_FAILED', () {
    test('WONEQR56-6-B: the setting reaches gate 3 through a minted '
        'invocation', () async {
      final document = sampleDoc();
      final context = WebworkAgentToolContext(
        audit: AgentMemoryAuditLog(),
        invocation: webworkAgentInvocation(
          settings: const WebworkAgentToolSettings(
            defaultScope: WebworkAgentDefaultScope(
              allowedTypes: {WebworkBodyKind.richtext},
            ),
          ),
        ),
        documents: [
          WebworkAgentDocument(
            locator: locator,
            dom: WebworkScopedDom(document, WebworkLocalDomSink(document)),
            document: document,
          ),
        ],
      );
      final e = await refusal(context, 'webwork_update_section', {
        'sectionId': idTodo,
        'headline': 'x',
      });
      expect(e.code, AgentToolErrorCode.outOfScope);
      await webworkAgentTools.invoke(context, 'webwork_update_section', {
        'sectionId': idNote,
        'headline': 'ok',
      });
      expect(document.sections[idNote]!.headline, 'ok');
    });

    test('WONEQR56-6-C: E_TRANSACTION_FAILED names the failed step, and the '
        'call\'s earlier steps are rolled back with it', () async {
      final h = harness(failAt: 2);
      final undo = WebworkUndoStack(h.document);
      final e = await refusal(h.context, 'webwork_update_section', {
        'sectionId': idNote,
        'headline': 'Half',
        'categories': ['+half'],
      });
      expect(e.code, AgentToolErrorCode.transactionFailed);
      expect(e.step, 2);
      expect(e.message, contains('Step 2'));
      expect(e.toMap()['step'], 2);
      expect(
        h.document.sections[idNote]!.headline,
        'Release notes',
        reason: 'step 1 was rolled back with the call',
      );
      expect(undo.undoCount, 0);
      final entries = h.audit.entries;
      expect(entries.first.op, 'updateHeadline');
      expect(entries.first.outcome, AgentAuditOutcome.rolledBack);
      expect(entries.last.outcome, AgentAuditOutcome.failed);
    });
  });
}
