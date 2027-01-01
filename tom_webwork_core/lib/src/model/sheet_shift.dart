/// D7 §6: a row or column shift is `tom_sheet`'s [SheetShift] — what it is
/// and what it does to one sheet body. What is Webwork's about it is here:
/// its history label, and which D7 §2.3 sheet string names a section.
///
/// The operations that carry a shift across sections — the readers in the
/// same document, other loaded documents, the annotation anchors — are W3's
/// (`tom_webwork_structure`). The value is W1's because a D32 run reports the
/// shifts it made ([WebworkSheetShiftRecord]) through the script host contract.
library;

import 'package:tom_sheet/tom_sheet.dart';

import 'ref.dart';
import 'user_message.dart';

/// What Webwork says about a [SheetShift]: its history label.
extension WebworkSheetShiftLabel on SheetShift {
  /// The history label — what a person reads next to Undo.
  ForgeText get label => switch ((insert, axis)) {
    (true, SheetAxis.row) => WebworkCoreText(
      'undo.insertRowsText.label',
      params: {'count': count},
    ),
    (false, SheetAxis.row) => WebworkCoreText(
      'undo.deleteRowsText.label',
      params: {'count': count},
    ),
    (true, SheetAxis.column) => WebworkCoreText(
      'undo.insertColumnsText.label',
      params: {'count': count},
    ),
    (false, SheetAxis.column) => WebworkCoreText(
      'undo.deleteColumnsText.label',
      params: {'count': count},
    ),
  };
}

/// Whether the D7 §2.3 sheet string [sheet] names the section [sectionId] —
/// what [SheetShift.applyTo]'s `isSelf` and the shift's carriers ask.
///
/// Matched on the section id alone: the id is a UUID, and the locator in
/// front of it is relative to whichever document holds the formula, so two
/// spellings of one target are routine and two targets with one id are not.
bool webworkSheetNamesSection(String sheet, String? sectionId) {
  if (sectionId == null) return false;
  try {
    return WebworkRef.parse(sheet).sectionId == sectionId;
  } on FormatException {
    return false;
  }
}

/// A shift applied to one section — what a script run reports so that the
/// parts a script cannot reach (other documents, the collaboration store) can
/// follow it.
class WebworkSheetShiftRecord {
  final String sectionId;
  final SheetShift shift;

  const WebworkSheetShiftRecord(this.sectionId, this.shift);

  @override
  bool operator ==(Object other) =>
      other is WebworkSheetShiftRecord &&
      other.sectionId == sectionId &&
      other.shift == shift;

  @override
  int get hashCode => Object.hash(sectionId, shift);
}
