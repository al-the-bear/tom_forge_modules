/// 06_woneb11 — D37 §2.2 and D-D37-3 as amended by 03a_woneb10: Webforge
/// hosts Webwork's full-screen application on the area layout.
///
/// - F1: one status row — Webwork's status line is not drawn; its fields are
///   the application's item in Forge's status bar while Webwork is shown and
///   gone when another application is; the module's indicator items stay;
/// - F2: one command stack — Webwork's icon bar directly under Forge's title
///   bar, which leaves out its own action cluster;
/// - F3: the frame's commands are in Forge's action registry while Webwork is
///   shown, run as the session's own, and gone when another application is;
/// - F4: a notification that needs the user is mirrored to Forge's
///   notifications once, and *Show* brings Webwork forward and opens it;
/// - F5: a mirrored command keeps its source's grade.
@Timeout(Duration(minutes: 5))
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:tom_forge_ui/tom_forge_ui.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';
import 'package:tom_webwork_forge/tom_webwork_forge.dart';

import 'support/wonecmpc30_hosting.dart';

/// Forge's own status bar: the one outside the Webwork application.
Finder _forgeStatusBar() => find.byType(ForgeStatusBarWidget);

void main() {
  testWidgets('F1: one status row — the fields are Webwork\'s item in Forge\'s '
      'status bar while Webwork is shown [1226]', (tester) async {
    final hosted = Wonecmpc30Hosted.create(tester);
    await tester.pumpWidget(hosted.widget());
    hosted.shell.applications.activate(webworkApplicationId);
    await tester.pumpAndSettle();
    hosted.open();
    hosted.app.tabs.openSection(
      locator: wonecmpc30Locator,
      sectionId: wonecmpc30Text,
    );
    await tester.pumpAndSettle();

    // Webwork draws no status line of its own.
    expect(
      find.descendant(
        of: wonecmpc30Application,
        matching: find.byType(ForgeStatusBar),
      ),
      findsNothing,
    );
    expect(_forgeStatusBar(), findsOneWidget);
    // Its fields are in Forge's bar: the section's headline among them.
    final fields = find.descendant(
      of: _forgeStatusBar(),
      matching: find.byKey(webworkApplicationStatusKey),
    );
    expect(fields, findsOneWidget);
    expect(
      find.descendant(
        of: fields,
        matching: find.textContaining('Planting plan'),
      ),
      findsWidgets,
    );

    // Another application: the fields go, Forge's bar stays one row.
    hosted.shell.applications.activate('panels');
    await tester.pumpAndSettle();
    expect(find.byKey(webworkApplicationStatusKey), findsNothing);
    expect(_forgeStatusBar(), findsOneWidget);

    hosted.shell.applications.activate(webworkApplicationId);
    await tester.pumpAndSettle();
    expect(find.byKey(webworkApplicationStatusKey), findsOneWidget);

    // The three indicators are the module's: in every application.
    final application = hosted.module.webworkApplication!;
    expect(application.contributions.statusBarItems, hasLength(1));
    expect(hosted.module.statusBarItems.length, greaterThanOrEqualTo(4));

    await hosted.close(tester);
  });

  testWidgets('F2: Webwork\'s icon bar is the one command row under Forge\'s '
      'title bar [1226]', (tester) async {
    final hosted = Wonecmpc30Hosted.create(tester);
    final layout = hosted.module.webworkApplication!.layout as FullScreenLayout;
    expect(layout.drawsOwnActionBar, isTrue);

    await tester.pumpWidget(hosted.widget());
    hosted.shell.applications.activate(webworkApplicationId);
    await tester.pumpAndSettle();
    // One action bar on screen: Webwork's, at the top of its application.
    expect(find.byType(ForgeActionBar), findsOneWidget);
    expect(
      find.descendant(
        of: wonecmpc30Application,
        matching: find.byType(ForgeActionBar),
      ),
      findsOneWidget,
    );
    final bar = tester.getRect(find.byType(ForgeActionBar));
    final application = tester.getRect(wonecmpc30Application);
    expect(bar.top - application.top, lessThan(8));

    await hosted.close(tester);
  });

  testWidgets('F3: the frame\'s commands are Forge actions while Webwork is '
      'shown, and run as the session\'s own [1226]', (tester) async {
    final hosted = Wonecmpc30Hosted.create(tester);
    await tester.pumpWidget(hosted.widget());
    const toggleLeft = 'webwork.toggleLeftPanel';

    hosted.shell.applications.activate('panels');
    await tester.pumpAndSettle();
    expect(hosted.shell.actionRegistry.getAction(toggleLeft), isNull);

    hosted.shell.applications.activate(webworkApplicationId);
    await tester.pumpAndSettle();
    final action = hosted.shell.actionRegistry.getAction(toggleLeft);
    expect(action, isNotNull);
    expect(action!.label, isNotEmpty);
    // The module's own actions are not offered twice.
    final ids = [
      for (final a in hosted.module.webworkApplication!.contributions.actions)
        a.id,
    ];
    for (final own in hosted.module.actions) {
      expect(ids, isNot(contains(own.id)), reason: own.id);
    }

    final layout = hosted.app.areaLayout;
    final shown = layout.isLeftShown;
    await tester.runAsync(() => action.execute(const {}));
    await tester.pumpAndSettle();
    expect(layout.isLeftShown, !shown);

    hosted.shell.applications.activate('panels');
    await tester.pumpAndSettle();
    expect(hosted.shell.actionRegistry.getAction(toggleLeft), isNull);

    await hosted.close(tester);
  });

  testWidgets('F4: an entry that needs the user reaches Forge\'s notifications '
      'once, and Show brings Webwork forward [1226]', (tester) async {
    final hosted = Wonecmpc30Hosted.create(tester);
    await tester.pumpWidget(hosted.widget());
    hosted.shell.applications.activate('panels');
    await tester.pumpAndSettle();

    hosted.app.notifications.raise(
      WebworkNotification(
        kind: WebworkNotificationKind.reminderDue,
        severity: WebworkNotificationSeverity.important,
        summary: 'Water the roses',
        raisedAt: DateTime(2026, 12, 26, 9),
        dedupeKey: 'reminder:roses',
      ),
    );
    // An entry that needs nobody is not mirrored.
    hosted.app.notifications.raise(
      WebworkNotification(
        kind: WebworkNotificationKind.reminderDue,
        summary: 'Read about tulips',
        raisedAt: DateTime(2026, 12, 26, 9),
        dedupeKey: 'reminder:tulips',
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Water the roses'), findsOneWidget);
    expect(find.text('Read about tulips'), findsNothing);

    // Raised again (deduplicated in the center): not mirrored twice.
    hosted.app.notifications.markRead('reminder:tulips');
    await tester.pumpAndSettle();
    expect(find.text('Water the roses'), findsOneWidget);

    await tester.tap(find.text('Show'));
    await tester.pumpAndSettle();
    expect(hosted.shell.applications.active?.id, webworkApplicationId);

    // Drain the toasts' auto-dismiss timers.
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
    await hosted.close(tester);
  });

  testWidgets('F5: a mirrored command is graded as its source [1226]', (
    tester,
  ) async {
    final hosted = Wonecmpc30Hosted.create(tester);
    final mirrored = hosted.module.webworkApplication!.contributions.actions
        .singleWhere((a) => a.id == 'webwork.toggleLeftPanel');
    final source = hosted.app.kitApi.actionRegistry.getAction(
      'webwork.toggleLeftPanel',
    )!;
    expect(mirrored.authPath, source.authPath);
    expect(forgeActionAuth(mirrored), TomAuthState.full);

    await withAuthGrades(
      {'tom_area_layout.actions.toggleLeftPanelAction': TomAuthState.none},
      () async {
        expect(forgeActionAuth(source), TomAuthState.none);
        expect(forgeActionAuth(mirrored), TomAuthState.none);
        expect(forgeActionListed(mirrored), isFalse);
      },
    );
    await hosted.close(tester);
  });
}
