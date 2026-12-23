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
import 'package:tom_webwork_export/tom_webwork_export.dart';

import 'support/texts.dart';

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
        type: WebworkBodyKind.container,
        children: const [WebworkChild(ref: WebworkRef(sectionId: idHost))],
      ),
    )
    ..attachSection(
      WebworkSection(
        id: idHost,
        headline: 'Host',
        type: WebworkBodyKind.richtext,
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
      type: WebworkBodyKind.richtext,
      content: const {'text': 'guide'},
    ),
  );

var _n = 0;
String newId() => 'n${_n++}';

void main() {
  group('WONEQR36-A — met on load', () {
    test('WONEQR36-A9: a print renders it as an unresolved reference with the '
        'reason, and asks for nothing to be loaded', () {
      const ref = WebworkRef(documentLocator: remote, sectionId: idTarget);
      final document = holder(children: const [WebworkChild(ref: ref)]);
      final stream = WebworkSerializeVisitor().serialize(
        document,
        document.rootId,
        resolver: WebworkOpenDocuments({local: document}),
        profile: const WebworkSerializeProfile(text: exportText),
      );
      final markers = stream.blocks.whereType<WebworkMarkerBlock>().toList();
      expect(markers.single.kind, WebworkMarkerKind.unresolvedReference);
      expect(
        markers.single.text,
        '[reference to another storage backend: ${ref.encode()}]',
      );
      expect(stream.unloadedDocuments, isEmpty);
      expect(exportText(stream.warnings.single), contains('storage backend'));
    });
  });
}
