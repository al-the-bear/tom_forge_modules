/// The block the user has selected, which a new annotation anchors on (D2
/// §4.1).
library;

import 'package:flutter/foundation.dart';

/// Which block, in which section, of which document is currently selected.
///
/// D2 §4.1 anchors an annotation at block level "when a block is selected" and
/// at section level otherwise, so the panel needs an answer to a question no
/// single content type can answer on its own — the panel is not inside the
/// editor that holds the selection, and there may be several such editors open.
/// The shell therefore owns one slot and the content types report into it.
///
/// It carries the document locator as well as the section id so a stale
/// selection cannot leak: two documents can hold sections with different ids,
/// but a selection left over from a *closed* tab would otherwise still look
/// live to whichever panel happened to match on section id alone.
@immutable
class WebworkBlockSelection {
  final String documentLocator;
  final String sectionId;

  /// The content-type's own block identifier, opaque to the shell.
  final String blockId;

  const WebworkBlockSelection({
    required this.documentLocator,
    required this.sectionId,
    required this.blockId,
  });

  /// Whether this selection is the one [sectionId] of [documentLocator] should
  /// anchor against.
  bool appliesTo(String documentLocator, String sectionId) =>
      this.documentLocator == documentLocator && this.sectionId == sectionId;

  @override
  bool operator ==(Object other) =>
      other is WebworkBlockSelection &&
      other.documentLocator == documentLocator &&
      other.sectionId == sectionId &&
      other.blockId == blockId;

  @override
  int get hashCode => Object.hash(documentLocator, sectionId, blockId);

  @override
  String toString() =>
      'WebworkBlockSelection($documentLocator#$sectionId/$blockId)';
}
