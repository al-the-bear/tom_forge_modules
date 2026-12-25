// Read-only by authorization (Forge's page ui_authorization.md, "Read-only
// editors"): a view the panel shell shows in an editor tab
// (ForgeViewEditorAdapter) is drawn as in a panel, through forgeViewBody, and
// below `read` while the tab's authorizationReadOnly is set.
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_forge_shell/src/widgets/forge_view_editor_adapter.dart';
import 'package:tom_forge_shell/tom_forge_shell.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

/// A view with a content line and a Rename button that narrows its own grade
/// by the grade above it, as a view's elements do.
class _View extends ForgeView {
  int renames = 0;

  @override
  ValueListenable<String> get title => ValueNotifier('Files');
  @override
  ValueListenable<String?> get titleExtension => ValueNotifier(null);
  @override
  IconData get icon => Icons.list;
  @override
  ForgeComponentSizeHints get sizeHints => const ForgeComponentSizeHints();
  @override
  Widget buildMain(BuildContext context) {
    final canRename = ForgeAuthGrade.narrow(
      context,
      TomAuthState.full,
    ).isInteractive;
    return Column(
      children: [
        const Text('notes.md'),
        Tooltip(
          message: canRename ? 'Rename the file' : forgeNotPermittedTooltip(),
          child: TextButton(
            onPressed: canRename ? () => renames++ : null,
            child: const Text('Rename'),
          ),
        ),
      ],
    );
  }

  @override
  Widget buildCopy(BuildContext context) => buildMain(context);
}

void main() {
  Future<void> pump(WidgetTester tester, ForgeEditor editor) =>
      tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: Builder(builder: editor.buildMain)),
        ),
      );

  String tooltipOfRename(WidgetTester tester) => tester
      .widget<Tooltip>(
        find.ancestor(of: find.text('Rename'), matching: find.byType(Tooltip)),
      )
      .message!;

  testWidgets('SHELL-RO-1: a view in an editor tab read-only by '
      'authorization shows its content, its changing controls are greyed out '
      'under the not-permitted tooltip and do nothing; they work again after '
      'the value is false', (tester) async {
    final view = _View();
    final adapter = ForgeViewEditorAdapter(view)
      ..authorizationReadOnly.value = true;

    await pump(tester, adapter);
    expect(find.text('notes.md'), findsOneWidget);
    expect(tooltipOfRename(tester), forgeNotPermittedTooltip());
    await tester.tap(find.text('Rename'), warnIfMissed: false);
    expect(view.renames, 0);

    adapter.authorizationReadOnly.value = false;
    await tester.pump();
    expect(tooltipOfRename(tester), 'Rename the file');
    await tester.tap(find.text('Rename'));
    expect(view.renames, 1);
  });

  testWidgets('SHELL-RO-2: the view\'s own grade applies in an editor tab as '
      'in a panel', (tester) async {
    await withAuthGrades(
      const {
        'docs.views.filesView': TomAuthState.disabled,
        'docs.views.readView': TomAuthState.read,
      },
      () async {
        final scope = runInScopePath('docs', ForgeTextScope.new);
        final disabled = _View();
        forgeBindViewAuth(disabled, scope, 'views.filesView');
        await pump(tester, ForgeViewEditorAdapter(disabled));
        expect(find.text('notes.md'), findsNothing);
        expect(find.text(forgeNotPermittedTooltip()), findsOneWidget);

        final read = _View();
        forgeBindViewAuth(read, scope, 'views.readView');
        await pump(tester, ForgeViewEditorAdapter(read));
        expect(find.text('notes.md'), findsOneWidget);
        expect(tooltipOfRename(tester), forgeNotPermittedTooltip());
      },
    );
  });
}
