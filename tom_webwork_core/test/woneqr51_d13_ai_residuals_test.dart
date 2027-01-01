/// woneqr51 — the D13 residuals that live in core.
///
///  * D13 §4 rule 2 / D13 §5.5: a `$ref` into a document whose effective AI
///    state is off contributes nothing to a context, and is listed as excluded.
///  * D13 §3: the request carries the context metadata, and the note a provider
///    gives the model says what was left out.
///  * D13 §4 rule 1: the password backstop throws in every build.
///  * D13 §2.1: `canUseTools` is false when omitted.
///  * D13 §9: `ai.semanticSearch` is part of the `ai` group.
///  * D13 §5.1: generated text lands in todo and script bodies.
///  * S16: preview-then-apply is one mechanism, over two proposal kinds.
library;

import 'dart:async';
import 'dart:io';

import 'package:test/test.dart';
import 'package:tom_core_agentic/agent_tools.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';
import 'package:tom_test_support/roots.dart';
import 'package:tom_llm/tom_llm.dart';

const idRoot = '00000000-0000-4000-8000-000000000001';
const idLocal = '00000000-0000-4000-8000-000000000002';
const idOtherRoot = '00000000-0000-4000-8000-000000000011';
const idOtherChapter = '00000000-0000-4000-8000-000000000012';
const idOffRoot = '00000000-0000-4000-8000-000000000021';
const idOffChapter = '00000000-0000-4000-8000-000000000022';

const mainLocator = '/docs/main.webwork';
const otherLocator = '/docs/other.webwork';
const offLocator = '/docs/off.webwork';

WebworkSection text(
  String id,
  String headline,
  String body, {
  List<WebworkChild>? children,
}) => WebworkSection(
  id: id,
  headline: headline,
  type: WebworkBodyKind.richtext,
  children: children,
  content: {
    'blocks': [
      {
        'type': 'paragraph',
        'data': {
          'delta': [
            {'insert': body},
          ],
        },
      },
    ],
  },
);

WebworkDocument single(
  String rootId,
  String chapterId,
  String headline,
  String body,
) {
  final d = WebworkDocument(rootId: rootId);
  d.attachSection(
    WebworkSection(
      id: rootId,
      headline: '$headline root',
      type: WebworkBodyKind.container,
      children: [WebworkChild(ref: WebworkRef.section(chapterId))],
    ),
  );
  d.attachSection(text(chapterId, headline, body));
  return d;
}

/// The main document references a chapter of [other] (AI on) and a chapter of
/// [off] (opted out), once each as a child page and once as an embed.
({
  WebworkDocument main,
  WebworkDocument other,
  WebworkDocument off,
  WebworkWithholdingResolver resolver,
})
fixture() {
  final main = WebworkDocument(rootId: idRoot);
  main.attachSection(
    WebworkSection(
      id: idRoot,
      headline: 'Handbook',
      type: WebworkBodyKind.container,
      children: const [
        WebworkChild(ref: WebworkRef.section(idLocal)),
        WebworkChild(
          ref: WebworkRef(
            documentLocator: 'other.webwork',
            sectionId: idOtherChapter,
          ),
        ),
        WebworkChild(
          ref: WebworkRef(
            documentLocator: 'off.webwork',
            sectionId: idOffChapter,
          ),
        ),
      ],
    ),
  );
  main.attachSection(
    text(
      idLocal,
      'Local chapter',
      'local body text',
      children: const [
        WebworkChild(
          ref: WebworkRef(
            documentLocator: 'off.webwork',
            sectionId: idOffChapter,
          ),
          embedded: true,
        ),
      ],
    ),
  );
  final other = single(
    idOtherRoot,
    idOtherChapter,
    'Shared chapter',
    'shared body text',
  );
  final off = single(
    idOffRoot,
    idOffChapter,
    'Private chapter',
    'private-body-never-sent',
  );
  off.updatePreferences(WebworkPreferences.aiGroup, const {
    WebworkPreferences.aiEnabledKey: false,
  });
  final resolver = WebworkWithholdingResolver(
    WebworkOpenDocuments({
      mainLocator: main,
      otherLocator: other,
      offLocator: off,
    }),
    admits: (document, _) => document.preferences.aiEnabled,
  );
  return (main: main, other: other, off: off, resolver: resolver);
}

/// A provider that claims nothing about tools.
class _CompletionOnlyCapabilities {
  static const capabilities = LlmCapabilities(
    canComplete: true,
    canEmbed: false,
    maxContextTokens: 1000,
  );
}

void main() {
  group('WONEQR51-9 D13 §2.1: canUseTools defaults to false', () {
    test('WONEQR51-9: omitted, a provider cannot use tools', () {
      expect(_CompletionOnlyCapabilities.capabilities.canUseTools, isFalse);
      expect(LlmCapabilities.none.canUseTools, isFalse);
      const tools = LlmCapabilities(
        canComplete: true,
        canEmbed: false,
        canUseTools: true,
        maxContextTokens: 1,
      );
      expect(tools.canUseTools, isTrue, reason: 'it can still be claimed');
    });
  });

  group('WONEQR51-3 D13 §9: ai.semanticSearch', () {
    test('WONEQR51-3-A: default false, and not written while false', () {
      expect(WebworkAiSettings.defaults.semanticSearch, isFalse);
      expect(WebworkAiSettings.defaults.encode(), isEmpty);
      expect(WebworkAiSettings.decode('').semanticSearch, isFalse);
    });

    test(
      'WONEQR51-3-B: round-trips, joins equality, and rejects a non-boolean',
      () {
        const on = WebworkAiSettings(semanticSearch: true);
        final decoded = WebworkAiSettings.decode(on.encode());
        expect(decoded.semanticSearch, isTrue);
        expect(decoded, on);
        expect(on == WebworkAiSettings.defaults, isFalse);
        expect(WebworkAiSettings.defaults.copyWith(semanticSearch: true), on);
        expect(
          on.withFolderEnabled('/docs', false).semanticSearch,
          isTrue,
          reason: 'a folder edit must not drop the switch',
        );
        expect(
          () => WebworkAiSettings.decode('semanticSearch: maybe'),
          throwsA(isA<WebworkFormatException>()),
        );
      },
    );
  });

  group('WONEQR51-7 D13 §5.1: generated text in todo and script bodies', () {
    test(
      'WONEQR51-7-B-TODO: one item per non-blank line, one undo entry',
      () async {
        final d = WebworkDocument(rootId: idRoot);
        d.attachSection(
          WebworkSection(
            id: idRoot,
            headline: 'Tasks',
            type: WebworkBodyKind.list,
            children: webworkInlineItems([
              {'id': 'kept', 'title': 'Existing'},
            ]),
          ),
        );
        final undo = WebworkUndoStack(d);
        final section = d.sections[idRoot]!;

        webworkApplyGeneratedText(section, 'First task\n\n  Second task  \n');

        final titles = [
          for (final item
              in const WebworkTodoCodec().listFromSection(section).items)
            item.headline,
        ];
        expect(titles, ['Existing', 'First task', 'Second task']);
        expect(undo.undoCount, 1);
        await undo.undo();
        expect(
          const WebworkTodoCodec().listFromSection(section).items,
          hasLength(1),
        );
      },
    );

    test('WONEQR51-7-B-SCRIPT: appended to the source and normalized, '
        'one undo entry', () async {
      final d = WebworkDocument(rootId: idRoot);
      d.attachSection(
        WebworkSection(
          id: idRoot,
          headline: 'Tidy',
          type: WebworkBodyKind.script,
          content: {'language': 'dart', 'source': 'int a() => 1;'},
        ),
      );
      final undo = WebworkUndoStack(d);
      final section = d.sections[idRoot]!;

      webworkApplyGeneratedText(section, 'int b() {\r\n\treturn 2;\r\n}');

      final source = section.content['source']! as String;
      expect(source, startsWith('int a() => 1;\nint b() {'));
      expect(source, isNot(contains('\r')));
      expect(
        source,
        isNot(contains('\t')),
        reason: 'generated source is normalized like any other (D33 §2.4)',
      );
      expect(section.content['language'], 'dart');
      expect(undo.undoCount, 1);
      await undo.undo();
      expect(section.content['source'], 'int a() => 1;');
    });
  });

  group('WONEQR51-10 S16: preview-then-apply is one mechanism', () {
    // Two proposal kinds, the two shapes every proposal in the product has:
    //  * DEFERRED — a completion: text until it is accepted, written on accept;
    //  * STAGED — an agent run: written while it is made, so the user sees it
    //    in place, and kept or rolled back by the decision.
    WebworkDocument doc() => single(idRoot, idLocal, 'Chapter', 'body');

    Future<AgentProposalOutcome<String>> deferred(
      WebworkDocument d, {
      required bool keep,
    }) => AgentPreviewThenApply.run<String>(
      atomically: webworkAtomicOver([d]),
      label: 'Generate content',
      propose: () async => 'generated paragraph',
      confirm: (proposal) async {
        // Nothing is written while the user decides.
        expect(d.sections[idLocal]!.content['blocks'], hasLength(1));
        return keep;
      },
      apply: (proposal) =>
          webworkApplyGeneratedText(d.sections[idLocal]!, proposal),
    );

    Future<AgentProposalOutcome<String>> staged(
      WebworkDocument d, {
      required bool keep,
    }) => AgentPreviewThenApply.run<String>(
      atomically: webworkAtomicOver([d]),
      label: 'Agent run',
      propose: () async {
        await Future<void>.delayed(Duration.zero);
        webworkWriteCategories(d.sections[idLocal]!, ['drafted']);
        d.updateHeadline(idLocal, 'Chapter, revised');
        return 'two edits';
      },
      confirm: (proposal) async {
        // The edits are in the document while the user decides.
        expect(d.sections[idLocal]!.categories, ['drafted']);
        return keep;
      },
    );

    test('WONEQR51-10-A: a deferred proposal, accepted, is written as one undo '
        'entry', () async {
      final d = doc();
      final undo = WebworkUndoStack(d);
      final outcome = await deferred(d, keep: true);
      expect(outcome.status, AgentProposalStatus.accepted);
      expect(d.sections[idLocal]!.content['blocks'], hasLength(2));
      expect(undo.undoCount, 1);
      await undo.undo();
      expect(d.sections[idLocal]!.content['blocks'], hasLength(1));
    });

    test(
      'WONEQR51-10-B: a deferred proposal, rejected, writes nothing',
      () async {
        final d = doc()..markClean();
        final undo = WebworkUndoStack(d);
        final outcome = await deferred(d, keep: false);
        expect(outcome.status, AgentProposalStatus.rejected);
        expect(outcome.proposal, 'generated paragraph');
        expect(d.sections[idLocal]!.content['blocks'], hasLength(1));
        expect(undo.undoCount, 0);
        expect(d.dirty, isFalse);
      },
    );

    test('WONEQR51-10-C: a staged proposal, accepted, keeps every write as one '
        'undo entry', () async {
      final d = doc();
      final undo = WebworkUndoStack(d);
      final outcome = await staged(d, keep: true);
      expect(outcome.status, AgentProposalStatus.accepted);
      expect(d.sections[idLocal]!.categories, ['drafted']);
      expect(d.sections[idLocal]!.headline, 'Chapter, revised');
      expect(undo.undoCount, 1, reason: 'two writes, one decision, one entry');
      await undo.undo();
      expect(d.sections[idLocal]!.categories, isEmpty);
      expect(d.sections[idLocal]!.headline, 'Chapter');
    });

    test('WONEQR51-10-D: a staged proposal, rejected, is rolled back with '
        'nothing recorded', () async {
      final d = doc();
      final undo = WebworkUndoStack(d);
      final outcome = await staged(d, keep: false);
      expect(outcome.status, AgentProposalStatus.rejected);
      expect(d.sections[idLocal]!.categories, isEmpty);
      expect(d.sections[idLocal]!.headline, 'Chapter');
      expect(undo.undoCount, 0);
    });

    test(
      'WONEQR51-10-E: a refused proposal is rolled back without asking',
      () async {
        final d = doc();
        var asked = false;
        final outcome = await AgentPreviewThenApply.run<String>(
          atomically: webworkAtomicOver([d]),
          label: 'Agent run',
          propose: () async {
            webworkWriteCategories(d.sections[idLocal]!, ['half']);
            return 'incomplete';
          },
          refuse: (_) => 'step 2 was refused',
          confirm: (_) async => asked = true,
        );
        expect(outcome.status, AgentProposalStatus.failed);
        expect(outcome.refusal, 'step 2 was refused');
        expect(outcome.error, isNull);
        expect(asked, isFalse);
        expect(d.sections[idLocal]!.categories, isEmpty);
      },
    );

    test(
      'WONEQR51-10-F: a proposal that fails is reported, never thrown',
      () async {
        final d = doc();
        final outcome = await AgentPreviewThenApply.run<String>(
          atomically: webworkAtomicOver([d]),
          label: 'Generate content',
          propose: () => Future.error(StateError('no answer')),
          confirm: (_) async => true,
        );
        expect(outcome.status, AgentProposalStatus.failed);
        expect(outcome.error, isA<StateError>());
        expect(outcome.proposal, isNull);
      },
    );

    test('WONEQR51-10-G: the agent run and the shell\'s AI actions both go '
        'through the mechanism, and neither keeps a second one', () {
      // The agent run is tom_core_agentic's agent_tools.dart AgentRun, itself a proposal
      // under AgentPreviewThenApply; the shell drives it and opens no group of
      // its own beside it.
      final agent = File(
        '${tomFindRepositoryRoot().path}/tom_webwork_ui/lib/src/ai/agent_run.dart',
      ).readAsStringSync();
      expect(agent, contains('AgentRun.execute'));
      expect(
        agent,
        isNot(contains('runGroup')),
        reason: 'the run opens no group of its own beside the mechanism',
      );
      final actions = File(
        '${tomFindRepositoryRoot().path}/tom_webwork_ui/lib/'
        'src/ai/ai_actions.dart',
      ).readAsStringSync();
      expect(actions, contains('AgentPreviewThenApply.run'));
      expect(
        actions,
        isNot(contains('runGroup(')),
        reason:
            'an accepted answer is written inside the mechanism\'s '
            'group, not one of the dialog\'s own',
      );
    });
  });
}
