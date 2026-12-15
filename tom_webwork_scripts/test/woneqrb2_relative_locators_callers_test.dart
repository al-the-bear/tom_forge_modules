/// woneqrb2 — the callers base-aware resolution (woneqr24 item 2) did not
/// reach: a template stamped from another document, and the script-facing
/// `formula.sheet(ref)`.
///
/// D1 §4.1 writes a cross-document reference relative to the document that
/// holds it. `webworkInstantiateTemplate` wrote the source's locator as it was
/// handed, and `formulaSheet` resolved inside the run's own document only, so
/// a reference either stopped resolving once the pair was opened from
/// anywhere else or never crossed at all.
///
/// Every test runs under **two working locations** and reads the same
/// reference in both; two decoys in every resolver catch a locator taken
/// literally and a nested reference joined to the wrong document's folder.
library;

import 'package:tom_formula/tom_formula.dart';
import 'package:test/test.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';
import 'package:tom_webwork_scripts/tom_webwork_scripts.dart';
import 'package:tom_webwork_structure/tom_webwork_structure.dart';

const idMain = 'b2000000-0000-4000-8000-000000000001';
const idMeetings = 'b2000000-0000-4000-8000-000000000002';
const idMainNote = 'b2000000-0000-4000-8000-000000000003';
const idSheet = 'b2000000-0000-4000-8000-000000000004';
const idHbRoot = 'b2000000-0000-4000-8000-000000000011';
const idTemplate = 'b2000000-0000-4000-8000-000000000012';
const idTplNote = 'b2000000-0000-4000-8000-000000000013';
const idHbShared = 'b2000000-0000-4000-8000-000000000014';
const idHbSheet = 'b2000000-0000-4000-8000-000000000015';
const idApp = 'b2000000-0000-4000-8000-000000000021';
const idAppSheet = 'b2000000-0000-4000-8000-000000000022';
const idElsewhere = 'b2000000-0000-4000-8000-000000000031';

/// As main writes it: the handbook one folder up.
const handbookRef = '../handbook.webwork';

/// As the handbook writes it: the appendix in a folder beside it, and main in
/// the docs folder beside it.
const appendixFromHandbook = 'appendix/app.webwork';
const mainFromHandbook = 'docs/main.webwork';

/// A locator written absolute, which stays absolute wherever it is copied.
const elsewhere = '/elsewhere/notes.webwork';

WebworkSection text(
  String id,
  String headline, {
  List<WebworkChild> children = const [],
  List<String> embeds = const [],
}) => WebworkSection(
  id: id,
  headline: headline,
  type: WebworkSectionType.text,
  children: children,
  content: {
    'format': webworkDocFormat,
    'blocks': [
      for (final ref in embeds)
        {
          'type': webworkEmbedBlockType,
          'data': {webworkEmbedRefKey: ref},
        },
    ],
  },
);

WebworkSection sheet(String id, Map<String, Object?> a1) => WebworkSection(
  id: id,
  headline: 'Sheet $id',
  type: WebworkSectionType.spreadsheet,
  content: {
    'columns': [
      {'key': 'A'},
    ],
    'cells': {'A1': a1},
  },
);

WebworkChild slot(String? locator, String id) => WebworkChild(
  ref: WebworkRef(documentLocator: locator, sectionId: id),
);

/// `<root>/docs/main.webwork`: a Meetings container to stamp into, a note the
/// template points back at, and a sheet.
WebworkDocument mainDocument() => WebworkDocument.of(
  rootId: idMain,
  sections: [
    WebworkSection(
      id: idMain,
      headline: 'Main',
      type: WebworkSectionType.container,
      children: [
        slot(null, idMeetings),
        slot(null, idMainNote),
        slot(null, idSheet),
      ],
    ),
    WebworkSection(
      id: idMeetings,
      headline: 'Meetings',
      type: WebworkSectionType.container,
    ),
    text(idMainNote, 'Main note'),
    sheet(idSheet, {'value': 7}),
  ],
);

/// `<root>/handbook.webwork`, tagged with its [place]: the template, a shared
/// section the template points at without copying, and a sheet reading the
/// appendix's through the handbook's own relative reference.
WebworkDocument handbook(String place) => WebworkDocument.of(
  rootId: idHbRoot,
  sections: [
    WebworkSection(
      id: idHbRoot,
      headline: 'Handbook $place',
      type: WebworkSectionType.container,
      children: [
        slot(null, idTemplate),
        slot(null, idHbShared),
        slot(null, idHbSheet),
      ],
    ),
    WebworkSection(
      id: idTemplate,
      headline: 'Meeting',
      type: WebworkSectionType.container,
      template: true,
      children: [
        slot(null, idTplNote), // copied
        slot(appendixFromHandbook, idApp), // a third document
        slot(mainFromHandbook, idMainNote), // back into the target
        slot(elsewhere, idElsewhere), // written absolute
      ],
    ),
    // The note embeds the shared section without a child slot to it, so the
    // reference leaves the copied subtree (D27 §3.3, "target outside").
    text(
      idTplNote,
      'Agenda',
      embeds: ['$appendixFromHandbook#$idApp', '#$idHbShared'],
    ),
    text(idHbShared, 'Shared $place'),
    sheet(idHbSheet, {'formula': "='$appendixFromHandbook#$idAppSheet'!A1*10"}),
  ],
);

/// `<root>/appendix/app.webwork`.
WebworkDocument appendix(String place, int value) => WebworkDocument.of(
  rootId: idApp,
  sections: [
    text(idApp, 'Appendix $place'),
    sheet(idAppSheet, {'value': value}),
  ],
);

/// One working location: the three documents opened under [root], plus the
/// two decoys.
class Location {
  final String root;
  final String place;
  final int value;
  final WebworkDocument main = mainDocument();
  late final WebworkDocument handbookDoc = handbook(place);
  late final WebworkDocument appendixDoc = appendix(place, value);
  late final Map<String, WebworkDocument> open = {
    '$root/docs/main.webwork': main,
    '$root/handbook.webwork': handbookDoc,
    '$root/appendix/app.webwork': appendixDoc,
    // The locator taken as written.
    handbookRef: handbook('WRONG-literal'),
    // The nested locator joined to main's folder rather than the handbook's.
    '$root/docs/appendix/app.webwork': appendix('WRONG-base', 99),
  };

  Location(this.root, this.place, this.value);

  String get mainLocator => '$root/docs/main.webwork';

  WebworkDocumentResolver get resolver => WebworkOpenDocuments(open);
}

String Function() minter() {
  var n = 0;
  return () => 'b2c00000-0000-4000-8000-${(++n).toString().padLeft(12, '0')}';
}

String stamp(Location at, {WebworkDocumentResolver? resolver}) =>
    webworkInstantiateTemplate(
      document: at.main,
      templateId: idTemplate,
      parentId: idMeetings,
      newId: minter(),
      source: at.handbookDoc,
      resolver: resolver ?? at.resolver,
    );

void main() {
  group('WONEQRB2 — formula.sheet(ref) resolves from the run\'s document', () {
    test('WONEQRB2-6: the DOM\'s resolver is the run\'s — its own document '
        'under its locator, plus what the owner lends; a worker-shaped context '
        'lends nothing beside the replica [1002]', () {
      for (final at in [
        Location('/a/x', 'at-a', 2),
        Location('/b/y', 'at-b', 3),
      ]) {
        final lending = WebworkDom(
          at.main,
          WebworkLocalDomSink(at.main),
          context: WebworkDomContext(
            locator: at.mainLocator,
            openDocuments: at.open.keys
                .where((l) => l != at.mainLocator)
                .toList(),
            documentAt: (locator) => at.open[locator],
          ),
        );
        expect(lending.resolver.locatorOf(at.main), at.mainLocator);
        expect(
          lending.resolver.locatorOf(at.handbookDoc),
          '${at.root}/handbook.webwork',
        );
        final formula = FormulaNamespace(
          references: WebworkSheetReferences(
            at.main,
            documents: lending.resolver,
          ),
        );
        expect(
          formula.sheet('$handbookRef#$idHbSheet').cell(0, 0),
          FormulaNumber(at.value * 10),
        );

        // Inside a worker: the replica under its own locator and nothing else.
        final worker = WebworkDom(
          at.main,
          WebworkLocalDomSink(at.main),
          context: WebworkDomContext(
            locator: at.mainLocator,
            openDocuments: ['${at.root}/handbook.webwork'],
          ),
        );
        final inRun = FormulaNamespace(
          references: WebworkSheetReferences(
            at.main,
            documents: worker.resolver,
          ),
        );
        expect(
          inRun.sheet('main.webwork#$idSheet').cell(0, 0),
          const FormulaNumber(7),
          reason: 'the run\'s own document, named relative to itself',
        );
        expect(
          inRun.sheet('$handbookRef#$idHbSheet').cell(0, 0),
          FormulaError.ref,
          reason: 'listed as open, lent to no run',
        );
        expect(worker.resolver.locatorOf(at.handbookDoc), isNull);
      }
    });
  });
}
