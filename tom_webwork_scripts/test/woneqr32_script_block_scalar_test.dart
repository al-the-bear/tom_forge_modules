/// woneqr32 — `script.content.source` is the one designated block-scalar key
/// of D1 §3.4 rule 4 (D33 §2).
///
/// Four properties carry the file. The canonical emission is the literal
/// block scalar D33 §2.3 fixes — chomping, indentation, indicator, the empty
/// value — and it is byte-identical in a bundle and a KDBX entry (§2.6) and
/// stable over a second save. A reader is lenient and a writer canonical
/// (§2.3 rule 5). Every writer path normalizes (§2.4) — one function, called
/// from each. And a tab in a block scalar's indentation is a hard load error
/// for that part alone (§2.5): the rest of the document loads, and the next
/// save does not turn the broken part into a deletion.
library;
// Section references: D33

import 'dart:convert';

import 'package:test/test.dart';
import 'package:tom_core_agentic/agent_tools.dart';
import 'package:tom_core_storage/tom_core_storage.dart';
import 'package:tom_kdbx_store/tom_kdbx_store.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';
import 'package:tom_webwork_core/tom_webwork_kdbx.dart';

import 'package:tom_webwork_scripts/tom_webwork_scripts.dart';

const idRoot = '00000000-0000-4000-8000-000000000001';
const idScript = '11111111-1111-4111-8111-111111111111';
const idOther = '22222222-2222-4222-8222-222222222222';
const idNew = '33333333-3333-4333-8333-333333333333';

final t0 = DateTime.utc(2026, 10, 2, 9, 0, 0);

WebworkSection scriptSection(String source, {String id = idScript}) =>
    WebworkSection(
      id: id,
      headline: 'Script',
      type: WebworkBodyKind.script,
      created: t0,
      updated: t0,
      content: {'language': 'dart', 'source': source},
    );

WebworkDocument docWith(String source) {
  final doc = WebworkDocument(rootId: idRoot);
  doc.attachSection(
    WebworkSection(
      id: idRoot,
      headline: 'Root',
      type: WebworkBodyKind.container,
      created: t0,
      updated: t0,
      children: [
        WebworkChild(ref: WebworkRef(sectionId: idScript)),
        WebworkChild(ref: WebworkRef(sectionId: idOther)),
      ],
    ),
  );
  doc.attachSection(scriptSection(source));
  doc.attachSection(
    WebworkSection(
      id: idOther,
      headline: 'Notes',
      type: WebworkBodyKind.richtext,
      created: t0,
      updated: t0,
      content: {'text': 'untouched'},
    ),
  );
  doc.markClean();
  return doc;
}

const codec = WebworkSectionCodec();

/// The `content:` block of [fragment] — the last key of a script fragment
/// with no children.
String contentOf(String fragment) =>
    fragment.substring(fragment.indexOf('content:\n'));

/// One D33 §2.3 round-trip fixture: the source as the model holds it, and
/// the `content:` block it must emit.
typedef Fixture = ({String name, String source, String content});

final List<Fixture> fixtures = [
  (
    name: 'leading-space first line, trailing newline',
    source: '  indented();\nfoo();\n',
    content:
        'content:\n  language: dart\n  source: |2\n'
        '      indented();\n    foo();\n',
  ),
  (
    name: 'leading-space first line, no trailing newline',
    source: '  x\ny',
    content: 'content:\n  language: dart\n  source: |2-\n      x\n    y\n',
  ),
  (
    name: 'empty first line',
    source: '\nfoo();\n',
    content: 'content:\n  language: dart\n  source: |2\n    \n    foo();\n',
  ),
  (
    name: 'trailing newline',
    source: 'a();\nb();\n',
    content: 'content:\n  language: dart\n  source: |\n    a();\n    b();\n',
  ),
  (
    name: 'no trailing newline',
    source: 'a();',
    content: 'content:\n  language: dart\n  source: |-\n    a();\n',
  ),
  (
    name: 'empty',
    source: '',
    content: 'content:\n  language: dart\n  source: ""\n',
  ),
  (
    name: 'lines that look like YAML',
    source: '---\n...\n# x\nkey: value\n- item\n',
    content:
        'content:\n  language: dart\n  source: |\n'
        '    ---\n    ...\n    # x\n    key: value\n    - item\n',
  ),
  (
    name: 'embedded blank lines',
    source: 'a();\n\n\nb();\n',
    content:
        'content:\n  language: dart\n  source: |\n'
        '    a();\n    \n    \n    b();\n',
  ),
  (
    name: 'non-leading tabs',
    source: "var s = 'a\tb';\t// c\n",
    content:
        "content:\n  language: dart\n  source: |\n"
        "    var s = 'a\tb';\t// c\n",
  ),
];

KdbxEntry entryOf(KdbxFile file, String id) => file.body.rootGroup.entries
    .singleWhere((e) => tomCanonicalFromKdbxUuid(e.uuid) == id);

String fragmentIn(KdbxFile file, String id) =>
    entryOf(file, id).getString(WebworkKdbxStore.keyContent)!.getText()!;

String bundleFragment(TomMemoryBundleMedium medium) {
  final name = medium.files.keys.singleWhere(
    (f) => f.startsWith('script--') && f.endsWith('.webwork.yaml'),
  );
  return utf8.decode(medium.files[name]!);
}

String bundleFileOf(TomMemoryBundleMedium medium) => medium.files.keys
    .singleWhere((f) => f.startsWith('script--') && !f.contains('/'));

void main() {
  group('woneqr32 ingest normalization (D33 §2.4)', () {
    test('WONEQR32-10: the D32 ScriptView and setContent normalize [1002]', () {
      final doc = docWith('a();\n');
      final dom = WebworkDom(doc, WebworkLocalDomSink(doc));
      final handle = dom.currentDocument.require(idScript);
      (handle.view as WebworkScriptContentView).source = 'b();  \r\n\r\n';
      expect(doc.sections[idScript]!.content['source'], 'b();\n');

      handle.setContent({'language': 'dart', 'source': '\tc();\r\n'});
      expect(doc.sections[idScript]!.content['source'], '  c();\n');

      dom.currentDocument.createSection(
        id: idNew,
        type: WebworkBodyKind.script,
        content: {'language': 'dart', 'source': 'd();\t\n\n'},
        parentId: idRoot,
      );
      expect(doc.sections[idNew]!.content['source'], 'd();\n');

      // A non-script body is never touched.
      dom.currentDocument.require(idOther).setContent({'text': 'x  \r\n'});
      expect(doc.sections[idOther]!.content['text'], 'x  \r\n');
    });

    test('WONEQR32-11: the D35 agent tools normalize [1002]', () async {
      final doc = docWith('a();\n');
      final context = WebworkAgentToolContext(
        audit: AgentMemoryAuditLog(),
        documents: [
          WebworkAgentDocument(
            locator: 'doc.webwork',
            dom: WebworkScopedDom(doc, WebworkLocalDomSink(doc)),
            document: doc,
          ),
        ],
        invocation: webworkAgentInvocation(),
      );
      final created =
          await webworkAgentTools.require('webwork_create_script_section').call(
                context,
                const {'headline': 'S', 'source': '\tmain();  \r\n\r\n'},
              )
              as Map;
      expect(
        doc.sections[created['sectionId']]!.content['source'],
        '  main();\n',
      );

      final viaGeneric =
          await webworkAgentTools.require('webwork_create_section').call(
                context,
                {
                  'type': 'script',
                  'headline': 'T',
                  'content': {'language': 'dart', 'source': 'x();\r\n'},
                },
              )
              as Map;
      expect(
        doc.sections[viaGeneric['sectionId']]!.content['source'],
        'x();\n',
      );

      await webworkAgentTools.require('webwork_update_section').call(context, {
        'sectionId': idScript,
        'content': {'language': 'dart', 'source': 'y();\t\t\n\n\n'},
      });
      expect(doc.sections[idScript]!.content['source'], 'y();\n');
    });
  });
}
