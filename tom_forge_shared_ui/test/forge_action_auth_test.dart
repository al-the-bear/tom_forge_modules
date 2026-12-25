/// UI authorization as the kit's elements draw it (the workspace guideline
/// ui_authorization.md section 3): an action of grade none is not listed,
/// one of grade disabled or read is greyed out with the not-permitted
/// tooltip, a full one is as ever — in the menu, the command list, the
/// action bar and the context menu.
library;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_forge_core/tom_forge_core.dart'
    show ForgeContextMenuContribution, ForgeContextTarget;
import 'package:tom_forge_kit/tom_forge_kit.dart';
import 'package:tom_forge_shared_ui/tom_forge_shared_ui.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

import 'support/bare_kit.dart';

const _grades = {
  'actions.deleteAction': TomAuthState.none,
  'actions.exportAction': TomAuthState.disabled,
  'actions.printAction': TomAuthState.read,
};

const _notPermitted = 'Not permitted';

ForgeAction _action(String name, List<String> runs, IconData icon) =>
    ForgeAction(
      id: 'a.$name',
      label: name,
      authId: 'actions.${name}Action',
      icon: icon,
      menu: ForgeMenuLocation.file,
      execute: (_) async {
        runs.add(name);
        return null;
      },
      isEnabled: () => true,
      isVisible: () => true,
    );

void main() {
  late DefaultKitApi api;
  late List<String> runs;

  setUp(() {
    runs = [];
    api = bareKit();
    api.actionRegistry
      ..registerAction(_action('save', runs, Icons.save))
      ..registerAction(_action('delete', runs, Icons.delete))
      ..registerAction(_action('export', runs, Icons.upload))
      ..registerAction(_action('print', runs, Icons.print));
    forgeNotPermittedTooltipText = () => _notPermitted;
  });
  tearDown(() => forgeNotPermittedTooltipText = null);

  Finder tooltipOf(Finder child) =>
      find.ancestor(of: child, matching: find.byType(Tooltip));

  testWidgets('FAA-1: the menu leaves out none, greys disabled and read '
      'with the tooltip, and runs full', (tester) async {
    await withAuthGrades(_grades, () async {
      await tester.pumpWidget(
        themed(ForgeMenuButton(api: api, location: ForgeMenuLocation.file)),
      );
      await tester.tap(find.byType(ForgeMenuButton));
      await tester.pumpAndSettle();

      expect(find.byKey(forgeMenuEntryKey('a.save')), findsOneWidget);
      expect(find.byKey(forgeMenuEntryKey('a.delete')), findsNothing);
      for (final id in ['a.export', 'a.print']) {
        final entry = find.byKey(forgeMenuEntryKey(id));
        expect(tester.widget<MenuItemButton>(entry).onPressed, isNull);
        expect(
          tester.widget<Tooltip>(tooltipOf(entry).first).message,
          _notPermitted,
          reason: id,
        );
      }
      expect(tooltipOf(find.byKey(forgeMenuEntryKey('a.save'))), findsNothing);

      await tester.tap(find.byKey(forgeMenuEntryKey('a.save')));
      await tester.pumpAndSettle();
    });
    expect(runs, ['save']);
  });

  testWidgets('FAA-2: the command list (a palette) does the same', (
    tester,
  ) async {
    await withAuthGrades(_grades, () async {
      await tester.pumpWidget(themed(ForgeCommandList(api: api)));
      expect(find.byKey(forgeCommandListEntryKey('a.delete')), findsNothing);
      final export = find.byKey(forgeCommandListEntryKey('a.export'));
      expect(tester.widget<InkWell>(export).onTap, isNull);
      expect(
        tester.widget<Tooltip>(tooltipOf(export).first).message,
        _notPermitted,
      );
      expect(
        tester
            .widget<InkWell>(find.byKey(forgeCommandListEntryKey('a.print')))
            .onTap,
        isNull,
      );
      await tester.tap(find.byKey(forgeCommandListEntryKey('a.save')));
      await tester.pump();
      await tester.tap(export, warnIfMissed: false);
      await tester.pump();
    });
    expect(runs, ['save']);
  });

  testWidgets('FAA-3: the action bar leaves out none and words a '
      'not-permitted button with the tooltip', (tester) async {
    await withAuthGrades(_grades, () async {
      await tester.pumpWidget(
        themed(
          ForgeKitActionBar(
            api: api,
            model: const ForgeActionBarModel(
              sections: [
                ForgeActionBarSection(
                  id: 'file',
                  actionIds: ['a.save', 'a.delete', 'a.export', 'a.print'],
                ),
              ],
            ),
          ),
        ),
      );
      expect(find.byIcon(Icons.save), findsOneWidget);
      expect(find.byIcon(Icons.delete), findsNothing);
      expect(find.byTooltip(_notPermitted), findsNWidgets(2));
      expect(find.byTooltip('save'), findsOneWidget);
      await tester.tap(find.byIcon(Icons.upload));
      await tester.tap(find.byIcon(Icons.save));
      await tester.pump();
    });
    expect(runs, ['save']);
  });

  testWidgets('FAA-4: the context menu shows a not-permitted entry disabled '
      'under the tooltip and leaves out none', (tester) async {
    api.registerModule(
      ContributingModule(const [
        ForgeContextMenuContribution(targetKind: 'file', actionId: 'a.save'),
        ForgeContextMenuContribution(targetKind: 'file', actionId: 'a.delete'),
        ForgeContextMenuContribution(targetKind: 'file', actionId: 'a.export'),
      ]),
    );
    await withAuthGrades(_grades, () async {
      await tester.pumpWidget(
        themed(
          ForgeContextMenuPresenter(
            controller: api.contextMenus,
            child: const SizedBox.expand(),
          ),
        ),
      );
      api.contextMenus.show(
        const ForgeContextTarget(kind: 'file'),
        const Offset(40, 40),
      );
      await tester.pumpAndSettle();
      expect(find.text('save'), findsOneWidget);
      expect(find.text('delete'), findsNothing);
      expect(find.text('export'), findsOneWidget);
      expect(find.byTooltip(_notPermitted), findsOneWidget);
    });
  });

  testWidgets('FAA-5: ForgeNotPermitted words a grade, and nothing for '
      'full or none', (tester) async {
    for (final (grade, shown) in [
      (TomAuthState.full, false),
      (TomAuthState.none, false),
      (TomAuthState.disabled, true),
      (TomAuthState.read, true),
    ]) {
      await tester.pumpWidget(
        themed(ForgeNotPermitted.grade(grade: grade, child: const Text('x'))),
      );
      expect(
        find.byTooltip(_notPermitted),
        shown ? findsOneWidget : findsNothing,
        reason: grade.name,
      );
    }
  });
}
