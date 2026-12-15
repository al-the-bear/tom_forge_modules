/// woneprpd133 — D7 §6: inserting and deleting spreadsheet rows and columns.
///
/// The property every case below checks is the one the operation exists for:
/// after the shift, **every formula computes what it computed before** — it
/// reads the same cells, wherever those cells now are. The case a naive
/// implementation gets wrong is an insert *above* a referenced cell, which
/// renumbers the cell and leaves the formula reading whatever moved into its
/// old address; it is the first test.
library;

import 'package:tom_formula/tom_formula.dart';
import 'package:tom_sheet/tom_sheet.dart';
import 'package:test/test.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';
import 'package:tom_webwork_scripts/tom_webwork_scripts.dart';

const idRoot = '00000000-0000-4000-8000-000000000001';
const idHost = '11111111-1111-4111-8111-111111111111';
const idReader = '22222222-2222-4222-8222-222222222222';

Map<String, Object?> hostBody() => {
  'columns': [
    {'key': 'A', 'width': 80.0},
    {'key': 'B', 'width': 120.0},
    {'key': 'C'},
  ],
  'rows': [
    {'key': '2', 'height': 40.0},
  ],
  'cells': {
    'A1': {'value': 1},
    'A2': {'value': 2},
    'A3': {'value': 4},
    'B1': {'formula': '=A1+A2'},
    'B2': {'formula': r'=$A$3*10'},
    'B3': {'formula': '=SUM(A1:A3)'},
    'C1': {'formula': r"=A2+'#11111111-1111-4111-8111-111111111111'!A3"},
    'C2': {'formula': '="see A1"'},
  },
};

WebworkDocument documentWith({Map<String, Object?>? reader}) {
  final document = WebworkDocument(rootId: idRoot)
    ..attachSection(
      WebworkSection(
        id: idRoot,
        headline: 'Root',
        type: WebworkSectionType.container,
        children: [
          const WebworkChild(ref: WebworkRef.section(idHost)),
          if (reader != null)
            const WebworkChild(ref: WebworkRef.section(idReader)),
        ],
      ),
    )
    ..attachSection(
      WebworkSection(
        id: idHost,
        headline: 'Host',
        type: WebworkSectionType.spreadsheet,
        content: hostBody(),
      ),
    );
  if (reader != null) {
    document.attachSection(
      WebworkSection(
        id: idReader,
        headline: 'Reader',
        type: WebworkSectionType.spreadsheet,
        content: reader,
      ),
    );
  }
  return document;
}

WebworkSection host(WebworkDocument d) => d.sections[idHost]!;

Sheet sheetOf(WebworkSection s) =>
    const WebworkSheetCodec().sheetFromSection(s);

String? formulaAt(WebworkSection s, String a1) =>
    sheetOf(s).cells[CellAddress.parse(a1)]?.formula;

Object? valueAt(WebworkSection s, String a1) =>
    formulaValueToDart(webworkSheetEngine(s).valueOf(CellAddress.parse(a1)));

void main() {
  group('WONEPRPD133 — the D32 §2.4 script view', () {
    test('WONEPRPD133-13: SheetView.insertRow performs the whole rewrite as '
        'one command, and the owner learns what moved', () {
      const readerBody = {
        'columns': [
          {'key': 'A'},
        ],
        'cells': {
          'A1': {'formula': "='#$idHost'!A1"},
        },
      };
      final document = documentWith(reader: readerBody);
      final sink = WebworkLocalDomSink(document);
      final dom = WebworkDom(document, sink);
      final view =
          dom.currentDocument.require(idHost).view as WebworkSheetContentView;

      view.insertRow(0);
      view.deleteColumn(2);

      expect(sink.mutationCount, 2);
      expect(sink.sheetShifts, [
        WebworkSheetShiftRecord(idHost, SheetShift.insertRows(0)),
        WebworkSheetShiftRecord(idHost, SheetShift.deleteColumns(2)),
      ]);
      expect(formulaAt(host(document), 'B2'), '=A2+A3');
      expect(formulaAt(document.sections[idReader]!, 'A1'), "='#$idHost'!A2");
      expect(view.columnCount, 2);
    });

    test(
      'WONEPRPD133-14: the command refuses a section that is not a sheet',
      () {
        final document = documentWith();
        final sink = WebworkLocalDomSink(document);
        final dom = WebworkDom(document, sink);
        expect(
          () => dom.currentDocument
              .require(idRoot)
              .applySheetShift(SheetShift.insertRows(0)),
          throwsStateError,
        );
      },
    );
  });
}
