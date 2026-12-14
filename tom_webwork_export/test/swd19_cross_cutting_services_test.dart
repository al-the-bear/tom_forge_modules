/// swd19 — Core cross-cutting services: category resolver (S2, §3), search
/// index (S4, §5), and TOC generation (S5, §6) in `tom_webwork_core`.
///
/// Normative references: `spec_core_model.webwork.md` §3/§5/§6 and the
/// per-type body schemas of `specification.webwork.docspecs.md` §7.
library;

import 'package:test/test.dart';
import 'package:tom_crypto/protected_value.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';
import 'package:tom_webwork_export/tom_webwork_export.dart';

const idRoot = '00000000-0000-4000-8000-000000000001';
const idA = '00000000-0000-4000-8000-000000000002';
const idB = '00000000-0000-4000-8000-000000000003';
const idC = '00000000-0000-4000-8000-000000000004';

WebworkSection container(
  String id,
  String headline, {
  List<String>? categories,
  List<WebworkChild>? children,
}) => WebworkSection(
  id: id,
  headline: headline,
  type: WebworkSectionType.container,
  categories: categories,
  children: children,
);

void main() {
  group('WebworkTocVisitor headline generator (§6)', () {
    const visitor = WebworkTocVisitor();

    test('depth-first pre-order with nesting depth', () {
      final doc = WebworkDocument(rootId: idRoot);
      doc.attachSection(
        container(
          idRoot,
          'Root',
          children: [
            WebworkChild(ref: WebworkRef(sectionId: idA)),
            WebworkChild(ref: WebworkRef(sectionId: idC)),
          ],
        ),
      );
      doc.attachSection(
        container(
          idA,
          'A',
          children: [WebworkChild(ref: WebworkRef(sectionId: idB))],
        ),
      );
      doc.attachSection(container(idB, 'B'));
      doc.attachSection(container(idC, 'C'));

      final toc = visitor.headlines(doc);
      expect(toc.map((e) => e.headline), ['Root', 'A', 'B', 'C']);
      expect(toc.map((e) => e.depth), [0, 1, 2, 1]);
      expect(toc.last.path, WebworkTreePath.start(idRoot).child(idRoot, 1));
    });

    test('unresolved refs yield a placeholder entry', () {
      final doc = WebworkDocument(rootId: idRoot);
      doc.attachSection(
        container(
          idRoot,
          'Root',
          children: [WebworkChild(ref: WebworkRef(sectionId: 'missing-uuid'))],
        ),
      );
      final toc = visitor.headlines(doc);
      expect(toc, hasLength(2));
      expect(toc[1].unresolved, isTrue);
      expect(toc[1].sectionId, 'missing-uuid');
    });

    test('cycles are cut at the closing edge', () {
      final doc = WebworkDocument(rootId: idRoot);
      doc.attachSection(
        container(
          idRoot,
          'Root',
          children: [WebworkChild(ref: WebworkRef(sectionId: idA))],
        ),
      );
      doc.attachSection(
        container(
          idA,
          'A',
          children: [WebworkChild(ref: WebworkRef(sectionId: idRoot))],
        ),
      );
      final toc = visitor.headlines(doc);
      // Root, A, then Root again (closing edge) but no infinite recursion.
      expect(toc.map((e) => e.headline), ['Root', 'A', 'Root']);
    });
  });

  group('WebworkSearch (§5)', () {
    WebworkDocument buildDoc() {
      final doc = WebworkDocument(rootId: idRoot);
      doc.attachSection(
        container(
          idRoot,
          'Handbook',
          categories: ['docs'],
          children: [
            WebworkChild(ref: WebworkRef(sectionId: idA)),
            WebworkChild(ref: WebworkRef(sectionId: idB)),
            WebworkChild(ref: WebworkRef(sectionId: idC)),
          ],
        ),
      );
      doc.attachSection(
        WebworkSection(
          id: idA,
          headline: 'Intro',
          type: WebworkSectionType.text,
          categories: ['+api'],
          content: {
            'format': 'appflowy-doc/1',
            'blocks': [
              {
                'type': 'paragraph',
                'data': {
                  'delta': [
                    {'insert': 'Welcome to the '},
                    {
                      'insert': 'handbook',
                      'attributes': {'bold': true},
                    },
                  ],
                },
              },
            ],
          },
        ),
      );
      doc.attachSection(
        WebworkSection(
          id: idB,
          headline: 'Budget',
          type: WebworkSectionType.spreadsheet,
          content: {
            'cells': {
              'A1': {'value': 'Salaries'},
              'B1': {'formula': '=SUM(B2:B9)'},
              'C1': {r'$ref': '#$idC'},
            },
          },
        ),
      );
      doc.attachSection(
        WebworkSection(
          id: idC,
          headline: 'Secret Login',
          type: WebworkSectionType.password,
          content: {
            'username': 'admin',
            'password': TomProtectedValue.of('hunter2'),
            'url': 'https://example.com',
          },
        ),
      );
      return doc;
    }

    test('indexes headline, type, categories and body text', () {
      final search = WebworkSearch();
      search.addDocument('doc.webwork', buildDoc());

      final intro = search.entries.firstWhere((e) => e.sectionId == idA);
      expect(intro.headline, 'Intro');
      expect(intro.type, WebworkSectionType.text);
      expect(intro.categoriesEffective, {'docs', 'api'});
      expect(intro.text, contains('Welcome'));
      expect(intro.text, contains('handbook'));
    });

    test('spreadsheet indexes values and formula sources, not refs', () {
      final search = WebworkSearch();
      search.addDocument('doc.webwork', buildDoc());
      final budget = search.entries.firstWhere((e) => e.sectionId == idB);
      expect(budget.text, contains('Salaries'));
      expect(budget.text, contains('=SUM(B2:B9)'));
    });

    test('password body is never indexed (headline only)', () {
      final search = WebworkSearch();
      search.addDocument('doc.webwork', buildDoc());
      final login = search.entries.firstWhere((e) => e.sectionId == idC);
      expect(login.text, isEmpty);
      expect(search.query(const WebworkSearchQuery(text: 'hunter2')), isEmpty);
      expect(search.query(const WebworkSearchQuery(text: 'admin')), isEmpty);
      // Headline is still searchable.
      expect(
        search.query(const WebworkSearchQuery(text: 'login')),
        hasLength(1),
      );
    });

    test('full-text AND semantics, headline hits rank first', () {
      final search = WebworkSearch();
      search.addDocument('doc.webwork', buildDoc());
      final results = search.query(const WebworkSearchQuery(text: 'handbook'));
      // "Handbook" root (headline) ranks above "Intro" (body-only mention).
      expect(results.first.sectionId, idRoot);
      expect(results.map((e) => e.sectionId), containsAll([idRoot, idA]));
    });

    test('type filter', () {
      final search = WebworkSearch();
      search.addDocument('doc.webwork', buildDoc());
      final results = search.query(
        const WebworkSearchQuery(type: WebworkSectionType.spreadsheet),
      );
      expect(results, hasLength(1));
      expect(results.first.sectionId, idB);
    });

    test('category filter is hierarchy-expanding', () {
      final search = WebworkSearch();
      final doc = WebworkDocument(rootId: idRoot);
      doc.attachSection(container(idRoot, 'Root', categories: ['docs/api']));
      search.addDocument('doc.webwork', doc);
      expect(
        search.query(const WebworkSearchQuery(category: 'docs')),
        hasLength(1),
      );
      expect(
        search.query(const WebworkSearchQuery(category: 'docs/api')),
        hasLength(1),
      );
      expect(
        search.query(const WebworkSearchQuery(category: 'other')),
        isEmpty,
      );
    });

    test('scope filter and incremental updates', () {
      final search = WebworkSearch();
      search.addDocument('a.webwork', buildDoc());
      search.addDocument('b.webwork', buildDoc());
      expect(
        search.query(
          WebworkSearchQuery(text: 'intro', scopeLocators: {'a.webwork'}),
        ),
        hasLength(1),
      );

      search.removeDocument('b.webwork');
      expect(search.entries.map((e) => e.documentLocator).toSet(), {
        'a.webwork',
      });

      search.removeSection('a.webwork', idA);
      expect(search.query(const WebworkSearchQuery(text: 'intro')), isEmpty);

      search.reindexSection(
        'a.webwork',
        WebworkSection(
          id: idA,
          headline: 'Intro Reloaded',
          type: WebworkSectionType.text,
        ),
      );
      expect(
        search.query(const WebworkSearchQuery(text: 'reloaded')),
        hasLength(1),
      );
    });
  });
}
