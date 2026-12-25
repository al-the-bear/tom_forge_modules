// Widgets render their own parameterised texts (Forge's i18n page, Widgets):
// the quest application's placeholder hands its TomText the element's tomId
// and the quest as params, and the text renders itself under the package's
// scope.
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_forge_kit/tom_forge_kit.dart';
import 'package:tom_forge_quests/tom_forge_quests.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

void main() {
  testWidgets('the placeholder names its quest through the text\'s parameter', (
    tester,
  ) async {
    final view = runInScopePath(
      'tom_forge_quests',
      () => ForgeQuestPlaceholderView(
        'webwork',
        ForgeQuestContainer.chat,
        ForgeTextScope(),
      ),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: Builder(builder: view.buildMain)),
      ),
    );
    expect(find.text('@CHAT — Chat of webwork'), findsOneWidget);
  });
}
