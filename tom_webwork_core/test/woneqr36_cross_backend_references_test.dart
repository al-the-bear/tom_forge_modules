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
  group('WONEQR36-A — a locator names its backend', () {
    test('WONEQR36-A1: the backend is the scheme; no scheme is local', () {
      expect(webworkLocatorBackend(remote), 'github');
      expect(webworkLocatorBackend('GitHub:acme/r/x.webwork'), 'github');
      expect(webworkLocatorBackend('mem:/library/a.webwork'), 'mem');
      expect(webworkLocatorBackend(local), webworkLocalBackend);
      expect(webworkLocatorBackend('../handbook.webwork'), webworkLocalBackend);
      // A drive letter is a path, as the local backend's own `handles` says.
      expect(webworkLocatorBackend(r'C:\docs\a.webwork'), webworkLocalBackend);
    });

    test(
      'WONEQR36-A2: only an absolute locator on another backend crosses',
      () {
        // Relative: resolves inside the holder's backend by construction.
        expect(
          webworkCrossBackendReference(
            holder: remote,
            written: '../other.webwork',
          ),
          isNull,
        );
        // Another repository is the same backend.
        expect(
          webworkCrossBackendReference(
            holder: remote,
            written: 'github:other/repo/x.webwork',
          ),
          isNull,
        );
        final toRemote = webworkCrossBackendReference(
          holder: local,
          written: remote,
        )!;
        expect(toRemote.holderBackend, webworkLocalBackend);
        expect(toRemote.targetBackend, 'github');
        expect(coreText(toRemote.message), contains('storage backend'));
        // An absolute path inside a remote document names the local disk.
        expect(
          webworkCrossBackendReference(
            holder: remote,
            written: '/etc/notes.webwork',
          )?.targetBackend,
          webworkLocalBackend,
        );
      },
    );
  });

  group('WONEQR36-A — met on load', () {
    test('WONEQR36-A8: a crossing never resolves, and says why, whatever is '
        'open', () {
      const ref = WebworkRef(documentLocator: remote, sectionId: idTarget);
      final document = holder(children: const [WebworkChild(ref: ref)]);
      final resolver = WebworkOpenDocuments({
        local: document,
        remote: target(),
      });
      expect(document.resolveRef(ref, resolver: resolver), isNull);
      final miss = resolver.unresolvedFrom(document, ref)!;
      expect(miss.reason, WebworkUnresolvedReason.crossBackend);
      expect(
        coreText(miss.label),
        startsWith('reference to another storage backend'),
      );
      expect(coreText(miss.message), contains('github'));

      // The other two reasons, for contrast.
      final notLoaded = WebworkOpenDocuments({local: document}).unresolvedFrom(
        document,
        const WebworkRef(documentLocator: 'guide.webwork', sectionId: idTarget),
      )!;
      expect(notLoaded.reason, WebworkUnresolvedReason.notLoaded);
      expect(notLoaded.locator, '/work/docs/guide.webwork');
      expect(
        resolver
            .unresolvedFrom(document, const WebworkRef.section('gone'))!
            .reason,
        WebworkUnresolvedReason.missingSection,
      );
      expect(
        resolver.unresolvedFrom(document, const WebworkRef.section(idHost)),
        isNull,
      );
    });
  });
}
