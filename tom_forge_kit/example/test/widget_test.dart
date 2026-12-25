import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_forge_kit_example/main.dart';
import 'package:tom_forge_shared_ui/tom_forge_shared_ui.dart'
    show ForgeRightPanel;

void main() {
  testWidgets('lists the actions of the kit as text', (tester) async {
    await tester.pumpWidget(const KitExampleApp());
    await tester.pumpAndSettle();
    expect(find.textContaining('Tom Forge Kit: 2 actions'), findsOneWidget);
    expect(find.text('example.hello: Say hello'), findsOneWidget);
    expect(find.text('example.goodbye: Say goodbye'), findsOneWidget);
  });

  testWidgets('the Review area adds its tab to the right panel, collapsed '
      'the first time; a notification badges the global tab while the Review '
      'tab is in front', (tester) async {
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const KitExampleApp());
    await tester.pumpAndSettle();
    final reviewTab = find.byKey(ForgeRightPanel.tabKey('example.review'));
    expect(reviewTab, findsNothing);
    expect(find.text('Nothing yet.'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('example.area.review')));
    await tester.pumpAndSettle();
    expect(reviewTab, findsOneWidget);
    await tester.tap(reviewTab);
    await tester.pumpAndSettle();
    expect(find.text('Outline'), findsOneWidget);
    expect(find.text('1 Introduction'), findsNothing);

    await tester.tap(find.byKey(const ValueKey('example.notify')));
    await tester.pumpAndSettle();
    final badge = tester.widget<Badge>(
      find.byKey(ForgeRightPanel.badgeKey('example.notifications')),
    );
    expect(badge.isLabelVisible, isTrue);

    await tester.tap(find.byKey(const ValueKey('example.area.none')));
    await tester.pumpAndSettle();
    expect(reviewTab, findsNothing);
    expect(find.text('1 notification(s) arrived.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
