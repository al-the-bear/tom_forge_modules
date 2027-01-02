/// woneqr56 in the shell: the source view shows the D1 §3.1 field-11 anchor and
/// refuses a change to it (S18); the Agent tools settings section edits
/// `agentTools.defaultScope.allowedTypes`, which reaches D31 gate 3 in a run;
/// and the audit viewer names the gate behind a denial.
library;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_core_agentic/agent_tools.dart';
import 'package:tom_core_storage/settings.dart';
import 'package:tom_core_storage/io.dart';
import 'package:tom_kdbx_store/tom_kdbx_store.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';
import 'package:tom_webwork_ui/tom_webwork_ui.dart';
import 'package:tom_llm/testing.dart';
import 'package:tom_llm/tom_llm.dart';

import 'support/ai_run_host.dart';
import 'package:tom_webwork_scripts/tom_webwork_scripts.dart';

import 'woneb17_typed_settings_test.dart' as w17;

const idRoot = '00000000-0000-4000-8000-0000000056d0';
const idText = '00000000-0000-4000-8000-0000000056d1';
const idTodo = '00000000-0000-4000-8000-0000000056d2';
const locator = '/docs/handbook.webwork';

class _ToolProvider extends LlmProvider {
  @override
  String get id => 'tool-provider';

  List<(String, Map<String, Object?>)> calls = [];
  final List<AgentToolResult> answers = [];

  @override
  bool get isAvailable => true;

  @override
  String? get unavailableReason => null;

  @override
  LlmCapabilities get capabilities => const LlmCapabilities(
    canComplete: true,
    canEmbed: false,
    canUseTools: true,
    maxContextTokens: 8000,
  );

  @override
  Stream<LlmEvent> run(LlmRequest request) =>
      llmFakeRun(request, _answer(request));

  Stream<String> _answer(LlmRequest request) async* {
    final binding = request.toolBinding! as AgentToolBinding;
    for (final (name, input) in calls) {
      answers.add(await binding.dispatch(name, input));
    }
    yield 'Done.';
  }

  @override
  Future<List<double>> embed(String text) => throw UnsupportedError('no');
}

WebworkDocument _doc() => WebworkDocument.of(
  rootId: idRoot,
  sections: [
    WebworkSection(
      id: idRoot,
      headline: 'Handbook',
      type: WebworkBodyKind.container,
      children: const [
        WebworkChild(ref: WebworkRef(sectionId: idText)),
        WebworkChild(ref: WebworkRef(sectionId: idTodo)),
      ],
    ),
    WebworkSection(
      id: idText,
      headline: 'Re: plans',
      type: WebworkBodyKind.richtext,
      content: {'format': webworkDocFormat, 'blocks': <Object?>[]},
      source: 'mail:acct/INBOX/42#2',
    ),
    WebworkSection(id: idTodo, headline: 'Chores', type: WebworkBodyKind.list),
  ],
);

({WebworkAppState app, _ToolProvider provider, WebworkDocument document})
_harness({
  WebworkAgentToolSettings agentTools = WebworkAgentToolSettings.defaults,
}) {
  final provider = _ToolProvider();
  final keys = WebworkKeyController(
    provider: TomKdbxKeyProvider(),
    store: TomInMemoryKeyStore(),
  );
  final app = WebworkAppState(
    workspace: WebworkWorkspaceController(),
    lifecycle: WebworkLifecycleController(
      keys: keys,
      backends: const [TomLocalFileSystemStorage()],
    ),
    keys: keys,
    ai: WebworkAiController(
      provider: provider,
      agentToolSettings: agentTools,
      persistAgentToolSettings: (_) async => true,
    ),
    scripts: WebworkScriptController(),
  );
  final document = _doc();
  app.workspace.openDocument(
    WebworkOpenDocument(locator: locator, document: document),
  );
  app.tabs.openSection(locator: locator, sectionId: idText);
  return (app: app, provider: provider, document: document);
}

void main() {
  group('WONEQR56-1-U the source view and field 11', () {
    test('WONEQR56-1-U-A: the anchor is in the source text, and a change to '
        'it is refused with the model untouched', () {
      final document = _doc();
      final text = webworkSectionSourceText(document.sections[idText]!);
      expect(text, contains('source: "mail:acct/INBOX/42#2"'));

      for (final edited in [
        text.replaceFirst('INBOX/42#2', 'INBOX/43'),
        text.replaceFirst(RegExp(r'source: .*\n'), ''),
      ]) {
        expect(
          () => webworkApplySectionSource(document, idText, edited),
          throwsA(
            isA<WebworkSourceEditRefused>().having(
              (e) => e.reason,
              'reason',
              contains('source anchor'),
            ),
          ),
        );
        expect(document.sections[idText]!.source, 'mail:acct/INBOX/42#2');
      }
    });

    test('WONEQR56-1-U-B: an edit to another field keeps the anchor', () {
      final document = _doc();
      final text = webworkSectionSourceText(document.sections[idText]!);
      webworkApplySectionSource(
        document,
        idText,
        text.replaceFirst('title: "Re: plans"', 'title: Plans'),
      );
      expect(document.sections[idText]!.headline, 'Plans');
      expect(document.sections[idText]!.source, 'mail:acct/INBOX/42#2');
    });
  });

  group('WONEQR56-6-U agentTools.defaultScope.allowedTypes in the shell', () {
    const agents = WebworkConfigurationIds.agentTools;

    testWidgets('WONEQR56-6-U-A: one choice per nameable type; leaving one '
        'out narrows the default scope, naming every kind lifts the '
        'restriction', (tester) async {
      final h = _harness();
      addTearDown(h.app.dispose);
      await w17.pumpTile(tester, h.app, agents);

      final every = [
        for (final type in WebworkAgentDefaultScope.nameableTypes) type.name,
      ];
      expect(w17.valueOf(h.app, agents, 'allowedTypes'), every);
      expect(every, isNot(contains('password')));
      expect(w17.isStored(h.app, agents, 'allowedTypes'), isFalse);

      await w17.setSetting(tester, h.app, agents, 'allowedTypes', [
        for (final name in every)
          if (name != 'list') name,
      ]);
      final narrowed = h.app.ai.agentToolSettings.defaultScope.allowedTypes!;
      expect(narrowed, isNot(contains(WebworkBodyKind.list)));
      expect(narrowed, contains(WebworkBodyKind.richtext));
      expect(
        webworkScopeTypesOf(h.app.ai.mintInvocation().scope),
        isNot(contains(WebworkBodyKind.list)),
      );
      expect(
        w17.valueOf(h.app, agents, 'allowedTypes'),
        isNot(contains('list')),
      );

      await w17.setSetting(tester, h.app, agents, 'allowedTypes', every);
      expect(h.app.ai.agentToolSettings.defaultScope.allowedTypes, isNull);
      expect(
        webworkScopeCoversWholeHandle(h.app.ai.mintInvocation().scope),
        isTrue,
      );
    });

    testWidgets('WONEQR56-6-U-B: the last kind left cannot be taken away', (
      tester,
    ) async {
      final h = _harness(
        agentTools: const WebworkAgentToolSettings(
          defaultScope: WebworkAgentDefaultScope(
            allowedTypes: {WebworkBodyKind.richtext},
          ),
        ),
      );
      addTearDown(h.app.dispose);
      await w17.pumpTile(tester, h.app, agents);
      expect(w17.valueOf(h.app, agents, 'allowedTypes'), ['richtext']);

      await w17.setSetting(tester, h.app, agents, 'allowedTypes', const []);

      expect(h.app.ai.agentToolSettings.defaultScope.allowedTypes, {
        WebworkBodyKind.richtext,
      });
      expect(w17.valueOf(h.app, agents, 'allowedTypes'), ['richtext']);
      expect(
        w17.said(await w17.stateOf(tester, h.app, agents)),
        contains('at least one kind of section must stay open to agents'),
      );
    });

    testWidgets('WONEQR56-6-U-C: a narrowed default scope reaches the run — a '
        'type outside it is E_OUT_OF_SCOPE, and the viewer names gate 3', (
      tester,
    ) async {
      final h = _harness(
        agentTools: const WebworkAgentToolSettings(
          defaultScope: WebworkAgentDefaultScope(
            allowedTypes: {WebworkBodyKind.container, WebworkBodyKind.richtext},
          ),
        ),
      );
      addTearDown(h.app.dispose);
      h.provider.calls = [
        ('webwork_get_section', {'sectionId': idText}),
        ('webwork_update_section', {'sectionId': idTodo, 'headline': 'No'}),
      ];
      await tester.pumpWidget(
        MaterialApp(
          home: WebworkAppScope(
            state: h.app,
            child: const Scaffold(body: SafeArea(child: AiRunHost())),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('webwork-action-ai')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('webwork-ai-agent')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('webwork-agent-run-instruction')),
        'Rename the chores',
      );
      await tester.tap(find.byKey(const Key('webwork-agent-run-start')));
      await tester.pumpAndSettle();

      expect(h.provider.answers[0].isError, isFalse);
      expect(
        (h.provider.answers[0].value! as Map)['source'],
        'mail:acct/INBOX/42#2',
        reason: 'the fragment a tool reads carries field 11',
      );
      expect(h.provider.answers[1].toText(), contains('E_OUT_OF_SCOPE'));
      expect(h.provider.answers[1].toText(), contains('gate 3'));
      expect(h.document.sections[idTodo]!.headline, 'Chores');

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: WebworkAuditViewer(audit: h.app.audit)),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('type-out-of-scope · gate 3'), findsOneWidget);
    });
  });
}
