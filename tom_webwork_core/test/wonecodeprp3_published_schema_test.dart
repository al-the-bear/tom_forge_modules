/// The published D1 JSON schemas, executed against real serializer output.
///
/// `.tom/json-schema/` of the libraries' repository publishes the
/// machine-readable form of the D1 format. Before this suite, **no test referenced either file** — so the
/// schema and the Dart codecs were free to drift apart silently: a D1
/// amendment could land on one side and not the other, and every test would
/// still pass. Wiring them together is the point.
///
/// Two rules make the wiring load-bearing rather than decorative:
///
/// 1. **The schema is the spec side.** When a fragment fails, the fix is the
///    code, not a loosened constraint. The schema is only edited to follow a
///    D1 amendment.
/// 2. **The instance is real output.** Every assertion runs
///    `WebworkSectionCodec.encode` / `WebworkBundleStore.save` and validates what
///    they actually wrote — including the YAML emitter. A hand-written
///    literal would prove only that the schema is self-consistent.
///
/// Coverage is per **body kind**, every authorable one, because the schema
/// branches on `body_type` and a suite that exercised one branch would leave
/// the others unguarded.
library;

import 'dart:io';

import 'package:test/test.dart';
import 'package:tom_basics/utilities.dart';
import 'package:tom_core_storage/io.dart';
import 'package:tom_crypto/protected_value.dart';
import 'package:tom_kdbx_store/tom_kdbx_store.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';
import 'package:tom_webwork_core/tom_webwork_kdbx.dart';
import 'package:tom_test_support/roots.dart';
import 'package:tom_todo_model/tom_todo_model.dart';
import 'package:yaml/yaml.dart' as yaml;

import 'support/published_schemas.dart';
import 'support/section_fixtures.dart';

const idRoot = 'aa000000-0000-4a5b-8c6d-000000000001';
const idText = 'aa000000-0000-4a5b-8c6d-000000000002';
const idSheet = 'aa000000-0000-4a5b-8c6d-000000000003';
const idTodo = 'aa000000-0000-4a5b-8c6d-000000000004';
const idKanban = 'aa000000-0000-4a5b-8c6d-000000000005';
const idCalendar = 'aa000000-0000-4a5b-8c6d-000000000006';
const idPassword = 'aa000000-0000-4a5b-8c6d-000000000007';
const idDataset = 'aa000000-0000-4a5b-8c6d-000000000008';
const idScript = 'aa000000-0000-4a5b-8c6d-000000000009';
const idItem = 'bb000000-0000-4a5b-8c6d-00000000000a';
const idMd = 'aa000000-0000-4a5b-8c6d-00000000000b';
const idJournal = 'aa000000-0000-4a5b-8c6d-00000000000c';
const idMindmap = 'aa000000-0000-4a5b-8c6d-00000000000d';
const idSmart = 'aa000000-0000-4a5b-8c6d-00000000000e';
const idContacts = 'aa000000-0000-4a5b-8c6d-00000000000f';

final t0 = DateTime.utc(2026, 8, 2, 10, 30);

const codec = WebworkSectionCodec();
const bundleStore = WebworkBundleStore();

WebworkSection _section(
  String id,
  WebworkBodyKind type, {
  Map<String, Object?> content = const {},
  List<WebworkChild> children = const [],
  List<String> categories = const [],
  WebworkPresentation? presentation,
  bool template = false,
}) => WebworkSection(
  id: id,
  headline: '${type.name} section',
  type: type,
  categories: List.of(categories),
  content: Map.of(content),
  children: List.of(children),
  created: t0,
  updated: t0,
  presentation: presentation,
  template: template,
);

/// One representative item per authorable body kind, each carrying a body that
/// exercises the schema's branch for that type rather than the minimum that
/// would pass.
Map<WebworkBodyKind, WebworkSection> _oneOfEachType() => {
  WebworkBodyKind.richtext: _section(
    idText,
    WebworkBodyKind.richtext,
    content: {
      'format': 'appflowy-doc/1',
      'blocks': [
        {'type': 'paragraph', 'delta': <Object?>[]},
        {
          'type': 'webwork_image',
          'data': {
            'asset':
                'e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855',
            'kind': 'bitmap',
            'width': 320,
            'align': 'center',
            'alt': 'A diagram',
          },
        },
      ],
    },
  ),
  WebworkBodyKind.spreadsheet: _section(
    idSheet,
    WebworkBodyKind.spreadsheet,
    content: {
      'columns': [
        {'key': 'A', 'width': 120},
        {'key': 'B'},
      ],
      'rows': [
        {'key': '2', 'height': 96},
      ],
      'cells': {
        'A1': {'value': 42},
        'B1': {'formula': '=A1*2'},
        'A2': {r'$ref': '#$idText'},
      },
    },
  ),
  WebworkBodyKind.list: _section(
    idTodo,
    WebworkBodyKind.list,
    children: webworkInlineItems([
      TomItem(
        id: idItem,
        headline: 'Ship the spec',
        description: 'Wire the codec over the real serialization.',
        status: TomTodoStatus.inProgress,
        priority: TomTodoPriority.high,
        due: DateTime.utc(2026, 9, 1),
        estimate: 'P1D',
        tags: const ['milestone-alpha'],
        dependencies: const [idText],
        created: t0,
        updated: t0,
      ).toMap(),
    ]),
  ),
  WebworkBodyKind.kanban: _section(
    idKanban,
    WebworkBodyKind.kanban,
    content: {
      'sort': 'priority',
      'columns': [
        {
          'name': 'Open',
          'match': {'type': 'todo', 'status': 'not-started'},
          'sort': 'due',
        },
        {
          'name': 'Waiting',
          'manual': true,
          'order': ['#$idTodo', '#$idItem'],
        },
      ],
    },
  ),
  WebworkBodyKind.calendar: _section(
    idCalendar,
    WebworkBodyKind.calendar,
    content: {
      'appointments': [
        {
          'id': idItem,
          'title': 'Review',
          'start': '2026-07-22T09:00:00Z',
          'end': '2026-07-22T10:00:00Z',
          'description': 'Bring the demo build.',
          'location': 'Room 2',
        },
        {
          'id': idText,
          'title': 'Conference',
          'allDay': true,
          'start': '2026-09-14',
          'end': '2026-09-16',
        },
        {
          'id': idSheet,
          'title': 'Standup',
          'start': '2026-07-21T08:30:00Z',
          'end': '2026-07-21T08:45:00Z',
          'recurrence': 'FREQ=WEEKLY;BYDAY=MO,TU,WE,TH,FR',
          'exceptions': ['2026-07-24T08:30:00Z'],
        },
      ],
    },
  ),
  // D1 §3.9: a password item has no YAML body at all. The in-memory model
  // carries the KDBX fields, so the codec must drop them — that drop is
  // exactly what the schema's password `propertyNames` checks.
  WebworkBodyKind.password: _section(idPassword, WebworkBodyKind.password),
  WebworkBodyKind.container: _section(
    idRoot,
    WebworkBodyKind.container,
    children: [
      WebworkChild(ref: WebworkRef.parse('#$idText')),
      WebworkChild(ref: WebworkRef.parse('#$idSheet'), embedded: true),
      WebworkChild(
        ref: WebworkRef.parse('../handbook.webwork#$idTodo'),
        alias: 'Employee Handbook',
      ),
    ],
  ),
  // The body is constrained from §2.2's D25 amendment and D25
  // §2/§3/§8 — §7 has no dataset entry because the normative body lives
  // in the wave-2 document. The fixture carries one property of each
  // shape that changes the schema's behaviour (a plain scalar, an
  // option list, a relation, and both computed kinds), inline records
  // *and* the section-backed `source` alternative — D25 §2.2 permits both
  // when the record sets are disjoint — and a fully-populated view.
  WebworkBodyKind.dataset: _section(
    idDataset,
    WebworkBodyKind.dataset,
    content: {
      'schema': [
        {'name': 'name', 'type': 'text'},
        {
          'name': 'tier',
          'type': 'select',
          'options': ['gold', 'silver', 'bronze'],
        },
        {'name': 'amount', 'type': 'number'},
        {'name': 'topics', 'type': 'multiSelect', 'source': 'categories'},
        {'name': 'invoices', 'type': 'relation', 'target': '#$idSheet'},
        {
          'name': 'total',
          'type': 'rollup',
          'via': 'invoices',
          'prop': 'amount',
          'agg': 'sum',
        },
        {'name': 'vip', 'type': 'formula', 'expr': 'total > 1000'},
      ],
      // Keys follow the schema's listed order (D25 §10.2), and `total`
      // and `vip` are absent because they are computed.
      'records': [
        {
          'id': idItem,
          'name': 'Acme',
          'tier': 'gold',
          'amount': 1400,
          'topics': ['clients'],
          'invoices': ['#$idTodo', '../ledger.webwork#$idCalendar'],
        },
      ],
      'source': {
        'root': '#$idRoot',
        'match': {
          'type': ['todo', 'text'],
          'tier': 'gold',
          'due': {'from': '2026-01-01', 'to': '2026-12-31'},
        },
      },
      'views': [
        {
          'id': idText,
          'name': 'By tier',
          'renderer': 'board',
          'groupBy': 'tier',
          'filter': {
            'tier': ['gold', 'silver'],
          },
          'sort': [
            {'key': 'total', 'asc': false},
            {'key': 'name'},
          ],
        },
      ],
    },
  ),
  WebworkBodyKind.md: _section(
    idMd,
    WebworkBodyKind.md,
    content: WebworkTextBody.of('# Notes\n\nPlain *Markdown*.\n'),
  ),
  WebworkBodyKind.journal: _section(
    idJournal,
    WebworkBodyKind.journal,
    content: const {
      'sort': 'newest-first',
      'members': [
        {r'$ref': '#$idText', 'order': '2026-12-15T09:00+01:00'},
      ],
    },
  ),
  WebworkBodyKind.mindmap: _section(
    idMindmap,
    WebworkBodyKind.mindmap,
    content: const {
      'central': '#m1',
      'layout': {
        'm1': {'x': 0, 'y': 0, 'collapsed': true},
        'm2': {'x': 120, 'y': -40},
      },
    },
    children: [
      WebworkChild.inline(
        TomItem(
          id: 'm1',
          itemTypes: const [],
          status: TomTodoStatus.none,
          headline: 'Centre',
          created: t0,
          updated: t0,
        ),
      ),
    ],
  ),
  WebworkBodyKind.smartlist: _section(
    idSmart,
    WebworkBodyKind.smartlist,
    content: const {
      'sort': 'due',
      'filters': {
        'flagged': true,
        'types': ['todo'],
      },
      'match': {'status': 'not-started', 'due': 'this-week'},
    },
  ),
  WebworkBodyKind.contacts: _section(
    idContacts,
    WebworkBodyKind.contacts,
    content: const {
      'contacts': [
        {'uid': 'urn:uuid:4b2a', 'fn': 'Ada Lovelace'},
      ],
    },
  ),
  WebworkBodyKind.script: _section(
    idScript,
    WebworkBodyKind.script,
    content: {
      'language': 'dart',
      'source':
          'for (final s in doc.root.children) {\n'
          '  s.headline = s.headline.trim();\n'
          '}\n',
    },
  ),
};

void main() {
  group('WONECODEPRP3-1: every authorable body kind conforms to the '
      'published section schema', () {
    final sections = _oneOfEachType();

    test(
      'the fixture covers every authorable body kind, with none invented',
      () {
        // Guards the suite against the format growing past it: adding a body
        // kind without a fixture must fail here rather than quietly leave the
        // new branch unvalidated.
        expect(
          sections.keys.toSet(),
          WebworkBodyKind.authorable.toSet(),
          reason: 'every body kind needs a representative fragment',
        );
      },
    );

    for (final type in WebworkBodyKind.authorable) {
      test('${type.name} fragment validates', () {
        expectSectionConforms(sections[type]!);
      });
    }
  });

  group('WONECODEPRP3-2: the D1 §3.1 common fields the schema constrains', () {
    test('the schema states exactly the codec\'s keys, in its order, and a '
        'light item the same keys without a body', () {
      // D1 §3.4: the field order is the todo model's, and the schema is its
      // published form — a key the codec writes and the schema lacks makes a
      // valid fragment invalid, and one the schema has and the codec never
      // writes is a format nobody implements.
      final schema = publishedSchemaJson('webwork-section.schema.json');
      expect(
        (schema['properties']! as Map).keys.toList(),
        WebworkSectionCodec.fieldOrder,
      );
      final light =
          ((schema[r'$defs']! as Map)['lightItem']! as Map)['properties']!
              as Map;
      expect(light.keys.toList(), [
        for (final key in WebworkSectionCodec.fieldOrder)
          if (!const {'body_type', 'body', 'presentation'}.contains(key)) key,
      ]);
    });

    test('children carry \$ref, embedded and alias', () {
      final section = _oneOfEachType()[WebworkBodyKind.container]!;
      final fragment = codec.encode(section);
      expectSectionConforms(section);

      final children =
          (tomYamlToPlain(yaml.loadYaml(fragment))
                  as Map<String, Object?>)['children']
              as List;
      expect(children, hasLength(3));
      // D1 §3.4 rule 1 fixes the within-entry order `$ref, embedded, alias`,
      // and a canonical fragment is compared byte-wise — so the order is part
      // of the contract, not a rendering detail.
      expect((children[2] as Map).keys.toList(), [r'$ref', 'alias']);
      expect((children[1] as Map)['embedded'], isTrue);
      expect((children[2] as Map)['alias'], 'Employee Handbook');
    });

    test('presentation (field 9) validates with every key set', () {
      final section = _section(
        idText,
        WebworkBodyKind.richtext,
        content: {'format': 'appflowy-doc/1'},
        presentation: const WebworkPresentation(
          slide: true,
          layout: WebworkSlideLayout.bullets,
          background: '#102030',
          notes: 'Mention the migration cost.',
          deck: true,
          aspect: WebworkDeckAspect.sixteenNine,
          filter: WebworkDeckFilter.slides,
        ),
      );
      expectSectionConforms(section);

      final map =
          tomYamlToPlain(yaml.loadYaml(codec.encode(section)))
              as Map<String, Object?>;
      expect((map['presentation'] as Map).keys.toList(), [
        'slide',
        'layout',
        'background',
        'notes',
        'deck',
        'aspect',
        'filter',
      ], reason: 'D1 §3.4 rule 1 fixes the presentation key order');
    });

    test('an all-null presentation is omitted, not emitted as {}', () {
      // The schema sets `minProperties: 1`, so an empty mapping is a
      // violation rather than a harmless no-op — which is what keeps a
      // fragment that "has presentation" meaningfully different from one
      // that does not.
      final section = _section(
        idText,
        WebworkBodyKind.richtext,
        content: {'format': 'appflowy-doc/1'},
        presentation: const WebworkPresentation(),
      );
      expect(codec.encode(section), isNot(contains('presentation')));
      expectSectionConforms(section);
    });

    test('template (field 10) is emitted last and only when true', () {
      final marked = _section(
        idText,
        WebworkBodyKind.richtext,
        content: {'format': 'appflowy-doc/1'},
        template: true,
      );
      expectSectionConforms(marked);
      final keys =
          (tomYamlToPlain(yaml.loadYaml(codec.encode(marked)))
                  as Map<String, Object?>)
              .keys
              .toList();
      expect(keys.last, 'template');

      final plain = _section(
        idText,
        WebworkBodyKind.richtext,
        content: {'format': 'appflowy-doc/1'},
      );
      expect(codec.encode(plain), isNot(contains('template')));
      expectSectionConforms(plain);
    });

    test('password items drop the body, presentation and template', () {
      // All three are forbidden on a password item by D1 §3.9, and the
      // writer is what enforces it. A section that acquired a marker before
      // changing type must serialize clean rather than fail the save.
      final section = _section(
        idPassword,
        WebworkBodyKind.password,
        content: {
          'username': 'ada',
          'password': TomProtectedValue.of('hunter2'),
        },
        presentation: const WebworkPresentation(slide: true),
        template: true,
      );
      final fragment = codec.encode(section);
      expect(fragment, isNot(contains('body:')));
      expect(fragment, isNot(contains('presentation')));
      expect(fragment, isNot(contains('template')));
      expectSectionConforms(section);
    });
  });

  group('WONECODEPRP3-3: fields 9/10 and alias survive the round trip', () {
    test('decode(encode(s)) restores presentation, template and alias', () {
      for (final section in _oneOfEachType().values) {
        if (section.type == WebworkBodyKind.password) continue;
        final decorated = sectionWith(
          section,
          presentation: const WebworkPresentation(
            slide: true,
            aspect: WebworkDeckAspect.fourThree,
          ),
          template: true,
        );
        final restored = codec.decode(codec.encode(decorated));
        expect(restored.presentation, decorated.presentation);
        expect(restored.template, isTrue);
        expect(restored.children, decorated.children);
        // D1 §3.4's round-trip requirement is byte-for-byte, so re-encoding the
        // decoded section is the real check — equality of the model would
        // pass even if the emitter reordered keys.
        expect(codec.encode(restored), codec.encode(decorated));
      }
    });
  });

  group('WONECODEPRP3-4: the bundle manifest conforms to the published '
      'manifest schema', () {
    late Directory dir;

    setUp(() {
      dir = tomWorkspaceZtmp().createTempSync('wonecodeprp3_');
    });

    tearDown(() {
      if (dir.existsSync()) dir.deleteSync(recursive: true);
    });

    WebworkDocument documentOfEachType() {
      final doc = WebworkDocument(rootId: idRoot);
      for (final section in _oneOfEachType().values) {
        doc.attachSection(section);
      }
      return doc;
    }

    test('a manifest with every section type validates', () async {
      final doc = documentOfEachType();
      await bundleStore.save(doc, TomDirectoryBundleMedium(dir));
      expectMatchesSchema(
        manifestSchema,
        File('${dir.path}/webwork.yaml').readAsStringSync(),
        what: 'Bundle manifest',
      );
    });

    test(
      'the optional keys validate in place: preferences and warnings',
      () async {
        final doc = documentOfEachType()
          ..updatePreferences('scripting', const {
            'full': {'dcliBridges': false},
            'agent': {'allowSave': false},
          });
        // The password section is stripped on export (P7, D1 §9.3), which is
        // what populates `warnings:` — so this one save exercises both keys.
        final result = await bundleStore.save(
          doc,
          TomDirectoryBundleMedium(dir),
        );
        expect(result.warnings, isNotEmpty);

        final manifest = File('${dir.path}/webwork.yaml').readAsStringSync();
        expectMatchesSchema(manifestSchema, manifest, what: 'Bundle manifest');

        final body =
            (tomYamlToPlain(yaml.loadYaml(manifest))
                    as Map<String, Object?>)['webwork']
                as Map<String, Object?>;
        expect(body['preferences'], isNotNull);
        expect(body['warnings'], isNotEmpty);
      },
    );

    test('the optional conflicts: key validates in place, against a manifest '
        'that actually carries one', () async {
      // The schema marks `conflicts` optional — correctly, since a clean
      // document has none — which is exactly why a store that never wrote it
      // validated perfectly for as long as it never wrote it. The key is only
      // guarded once an instance carries it, so this test manufactures a real
      // D1 §8.4 conflict rather than asserting over an absent key.
      await bundleStore.save(
        documentOfEachType(),
        TomDirectoryBundleMedium(dir),
      );

      final ancestor = await bundleStore.load(TomDirectoryBundleMedium(dir));
      final ours = await bundleStore.load(TomDirectoryBundleMedium(dir));
      final theirs = await bundleStore.load(TomDirectoryBundleMedium(dir));
      restateSection(
        ours,
        idText,
        content: {'blocks': <Object?>[]},
        updated: t0.add(const Duration(minutes: 10)),
      );
      restateSection(
        theirs,
        idText,
        content: {'blocks': <Object?>[], 'version': 2},
        updated: t0.add(const Duration(minutes: 20)),
      );

      final result = webworkMergeDocuments(ours, theirs, base: ancestor);
      expect(result.conflicts, hasLength(1));
      await bundleStore.save(
        result.merged,
        TomDirectoryBundleMedium(dir),
        extraHistory: result.losersForHistory,
      );

      final manifest = File('${dir.path}/webwork.yaml').readAsStringSync();
      expectMatchesSchema(manifestSchema, manifest, what: 'Bundle manifest');

      final body =
          (tomYamlToPlain(yaml.loadYaml(manifest))
                  as Map<String, Object?>)['webwork']
              as Map<String, Object?>;
      final conflicts = (body['conflicts'] as List)
          .cast<Map<String, Object?>>();
      expect(conflicts, hasLength(1));
      expect(conflicts.single['item'], idText);
      // The schema constrains `loser` to a `.history/` path; asserting it here
      // too keeps the failure legible when the store stops honouring it.
      expect(
        conflicts.single['loser'],
        startsWith('${WebworkBundleStore.historyDirName}/'),
      );
      expect(
        File('${dir.path}/${conflicts.single['loser']}').existsSync(),
        isTrue,
      );
    });

    test('every section file in the bundle validates against the section '
        'schema', () async {
      // The manifest names the files; validating what it names closes the
      // loop between the two schemas on one real save.
      final doc = documentOfEachType();
      await bundleStore.save(doc, TomDirectoryBundleMedium(dir));
      final manifest =
          (tomYamlToPlain(
                    yaml.loadYaml(
                      File('${dir.path}/webwork.yaml').readAsStringSync(),
                    ),
                  )
                  as Map<String, Object?>)['webwork']
              as Map<String, Object?>;
      final files = (manifest['sections'] as Map).values.cast<String>();

      expect(files, isNotEmpty);
      for (final file in files) {
        final text = File('${dir.path}/$file').readAsStringSync();
        expectMatchesSchema(sectionSchema, text, what: 'Section file $file');
        expectNoComputedValuesPersisted(text, what: 'Section file $file');
      }
    });
  });

  group('WONECODEPRP3-5: the harness fails on a violation, naming the '
      'pointer', () {
    /// A format-2.0 fragment with the required keys and [rest] after them.
    String fragment(String rest, {String id = idText}) =>
        'id: $id\n'
        'title: Broken\n'
        'created: "2026-08-02T10:30:00Z"\n'
        'updated: "2026-08-02T10:30:00Z"\n'
        '$rest';

    Object failure(String yamlText, String what) {
      try {
        expectMatchesSchema(sectionSchema, yamlText, what: what);
      } catch (e) {
        return e;
      }
      fail('expected the schema check to fail: $what');
    }

    test('a bad section fragment reports its JSON pointer', () {
      // Without this, a broken validator would make every test above pass
      // vacuously — the one failure mode a conformance suite cannot detect
      // about itself.
      final error = failure(
        fragment('', id: 'not an id'),
        'Deliberately invalid fragment',
      );
      expect(error.toString(), contains('/id'));
      expect(error.toString(), contains('published schema'));
    });

    test('every per-type branch names a pointer, not just the two the other '
        'cases exercise', () {
      // The collapse was a property of `allOf`, so it hid every body
      // equally. Each case below is a violation the branch alone catches —
      // the fragment's `body` is well-formed at the top level, so only the
      // branch for its body type can object. Without the branch re-run every
      // row here reports `#: allOf violated` and nothing else.
      const v = 'application/vnd.tom.webwork';
      const cases = <({WebworkBodyKind kind, String rest, String pointer})>[
        (
          kind: WebworkBodyKind.richtext,
          rest: 'body_type: $v.richtext+yaml\nbody: {}\n',
          pointer: '/body',
        ),
        // A `text/*` body is a string (D1 §3.6); a mapping is the fault.
        (
          kind: WebworkBodyKind.md,
          rest: 'body_type: text/markdown\nbody: {text: x}\n',
          pointer: '/body',
        ),
        (
          kind: WebworkBodyKind.spreadsheet,
          rest: 'body_type: $v.spreadsheet+yaml\nbody: {columns: [{}]}\n',
          pointer: '/body/columns/0',
        ),
        (
          kind: WebworkBodyKind.list,
          rest: 'body_type: $v.list+yaml\nbody: {sort: sideways}\n',
          pointer: '/body/sort',
        ),
        (
          kind: WebworkBodyKind.kanban,
          rest: 'body_type: $v.kanban+yaml\nbody: {columns: [{}]}\n',
          pointer: '/body/columns/0',
        ),
        (
          kind: WebworkBodyKind.calendar,
          rest: 'body_type: $v.calendar+yaml\nbody: {appointments: [{}]}\n',
          pointer: '/body/appointments/0',
        ),
        (
          kind: WebworkBodyKind.script,
          rest: 'body_type: $v.script+yaml\nbody: {language: dart}\n',
          pointer: '/body',
        ),
        (
          kind: WebworkBodyKind.dataset,
          rest: 'body_type: $v.dataset+yaml\nbody: {}\n',
          pointer: '/body',
        ),
        (
          kind: WebworkBodyKind.journal,
          rest: 'body_type: $v.journal+yaml\nbody: {sort: sideways}\n',
          pointer: '/body/sort',
        ),
        (
          kind: WebworkBodyKind.mindmap,
          rest: 'body_type: $v.mindmap+yaml\nbody: {layout: {m1: {x: 0}}}\n',
          pointer: '/body/layout/m1',
        ),
        (
          kind: WebworkBodyKind.smartlist,
          rest: 'body_type: $v.smartlist+yaml\nbody: {sort: due}\n',
          pointer: '/body',
        ),
        (
          kind: WebworkBodyKind.contacts,
          rest: 'body_type: $v.contacts+yaml\nbody: {contacts: [{fn: Ada}]}\n',
          pointer: '/body/contacts/0',
        ),
        // A container has no body_type, so a body is forbidden outright
        // (D1 §3.1 field 26): the fault is that `body` is there, so the honest
        // pointer is the item itself.
        (kind: WebworkBodyKind.container, rest: 'body: {}\n', pointer: '#'),
        // A password item takes only the D1 §3.9 keys; `propertyNames` names
        // the key that is not one of them.
        (
          kind: WebworkBodyKind.password,
          rest: 'body_type: $v.password+yaml\nbody: {}\n',
          pointer: '/body',
        ),
      ];

      expect(
        cases.map((c) => c.kind).toSet(),
        WebworkBodyKind.authorable.toSet(),
        reason:
            'every per-type branch is covered, or the sweep is a sample '
            'wearing the name of a proof',
      );

      for (final one in cases) {
        final error = failure(
          fragment(one.rest),
          'Invalid ${one.kind.name} body',
        );
        expect(
          error.toString(),
          contains('${one.pointer}: '),
          reason: '${one.kind.name}: the branch failure must name a pointer',
        );
        expect(
          error.toString(),
          isNot(contains('allOf violated')),
          reason: '${one.kind.name}: the pathless summary is superseded',
        );
      }
    });

    test('a body with no body_type is diagnosed by the one branch that '
        'speaks about it, not as a malformed vendor body', () {
      // Every vendor branch's `if` requires `body_type`, so a fragment
      // without one matches none of them — only the branch that forbids a
      // body without its type. A refinement that took any matching branch
      // would otherwise be free to report a vendor body's pointer here.
      final error = failure(fragment('body: {format: x}\n'), 'Typeless body');
      expect(error.toString(), contains('#: '));
      expect(
        error.toString(),
        isNot(contains('/body')),
        reason:
            'no vendor branch was singled out, so no body detail is '
            'invented',
      );
    });

    test('WONEQR44-1-D: an unknown body type validates as an opaque item, '
        'held to the common fields alone [1004]', () {
      // D6 §1 / D1 §2.2: a body type this build does not know is one a later
      // build wrote. It loads opaque and round-trips byte for byte, so the
      // published schema must not call its fragment invalid. A vendor type
      // the schema has no branch for keeps whatever body the later build put
      // there.
      expectMatchesSchema(
        sectionSchema,
        fragment(
          'body_type: application/vnd.tom.webwork.diagram+yaml\n'
          'body: {nodes: [{shape: box}], edges: []}\n',
        ),
        what: 'A later build\'s diagram type',
      );
      // The common fields still bind it: the body type is a MIME type.
      final error = failure(fragment('body_type: ""\n'), 'Empty body type');
      expect(error.toString(), contains('/body_type'));
    });
  });
  group('WONECODEPRP3-6: the KDBX fragment conforms to the same schema', () {
    // D1 §2.4 claims the canonical fragment is byte-identical across modes.
    // Validating only the bundle would leave that claim untested on the side
    // that a user's encrypted document actually ships in.
    test('every webwork.content entry validates, and matches the bundle '
        'fragment byte-for-byte', () async {
      final doc = WebworkDocument(rootId: idRoot);
      for (final section in _oneOfEachType().values) {
        doc.attachSection(section);
      }

      final kdbxStore = WebworkKdbxStore();
      final creds = Credentials(ProtectedValue.fromString('schema-key'));
      final bytes = await kdbxStore.saveBytes(
        kdbxStore.create(doc.clone(), creds),
      );
      final file = await kdbxStore.load(bytes, creds);

      var validated = 0;
      for (final entry in file.body.rootGroup.entries) {
        if (WebworkKdbxStore.isNonSectionEntry(entry)) continue;
        final fragment = entry
            .getString(WebworkKdbxStore.keyContent)
            ?.getText();
        // A password entry carries no fragment at all (P7, D1 §7.6) — its
        // absence is the format rule, not a gap in the fixture.
        final id = tomCanonicalFromKdbxUuid(entry.uuid);
        if (doc.sections[id]!.type == WebworkBodyKind.password) {
          expect(fragment, isNull);
          continue;
        }
        expectMatchesSchema(
          sectionSchema,
          fragment!,
          what: 'KDBX entry $id (${entry.label})',
        );
        expectNoComputedValuesPersisted(
          fragment,
          what: 'KDBX entry $id (${entry.label})',
        );
        expect(
          fragment,
          codec.encode(doc.sections[id]!),
          reason: 'D1 §2.4: the fragment is byte-identical across modes',
        );
        validated++;
      }
      expect(validated, WebworkBodyKind.authorable.length - 1);
    });
  });

  group('WONECODEPRPB2: the dataset branch has teeth', () {
    /// The fixture's body, with [mutate] applied, wrapped back into a fragment.
    ///
    /// Mutating the real fixture rather than hand-writing a broken literal
    /// keeps each negative test one step away from a passing document, so a
    /// failure names the constraint under test instead of whichever unrelated
    /// key the literal happened to get wrong.
    String datasetFragment(void Function(Map<String, Object?> content) mutate) {
      final section = _oneOfEachType()[WebworkBodyKind.dataset]!;
      final content = Map<String, Object?>.of(section.content);
      mutate(content);
      return codec.encode(sectionWith(section, content: content));
    }

    /// Asserts the published schema rejects [fragment].
    ///
    /// Deliberately asserts *rejection* and not a JSON pointer: `json_schema`
    /// reports every failure inside an `if`/`then` branch as one `allOf`
    /// violation at the document root, so a body error carries no path. That
    /// is true of every per-type branch, not just this one — see the
    /// WONECODEPRPB2 test below that pins the behaviour down.
    void expectRejected(String fragment, String constraint) {
      late Object error;
      try {
        expectMatchesSchema(sectionSchema, fragment, what: 'Mutated dataset');
        fail('the published schema accepted a fragment violating $constraint');
      } catch (e) {
        error = e;
      }
      expect(
        error.toString(),
        contains('published schema'),
        reason:
            'expected a schema rejection for $constraint, not a '
            'harness failure',
      );
    }

    test('D25 §3.1: the encoder withholds a computed value instead of emitting '
        'it — rollup and formula alike', () {
      // The never-serialized rule is the one constraint here a writer can
      // break without breaking anything visible: the file still validates,
      // still loads, and then serves a stale `total` forever. So it is
      // enforced where a fragment is *produced* rather than checked after the
      // fact — [WebworkSectionCodec] drops a key the body's own schema declares
      // computed, on every path that writes a fragment.
      //
      // Both kinds in one pass: they share one rule, and guarding only the one
      // the fixture exercises first would leave the other open.
      final section = _oneOfEachType()[WebworkBodyKind.dataset]!;
      final polluted = sectionWith(
        section,
        content: {
          ...section.content,
          'records': [
            for (final record
                in (section.content['records']! as List)
                    .cast<Map<String, Object?>>())
              {...record, 'total': 1400, 'vip': true},
          ],
        },
      );

      final fragment = codec.encode(polluted);
      final row =
          ((tomYamlToPlain(yaml.loadYaml(fragment))
                      as Map<String, Object?>)['body']!
                  as Map<String, Object?>)['records']
              as List;
      expect(
        (row.first as Map<String, Object?>).keys,
        isNot(anyElement(anyOf('total', 'vip'))),
        reason: 'D25 §3.1: `rollup` and `formula` values are never written',
      );
      // Withheld, not rejected — the section still saves, and what it saves
      // is the body the format requires.
      expectNoComputedValuesPersisted(fragment, what: 'Encoded dataset');
      expectMatchesSchema(sectionSchema, fragment, what: 'Encoded dataset');
      // And the stored values are all still there: the encoder keys on the
      // *declared* type, so a checker that dropped any numeric column would
      // fail here rather than being noticed later.
      expect((row.first as Map<String, Object?>)['amount'], 1400);
    });

    test('the standalone check still catches a fragment our encoder did not '
        'write', () {
      // With the rule at write time, the validator's remaining job is files
      // from elsewhere — hand-edited, or written by another implementation.
      // Built as text rather than through [codec] on purpose: routing it
      // through the encoder is exactly what would strip the violation and
      // leave this asserting nothing.
      final fragment = codec
          .encode(_oneOfEachType()[WebworkBodyKind.dataset]!)
          .replaceFirst(
            '    - clients\n',
            '    - clients\n      total: 1400\n',
          );
      expect(
        fragment,
        contains('total: 1400'),
        reason: 'the fixture must actually carry the violation',
      );
      expectMatchesSchema(sectionSchema, fragment, what: 'Foreign dataset');

      late Object error;
      try {
        expectNoComputedValuesPersisted(fragment, what: 'Foreign dataset');
        fail('expected the computed-value check to fail');
      } catch (e) {
        error = e;
      }
      expect(error.toString(), contains('/body/records/0/total'));
      expect(error.toString(), contains('never serialized'));
    });

    test('every D25 §3.1 property type requires the keys that give it '
        'meaning', () {
      // One test over the five conditional shapes rather than five: they are
      // one rule of D25 §3.1 ("a definition without its type-specific keys is
      // not a definition"), and splitting it would only multiply the fixture.
      final incomplete = <String, Map<String, Object?>>{
        'relation without target': {'name': 'invoices', 'type': 'relation'},
        'rollup without agg': {
          'name': 'total',
          'type': 'rollup',
          'via': 'invoices',
        },
        'select without options': {'name': 'tier', 'type': 'select'},
        'formula without expr': {'name': 'vip', 'type': 'formula'},
        'multiSelect claiming both options and categories': {
          'name': 'topics',
          'type': 'multiSelect',
          'options': ['a'],
          'source': 'categories',
        },
        'a property type outside D25 §3.1': {'name': 'where', 'type': 'geo'},
      };
      for (final entry in incomplete.entries) {
        expectRejected(
          datasetFragment((content) {
            content['schema'] = [entry.value];
            content
              ..remove('records')
              ..remove('views');
          }),
          entry.key,
        );
      }
    });

    test('the schema rejects an unknown renderer', () {
      expectRejected(
        datasetFragment((content) {
          content['views'] = [
            {'id': idText, 'name': 'Gantt', 'renderer': 'gantt'},
          ];
        }),
        'a renderer outside the D25 §8.2 set',
      );
    });

    test('the schema rejects groupBy on a renderer that cannot group', () {
      // D25 §8.3 scopes `groupBy` to board/chart. Left unstated, a table view
      // carrying a grouping key would round-trip and then be silently ignored
      // at render time — a setting the user set and the app discards.
      expectRejected(
        datasetFragment((content) {
          content['views'] = [
            {
              'id': idText,
              'name': 'Grouped table',
              'renderer': 'table',
              'groupBy': 'tier',
            },
          ];
        }),
        'D25 §8.3 scoping groupBy to board/chart',
      );

      final grouped = datasetFragment((content) {
        content['views'] = [
          {
            'id': idText,
            'name': 'Grouped board',
            'renderer': 'board',
            'groupBy': 'tier',
          },
        ];
      });
      expectMatchesSchema(sectionSchema, grouped, what: 'Grouped board view');
    });

    test('the schema rejects a record whose id is no item id', () {
      // §2.2: record identity is an item id (D1 §2.3) in the same space as
      // items, so a relation `$ref` can address a row and an item
      // identically. A row keyed `#row-1` is a reference, not an id, and
      // nothing downstream would notice until a reference failed to resolve.
      expectRejected(
        datasetFragment((content) {
          content['records'] = [
            {'id': '#row-1', 'name': 'Acme'},
          ];
        }),
        'D25 §2.2 item-id record identity',
      );
    });

    test('the schema rejects a dataset with no schema, and an unknown '
        'content key', () {
      expectRejected(
        datasetFragment((content) => content.remove('schema')),
        'D25 §2.1 requiring a schema',
      );
      expectRejected(
        datasetFragment((content) => content['groups'] = <Object?>[]),
        'the closed D25 §2.1 content key set',
      );
    });

    test('a branch violation names its JSON pointer', () {
      // `json_schema` collapses any failure inside an `if`/`then` into one
      // `allOf` violation at the root, with no instance path and the whole
      // instance inlined — so every per-type body failure used to read the
      // same, and a reader could not tell a fired branch from an unfired one.
      // [expectMatchesSchema] now re-runs the selected branch on its own,
      // which is where the paths survive.
      late Object error;
      try {
        expectMatchesSchema(
          sectionSchema,
          datasetFragment((content) => content.remove('schema')),
          what: 'Schemaless dataset',
        );
        fail('expected the schema check to fail');
      } catch (e) {
        error = e;
      }
      expect(error.toString(), contains('/body'));
      expect(
        error.toString(),
        isNot(contains('allOf violated')),
        reason:
            'the pathless summary is superseded, not printed beside its '
            'own detail',
      );
    });

    test('records and source coexist — the schema does not force a choice', () {
      // D25 §2.2 permits a mixed dataset when the two record sets are disjoint
      // and makes the one-kind preference authoring guidance. An `oneOf` here
      // would have been stricter than the format it publishes, which is the
      // exact failure this branch was held back to avoid.
      final section = _oneOfEachType()[WebworkBodyKind.dataset]!;
      expect(section.content.containsKey('records'), isTrue);
      expect(section.content.containsKey('source'), isTrue);
      expectSectionConforms(section);
    });

    test('D1 §3.4: the encoder PRODUCES schema order from a body that is not '
        'in it, and round-trips byte-for-byte', () {
      // §3.4 rule 1 orders `body` by the per-type schema, and D25 §10.2
      // fixes that order as schema-then-records-then-source-then-views with
      // each row's keys following the schema list. Encoding the fixture proves
      // only that the fixture was already written that way — so the body here
      // is deliberately built in the *wrong* order, both at the top level and
      // inside the row, and the claim is that the emitted bytes come out right
      // regardless.
      //
      // What it guards: an emitter that sorted these keys (the D1 §3.4 woneprp9
      // rule, which is correct for an OPEN mapping such as `preferences:`)
      // would put `records` before `schema` and re-key every row into
      // alphabetical order — a silent rewrite of every dataset on every save,
      // and the byte-identity the merge layer compares on gone with it.
      final fixture = _oneOfEachType()[WebworkBodyKind.dataset]!;
      final content = fixture.content;
      final row = (content['records']! as List).first as Map<String, Object?>;

      final scrambled = sectionWith(
        fixture,
        content: {
          // Reverse of D25 §10.2, and none of the four in alphabetical order
          // either, so neither "kept as given" nor "sorted" can pass by
          // accident.
          'views': content['views'],
          'source': content['source'],
          'records': [
            {for (final key in row.keys.toList().reversed) key: row[key]},
          ],
          'schema': content['schema'],
        },
      );
      expect(
        scrambled.content.keys.toList(),
        isNot(['schema', 'records', 'source', 'views']),
        reason: 'the input must actually be out of order',
      );

      final fragment = codec.encode(scrambled);
      final emitted =
          (tomYamlToPlain(yaml.loadYaml(fragment))
                  as Map<String, Object?>)['body']
              as Map<String, Object?>;
      expect(emitted.keys.toList(), ['schema', 'records', 'source', 'views']);

      final declared = [
        for (final property in (emitted['schema']! as List).cast<Map>())
          property['name'] as String,
      ];
      final emittedRow =
          (emitted['records']! as List).first as Map<String, Object?>;
      expect(emittedRow.keys.first, 'id');
      expect(
        emittedRow.keys.skip(1).toList(),
        declared.where(emittedRow.containsKey).toList(),
        reason:
            'D25 §10.2: property keys follow the schema order, and the '
            'sorted-key rule for open mappings must not apply here',
      );
      expect(
        emittedRow.keys.toList(),
        isNot(emittedRow.keys.toList()..sort()),
        reason:
            'schema order and alphabetical order must differ here, or the '
            'assertion above would hold under a sorting emitter too',
      );

      // Same bytes as the in-order fixture, and stable under a reload: the
      // point of imposing an order is that two writers holding the same body
      // produce one file.
      expect(fragment, codec.encode(fixture));
      expect(codec.encode(codec.decode(fragment)), fragment);
    });

    // ── Names that resolve to nothing (D25 §4.1/§4.2/§6.2) ────────────────
    //
    // The schema checks the SHAPE of every name-bearing key and can say
    // nothing about whether the name resolves — a cross-field dependency, the
    // same 2020-12 limit that forced the never-serialized rule out. Each class
    // below validates cleanly and then renders a view that is silently
    // unfiltered, unsorted or ungrouped, which is worse than an error.

    /// Asserts the name check rejects [fragment], naming [pointer].
    void expectNameRejected(String fragment, String pointer) {
      // It passes the schema — which is why a separate check has to exist.
      expectMatchesSchema(sectionSchema, fragment, what: 'Mutated dataset');
      late Object error;
      try {
        expectDatasetNamesResolve(fragment, what: 'Mutated dataset');
        fail('expected the name check to fail for $pointer');
      } catch (e) {
        error = e;
      }
      expect(error.toString(), contains(pointer));
      expect(error.toString(), contains('resolves to nothing'));
    }

    test('D25 §4.1: a filter key naming no column is caught, in a view and in '
        'source.match alike', () {
      expectNameRejected(
        datasetFragment((content) {
          content['views'] = [
            {
              ...(content['views']! as List).first as Map<String, Object?>,
              'filter': {'nosuchcolumn': 'x'},
            },
          ];
        }),
        '/body/views/0/filter/nosuchcolumn',
      );
      expectNameRejected(
        datasetFragment((content) {
          content['source'] = {
            ...content['source']! as Map<String, Object?>,
            'match': {'nosuchfacet': 'x'},
          };
        }),
        '/body/source/match/nosuchfacet',
      );
    });

    test('D25 §4.2: a sort key naming no column is caught', () {
      expectNameRejected(
        datasetFragment((content) {
          content['views'] = [
            {
              ...(content['views']! as List).first as Map<String, Object?>,
              'sort': [
                {'key': 'nosuchcolumn', 'asc': true},
              ],
            },
          ];
        }),
        '/body/views/0/sort/0/key',
      );
    });

    test('D25 §8.3: a groupBy naming no column is caught', () {
      expectNameRejected(
        datasetFragment((content) {
          content['views'] = [
            {
              ...(content['views']! as List).first as Map<String, Object?>,
              'groupBy': 'nosuchcolumn',
            },
          ];
        }),
        '/body/views/0/groupBy',
      );
    });

    test(
      'D25 §6.2: a rollup via-ing something that is not a relation is caught',
      () {
        // Two ways to be wrong, and the schema catches neither: a `via` naming
        // nothing at all, and one naming a property that exists but cannot be
        // traversed. The second is the one a reader would miss.
        expectNameRejected(
          datasetFragment((content) {
            content['schema'] = [
              for (final property
                  in (content['schema']! as List).cast<Map<String, Object?>>())
                if (property['type'] == 'rollup')
                  {...property, 'via': 'amount'}
                else
                  property,
            ];
          }),
          '/body/schema/5/via',
        );
      },
    );

    test('a rollup\'s prop is deliberately NOT resolved here — that is the '
        'index boundary, not an oversight', () {
      // `prop` names a property of the TARGET dataset: a different section,
      // possibly in a different document. Only `WebworkDatasetIndex` (D25 §5)
      // can see it. Asserting the silence keeps the boundary a decision rather
      // than something a later reader has to infer from its absence.
      final fragment = datasetFragment((content) {
        content['schema'] = [
          for (final property
              in (content['schema']! as List).cast<Map<String, Object?>>())
            if (property['type'] == 'rollup')
              {...property, 'prop': 'definitely-not-on-the-target'}
            else
              property,
        ];
      });
      expectMatchesSchema(sectionSchema, fragment, what: 'Unresolvable prop');
      expectDatasetNamesResolve(fragment, what: 'Unresolvable prop');
    });

    test('D25 §3.3: an intrinsic resolves only where section-backed records '
        'can reach it', () {
      // D25 §3.3 grants the intrinsics "for section-backed records". So the
      // same filter is legal on a body carrying `source` and an unresolvable
      // name on a purely lightweight one — which must declare `status`
      // itself, as the schema\'s own datasetMatch note observes.
      Map<String, Object?> withStatusFilter(Map<String, Object?> content) => {
        ...content,
        'views': [
          {
            ...(content['views']! as List).first as Map<String, Object?>,
            'filter': {'status': 'open'},
          },
        ],
      };

      final backed = datasetFragment((content) {
        content.addAll(withStatusFilter(content));
      });
      expectDatasetNamesResolve(backed, what: 'Section-backed dataset');

      expectNameRejected(
        datasetFragment((content) {
          content
            ..addAll(withStatusFilter(content))
            ..remove('source');
        }),
        '/body/views/0/filter/status',
      );
    });
  });
}
