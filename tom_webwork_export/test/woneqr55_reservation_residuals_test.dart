/// woneqr55 — the D25 / D29 / D23 wave-1 reservation residuals.
///
/// Format and IR shape only; nothing here has a user-facing surface.
///
/// 1. D25 §10.2 / D1 §3.4: a dataset body encodes in canonical order — schema
///    entries' keys declared, records and views by `id`, view keys
///    `id, name, renderer, filter, sort, groupBy` — and the view-descriptor
///    model writes the same bytes the codec does.
/// 2. D25 §2.2: a record id must be a UUID; a `#<uuid>` naming a record
///    resolves to its dataset section and record through `resolveRecordRef`,
///    and `resolveRef` (the section path) is unchanged.
/// 3. D25 §11: the index contract never answers for a password section.
/// 4. S21: `webworkRenderBackendStream` hands a backend the page IR for
///    `office` / `htmlSite`; a backend written only against the barrel
///    consumes it and the slide-list IR.
/// 5. S22: `WebworkExportBackendAvailability` reports target → available.
/// 6. D23: a password section is excluded under the `office` target.
library;

import 'package:test/test.dart';
import 'package:tom_basics/utilities.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';
import 'package:yaml/yaml.dart' as yaml;
import 'package:tom_webwork_export/tom_webwork_export.dart';

import 'support/texts.dart';

const idRoot = 'a5500000-0000-4000-8000-000000000001';
const idData = 'a5500000-0000-4000-8000-000000000002';
const idText = 'a5500000-0000-4000-8000-000000000003';
const idLogin = 'a5500000-0000-4000-8000-000000000004';
const idRecA = 'a5500000-0000-4000-8000-0000000000a1';
const idRecB = 'a5500000-0000-4000-8000-0000000000b2';
const idRecC = 'a5500000-0000-4000-8000-0000000000c3';
const idViewA = 'a5500000-0000-4000-8000-0000000000fa';
const idViewB = 'a5500000-0000-4000-8000-0000000000fb';
final t0 = DateTime.utc(2026, 10, 5, 9);

const codec = WebworkSectionCodec();

Map<String, Object?> prose(String words) => {
  'format': webworkDocFormat,
  'blocks': [
    {
      'type': WebworkBlockType.paragraph.wire,
      'data': {
        'delta': [
          {'insert': words},
        ],
      },
    },
  ],
};

/// A dataset body written in deliberately scrambled order everywhere the
/// canonical form fixes one.
Map<String, Object?> scrambledBody() => {
  'views': [
    {
      'sort': [
        {'asc': false, 'key': 'name'},
      ],
      'groupBy': 'tier',
      'renderer': 'board',
      'zeta': 1,
      'name': 'Pipeline',
      'id': idViewB,
    },
    {
      'filter': {'tier': 'gold', 'category': 'work'},
      'renderer': 'list',
      'name': 'Gold',
      'id': idViewA,
    },
  ],
  'records': [
    {'tier': 'silver', 'name': 'Globex', 'id': idRecC},
    {'name': 'Acme', 'id': idRecA, 'tier': 'gold'},
    {'id': idRecB.toUpperCase(), 'name': 'Initech'},
  ],
  'schema': [
    {
      'options': ['gold', 'silver'],
      'type': 'select',
      'name': 'tier',
    },
    {'type': 'text', 'name': 'name'},
  ],
};

WebworkSection datasetSection(Map<String, Object?> content) => WebworkSection(
  id: idData,
  headline: 'Clients',
  type: WebworkBodyKind.dataset,
  created: t0,
  updated: t0,
  content: content,
);

/// The decoded `content` of [section]'s fragment, keys in emitted order.
Map<String, Object?> emittedContent(WebworkSection section) =>
    (tomYamlToPlain(yaml.loadYaml(codec.encode(section)))
            as Map<String, Object?>)['content']!
        as Map<String, Object?>;

/// Root (text) → dataset, a text page with a slide marker, a password.
WebworkDocument handbook() {
  final document = WebworkDocument(rootId: idRoot);
  void add(
    String id,
    String headline,
    WebworkBodyKind type, {
    Map<String, Object?>? content,
    List<WebworkChild> children = const [],
    WebworkPresentation? presentation,
  }) => document.attachSection(
    WebworkSection(
      id: id,
      headline: headline,
      type: type,
      created: t0,
      updated: t0,
      content: content,
      children: children,
      presentation: presentation,
    ),
  );
  add(
    idRoot,
    'Handbook',
    WebworkBodyKind.richtext,
    content: prose('Welcome.'),
    children: [
      for (final id in [idData, idText, idLogin])
        WebworkChild(ref: WebworkRef.section(id)),
    ],
  );
  add(idData, 'Clients', WebworkBodyKind.dataset, content: scrambledBody());
  add(
    idText,
    'Roadmap',
    WebworkBodyKind.richtext,
    content: prose('Ship it.'),
    presentation: const WebworkPresentation(slide: true),
  );
  add(
    idLogin,
    'Bank login',
    WebworkBodyKind.password,
    content: const {'secret': 'hunter2-never-exported'},
  );
  return document;
}

/// A backend this build does not have — written against the public barrel
/// only, and never naming the visitor (S10). It renders the page IR as an
/// outline and the slide-list IR as a deck summary.
class OutlineBackend {
  String renderPages(WebworkSerializedStream stream) => [
    for (final page in stream.pages)
      for (final block in page.blocks) _line(block),
  ].join('\n');

  String renderDeck(WebworkSlideList deck) => [
    for (final slide in deck.slides)
      '[${slide.slideIndex}] ${slide.sectionUuid}: '
          '${slide.page.blocks.whereType<WebworkHeadingBlock>().first.text}',
  ].join('\n');

  String _line(WebworkSerializedBlock block) => switch (block) {
    WebworkHeadingBlock(:final level, :final text) => '${'#' * level} $text',
    WebworkParagraphBlock(:final text) => text,
    WebworkTableBlock(:final rows) =>
      rows.map((row) => row.join(' | ')).join('\n'),
    WebworkMarkerBlock(:final kind) => '<${kind.name}>',
    _ => '<${block.runtimeType}>',
  };
}

void main() {
  group('4 — S21 the IR, consumable by an unanticipated backend', () {
    test('WONEQR55-4-A: the stream for office and htmlSite is the page IR '
        '[1005]', () {
      final document = handbook();
      for (final target in WebworkBackendTarget.values) {
        final stream = webworkRenderBackendStream(
          document: document,
          rootId: idRoot,
          target: target,
          text: exportText,
        );
        expect(
          [for (final p in stream.pages) p.sectionId],
          [idRoot, idData, idText, idLogin],
        );
        expect(stream.pages.first.blocks.first, isA<WebworkHeadingBlock>());
      }
      expect(
        WebworkBackendTarget.office.serializeTarget,
        WebworkSerializeTarget.office,
      );
      expect(
        WebworkBackendTarget.htmlSite.serializeTarget,
        WebworkSerializeTarget.htmlSite,
      );

      final shallow = webworkRenderBackendStream(
        document: document,
        rootId: idRoot,
        target: WebworkBackendTarget.htmlSite,
        scope: WebworkSerializeScope.thisPage,
        text: exportText,
      );
      expect([for (final p in shallow.pages) p.sectionId], [idRoot]);
    });

    test('WONEQR55-4-B: a test-local backend renders the page IR and the '
        'slide-list IR [1005]', () {
      final document = handbook();
      final backend = OutlineBackend();

      final outline = backend.renderPages(
        webworkRenderBackendStream(
          document: document,
          rootId: idRoot,
          target: WebworkBackendTarget.office,
          text: exportText,
        ),
      );
      expect(outline.split('\n'), [
        '# Handbook',
        'Welcome.',
        '## Clients',
        'tier | name',
        // Stored order: canonical order is the file's, not the reading's.
        'silver | Globex',
        'gold | Acme',
        ' | Initech',
        '## Roadmap',
        'Ship it.',
        '<passwordExcluded>',
      ]);

      final deck = backend.renderDeck(
        webworkSlideList(
          document: document,
          rootId: idRoot,
          filter: WebworkDeckFilter.slides,
        ),
      );
      expect(deck, '[0] $idText: Roadmap');
    });
  });

  group('5 — S22 programmatic availability', () {
    test('WONEQR55-5: the report is total over its targets and names the '
        'reasons [1005]', () {
      final both = WebworkExportBackendAvailability.forPrint(
        canPrint: true,
        canWriteFiles: true,
      );
      expect(both.available, WebworkPrintTarget.values.toSet());
      expect(both.of(WebworkPrintTarget.printer).reason, isNull);

      final printOnly = WebworkExportBackendAvailability.forPrint(
        canPrint: true,
        canWriteFiles: false,
      );
      expect(printOnly.available, {WebworkPrintTarget.printer});
      expect(printOnly.isAvailable(WebworkPrintTarget.htmlFile), isFalse);
      expect(
        exportText(printOnly.of(WebworkPrintTarget.htmlFile).reason),
        contains('cannot write files'),
      );

      final none = WebworkExportBackendAvailability.forPrint(
        canPrint: false,
        canWriteFiles: false,
      );
      expect(none.anyAvailable, isFalse);
      expect(none.targets.keys, WebworkPrintTarget.values);

      final later = WebworkExportBackendAvailability.forBackends();
      expect(later.anyAvailable, isFalse);
      expect(
        exportText(later.of(WebworkBackendTarget.office).reason),
        contains('D23'),
      );
      expect(
        exportText(later.of(WebworkBackendTarget.htmlSite).reason),
        contains('D29'),
      );

      expect(
        () => WebworkExportBackendAvailability(WebworkPrintTarget.values, {
          WebworkPrintTarget.printer:
              const WebworkExportAvailability.available(),
        }),
        throwsArgumentError,
        reason: 'a report with a missing line is refused, not partial',
      );
    });
  });

  group('6 — D23 passwords excluded from office export', () {
    test('WONEQR55-6: a password section is excluded under the office target '
        '[1005]', () {
      final stream = webworkRenderBackendStream(
        document: handbook(),
        rootId: idRoot,
        target: WebworkBackendTarget.office,
        text: exportText,
      );
      final login = stream.pages.singleWhere((p) => p.sectionId == idLogin);
      expect(login.blocks, hasLength(1));
      expect(
        (login.blocks.single as WebworkMarkerBlock).kind,
        WebworkMarkerKind.passwordExcluded,
      );
      final text = webworkSerializedTextLines(stream.blocks).join('\n');
      expect(text, isNot(contains('hunter2')));
      expect(
        text,
        isNot(contains('Bank login')),
        reason: 'not even the title, outside the context target',
      );
      expect(exportText(stream.warnings.single), contains('excluded'));
    });
  });
}
