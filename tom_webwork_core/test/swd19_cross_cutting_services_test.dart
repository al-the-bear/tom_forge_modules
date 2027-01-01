/// swd19 — Core cross-cutting services: category resolver (S2, §3), search
/// index (S4, §5), and TOC generation (S5, §6) in `tom_webwork_core`.
///
/// Normative references: `spec_core_model.webwork.md` §3/§5/§6 and the
/// per-type body schemas of `specification.webwork.docspecs.md` §7.
library;

// Section references: D2

import 'package:test/test.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';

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
  type: WebworkBodyKind.container,
  categories: categories,
  children: children,
);

void main() {
  group('WebworkCategoryResolver.apply (§3.1)', () {
    const resolver = WebworkCategoryResolver();

    test('absent/empty list inherits unchanged', () {
      expect(resolver.apply([], {'a', 'b'}), {'a', 'b'});
    });

    test('no prefix replaces (inheritance cut)', () {
      expect(resolver.apply(['x', 'y'], {'a', 'b'}), {'x', 'y'});
    });

    test('prefixed entries modify the inherited set in list order', () {
      expect(
        resolver.apply(
          ['project-alpha', '+api-docs', '-internal'],
          {'internal', 'shared'},
        ),
        {'internal', 'shared', 'project-alpha', 'api-docs'}..remove('internal'),
      );
    });

    test('bare name in a modify-mode list is an addition', () {
      expect(resolver.apply(['+a', 'b'], {'x'}), {'x', 'a', 'b'});
    });

    test('removing a name not present is a no-op', () {
      expect(resolver.apply(['-missing'], {'a'}), {'a'});
    });

    test('preserves insertion order', () {
      final result = resolver.apply(['+z', '+a', '+m'], {});
      expect(result.toList(), ['z', 'a', 'm']);
    });

    test('rejects invalid category names', () {
      expect(() => resolver.apply(['a,b'], {}), throwsFormatException);
      expect(() => resolver.apply([' a'], {}), throwsFormatException);
      expect(() => resolver.apply([''], {}), throwsFormatException);
      expect(() => resolver.apply(['a;b'], {}), throwsFormatException);
    });
  });

  group('WebworkCategoryResolver.effectiveByPrimaryPath (§3.3)', () {
    const resolver = WebworkCategoryResolver();

    test('inherits down the tree, applies modify/replace per section', () {
      final doc = WebworkDocument(rootId: idRoot);
      doc.attachSection(
        container(
          idRoot,
          'Root',
          categories: ['project-alpha', 'documentation'],
          children: [
            WebworkChild(ref: WebworkRef(sectionId: idA)),
            WebworkChild(ref: WebworkRef(sectionId: idB)),
          ],
        ),
      );
      // Modify: inherits both, adds api-docs.
      doc.attachSection(container(idA, 'A', categories: ['+api-docs']));
      // Replace: only project-beta.
      doc.attachSection(container(idB, 'B', categories: ['project-beta']));

      final effective = resolver.effectiveByPrimaryPath(doc);
      expect(effective[idRoot], {'project-alpha', 'documentation'});
      expect(effective[idA], {'project-alpha', 'documentation', 'api-docs'});
      expect(effective[idB], {'project-beta'});
    });

    test('root resolves against document defaults', () {
      final doc = WebworkDocument(rootId: idRoot);
      doc.attachSection(container(idRoot, 'Root', categories: ['+extra']));
      final effective = resolver.effectiveByPrimaryPath(
        doc,
        documentDefaults: {'base'},
      );
      expect(effective[idRoot], {'base', 'extra'});
    });

    test('cycles terminate; orphans resolve at root context', () {
      final doc = WebworkDocument(rootId: idRoot);
      doc.attachSection(
        container(
          idRoot,
          'Root',
          categories: ['top'],
          children: [WebworkChild(ref: WebworkRef(sectionId: idA))],
        ),
      );
      // A points back to root -> cycle.
      doc.attachSection(
        container(
          idA,
          'A',
          categories: ['+mid'],
          children: [WebworkChild(ref: WebworkRef(sectionId: idRoot))],
        ),
      );
      // Orphan, unreachable from root.
      doc.attachSection(container(idC, 'Orphan', categories: ['solo']));

      final effective = resolver.effectiveByPrimaryPath(doc);
      expect(effective[idRoot], {'top'});
      expect(effective[idA], {'top', 'mid'});
      expect(effective[idC], {'solo'});
    });
  });
}
