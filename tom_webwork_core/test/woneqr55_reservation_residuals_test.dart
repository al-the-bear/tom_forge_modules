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

/// The decoded `body` of [section]'s fragment, keys in emitted order.
Map<String, Object?> emittedContent(WebworkSection section) =>
    (tomYamlToPlain(yaml.loadYaml(codec.encode(section)))
            as Map<String, Object?>)['body']!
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

void main() {
  group('1 — D25 §10.2 canonical dataset order', () {
    test('WONEQR55-1-A: records and views by id, schema entries keyed in '
        'declared order [1005]', () {
      final content = emittedContent(datasetSection(scrambledBody()));
      expect(content.keys, ['schema', 'records', 'views']);

      final schema = (content['schema']! as List).cast<Map<String, Object?>>();
      // Listed order kept — it is the column order — keys declared.
      expect([for (final p in schema) p['name']], ['tier', 'name']);
      expect(schema.first.keys, ['name', 'type', 'options']);
      expect(schema.last.keys, ['name', 'type']);

      final records = (content['records']! as List)
          .cast<Map<String, Object?>>();
      expect(
        [for (final r in records) r['id']],
        [idRecA, idRecB, idRecC],
        reason: 'by id, the upper-case UUID canonicalized first',
      );
      expect(records.first.keys, [
        'id',
        'tier',
        'name',
      ], reason: 'record keys: id, then the schema order');

      final views = (content['views']! as List).cast<Map<String, Object?>>();
      expect([for (final v in views) v['id']], [idViewA, idViewB]);
      expect(views.first.keys, ['id', 'name', 'renderer', 'filter']);
      expect((views.first['filter']! as Map).keys, ['category', 'tier']);
      expect(views.last.keys, [
        'id',
        'name',
        'renderer',
        'sort',
        'groupBy',
        'zeta',
      ]);
      expect(((views.last['sort']! as List).single as Map).keys, [
        'key',
        'asc',
      ]);
    });

    test('WONEQR55-1-B: the canonical fragment round-trips byte for byte '
        '[1005]', () {
      final section = datasetSection(scrambledBody());
      final fragment = codec.encode(section);
      expect(codec.encode(codec.decode(fragment)), fragment);
      expect(codec.encodeChecked(section), fragment);

      // Two writers, two insertion orders, one file.
      final reordered = scrambledBody()
        ..['records'] = (scrambledBody()['records']! as List).reversed.toList()
        ..['views'] = (scrambledBody()['views']! as List).reversed.toList();
      expect(codec.encode(datasetSection(reordered)), fragment);
    });

    test('WONEQR55-1-C: the view-descriptor model reads and writes the codec\'s '
        'bytes [1005]', () {
      final dataset = WebworkDataset.fromContent(scrambledBody());
      expect(
        [for (final v in dataset.views) v.id],
        [idViewB, idViewA],
        reason: 'the reader keeps stored order; the writer sorts',
      );
      final pipeline = dataset.views.first;
      expect(pipeline.renderer, 'board');
      expect(pipeline.groupBy, 'tier');
      expect(pipeline.sort, [
        {'key': 'name', 'asc': false},
      ]);
      expect(pipeline.extra, {'zeta': 1});

      final emitted =
          (emittedContent(datasetSection(scrambledBody()))['views']! as List)
              .cast<Map<String, Object?>>();
      for (final view in dataset.views) {
        final written = emitted.singleWhere((v) => v['id'] == view.id);
        expect(view.toMap(), written);
        expect(view.toMap().keys, written.keys);
        // Model round trip.
        expect(WebworkDatasetView.fromMap(view.toMap())!.toMap(), written);
      }

      // Built by hand in any order — still the canonical keys.
      const built = WebworkDatasetView(
        groupBy: 'stage',
        renderer: 'board',
        name: 'Pipeline',
        id: idViewA,
      );
      expect(built.toMap().keys, ['id', 'name', 'renderer', 'groupBy']);
      // A descriptor missing a required key is not one.
      expect(
        WebworkDatasetView.fromMap({'id': idViewA, 'renderer': 'list'}),
        isNull,
      );
      expect(
        WebworkDatasetView.fromMap({
          'id': 'v1',
          'name': 'x',
          'renderer': 'list',
        }),
        isNull,
      );
    });

    test('WONEQR55-1-D: a property definition writes its keys in the declared '
        'order [1005]', () {
      const raw = {
        'expr': 'total > 1000',
        'type': 'formula',
        'name': 'vip',
        'extra': true,
      };
      final property = WebworkDataset.fromContent({
        'schema': [raw],
      }).schema.single;
      expect(property.toMap().keys, ['name', 'type', 'expr', 'extra']);
      expect(WebworkDatasetProperty.canonicalMap(raw), property.toMap());
    });
  });

  group('2 — D25 §2.2 record identity', () {
    test('WONEQR55-2-A: the reader refuses a record whose id is not a UUID '
        '[1005]', () {
      final dataset = WebworkDataset.fromContent({
        'schema': [
          {'name': 'name', 'type': 'text'},
        ],
        'records': [
          {'id': idRecA.toUpperCase(), 'name': 'Acme'},
          {'id': 'r2', 'name': 'Globex'},
          {'name': 'Nameless'},
        ],
      });
      expect([for (final r in dataset.records) r.id], [idRecA]);
      expect(
        [for (final r in dataset.refusedRecords) r.raw['name']],
        ['Globex', 'Nameless'],
      );
      expect(dataset.refusedRecords.first.reason, contains('"r2"'));

      // The projection reports the refusal; the body is preserved on save.
      final warnings = <String>[];
      final blocks = const WebworkDatasetCodec().project(
        dataset,
        headline: 'Clients',
        warn: (message) => warnings.add(coreText(message)),
      );
      expect((blocks.single as WebworkTableBlock).rows.length, 2);
      expect(warnings.single, contains('2 rows without a UUID id'));
    });

    test('WONEQR55-2-B: a #<uuid> naming a record resolves to its dataset and '
        'record; the section path is unchanged [1005]', () {
      final document = handbook();
      final ref = WebworkRef.section(idRecB.toUpperCase());

      final found = document.resolveRecordRef(ref)!;
      expect(found.section.id, idData);
      expect(found.record.id, idRecB);
      expect(found.record.values['name'], 'Initech');
      expect(found.ref, ref);

      // The section path neither sees records nor changes for sections.
      expect(document.resolveRef(ref), isNull);
      expect(document.resolveRef(const WebworkRef.section(idData))!.id, idData);
      expect(
        document.resolveRecordRef(const WebworkRef.section(idData)),
        isNull,
        reason: 'a section id is resolveRef\'s answer',
      );
      expect(
        document.resolveRecordRef(const WebworkRef.section(idViewA)),
        isNull,
      );

      // Cross-document, through the same resolver resolveRef uses.
      final holder = WebworkDocument(rootId: idRoot)
        ..attachSection(
          WebworkSection(
            id: idRoot,
            headline: 'Notes',
            type: WebworkBodyKind.richtext,
          ),
        );
      final resolver = WebworkOpenDocuments({
        'clients.webwork': document,
        'n': holder,
      });
      final external = const WebworkRef(
        documentLocator: 'clients.webwork',
        sectionId: idRecC,
      );
      expect(
        holder.resolveRecordRef(external, resolver: resolver)!.record.id,
        idRecC,
      );
      expect(
        holder.resolveRecordRef(external),
        isNull,
        reason: 'not loaded without a resolver',
      );
    });
  });

  group('3 — D25 §11 the index contract and password sections', () {
    test('WONEQR55-3: no index answers for a password section [1005]', () {
      final password = WebworkSection(
        id: idLogin,
        headline: 'Bank login',
        type: WebworkBodyKind.password,
        categories: const ['finance'],
        children: [WebworkChild(ref: WebworkRef.section(idText))],
      );
      final text = WebworkSection(
        id: idText,
        headline: 'Roadmap',
        type: WebworkBodyKind.richtext,
        categories: const ['finance'],
        children: [WebworkChild(ref: WebworkRef.section(idLogin))],
      );
      final facts = WebworkIndexSections(() => [password, text]);
      expect(facts.answersFor(idLogin), isFalse);
      expect(facts.answersFor(idText), isTrue);
      expect(facts.valueOf(idLogin, WebworkMatchKey.type), isNull);
      expect(facts.valueOf(idLogin, WebworkMatchKey.category), isNull);
      expect(facts.valueOf(idText, WebworkMatchKey.type), isEmpty,
          reason: 'a section\'s item types; none are stated');

      // Through the contract: the backlink index holds an edge out of each,
      // and a query reaches only the text section's.
      final document = WebworkDocument(rootId: idText)
        ..attachSection(text)
        ..attachSection(password);
      final index = WebworkBacklinkIndex.build(documents: {'d': document});
      expect(index.entries.map((e) => e.ownerId).toSet(), {idText, idLogin});
      final byCategory = index.query(
        webworkMatchGrammar
            .parse({
              'category': ['finance'],
            })
            .lower(today: t0),
      );
      expect([for (final e in byCategory) e.ownerId], [idText]);
      final byType = index.query(
        webworkMatchGrammar
            .parse({
              // `type` names item types; neither section holds any.
              'type': ['todo'],
            })
            .lower(today: t0),
      );
      expect(byType, isEmpty);
    });
  });
}
