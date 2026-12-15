/// The compiled form of the README's Example section: a document built with
/// W1, restructured with W3.
library;

// ignore_for_file: avoid_print

import 'package:tom_webwork_core/tom_webwork_core.dart';
import 'package:tom_webwork_structure/tom_webwork_structure.dart';

const idRoot = '00000000-0000-4000-8000-000000000001';
const idNotes = '00000000-0000-4000-8000-000000000002';

void main() {
  final document = WebworkDocument(rootId: idRoot)
    ..createSection(
      id: idRoot,
      headline: 'Handbook',
      type: WebworkSectionType.container,
    )
    ..createSection(
      id: idNotes,
      headline: 'Notes',
      type: WebworkSectionType.container,
    );
  final root = document.sections[idRoot]!;
  final notes = document.sections[idNotes]!;

  // A reference is one undo group, checked before anything is written.
  var n = 0;
  String newId() =>
      '00000000-0000-4000-8000-${(++n).toString().padLeft(12, '0')}';
  webworkInsertReference(
    host: root,
    ref: const WebworkRef.section(idNotes),
    newId: newId,
  );
  print(
    webworkOutgoingRefs(root).map((r) => r.sectionId),
  ); // (00000000-0000-4000-8000-000000000002)

  // One that would make a section embed itself is refused, naming the cycle.
  try {
    webworkInsertReference(
      host: notes,
      ref: const WebworkRef.section(idRoot),
      newId: newId,
    );
  } on WebworkReferenceRefused catch (refused) {
    print(refused.kind); // WebworkReferenceRefusal.cycle
  }
}
