// Widgets render their own parameterised texts (Forge's i18n page, Widgets):
// the shell hands a widget its tomId and params, and the widget reads and
// renders the text under the shell's scope.
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_forge_shell/tom_forge_shell.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

void main() {
  testWidgets('Open With names the file through its text\'s parameter', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: ForgeShellScope(
          textScope: runInScopePath('tom_forge_shell', ForgeTextScope.new),
          child: ForgeOpenWithDialog(
            uri: Uri.file('/notes/report.doc'),
            choices: const [],
            onChoiceSelected: (_) {},
            onCancel: () {},
          ),
        ),
      ),
    );
    expect(find.text('Choose an editor to open "report.doc"'), findsOneWidget);
  });
}
