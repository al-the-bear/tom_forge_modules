/// ForgeRightPanel draws the kit's right-panel model: the active area's tabs
/// appear beside the global ones and go with the area, a global tab shows a
/// badge for what arrived while an area tab was in front, an area's
/// subpanels start collapsed the first time it opens, and each area gets its
/// layout back.
library;

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_forge_kit/tom_forge_kit.dart';
import 'package:tom_forge_shared_ui/tom_forge_shared_ui.dart';

class _View extends ForgeView {
  _View(String title) : title = ValueNotifier(title);

  @override
  final ValueNotifier<String> title;

  @override
  ValueListenable<String?> get titleExtension => ValueNotifier(null);

  @override
  IconData get icon => Icons.circle;

  @override
  ForgeComponentSizeHints get sizeHints => const ForgeComponentSizeHints(
    minSize: Size(100, 60),
    preferredSize: Size(200, 100),
  );

  @override
  Widget buildMain(BuildContext context) =>
      Text('body of ${title.value}', key: ValueKey('body.${title.value}'));

  @override
  Widget buildCopy(BuildContext context) => buildMain(context);
}

ForgeRightPanelTab _tab(String id, IconData icon, List<String> subpanels) =>
    ForgeRightPanelTab(
      id: id,
      title: id,
      icon: icon,
      subpanels: [
        for (final s in subpanels)
          ForgeRightPanelSubpanel(id: s, view: _View(s)),
      ],
    );

ForgeRightPanelModel _model() =>
    ForgeRightPanelModel(
      globalTabs: [
        _tab('notifications', Icons.notifications, ['inbox']),
        _tab('messages', Icons.forum, ['threads']),
      ],
    )..setAreaTabs('review', [
      _tab('review', Icons.rate_review, ['outline', 'items']),
    ]);

Future<void> _pump(WidgetTester tester, ForgeRightPanelModel model) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: Align(
          alignment: Alignment.topRight,
          child: SizedBox(
            width: 300,
            height: 600,
            child: ForgeRightPanel(model: model),
          ),
        ),
      ),
    ),
  );
}

void main() {
  testWidgets('FRPW-1: the area tab appears with its area and goes with it; '
      'the global tabs stay', (tester) async {
    final model = _model();
    addTearDown(model.dispose);
    await _pump(tester, model);
    expect(find.byKey(ForgeRightPanel.tabKey('notifications')), findsOneWidget);
    expect(find.byKey(ForgeRightPanel.tabKey('messages')), findsOneWidget);
    expect(find.byKey(ForgeRightPanel.tabKey('review')), findsNothing);
    expect(find.byKey(const ValueKey('body.inbox')), findsOneWidget);

    model.activateArea('review');
    await tester.pump();
    expect(find.byKey(ForgeRightPanel.tabKey('review')), findsOneWidget);
    expect(find.byKey(ForgeRightPanel.tabKey('notifications')), findsOneWidget);

    model.activateArea(null);
    await tester.pump();
    expect(find.byKey(ForgeRightPanel.tabKey('review')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('FRPW-2: the first time the area opens its tab and subpanels '
      'are collapsed; tapping the tab brings it to front with its sections '
      'closed, a section opens and is resized', (tester) async {
    final model = _model()..activateArea('review');
    addTearDown(model.dispose);
    await _pump(tester, model);
    expect(model.frontTabId, 'notifications');

    await tester.tap(find.byKey(ForgeRightPanel.tabKey('review')));
    await tester.pump();
    expect(
      find.byKey(ForgeRightPanel.subpanelKey('review', 'outline')),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('body.outline')), findsNothing);
    expect(find.byKey(const ValueKey('body.items')), findsNothing);

    await tester.tap(
      find.byKey(ForgeRightPanel.subpanelKey('review', 'items')),
    );
    await tester.pump();
    expect(find.byKey(const ValueKey('body.items')), findsOneWidget);
    expect(model.isSubpanelOpen('review', 'items'), isTrue);

    final before = tester
        .getSize(
          find
              .ancestor(
                of: find.byKey(const ValueKey('body.items')),
                matching: find.byType(SizedBox),
              )
              .first,
        )
        .height;
    expect(before, 100);
    await tester.drag(
      find.byKey(ForgeRightPanel.resizeKey('review', 'items')),
      const Offset(0, 40),
    );
    await tester.pump();
    expect(model.subpanelSize('review', 'items'), greaterThan(100));
  });

  testWidgets('FRPW-3: a global tab shows a badge for what arrives while the '
      'area tab is in front; selecting it clears the badge', (tester) async {
    final model = _model()..activateArea('review');
    addTearDown(model.dispose);
    await _pump(tester, model);
    await tester.tap(find.byKey(ForgeRightPanel.tabKey('review')));
    await tester.pump();

    Badge badge() =>
        tester.widget<Badge>(find.byKey(ForgeRightPanel.badgeKey('messages')));
    expect(badge().isLabelVisible, isFalse);
    model.notifyArrival('messages');
    model.notifyArrival('messages');
    await tester.pump();
    expect(badge().isLabelVisible, isTrue);
    expect(
      find.descendant(
        of: find.byKey(ForgeRightPanel.badgeKey('messages')),
        matching: find.text('2'),
      ),
      findsOneWidget,
    );

    await tester.tap(find.byKey(ForgeRightPanel.tabKey('messages')));
    await tester.pump();
    expect(badge().isLabelVisible, isFalse);
    expect(find.byKey(const ValueKey('body.threads')), findsOneWidget);
  });

  testWidgets('FRPW-4: leaving and coming back to the area gives back its '
      'layout: the tab in front and the open section', (tester) async {
    final model = _model()..activateArea('review');
    addTearDown(model.dispose);
    await _pump(tester, model);
    await tester.tap(find.byKey(ForgeRightPanel.tabKey('review')));
    await tester.pump();
    await tester.tap(
      find.byKey(ForgeRightPanel.subpanelKey('review', 'outline')),
    );
    await tester.pump();

    model.activateArea(null);
    await tester.pump();
    expect(find.byKey(const ValueKey('body.inbox')), findsOneWidget);

    model.activateArea('review');
    await tester.pump();
    expect(find.byKey(const ValueKey('body.outline')), findsOneWidget);
    expect(find.byKey(const ValueKey('body.items')), findsNothing);
  });

  testWidgets('FRPW-6: a host\'s trailing widgets sit at the end of the tab '
      'strip, after the tabs', (tester) async {
    final model = _model();
    addTearDown(model.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Align(
            alignment: Alignment.topRight,
            child: SizedBox(
              width: 300,
              height: 600,
              child: ForgeRightPanel(
                model: model,
                trailing: const [SizedBox(key: ValueKey('end'), width: 20)],
              ),
            ),
          ),
        ),
      ),
    );
    final end = tester.getRect(find.byKey(const ValueKey('end')));
    final tab = tester.getRect(find.byKey(ForgeRightPanel.tabKey('messages')));
    expect(end.right, tester.getRect(find.byType(ForgeRightPanel)).right);
    expect(end.left, greaterThanOrEqualTo(tab.right));
  });

  testWidgets('FRPW-V: a tab drawn by its own view fills the panel, and a '
      'tab with its own count shows that as its badge', (tester) async {
    final unread = ValueNotifier(3);
    final model = ForgeRightPanelModel(
      globalTabs: [
        ForgeRightPanelTab(
          id: 'activity',
          title: 'Activity',
          icon: Icons.notifications,
          view: _View('activity'),
          badge: unread,
        ),
      ],
    );
    await _pump(tester, model);
    expect(find.byKey(ForgeRightPanel.viewKey('activity')), findsOneWidget);
    expect(find.byKey(const ValueKey('body.activity')), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(ForgeRightPanel.badgeKey('activity')),
        matching: find.text('3'),
      ),
      findsOneWidget,
    );
    expect(model.badge('activity'), same(unread));
    unread.value = 0;
    await tester.pump();
    expect(
      tester
          .widget<Badge>(find.byKey(ForgeRightPanel.badgeKey('activity')))
          .isLabelVisible,
      isFalse,
    );
  });
}
