/// woneqr12 — D27 §3's `instantiateTemplate`, the twelfth D2 §2.3 operation.
///
/// A template is stamped into a deep copy under fresh UUIDs. The tests hold the
/// D27 §3.3 remap rule in every place a section can hold a reference (child
/// slots, embed blocks, sheet section cells, the sheet a formula names, script
/// markers), the boundaries that are copied verbatim, one undo entry, the
/// D2 §8.2 events, the password exclusion, and the D32 DOM route a script
/// takes.
library;

import 'package:test/test.dart';
import 'package:tom_crypto/protected_value.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';
import 'package:tom_webwork_scripts/tom_webwork_scripts.dart';
import 'package:tom_webwork_structure/tom_webwork_structure.dart';

const idHome = 'b0000000-0000-4000-8000-000000000001';
const idTemplate = 'b0000000-0000-4000-8000-000000000002';
const idNotes = 'b0000000-0000-4000-8000-000000000003';
const idSheet = 'b0000000-0000-4000-8000-000000000004';
const idScript = 'b0000000-0000-4000-8000-000000000005';
const idShared = 'b0000000-0000-4000-8000-000000000006';
const idLogin = 'b0000000-0000-4000-8000-000000000007';
const idMissing = 'b0000000-0000-4000-8000-0000000000ff';
const idTarget = 'b0000000-0000-4000-8000-000000000008';
final t0 = DateTime.utc(2026, 10, 1, 9);
final t1 = DateTime.utc(2026, 10, 1, 10);

/// `Meeting` template: notes (embedding the sheet, and a section *outside* the
/// subtree), a sheet (a section cell on the notes, a formula on its own sheet),
/// a script (embedding the notes), plus three boundary slots — a
/// cross-document section, a broken reference and a password section. A child
/// slot is what makes a section part of the subtree (D27 §3.1), so the outside
/// section is reached only from a body.
WebworkDocument fixture() {
  final doc = WebworkDocument(rootId: idHome);
  void add(
    String id,
    WebworkBodyKind type,
    String headline, {
    Map<String, Object?>? content,
    List<WebworkChild> children = const [],
    bool template = false,
  }) => doc.attachSection(
    WebworkSection(
      id: id,
      headline: headline,
      type: type,
      created: t0,
      content: content,
      children: children,
      template: template,
    ),
  );
  WebworkChild slot(String id, {bool embedded = false, String? alias}) =>
      WebworkChild(
        ref: WebworkRef.section(id),
        embedded: embedded,
        alias: alias,
      );

  add(
    idHome,
    WebworkBodyKind.container,
    'Home',
    children: [slot(idTemplate), slot(idShared), slot(idTarget)],
  );
  add(
    idTemplate,
    WebworkBodyKind.container,
    'Meeting',
    template: true,
    children: [
      slot(idNotes, alias: 'notes'),
      slot(idSheet, embedded: true),
      slot(idScript),
      WebworkChild(
        ref: WebworkRef(documentLocator: '../lib.webwork', sectionId: idShared),
      ),
      slot(idMissing),
      slot(idLogin),
    ],
  );
  add(
    idNotes,
    WebworkBodyKind.richtext,
    'Notes',
    content: {
      'format': webworkDocFormat,
      'blocks': [
        {
          'type': webworkEmbedBlockType,
          'data': {webworkEmbedRefKey: '#$idSheet'},
        },
        {
          'type': webworkEmbedBlockType,
          'data': {webworkEmbedRefKey: '#$idShared'},
        },
      ],
    },
  );
  add(
    idSheet,
    WebworkBodyKind.spreadsheet,
    'Budget',
    content: {
      'cells': {
        'A1': {r'$ref': '#$idNotes'},
        'B1': {'formula': "='#$idSheet'!C1+1"},
        'C1': {'value': 2},
      },
    },
  );
  add(
    idScript,
    WebworkBodyKind.script,
    'Tally',
    content: {
      'language': 'dart',
      'source': 'void main() {\n  // webwork:embed #$idNotes\n}',
    },
  );
  add(
    idShared,
    WebworkBodyKind.richtext,
    'Shared',
    content: {'format': webworkDocFormat, 'blocks': []},
  );
  add(
    idLogin,
    WebworkBodyKind.password,
    'Login',
    content: {'username': 'u', 'password': TomProtectedValue.of('p')},
  );
  add(idTarget, WebworkBodyKind.container, 'Meetings');
  doc.markClean();
  return doc;
}

String Function() minter() {
  var n = 0;
  return () => 'c0000000-0000-4000-8000-${(++n).toString().padLeft(12, '0')}';
}

String stamp(
  WebworkDocument doc, {
  String Function()? newId,
  bool clear = true,
}) => webworkInstantiateTemplate(
  document: doc,
  templateId: idTemplate,
  parentId: idTarget,
  newId: newId ?? minter(),
  clearTemplateFlag: clear,
  now: t1,
);

void main() {
  group('across documents and from a script', () {
    test('WONEQR12-8: a script stamps through the DOM, and the ids it read '
        'back are the ids the owner got [1001]', () {
      final doc = fixture();
      final dom = WebworkDom(doc, WebworkLocalDomSink(doc));
      final root = dom.currentDocument.instantiateTemplate(
        idTemplate,
        parentId: idTarget,
      );
      expect(doc.sections, contains(root.id));
      expect(
        doc.sections[idTarget]!.children.last.ref,
        WebworkRef.section(root.id),
      );
    });

    test('WONEQR12-9: an agent cannot stamp a subtree that reaches a section '
        'hidden from it (D35 §4) [1001]', () {
      final doc = fixture();
      final dom = WebworkScopedDom(doc, WebworkLocalDomSink(doc));
      expect(
        () => dom.currentDocument.instantiateTemplate(
          idTemplate,
          parentId: idTarget,
        ),
        throwsA(isA<WebworkDomException>()),
      );
    });
  });
}

/// Rewrites a section's content as an author would.
void restate(WebworkDocument doc, String id, Map<String, Object?> content) =>
    doc.updateContent(id, content, label: const ForgeText.literal('Edit'));
