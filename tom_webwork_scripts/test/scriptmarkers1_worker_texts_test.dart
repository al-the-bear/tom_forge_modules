/// scriptmarkers1 — a script's worker resolves the words the DOM hands it with
/// the root's texts: a marker in expanded text, and a DOM refusal the run
/// reports. The host sends the installed texts with the run; without any the
/// reference reads unresolved and still names what is missing.
library;

import 'dart:convert';

import 'package:test/test.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart'
    show TomTextResourceProvider;
import 'package:tom_webwork_core/tom_webwork_core.dart';
import 'package:tom_webwork_scripts/d4rt.dart';

import 'package:tom_webwork_testkit/tom_webwork_testkit.dart'
    show installWebworkTexts, webworkTestText;

const idRoot = '7f3c9e21-1111-4a5b-8c6d-0000000a5101';
const idHost = '7f3c9e21-2222-4a5b-8c6d-0000000a5102';
const idGone = '7f3c9e21-3333-4a5b-8c6d-0000000a5103';

/// A section embedding a section that is not in the document.
WebworkDocument missingEmbedDoc() => WebworkDocument.of(
  rootId: idRoot,
  sections: [
    WebworkSection(
      id: idRoot,
      headline: 'Root',
      type: WebworkBodyKind.container,
      children: [WebworkChild(ref: WebworkRef(sectionId: idHost))],
    ),
    WebworkSection(
      id: idHost,
      headline: 'Host',
      type: WebworkBodyKind.richtext,
      content: {
        'format': webworkDocFormat,
        'blocks': [
          {
            'id': 'e1',
            'type': webworkEmbedBlockType,
            'data': {webworkEmbedRefKey: '#$idGone'},
          },
        ],
      },
      children: [
        WebworkChild(ref: WebworkRef(sectionId: idGone), embedded: true),
      ],
    ),
  ],
);

/// Runs [source] over [document] and answers the result.
Future<WebworkScriptResult> run(String source, WebworkDocument document) async {
  final host = WebworkD4rtScriptHost();
  addTearDown(host.dispose);
  return host.run(
    WebworkScriptRun(
      document: document,
      source: WebworkScriptSource(source: source),
      profile: ScriptProfile.agent,
      settings: ScriptingPermissionSet.empty,
    ),
  );
}

const readExpanded =
    '''
import 'package:webwork/webwork.dart';

List<String> main() => document.require('$idHost').view.expandedLines;
''';

const requireGone =
    '''
import 'package:webwork/webwork.dart';

String main() => document.require('$idGone').headline;
''';

/// The packages' English files, mounted as a root mounts them.
void installTexts() => installWebworkTexts([
  'tom_webwork_core',
  'tom_webwork_export',
  'tom_webwork_structure',
  'tom_webwork_scripts',
]);

void main() {
  tearDown(TomTextResourceProvider.clearAppResourceProvider);

  test('SM-1: a script reading expandedLines over a missing embed gets the '
      'marker in the root\'s English', () async {
    installTexts();
    final result = await run(readExpanded, missingEmbedDoc());
    expect(result.error?.message, isNull);
    final marker = webworkTestText(
      const WebworkCoreText(
        'refs.missingText.label',
        params: {'ref': '#$idGone'},
      ),
    );
    expect(marker, 'unresolved reference: #$idGone');
    final lines = (result.value! as List).cast<String>();
    expect(lines.where((l) => l.contains(marker)), hasLength(1));
    expect(lines.join('\n'), isNot(contains('tom_webwork_core.')));
  }, timeout: const Timeout(Duration(seconds: 90)));

  test('SM-2: without texts on the owner the marker reads unresolved and '
      'still names what is missing', () async {
    TomTextResourceProvider.clearAppResourceProvider();
    final result = await run(readExpanded, missingEmbedDoc());
    expect(result.error?.message, isNull);
    final lines = (result.value! as List).cast<String>();
    expect(
      lines.where(
        (l) =>
            l.contains('tom_webwork_core.refs.missingText.label') &&
            l.contains('#$idGone'),
      ),
      hasLength(1),
    );
  }, timeout: const Timeout(Duration(seconds: 90)));

  test('SM-3: a refused DOM call reaches the result in the reader\'s words, '
      'not as its developer message', () async {
    installTexts();
    // The installed texts with the refusal worded differently from the code's
    // English, standing in for another language: the result can only carry
    // these words if the worker resolved the refusal's reference.
    final texts =
        jsonDecode(
              jsonEncode(TomTextResourceProvider.getAppResources().resources),
            )
            as Map<String, dynamic>;
    ((texts['tom_webwork_scripts'] as Map)['dom'] as Map)['noSectionMessage'] =
        {'text': r'Keine Sektion "${id}" in diesem Dokument.'};
    TomTextResourceProvider.setAppResourceProvider(
      TomTextResourceProvider.from(texts),
    );
    final result = await run(requireGone, missingEmbedDoc());
    expect(result.error, isNotNull);
    expect(
      result.error!.message,
      'Keine Sektion "$idGone" in diesem Dokument.',
    );
    expect(result.error!.kind, 'WebworkDomException');
  }, timeout: const Timeout(Duration(seconds: 90)));
}
