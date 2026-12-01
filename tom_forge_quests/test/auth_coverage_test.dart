// The package's authorization declarations and its code agree (the
// workspace guideline ui_authorization.md section 8): the module's action,
// the quest view and its tabs, selects and button are declared in
// lib/resources/tom_forge_quests_auth.json, and nothing declared is unused.
// The view's id is data (its placement), so it is named as used.
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_forge_kit/tom_forge_kit.dart' show forgeViewAuthId;
import 'package:tom_forge_quests/tom_forge_quests.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

void main() {
  test('authorization declarations and code agree', () {
    expectAuthCoverage(
      'tom_forge_quests',
      carriers: const [
        TextIdCarrier.call(r'\bForgeText\.id', includesKey: true),
        TextIdCarrier.call(r'\b[tT]extScope\.text', includesKey: true),
        TextIdCarrier.call(r'[tT]extScope\.auth'),
        TextIdCarrier.namedArgument('authId'),
        TextIdCarrier.namedArgument('tomId'),
      ],
      usedIds: [forgeViewAuthId(forgeQuestViewId)],
    );
  });
}
