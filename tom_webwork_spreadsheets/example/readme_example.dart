/// The compiled form of the `## Example` section in `../README.md`.
///
/// Every `dart` fence in that section appears here verbatim, and
/// `tom_webwork_core`'s `wonecodeprpb4_package_readme_test.dart` fails if it
/// stops doing so — a snippet that is only displayed has not been shown to
/// compile.
///
/// The example reads a section's body with core's codec and computes it with
/// `tom_formula`, not this package's widget: what a section *holds* is
/// headless (D7, D34), and this package is the grid's binding to it.
library;

// ignore_for_file: avoid_print

import 'package:tom_formula/tom_formula.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';

void main() {
  final sheet = const WebworkSheetCodec().sheetFromContent({
    'columns': [
      {'key': 'A'},
      {'key': 'B'},
    ],
    'cells': {
      'A1': {'value': 10},
      'A2': {'value': 32},
      'B1': {'formula': '=SUM(A1:A2)'},
    },
  });

  final engine = SheetEngine(sheet.cells);
  print(engine.valueOf(CellAddress.parse('B1'))); // 42

  // An edit recalculates its dependents.
  engine.setValue(CellAddress.parse('A1'), 8);
  print(engine.valueOf(CellAddress.parse('B1'))); // 40
}
