/// woneqr36 item 1 — D3 §2.2: a reference stays within one storage backend.
///
/// Three claims. A locator's backend is its scheme, read without a registry.
/// A reference that crosses is refused at every authoring path — the D5
/// insert-reference operation and a script's DOM insert here, the section
/// picker in the ui suite — with a typed reason. And one met on load never
/// resolves: it renders as an unresolved reference that names the crossing,
/// and is not reported as a document to load, because loading cannot help.
library;

import 'package:test/test.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';
import 'package:tom_webwork_scripts/tom_webwork_scripts.dart';
import 'package:tom_webwork_structure/tom_webwork_structure.dart';

const idRoot = '00000000-0000-4000-8000-000000000001';
const idHost = '11111111-1111-4111-8111-111111111111';
const idTarget = '22222222-2222-4222-8222-222222222222';

const local = '/work/docs/plan.webwork';
const remote = 'github:acme/handbook/docs/guide.webwork';

WebworkDocument holder({List<WebworkChild> children = const []}) {
  final d = WebworkDocument(rootId: idRoot);
  d
    ..attachSection(
      WebworkSection(
        id: idRoot,
        headline: 'Plan',
        type: WebworkSectionType.container,
        children: const [WebworkChild(ref: WebworkRef(sectionId: idHost))],
      ),
    )
    ..attachSection(
      WebworkSection(
        id: idHost,
        headline: 'Host',
        type: WebworkSectionType.text,
        content: const {'text': 'host'},
        children: children,
      ),
    );
  return d;
}

WebworkDocument target() => WebworkDocument(rootId: idTarget)
  ..attachSection(
    WebworkSection(
      id: idTarget,
      headline: 'Guide',
      type: WebworkSectionType.text,
      content: const {'text': 'guide'},
    ),
  );

var _n = 0;
String newId() => 'n${_n++}';

void main() {
  group('WONEQR36-A — refused at authoring', () {
    test('WONEQR36-A6: a script DOM insert into another backend is refused '
        'before it writes', () {
      final document = holder();
      final dom = WebworkDom(
        document,
        WebworkLocalDomSink(document, documentLocator: local),
      );
      final children = dom.currentDocument.require(idHost).children;
      expect(
        () => children.insert(idTarget, documentLocator: remote),
        throwsA(
          isA<WebworkReferenceRefused>().having(
            (e) => e.kind,
            'kind',
            WebworkReferenceRefusal.crossBackend,
          ),
        ),
      );
      expect(document.sections[idHost]!.children, isEmpty);
      // The same backend is written as ever.
      children.insert(idTarget, documentLocator: 'guide.webwork');
      expect(
        document.sections[idHost]!.children.single.ref.documentLocator,
        'guide.webwork',
      );
    });

    test('WONEQR36-A7: the worker replica refuses it at the script call', () {
      final replica = holder();
      final sent = <WebworkDomCommand>[];
      final sink = WebworkReplicaDomSink(
        replica,
        sent.add,
        documentLocator: local,
      );
      expect(
        () => WebworkDom(replica, sink).currentDocument
            .require(idHost)
            .children
            .insert(idTarget, documentLocator: remote),
        throwsA(isA<WebworkReferenceRefused>()),
      );
      expect(sent, isEmpty, reason: 'a refused write never reaches the owner');
    });
  });
}
