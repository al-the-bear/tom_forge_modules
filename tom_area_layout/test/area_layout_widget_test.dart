// The area layout drawn (D4 §2): the action bar's entries switch areas and
// keep each area's views alive, the pinned entries take the left panel only,
// the separators size the panels, the context menu hides and shows entries,
// the panes take tabs dragged onto their rows and edges, the harmonium opens
// and pins sections, and the elements honour their grades.
import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tom_area_layout/tom_area_layout.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart'
    show TomAuthState;
import 'package:tom_forge_shared_ui/tom_forge_shared_ui.dart'
    show
        ForgeActionBarButton,
        ForgeActionGroup,
        ForgeActionItem,
        ForgeDimensions;
import 'package:tom_resource_testing/tom_resource_testing.dart';

import 'support/stub_application.dart';

Uri _uri(String name) => Uri.parse('file:///notes/$name');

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

  testWidgets('AREAUI-1: an entry switches the area; a view\'s state survives '
      'the switch', (tester) async {
    await pumpApp(tester);
    await tester.enterText(
      find.byKey(const ValueKey('stub.notes.filter')),
      'abc',
    );
    expect(find.text('Area: Notes'), findsOneWidget);

    await tester.tap(find.byKey(TomAreaLayout.areaEntryKey('board')));
    await tester.pumpAndSettle();
    expect(find.text('Board list'), findsOneWidget);
    expect(find.text('Cards 0'), findsOneWidget);
    expect(find.text('Area: Board'), findsOneWidget);

    await tester.tap(find.byKey(TomAreaLayout.areaEntryKey('notes')));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<EditableText>(
            find.descendant(
              of: find.byKey(const ValueKey('stub.notes.filter')),
              matching: find.byType(EditableText),
            ),
          )
          .controller
          .text,
      'abc',
    );
    expect(find.text('No notes open'), findsOneWidget);
  });

  testWidgets('AREAUI-2: configuration shows in the left panel only; the '
      'middle panel keeps the area', (tester) async {
    await pumpApp(tester);
    await tester.tap(
      find.byKey(TomAreaLayout.pinnedEntryKey(TomPinnedAreaKind.configuration)),
    );
    await tester.pumpAndSettle();
    expect(find.text('Settings tiles'), findsOneWidget);
    expect(find.text('No notes open'), findsOneWidget);
    await tester.tap(
      find.byKey(TomAreaLayout.pinnedEntryKey(TomPinnedAreaKind.configuration)),
    );
    await tester.pumpAndSettle();
    expect(find.text('Settings tiles'), findsNothing);
  });

  testWidgets('AREAUI-3: the separators size the left, right and bottom '
      'panels; a side panel is drawn at most half the window', (tester) async {
    await pumpApp(tester);
    final left = tester.getSize(find.byKey(TomAreaLayout.leftPanelKey)).width;
    await tester.drag(
      find.byKey(TomAreaLayout.leftSeparatorKey),
      const Offset(60, 0),
      touchSlopX: 0,
    );
    await tester.pumpAndSettle();
    expect(
      tester.getSize(find.byKey(TomAreaLayout.leftPanelKey)).width,
      closeTo(left + 60, 1),
    );

    final right = tester.getSize(find.byKey(TomAreaLayout.rightPanelKey)).width;
    await tester.drag(
      find.byKey(TomAreaLayout.rightSeparatorKey),
      const Offset(-40, 0),
      touchSlopX: 0,
    );
    await tester.pumpAndSettle();
    expect(
      tester.getSize(find.byKey(TomAreaLayout.rightPanelKey)).width,
      closeTo(right + 40, 1),
    );

    stub.controller.selectBottomTab('output');
    await tester.pumpAndSettle();
    expect(find.text('Output log'), findsOneWidget);
    final bottom = tester
        .getSize(find.byKey(TomAreaLayout.bottomPanelKey))
        .height;
    await tester.drag(
      find.byKey(TomAreaLayout.bottomSeparatorKey),
      const Offset(0, -50),
      touchSlopY: 0,
    );
    await tester.pumpAndSettle();
    expect(
      tester.getSize(find.byKey(TomAreaLayout.bottomPanelKey)).height,
      closeTo(bottom + 50, 1),
    );

    stub.controller.leftWidth = 640;
    await tester.pumpWidget(stub.app());
    tester.view.physicalSize = const Size(900, 800);
    await tester.pumpAndSettle();
    expect(
      tester.getSize(find.byKey(TomAreaLayout.leftPanelKey)).width,
      lessThanOrEqualTo(450),
    );
  });

  testWidgets('AREAUI-4: the panel toggles hide and show the panels', (
    tester,
  ) async {
    await pumpApp(tester);
    await tester.tap(
      find.byKey(
        TomAreaLayout.frameActionKey(TomAreaFrameActions.toggleLeftPanel.id),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('List'), findsNothing);
    await tester.tap(
      find.byKey(
        TomAreaLayout.frameActionKey(TomAreaFrameActions.toggleRightPanel.id),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Nothing new'), findsNothing);
    await tester.tap(
      find.byKey(
        TomAreaLayout.frameActionKey(TomAreaFrameActions.toggleBottomPanel.id),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('No problems'), findsOneWidget);
  });

  testWidgets('AREAUI-5: the context menu hides an entry and shows it again '
      'at its place', (tester) async {
    await pumpApp(tester);
    await tester.tap(
      find.byKey(TomAreaLayout.areaEntryKey('board')),
      buttons: kSecondaryButton,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Hide Board'));
    await tester.pumpAndSettle();
    expect(find.byKey(TomAreaLayout.areaEntryKey('board')), findsNothing);

    await tester.tap(
      find.byKey(TomAreaLayout.areaEntryKey('notes')),
      buttons: kSecondaryButton,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Show Board'));
    await tester.pumpAndSettle();
    expect(find.byKey(TomAreaLayout.areaEntryKey('board')), findsOneWidget);
  });

  testWidgets('AREAUI-6: an editor tab dragged onto a pane\'s edge splits the '
      'pane; its close button closes it and the pane goes', (tester) async {
    await pumpApp(tester);
    final a = (await stub.controller.openEditorFor(_uri('a.md')))!;
    final b = (await stub.controller.openEditorFor(_uri('b.md')))!;
    await tester.pumpAndSettle();
    expect(find.byKey(TomAreaLayout.editorTabKey(b)), findsOneWidget);

    final pane = tester.getRect(find.byKey(TomAreaLayout.paneKey(0)));
    final gesture = await tester.startGesture(
      tester.getCenter(find.byKey(TomAreaLayout.editorTabKey(b))),
    );
    await gesture.moveBy(const Offset(20, 20));
    await tester.pump();
    await gesture.moveTo(Offset(pane.right - 10, pane.center.dy));
    await tester.pump();
    await gesture.up();
    await tester.pumpAndSettle();
    expect(stub.controller.panesOf('notes'), hasLength(2));
    expect(stub.controller.placementOf(b)?.pane, 1);
    expect(stub.controller.placementOf(a)?.pane, 0);

    await tester.tap(find.byKey(TomAreaLayout.closeTabKey(b)));
    await tester.pumpAndSettle();
    expect(stub.controller.panesOf('notes'), hasLength(1));
    expect(find.byKey(TomAreaLayout.editorTabKey(b)), findsNothing);
  });

  testWidgets('AREAUI-7: a dirty editor shows the modified dot', (
    tester,
  ) async {
    await pumpApp(tester);
    final a = (await stub.controller.openEditorFor(_uri('a.md'))) as StubEditor;
    await tester.pumpAndSettle();
    final modified = find.byWidgetPredicate(
      (widget) => widget is Icon && widget.semanticLabel == 'Modified',
    );
    expect(modified, findsNothing);
    a.dirty.value = true;
    await tester.pumpAndSettle();
    expect(modified, findsOneWidget);
  });

  testWidgets('AREAUI-8: the harmonium opens a section, closing the unpinned '
      'others; a pinned one stays open', (tester) async {
    await pumpApp(tester);
    await tester.tap(find.byKey(TomAreaLayout.leftTabKey('outline')));
    await tester.pumpAndSettle();
    expect(find.text('Heading list'), findsOneWidget);
    expect(find.text('Figure list'), findsNothing);

    await tester.tap(find.byKey(TomHarmonium.headerKey('figures')));
    await tester.pumpAndSettle();
    expect(find.text('Heading list'), findsNothing);
    expect(find.text('Figure list'), findsOneWidget);

    await tester.tap(find.byKey(TomHarmonium.pinKey('figures')));
    await tester.pump();
    await tester.tap(find.byKey(TomHarmonium.headerKey('headings')));
    await tester.pumpAndSettle();
    expect(find.text('Heading list'), findsOneWidget);
    expect(find.text('Figure list'), findsOneWidget);
    expect(find.byKey(TomHarmonium.separatorKey('headings')), findsOneWidget);
  });

  testWidgets('AREAUI-9: a badge counts on an area\'s entry, nothing while it '
      'is zero', (tester) async {
    final badge = ValueNotifier(0);
    addTearDown(badge.dispose);
    stub = StubApplication(notesBadge: badge);
    await pumpApp(tester);
    expect(find.text('3'), findsNothing);
    badge.value = 3;
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byKey(TomAreaLayout.badgeKey('notes')),
        matching: find.text('3'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('AREAUI-17: an icon bar too wide for the window scrolls; no '
      'group moves into an overflow menu', (tester) async {
    final controller = TomAreaLayoutController(
      areas: [
        TomAreaRegistration(
          id: 'notes',
          title: () => 'Notes',
          icon: Icons.note,
        ),
      ],
      editorFor: (uri) async => StubEditor(uri),
    );
    addTearDown(controller.dispose);
    tester.view.physicalSize = const Size(400, 600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await controller.restore();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TomAreaLayout(
            controller: controller,
            iconBarGroups: (context) => [
              for (var g = 0; g < 4; g++)
                ForgeActionGroup(
                  id: 'g$g',
                  items: [
                    for (var i = 0; i < 6; i++)
                      ForgeActionItem(
                        id: 'a$g$i',
                        icon: Icons.star,
                        label: 'Action $g$i',
                        onInvoke: () {},
                      ),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('forge.actionBar.scroll')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('forge.actionBar.overflow')),
      findsNothing,
    );
    expect(find.byType(ForgeActionBarButton), findsNWidgets(24));
    expect(tester.takeException(), isNull);
  });

  testWidgets('AREAUI-18: eight left tabs on a padded tap target fit or '
      'scroll; the strip never overflows (webwork 07_woneb2)', (tester) async {
    final controller = TomAreaLayoutController(
      areas: [
        TomAreaRegistration(
          id: 'notes',
          title: () => 'Notes',
          icon: Icons.note,
          leftTabs: [
            for (var i = 0; i < 8; i++)
              TomAreaTab(
                id: 't$i',
                title: () => 'Tab $i',
                icon: Icons.star,
                builder: (_) => Text('Body $i'),
              ),
          ],
        ),
      ],
      editorFor: (uri) async => StubEditor(uri),
    );
    addTearDown(controller.dispose);
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await controller.restore();
    for (final width in [300.0, 380.0, 460.0]) {
      controller.leftWidth = width;
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(materialTapTargetSize: MaterialTapTargetSize.padded),
          home: Scaffold(body: TomAreaLayout(controller: controller)),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: 'at $width');
      expect(find.byKey(TomAreaLayout.leftTabKey('t0')), findsOneWidget);
    }
  });

  testWidgets('AREAUI-16: a pane\'s tab row grows with the reader\'s text '
      'scale, so a tab\'s title is never cut', (tester) async {
    final controller = TomAreaLayoutController(
      areas: [
        TomAreaRegistration(
          id: 'notes',
          title: () => 'Notes',
          icon: Icons.note,
        ),
      ],
      editorFor: (uri) async => StubEditor(uri),
    );
    addTearDown(controller.dispose);
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await controller.restore();
    final editor = (await controller.openEditorFor(
      Uri.parse('file:///notes/a.md'),
    ))!;
    Future<(double, double)> rowAndTitle(double scale) async {
      await tester.pumpWidget(
        MediaQuery(
          data: MediaQueryData(
            size: const Size(1200, 800),
            textScaler: TextScaler.linear(scale),
          ),
          child: MaterialApp(
            home: Scaffold(body: TomAreaLayout(controller: controller)),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final tab = tester.getRect(
        find.byKey(TomAreaLayout.editorTabKey(editor)),
      );
      final title = tester.getRect(
        find.descendant(
          of: find.byKey(TomAreaLayout.editorTabKey(editor)),
          matching: find.text('a.md'),
        ),
      );
      return (tab.height, title.height);
    }

    final (row1, title1) = await rowAndTitle(1);
    final (row2, title2) = await rowAndTitle(2);
    expect(row1, ForgeDimensions.tabBarHeight);
    expect(title2, greaterThan(title1));
    expect(row2, greaterThanOrEqualTo(title2));
    expect(row2, greaterThan(row1));
  });

  testWidgets('AREAUI-15: what an area shows below its panes is drawn under '
      'them across the middle panel, given its height', (tester) async {
    double? given;
    final controller = TomAreaLayoutController(
      areas: [
        TomAreaRegistration(
          id: 'notes',
          title: () => 'Notes',
          icon: Icons.note,
          middle: TomAreaPanes(
            below: (context, available) {
              given = available;
              return const SizedBox(
                key: ValueKey('below'),
                height: 120,
                width: double.infinity,
              );
            },
          ),
        ),
      ],
      editorFor: (uri) async => StubEditor(uri),
    );
    addTearDown(controller.dispose);
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await controller.restore();
    await controller.openEditorFor(Uri.parse('file:///notes/a.md'));
    controller.splitRight();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: TomAreaLayout(controller: controller)),
      ),
    );
    await tester.pumpAndSettle();

    final below = tester.getRect(find.byKey(const ValueKey('below')));
    final middle = tester.getRect(find.byKey(TomAreaLayout.middlePanelKey));
    final left = tester.getRect(find.byKey(TomAreaLayout.paneKey(0)));
    final right = tester.getRect(find.byKey(TomAreaLayout.paneKey(1)));
    expect(given, middle.height);
    expect(below.height, 120);
    expect(below.top, greaterThanOrEqualTo(left.bottom));
    expect(below.left, left.left);
    expect(below.right, right.right);
  });

  testWidgets('AREAUI-14: an application\'s own item dropped on a pane or '
      'its edge goes to the area\'s drop handler', (tester) async {
    final drops = <(String, int, TomAreaPaneEdge?)>[];
    final controller = TomAreaLayoutController(
      areas: [
        TomAreaRegistration(
          id: 'notes',
          title: () => 'Notes',
          icon: Icons.note,
          middle: TomAreaPanes(
            drops: TomAreaDropHandler(
              accepts: (data) => data is String,
              drop: (data, at) =>
                  drops.add((data as String, at.paneIndex, at.edge)),
            ),
          ),
        ),
      ],
      editorFor: (uri) async => StubEditor(uri),
    );
    addTearDown(controller.dispose);
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await controller.restore();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Row(
            children: [
              const Draggable<String>(
                data: 'item',
                feedback: Text('item'),
                child: SizedBox(
                  key: ValueKey('source'),
                  width: 40,
                  height: 40,
                  child: Text('item'),
                ),
              ),
              Expanded(child: TomAreaLayout(controller: controller)),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    Future<void> dragTo(Offset target) async {
      final gesture = await tester.startGesture(
        tester.getCenter(find.byKey(const ValueKey('source'))),
      );
      await gesture.moveBy(const Offset(20, 20));
      await tester.pump();
      await gesture.moveTo(target);
      await tester.pump();
      await gesture.up();
      await tester.pumpAndSettle();
    }

    // Nothing open: the empty panes take it.
    await dragTo(tester.getCenter(find.byKey(TomAreaLayout.emptyPanesKey)));
    expect(drops, [('item', 0, null)]);

    await controller.openEditorFor(_uri('a.md'));
    await tester.pumpAndSettle();
    await dragTo(tester.getCenter(find.byKey(TomAreaLayout.paneBodyKey(0))));
    final pane = tester.getRect(find.byKey(TomAreaLayout.paneKey(0)));
    await dragTo(Offset(pane.right - 8, pane.center.dy));
    expect(drops, [
      ('item', 0, null),
      ('item', 0, null),
      ('item', 0, TomAreaPaneEdge.right),
    ]);
  });

  group('grades', () {
    testWidgets('AREAUI-10: a pinned entry, a panel, the close button and the '
        'toggles graded none are not built', (tester) async {
      await withAuthGrades(
        {
          'tom_area_layout.areas.accountTab': TomAuthState.none,
          'tom_area_layout.panels.rightPanel': TomAuthState.none,
          'tom_area_layout.panes.closeTabIconButton': TomAuthState.none,
          'tom_area_layout.actions.toggleBottomPanelAction': TomAuthState.none,
          'tom_area_layout.actions.pinSectionAction': TomAuthState.none,
        },
        () async {
          await pumpApp(tester);
          final a = (await stub.controller.openEditorFor(_uri('a.md')))!;
          await tester.pumpAndSettle();
          expect(
            find.byKey(TomAreaLayout.pinnedEntryKey(TomPinnedAreaKind.account)),
            findsNothing,
          );
          expect(
            find.byKey(
              TomAreaLayout.pinnedEntryKey(TomPinnedAreaKind.configuration),
            ),
            findsOneWidget,
          );
          expect(find.byKey(TomAreaLayout.rightPanelKey), findsNothing);
          expect(find.byKey(TomAreaLayout.closeTabKey(a)), findsNothing);
          expect(
            find.byKey(
              TomAreaLayout.frameActionKey(
                TomAreaFrameActions.toggleBottomPanel.id,
              ),
            ),
            findsNothing,
          );
          await tester.tap(find.byKey(TomAreaLayout.leftTabKey('outline')));
          await tester.pumpAndSettle();
          expect(find.byKey(TomHarmonium.pinKey('headings')), findsNothing);
        },
      );
    });

    testWidgets('AREAUI-11: disabled shows the element inactive with the '
        'not-permitted tooltip; its action does not run', (tester) async {
      await withAuthGrades(
        {
          'tom_area_layout.actions.toggleLeftPanelAction':
              TomAuthState.disabled,
          'tom_area_layout.areas.configurationTab': TomAuthState.read,
        },
        () async {
          await pumpApp(tester);
          final toggle = find.byKey(
            TomAreaLayout.frameActionKey(
              TomAreaFrameActions.toggleLeftPanel.id,
            ),
          );
          expect(tester.widget<IconButton>(toggle).onPressed, isNull);
          expect(
            find.ancestor(of: toggle, matching: find.byType(Tooltip)),
            findsWidgets,
          );
          final configuration = find.byKey(
            TomAreaLayout.pinnedEntryKey(TomPinnedAreaKind.configuration),
          );
          expect(tester.widget<IconButton>(configuration).onPressed, isNull);
          expect(stub.controller.isLeftShown, isTrue);
        },
      );
    });

    testWidgets('AREAUI-12: an area graded none has no entry; one graded '
        'disabled cannot be chosen', (tester) async {
      stub = StubApplication(boardGrade: () => TomAuthState.none);
      await pumpApp(tester);
      expect(find.byKey(TomAreaLayout.areaEntryKey('board')), findsNothing);
      stub.dispose();

      stub = StubApplication(boardGrade: () => TomAuthState.disabled);
      await pumpApp(tester);
      final board = find.byKey(TomAreaLayout.areaEntryKey('board'));
      expect(board, findsOneWidget);
      expect(tester.widget<IconButton>(board).onPressed, isNull);
    });

    testWidgets('AREAUI-13: the action bar graded none is not built', (
      tester,
    ) async {
      await withAuthGrades(
        {'tom_area_layout.areas.areaListView': TomAuthState.none},
        () async {
          await pumpApp(tester);
          expect(find.byKey(TomAreaLayout.areaEntryKey('notes')), findsNothing);
          expect(find.text('No notes open'), findsOneWidget);
        },
      );
    });
  });

  testWidgets('AREAUI-B1: a bottom tab\'s badge counts, none at zero; its '
      'command shows the panel on it and hides it again', (tester) async {
    final count = ValueNotifier(0);
    addTearDown(count.dispose);
    stub = StubApplication(problemsBadge: count);
    await tester.pumpWidget(stub.app());
    await tester.pumpAndSettle();

    stub.controller.toggleBottomTab('problems');
    await tester.pumpAndSettle();
    expect(stub.controller.isBottomShown, isTrue);
    expect(stub.controller.bottomTabId, 'problems');
    expect(find.byKey(TomAreaLayout.tabBadgeKey('problems')), findsNothing);

    count.value = 3;
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byKey(TomAreaLayout.tabBadgeKey('problems')),
        matching: find.text('3'),
      ),
      findsOneWidget,
    );

    // On another tab, the command brings Problems to front; on it, hides.
    stub.controller.selectBottomTab('output');
    stub.controller.toggleBottomTab('problems');
    expect(stub.controller.bottomTabId, 'problems');
    expect(stub.controller.isBottomShown, isTrue);
    stub.controller.toggleBottomTab('problems');
    expect(stub.controller.isBottomShown, isFalse);
  });
}
