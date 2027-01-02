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

import 'dart:io';

import 'package:test/test.dart';
import 'package:tom_crypto/protected_value.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';
import 'package:tom_webwork_export/tom_webwork_export.dart';

import 'support/texts.dart';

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

void main() {
  group(
    'WONEQR51-2 D13 §4 rule 2: an opted-out document contributes nothing',
    () {
      test(
        'WONEQR51-2-A: a child \$ref and an embed into it are absent from the '
        'text and listed as excluded',
        () {
          final f = fixture();
          final context = const WebworkAiContextAssembler().assemble(
            f.main,
            idRoot,
            resolver: f.resolver,
          );

          expect(
            context.text,
            contains('shared body text'),
            reason: 'an allowed document still contributes',
          );
          expect(context.text, contains('local body text'));
          expect(context.text, isNot(contains('private-body-never-sent')));
          expect(
            context.text,
            isNot(contains('Private chapter')),
            reason: 'the headline is the document\'s content too',
          );
          expect(
            context.text,
            isNot(contains('unopened')),
            reason:
                'no marker: an "unopened document" marker would tell the '
                'model something could be loaded, and nothing may',
          );
          expect(
            context.metadata.excludedSectionIds,
            [idOffChapter, idOffChapter],
            reason:
                'the embed in the local chapter and the child page, in walk '
                'order',
          );
          expect(
            context.metadata.elidedSectionIds,
            isEmpty,
            reason: 'exclusion is not budget truncation',
          );
          expect(context.metadata.truncated, isFalse);
        },
      );

      test('WONEQR51-2-B: a document that is itself withheld yields no context '
          'and names its focus as excluded', () {
        final f = fixture();
        final context = const WebworkAiContextAssembler().assemble(
          f.off,
          idOffChapter,
          resolver: f.resolver,
        );
        expect(context.text, isEmpty);
        expect(context.metadata.excludedSectionIds, [idOffChapter]);
      });

      test('WONEQR51-2-C: without a withholding resolver nothing is excluded — '
          'print and copy keep their markers', () {
        final f = fixture();
        final stream = WebworkSerializeVisitor().serialize(
          f.main,
          idRoot,
          resolver: f.resolver.inner,
        );
        expect(stream.excludedSectionIds, isEmpty);
        final rendered = [for (final page in stream.pages) page.sectionId];
        expect(
          rendered,
          contains(idOffChapter),
          reason:
              'anti-vacuity: the opted-out chapter is reachable, so its '
              'absence above is the resolver\'s doing',
        );
      });

      test('WONEQR51-2-D: a reference that is merely not loaded is still a '
          'marker, not an exclusion', () {
        final f = fixture();
        final resolver = WebworkWithholdingResolver(
          WebworkOpenDocuments({mainLocator: f.main, otherLocator: f.other}),
          admits: (document, _) => document.preferences.aiEnabled,
        );
        final context = const WebworkAiContextAssembler().assemble(
          f.main,
          idRoot,
          resolver: resolver,
          text: exportText,
        );
        expect(context.metadata.excludedSectionIds, isEmpty);
        expect(context.text, contains('unopened document'));
      });
    },
  );

  group('WONEQR51-4 D13 §3: the request carries the context metadata', () {
    test(
      'WONEQR51-4-A: a request defaults to "no context" metadata and carries '
      'what it is given',
      () {
        final bare = webworkAiRequest(
          task: WebworkAiTask.generate,
          instruction: 'x',
        );
        expect(bare.context.length, 0);
        expect(bare.context.elidedCount, 0);
        expect(bare.context.excludedCount, 0);

        final f = fixture();
        final context = const WebworkAiContextAssembler().assemble(
          f.main,
          idRoot,
          resolver: f.resolver,
        );
        final request = webworkAiRequest(
          task: WebworkAiTask.summarize,
          instruction: 'Summarize.',
          context: context.text,
          contextMetadata: context.metadata,
          text: exportText,
        );
        expect(request.context.excludedCount, 2);
        expect(request.prompt.system, contains(idOffChapter));
      },
    );

    test('WONEQR51-4-B: the elision note names elided and excluded sections '
        'by id, and is null when nothing was left out', () {
      expect(webworkAiElisionNote(WebworkAiContextMetadata.none), isNull);
      final note = exportText(
        webworkAiElisionNote(
          const WebworkAiContextMetadata(
            approxTokens: 10,
            truncated: true,
            elidedSectionIds: ['a1', 'a2'],
            excludedSectionIds: ['x1'],
          ),
        )!,
      );
      expect(note, contains('fit the context budget (2): a1, a2'));
      expect(note, contains('AI is switched off'));
      expect(note, contains('(1): x1'));
    });

    test('WONEQR51-4-C: a budget elision and an exclusion are reported side by '
        'side', () {
      final f = fixture();
      final context = const WebworkAiContextAssembler().assemble(
        f.main,
        idRoot,
        resolver: f.resolver,
        maxContextTokens: 8,
      );
      expect(context.metadata.truncated, isTrue);
      expect(context.metadata.elidedSectionIds, isNotEmpty);
      expect(context.metadata.excludedSectionIds, contains(idOffChapter));
      final note = exportText(webworkAiElisionNote(context.metadata)!);
      expect(note, contains(context.metadata.elidedSectionIds.first));
    });
  });

  group('WONEQR51-8 D13 §4 rule 1: the password backstop throws in every build', () {
    WebworkDocument passwordDocument() =>
        WebworkDocument(rootId: idRoot)..attachSection(
          WebworkSection(
            id: idRoot,
            headline: 'My login',
            type: WebworkBodyKind.password,
            content: {'password': TomProtectedValue.of('hunter2')},
          ),
        );

    final leaky = WebworkAiContextAssembler(
      renderer:
          ({
            required document,
            required rootId,
            required resolver,
            text = webworkUnresolvedText,
          }) => WebworkContextRendering(
            pages: [
              WebworkContextPage(
                sectionId: rootId,
                path: [rootId],
                headingLevel: 1,
                text:
                    '# My login\n\n'
                    '${WebworkPasswordFields.of(document.sections[rootId]!).revealPassword()}',
              ),
            ],
          ),
    );

    test('WONEQR51-8-A: a leaking rendering raises the dedicated error, which '
        'is not an AssertionError', () {
      expect(
        () => leaky.assemble(passwordDocument(), idRoot),
        throwsA(
          isA<WebworkAiPasswordContextError>()
              .having((e) => e.sectionId, 'sectionId', idRoot)
              .having((e) => e, 'not an assert', isNot(isA<AssertionError>())),
        ),
      );
    });

    /// A main document whose child is a password section in ANOTHER document.
    ({WebworkDocument main, WebworkDocumentResolver resolver}) crossDocument() {
      final main = WebworkDocument(rootId: idRoot)
        ..attachSection(
          WebworkSection(
            id: idRoot,
            headline: 'Ops',
            type: WebworkBodyKind.container,
            children: const [
              WebworkChild(
                ref: WebworkRef(
                  documentLocator: 'vault.webwork',
                  sectionId: idOffChapter,
                ),
              ),
            ],
          ),
        );
      final vault = WebworkDocument(rootId: idOffRoot)
        ..attachSection(
          WebworkSection(
            id: idOffRoot,
            headline: 'Vault',
            type: WebworkBodyKind.container,
            children: const [
              WebworkChild(ref: WebworkRef.section(idOffChapter)),
            ],
          ),
        )
        ..attachSection(
          WebworkSection(
            id: idOffChapter,
            headline: 'Router login',
            type: WebworkBodyKind.password,
            content: {
              'username': 'admin-x9',
              'password': TomProtectedValue.of('hunter2-x9'),
            },
          ),
        );
      return (
        main: main,
        resolver: WebworkOpenDocuments({
          mainLocator: main,
          '/docs/vault.webwork': vault,
        }),
      );
    }

    test('WONEQR51-8-B: the assembler holds no assert a release build would '
        'strip', () {
      final source = File(
        'lib/src/ai/context_assembler.dart',
      ).readAsStringSync();
      expect(RegExp(r'\bassert\s*\(').hasMatch(source), isFalse);
    });

    test('WONEQR51-8-C: a password page reached through a \$ref into another '
        'document is checked too', () {
      final f = crossDocument();
      // The real rendering, with the cross-document password page given a
      // body — what a projection that leaked would produce.
      final leaky = WebworkAiContextAssembler(
        renderer:
            ({
              required document,
              required rootId,
              required resolver,
              text = webworkUnresolvedText,
            }) {
              final real = webworkRenderContext(
                document: document,
                rootId: rootId,
                resolver: resolver,
                text: text,
              );
              return WebworkContextRendering(
                pages: [
                  for (final page in real.pages)
                    page.section?.type == WebworkBodyKind.password
                        ? WebworkContextPage(
                            sectionId: page.sectionId,
                            path: page.path,
                            headingLevel: page.headingLevel,
                            section: page.section,
                            text: '${page.text}\n\nhunter2-x9',
                          )
                        : page,
                ],
              );
            },
      );
      expect(
        f.main.sections.containsKey(idOffChapter),
        isFalse,
        reason: 'the password section is not in the focus\'s document',
      );
      expect(
        () => leaky.assemble(f.main, idRoot, resolver: f.resolver),
        throwsA(
          isA<WebworkAiPasswordContextError>().having(
            (e) => e.sectionId,
            'sectionId',
            idOffChapter,
          ),
        ),
      );
    });

    test('WONEQR51-8-D: the title-only page of a cross-document password '
        'section passes', () {
      final f = crossDocument();
      final context = const WebworkAiContextAssembler().assemble(
        f.main,
        idRoot,
        resolver: f.resolver,
      );
      expect(
        context.text,
        contains('Router login'),
        reason: 'anti-vacuity: the password page is in the walk',
      );
      expect(context.text, isNot(contains('hunter2-x9')));
      expect(context.text, isNot(contains('admin-x9')));
    });
  });
}
