// The frame's behaviours of D4 §2.6 and §2.8 on the stub application:
// maximizing the middle, bottom and right panels in both modes (restored by
// the same button or Escape, kept per area, stored), narrow windows (the
// right panel, then the left panel collapsed to their strips and opened
// over the middle panel), items from another area (moved home with their
// state, an existing tab brought to front instead), the focus moving region
// to region, and the elements' grades.
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tom_area_layout/tom_area_layout.dart';
import 'package:tom_forge_kit/tom_forge_kit.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

import 'support/stub_application.dart';

Uri _uri(String name) => Uri.parse('file:///notes/$name');

/// The editor field of [name].
Finder _field(String name) => find.byKey(ValueKey('stub.editor.$name'));

void main() {
  late StubApplication stub;

  setUp(() => stub = StubApplication());
  tearDown(() => stub.dispose());

  Future<void> pumpApp(
    WidgetTester tester, {
    Size size = const Size(1200, 800),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await stub.controller.restore();
    await tester.pumpWidget(stub.app());
    await tester.pumpAndSettle();
  }

  Finder maximizeButton(TomAreaMaximizable part, TomAreaMaximizeMode mode) =>
      find.byKey(TomAreaLayout.maximizeKey(part, mode));

  group('maximizing (D4 §2.6)', () {
    testWidgets('FRM-1: over the middle, the editors cover the middle and the '
        'bottom panel; the side panels and the icon bar stay; pressed again, '
        'the layout comes back with the editor\'s state', (tester) async {
      await pumpApp(tester);
      await stub.controller.openEditorFor(_uri('plan.md'));
      stub.controller.selectBottomTab('problems');
      await tester.pumpAndSettle();
      final editorState = tester.state(
        find.descendant(
          of: _field('plan.md'),
          matching: find.byType(EditableText),
        ),
      );

      await tester.tap(
        maximizeButton(
          TomAreaMaximizable.middlePanel,
          TomAreaMaximizeMode.coverMiddle,
        ).first,
      );
      await tester.pumpAndSettle();
      final cover = tester.getRect(find.byKey(TomAreaLayout.maximizedKey));
      final left = tester.getRect(find.byKey(TomAreaLayout.leftPanelKey));
      final right = tester.getRect(find.byKey(TomAreaLayout.rightPanelKey));
      expect(cover.left, greaterThanOrEqualTo(left.right));
      expect(cover.right, lessThanOrEqualTo(right.left));
      expect(
        cover.bottom,
        greaterThanOrEqualTo(
          tester.getRect(find.byKey(TomAreaLayout.bottomPanelKey)).bottom - 1,
        ),
        reason: 'the bottom panel is covered',
      );
      expect(
        find.byKey(
          TomAreaLayout.frameActionKey(TomAreaFrameActions.toggleLeftPanel.id),
        ),
        findsOneWidget,
        reason: 'the icon bar stays',
      );
      expect(
        tester.state(
          find.descendant(
            of: _field('plan.md'),
            matching: find.byType(EditableText),
          ),
        ),
        same(editorState),
        reason: 'the editor moved into the cover with its state',
      );

      await tester.tap(
        maximizeButton(
          TomAreaMaximizable.middlePanel,
          TomAreaMaximizeMode.coverMiddle,
        ).first,
      );
      await tester.pumpAndSettle();
      expect(find.byKey(TomAreaLayout.maximizedKey), findsNothing);
      expect(stub.controller.maximized, isNull);
    });

    testWidgets('FRM-2: over everything, only the action bar and the status '
        'line stay; Escape in the maximized part restores', (tester) async {
      await pumpApp(tester);
      stub.controller.selectBottomTab('problems');
      await tester.pumpAndSettle();
      await tester.tap(
        maximizeButton(
          TomAreaMaximizable.bottomPanel,
          TomAreaMaximizeMode.coverAll,
        ),
      );
      await tester.pumpAndSettle();
      final cover = tester.getRect(find.byKey(TomAreaLayout.maximizedKey));
      final bar = tester.getRect(
        find.byKey(TomAreaLayout.areaEntryKey('notes')),
      );
      expect(cover.left, greaterThanOrEqualTo(bar.right));
      expect(find.text('Area: Notes'), findsOneWidget);
      expect(
        find.byKey(
          TomAreaLayout.frameActionKey(TomAreaFrameActions.toggleLeftPanel.id),
        ),
        findsNothing,
        reason: 'the icon bar is covered',
      );
      expect(
        find.descendant(
          of: find.byKey(TomAreaLayout.maximizedKey),
          matching: find.text('No problems'),
        ),
        findsOneWidget,
      );

      expect(stub.controller.focusRegion(TomAreaRegion.bottom), isTrue);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(stub.controller.maximized, isNull);
      expect(find.byKey(TomAreaLayout.maximizedKey), findsNothing);
    });

    testWidgets('FRM-3: an area keeps its maximized part across a switch and '
        'a restart; the right panel\'s is global', (tester) async {
      await pumpApp(tester);
      stub.controller.maximize(
        TomAreaMaximizable.middlePanel,
        TomAreaMaximizeMode.coverMiddle,
      );
      await tester.pumpAndSettle();
      stub.controller.selectArea('board');
      await tester.pumpAndSettle();
      expect(stub.controller.maximized, isNull, reason: 'Board has its own');
      stub.controller.selectArea('notes');
      await tester.pumpAndSettle();
      expect(stub.controller.maximized, TomAreaMaximizable.middlePanel);

      final json = stub.controller.toJson();
      expect(((json['areas'] as Map)['notes'] as Map)['maximized'], {
        'part': 'middlePanel',
        'mode': 'coverMiddle',
      });

      stub.controller.maximize(
        TomAreaMaximizable.rightPanel,
        TomAreaMaximizeMode.coverAll,
      );
      stub.controller.selectArea('board');
      await tester.pumpAndSettle();
      expect(stub.controller.maximized, TomAreaMaximizable.rightPanel);
      expect(
        (stub.controller.toJson()['right'] as Map)['maximized'],
        'coverAll',
      );
      expect(
        find.descendant(
          of: find.byKey(TomAreaLayout.maximizedKey),
          matching: find.text('Nothing new'),
        ),
        findsOneWidget,
      );

      // A restart reads both back.
      final store = ForgeMemoryStateStore();
      await store.write(TomAreaLayoutController.defaultLayoutKey, json);
      final again = StubApplication();
      addTearDown(again.dispose);
      await again.controller.restore(store: store);
      expect(again.controller.maximized, TomAreaMaximizable.middlePanel);
      expect(again.controller.maximizeMode, TomAreaMaximizeMode.coverMiddle);
    });

    testWidgets('FRM-4: the keys maximize the part holding the focus', (
      tester,
    ) async {
      await pumpApp(tester);
      stub.controller.selectBottomTab('problems');
      await tester.pumpAndSettle();
      stub.controller.focusRegion(TomAreaRegion.bottom);
      await tester.pump();
      TomAreaFrameActions.maximizeAll.run(stub.controller);
      await tester.pumpAndSettle();
      expect(stub.controller.maximized, TomAreaMaximizable.bottomPanel);
      expect(stub.controller.maximizeMode, TomAreaMaximizeMode.coverAll);
      TomAreaFrameActions.maximizeAll.run(stub.controller);
      await tester.pumpAndSettle();
      expect(stub.controller.maximized, isNull);
    });
  });

  group('narrow windows (D4 §2.8)', () {
    testWidgets('FRN-1: below 1000 lp the right panel is its tab strip with '
        'badges, opens over the middle panel and closes outside it; widening '
        'puts it back', (tester) async {
      await pumpApp(tester, size: const Size(900, 800));
      expect(
        find.byKey(TomAreaLayout.collapsedStripKey(TomAreaPanel.right)),
        findsOneWidget,
      );
      expect(find.byKey(TomAreaLayout.rightPanelKey), findsNothing);
      expect(find.byKey(TomAreaLayout.leftPanelKey), findsOneWidget);
      // The strip carries the right panel's count badges (the model counts
      // what arrives while another tab is in front).
      expect(
        find.descendant(
          of: find.byKey(TomAreaLayout.collapsedStripKey(TomAreaPanel.right)),
          matching: find.byType(Badge),
        ),
        findsOneWidget,
      );

      await tester.tap(
        find.byKey(
          TomAreaLayout.collapsedTabKey(TomAreaPanel.right, 'activity'),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(TomAreaLayout.overlayKey(TomAreaPanel.right)),
        findsOneWidget,
      );
      expect(find.text('Nothing new'), findsOneWidget);

      await tester.tapAt(const Offset(450, 400));
      await tester.pumpAndSettle();
      expect(
        find.byKey(TomAreaLayout.overlayKey(TomAreaPanel.right)),
        findsNothing,
      );

      tester.view.physicalSize = const Size(1200, 800);
      await tester.pumpAndSettle();
      expect(find.byKey(TomAreaLayout.rightPanelKey), findsOneWidget);
      expect(
        find.byKey(TomAreaLayout.collapsedStripKey(TomAreaPanel.right)),
        findsNothing,
      );
    });

    testWidgets('FRN-2: below 800 lp the left panel collapses too and opens '
        'over the middle panel from the action bar', (tester) async {
      await pumpApp(tester, size: const Size(700, 800));
      expect(
        find.byKey(TomAreaLayout.collapsedStripKey(TomAreaPanel.left)),
        findsOneWidget,
      );
      final filter = find.byKey(const ValueKey('stub.notes.filter'));
      expect(filter.hitTestable(), findsNothing);
      await tester.tap(find.byKey(TomAreaLayout.areaEntryKey('notes')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(TomAreaLayout.overlayKey(TomAreaPanel.left)),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(TomAreaLayout.overlayKey(TomAreaPanel.left)),
          matching: filter,
        ),
        findsOneWidget,
      );
      expect(
        stub.controller.isLeftShown,
        isTrue,
        reason: 'choosing the area on show opens, it does not hide',
      );

      stub.controller.focusRegion(TomAreaRegion.left);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(
        find.byKey(TomAreaLayout.overlayKey(TomAreaPanel.left)),
        findsNothing,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('FRN-3: the bottom panel is at most half the window unless '
        'maximized', (tester) async {
      await pumpApp(tester, size: const Size(900, 700));
      stub.controller
        ..selectBottomTab('problems')
        ..bottomHeight = 2000;
      await tester.pumpAndSettle();
      final middle = tester.getRect(find.byKey(TomAreaLayout.middlePanelKey));
      final bottom = tester.getRect(find.byKey(TomAreaLayout.bottomPanelKey));
      expect(
        bottom.height,
        lessThanOrEqualTo((middle.height + bottom.height + 20) / 2),
      );
    });
  });

  group('items from another area (D4 §2.2)', () {
    late TomAreaLayoutController controller;

    Future<void> pumpTwoAreas(WidgetTester tester) async {
      tester.view.physicalSize = const Size(1200, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      controller = TomAreaLayoutController(
        areas: [
          TomAreaRegistration(
            id: 'notes',
            title: () => 'Notes',
            icon: Icons.note,
          ),
          TomAreaRegistration(
            id: 'calendar',
            title: () => 'Calendar',
            icon: Icons.event,
          ),
        ],
        editorFor: (uri) async => StubEditor(uri),
        homeAreaOf: (editor) =>
            editor.uri.path.contains('/events/') ? 'calendar' : null,
      );
      addTearDown(controller.dispose);
      await controller.restore();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: TomAreaLayout(controller: controller)),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('FRA-1: an item of another area opens here with its area\'s '
        'button; the button moves it home with its state and shows that area', (
      tester,
    ) async {
      await pumpTwoAreas(tester);
      final event = await controller.openEditorFor(
        Uri.parse('file:///events/standup'),
      );
      await tester.pumpAndSettle();
      expect(controller.placementOf(event!)?.areaId, 'notes');
      final home = find.byKey(TomAreaLayout.homeAreaKey(event));
      expect(home, findsOneWidget);
      expect(
        find.descendant(of: home, matching: find.byIcon(Icons.event)),
        findsOneWidget,
      );
      await tester.enterText(_field('standup'), 'at nine');
      final state = tester.state(
        find.descendant(
          of: _field('standup'),
          matching: find.byType(EditableText),
        ),
      );

      await tester.tap(home);
      await tester.pumpAndSettle();
      expect(controller.activeArea.id, 'calendar');
      expect(controller.placementOf(event)?.areaId, 'calendar');
      expect(find.byKey(TomAreaLayout.homeAreaKey(event)), findsNothing);
      expect(
        tester.state(
          find.descendant(
            of: _field('standup'),
            matching: find.byType(EditableText),
          ),
        ),
        same(state),
        reason: 'the editor moved, not reopened',
      );
      expect(find.text('at nine'), findsOneWidget);
    });

    testWidgets('FRA-2: when the area already has the item open, that tab '
        'comes to front and the moved one closes', (tester) async {
      await pumpTwoAreas(tester);
      final there = StubEditor(Uri.parse('file:///events/standup'));
      await controller.showEditor(
        there,
        placement: const TomAreaPlacement('calendar'),
      );
      controller.selectArea('notes');
      final here = StubEditor(Uri.parse('file:///events/standup'));
      await controller.showEditor(
        here,
        placement: const TomAreaPlacement('notes'),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(TomAreaLayout.homeAreaKey(here)));
      await tester.pumpAndSettle();
      expect(controller.activeArea.id, 'calendar');
      expect(controller.placementOf(here), isNull);
      expect(controller.activePaneOf('calendar')!.editors, [there]);
    });

    testWidgets('FRA-3: the home button graded none is not there; graded '
        'disabled it is shown and does nothing', (tester) async {
      for (final (grade, shown) in [
        (TomAuthState.none, false),
        (TomAuthState.disabled, true),
      ]) {
        await withAuthGrades(
          {'tom_area_layout.panes.openInAreaIconButton': grade},
          () async {
            await pumpTwoAreas(tester);
            final event = await controller.openEditorFor(
              Uri.parse('file:///events/standup'),
            );
            await tester.pumpAndSettle();
            final home = find.byKey(TomAreaLayout.homeAreaKey(event!));
            expect(home, shown ? findsOneWidget : findsNothing);
            if (shown) {
              expect(tester.widget<IconButton>(home).onPressed, isNull);
            }
          },
        );
      }
    });
  });

  group('keyboard (D4 §2.8)', () {
    testWidgets('FRK-1: the focus moves region to region in order, both ways, '
        'over the regions shown', (tester) async {
      await pumpApp(tester);
      await stub.controller.openEditorFor(_uri('plan.md'));
      stub.controller.selectBottomTab('problems');
      await tester.pumpAndSettle();
      final seen = <TomAreaRegion?>[];
      for (var i = 0; i < 5; i++) {
        TomAreaFrameActions.focusNextRegion.run(stub.controller);
        await tester.pump();
        seen.add(stub.controller.focusedRegion);
      }
      expect(seen, TomAreaRegion.values);
      TomAreaFrameActions.focusPreviousRegion.run(stub.controller);
      await tester.pump();
      expect(stub.controller.focusedRegion, TomAreaRegion.bottom);

      stub.controller.toggleBottomPanel();
      await tester.pumpAndSettle();
      stub.controller.focusRegion(TomAreaRegion.middle);
      await tester.pump();
      TomAreaFrameActions.focusNextRegion.run(stub.controller);
      await tester.pump();
      expect(
        stub.controller.focusedRegion,
        TomAreaRegion.right,
        reason: 'a hidden bottom panel is skipped',
      );
    });
  });

  group('grades', () {
    testWidgets('FRG-1: maximize actions graded none have no buttons; the '
        'home button follows its grade', (tester) async {
      await withAuthGrades(
        {
          'tom_area_layout.actions.maximizeMiddleAction': TomAuthState.none,
          'tom_area_layout.actions.maximizeAllAction': TomAuthState.disabled,
        },
        () async {
          await pumpApp(tester);
          await stub.controller.openEditorFor(_uri('plan.md'));
          await tester.pumpAndSettle();
          expect(
            maximizeButton(
              TomAreaMaximizable.middlePanel,
              TomAreaMaximizeMode.coverMiddle,
            ),
            findsNothing,
          );
          final all = maximizeButton(
            TomAreaMaximizable.middlePanel,
            TomAreaMaximizeMode.coverAll,
          );
          expect(all, findsOneWidget);
          expect(tester.widget<IconButton>(all).onPressed, isNull);
        },
      );
    });
  });
}
