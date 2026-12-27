// The area layout's state (D4 §2.1, §2.2, §2.7): switching areas keeps each
// area's panels and panes, the pinned entries show in the left panel only,
// the editor host places kit editors by the placement hint, a middle panel
// holds at most four panes, and the layout is written once per gesture,
// never before the restore, and read back at the next start.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tom_area_layout/tom_area_layout.dart';
import 'package:tom_forge_kit/tom_forge_kit.dart';

import 'support/stub_application.dart';

/// A store that counts its writes per key.
class CountingStore extends ForgeMemoryStateStore {
  CountingStore({super.initial});

  final Map<String, int> counts = {};

  @override
  Future<void> write(String key, Object? document) {
    counts[key] = (counts[key] ?? 0) + 1;
    return super.write(key, document);
  }
}

Uri _uri(String name) => Uri.parse('file:///notes/$name');

void main() {
  late StubApplication stub;
  late TomAreaLayoutController layout;

  setUp(() {
    stub = StubApplication();
    layout = stub.controller;
  });

  tearDown(() => stub.dispose());

  group('areas', () {
    test(
      'AREA-1: switching keeps each area\'s left tab, width and editors',
      () async {
        await layout.restore();
        layout
          ..selectLeftTab('outline')
          ..leftWidth = 320;
        final editor = await layout.openEditorFor(_uri('a.md'));

        layout.selectArea('board');
        expect(layout.activeArea.id, 'board');
        expect(layout.leftTabId, 'boards');
        expect(layout.leftWidth, 280);

        layout.selectArea('notes');
        expect(layout.leftTabId, 'outline');
        expect(layout.leftWidth, 320);
        expect(layout.panesOf('notes').single.editors, [editor]);
        expect(layout.activeEditor.value, editor);
      },
    );

    test('AREA-2: choosing the area on show again hides its left panel, once '
        'more shows it', () async {
      await layout.restore();
      expect(layout.isLeftShown, isTrue);
      layout.selectArea('notes');
      expect(layout.isLeftShown, isFalse);
      layout.selectArea('notes');
      expect(layout.isLeftShown, isTrue);
    });

    test('AREA-3: a pinned entry takes the left panel only; choosing it again '
        'or an area gives it back', () async {
      await layout.restore();
      layout.showPinned(TomPinnedAreaKind.configuration);
      expect(layout.pinnedShown, TomPinnedAreaKind.configuration);
      expect(layout.activeArea.id, 'notes');
      expect([for (final t in layout.leftTabs) t.id], ['settings']);
      layout.showPinned(TomPinnedAreaKind.configuration);
      expect(layout.pinnedShown, isNull);
      expect([for (final t in layout.leftTabs) t.id], ['list', 'outline']);

      layout.showPinned(TomPinnedAreaKind.account);
      layout.selectArea('board');
      expect(layout.pinnedShown, isNull);
      expect(layout.activeArea.id, 'board');
    });

    test('AREA-4: hidden and reordered entries; an area graded none is not '
        'offered', () async {
      await layout.restore();
      layout.moveArea('board', 0);
      expect(layout.areaOrder, ['board', 'notes']);
      layout.hideArea('board');
      expect([for (final a in layout.visibleAreas) a.id], ['notes']);
      expect([for (final a in layout.hiddenOfferedAreas) a.id], ['board']);
      layout.showArea('board');
      expect([for (final a in layout.visibleAreas) a.id], ['board', 'notes']);

      final graded = StubApplication(boardGrade: () => TomAuthState.none);
      addTearDown(graded.dispose);
      expect([for (final a in graded.controller.visibleAreas) a.id], ['notes']);
      graded.controller.selectArea('board');
      expect(graded.controller.activeArea.id, 'notes');
    });
  });

  group('editors', () {
    test('AREA-5: an editor goes to the hinted area and pane, else to the '
        'active pane; an area of its own middle panel takes none', () async {
      await layout.restore();
      final a = StubEditor(_uri('a.md'));
      final b = StubEditor(_uri('b.md'));
      await layout.showEditor(a);
      expect(layout.placementOf(a), const TomAreaPlacement('notes', pane: 0));

      expect(layout.splitRight(), isTrue);
      await layout.showEditor(
        b,
        placement: const TomAreaPlacement('notes', pane: 1),
      );
      expect(layout.placementOf(b), const TomAreaPlacement('notes', pane: 1));

      // The Board area draws its own middle panel: an editor shown while it
      // is on show goes to the first area that holds panes.
      layout.selectArea('board');
      final c = StubEditor(_uri('c.md'));
      await layout.showEditor(c, focus: false);
      expect(layout.placementOf(c)?.areaId, 'notes');
      expect(layout.activeArea.id, 'board');
    });

    test('AREA-6: a fifth pane is refused; closing a pane\'s last editor '
        'removes the pane and its width goes to its neighbour', () async {
      await layout.restore();
      await layout.showEditor(StubEditor(_uri('a.md')));
      expect(layout.splitRight(), isTrue);
      expect(layout.splitRight(), isTrue);
      expect(layout.splitRight(), isTrue);
      expect(layout.panesOf('notes'), hasLength(4));
      expect(layout.splitRight(), isFalse);

      final d = StubEditor(_uri('d.md'));
      await layout.showEditor(
        d,
        placement: const TomAreaPlacement('notes', pane: 3),
      );
      final before = [for (final p in layout.panesOf('notes')) p.weight];
      expect(await layout.closeEditor(d), isTrue);
      final after = [for (final p in layout.panesOf('notes')) p.weight];
      expect(after, hasLength(3));
      expect(after.fold<double>(0, (s, w) => s + w), closeTo(1, 1e-9));
      expect(before.fold<double>(0, (s, w) => s + w), closeTo(1, 1e-9));
    });

    test('AREA-7: openEditorFor brings an open editor to front instead of a '
        'second one; confirmClose can keep an editor open', () async {
      final kept = TomAreaLayoutController(
        areas: [
          TomAreaRegistration(
            id: 'notes',
            title: () => 'Notes',
            icon: Icons.note,
          ),
        ],
        editorFor: (uri) async => StubEditor(uri),
        confirmClose: (editor) async => false,
      );
      addTearDown(kept.dispose);
      await kept.restore();
      final first = await kept.openEditorFor(_uri('a.md'));
      final again = await kept.openEditorFor(_uri('a.md'));
      expect(again, same(first));
      expect(kept.editors, hasLength(1));
      expect(await kept.closeEditor(first!), isFalse);
      expect(kept.editors, [first]);
    });

    test('AREA-8: with no area holding panes the host says so', () async {
      final custom = TomAreaLayoutController(
        areas: [
          TomAreaRegistration(
            id: 'only',
            title: () => 'Only',
            icon: Icons.note,
            middle: TomAreaCustomMiddle(builder: (_) => const SizedBox()),
          ),
        ],
      );
      addTearDown(custom.dispose);
      await custom.restore();
      await expectLater(
        custom.showEditor(StubEditor(_uri('a.md'))),
        throwsStateError,
      );
    });

    test('AREA-8b: a custom middle panel\'s editor is the active editor '
        'while its area is shown, and follows it [1227]', () async {
      final shown = ValueNotifier<ForgeEditor?>(StubEditor(_uri('board')));
      addTearDown(shown.dispose);
      final custom = TomAreaLayoutController(
        areas: [
          TomAreaRegistration(
            id: 'first',
            title: () => 'First',
            icon: Icons.note,
            middle: TomAreaCustomMiddle(builder: (_) => const SizedBox()),
          ),
          TomAreaRegistration(
            id: 'boards',
            title: () => 'Boards',
            icon: Icons.note,
            middle: TomAreaCustomMiddle(
              builder: (_) => const SizedBox(),
              editor: shown,
            ),
          ),
        ],
      );
      addTearDown(custom.dispose);
      await custom.restore();
      expect(custom.activeEditor.value, isNull);
      custom.selectArea('boards');
      expect(custom.activeEditor.value, same(shown.value));
      final next = StubEditor(_uri('garden'));
      shown.value = next;
      expect(custom.activeEditor.value, same(next));
      custom.selectArea('first');
      expect(custom.activeEditor.value, isNull);
      shown.value = StubEditor(_uri('other'));
      expect(custom.activeEditor.value, isNull, reason: 'not shown');
    });

    test('AREA-9: dragging a separator trades width between its two panes '
        'only, neither below 96 lp', () async {
      await layout.restore();
      await layout.showEditor(StubEditor(_uri('a.md')));
      layout.splitRight();
      layout.splitRight();
      // Each split halves the active pane: 1/2, 1/4 and 1/4 of 1000 lp.
      layout.resizePanes(1, -1000, 1000);
      final weights = [for (final p in layout.panesOf('notes')) p.weight];
      expect(weights[0] * 1000, closeTo(96, 1e-6));
      expect(weights[1] * 1000, closeTo(750 - 96, 1e-6));
      expect(weights[2], closeTo(0.25, 1e-9));
    });
  });

  group('persistence', () {
    test('AREA-10: nothing is written before the restore', () async {
      final store = CountingStore();
      layout
        ..leftWidth = 400
        ..selectArea('board');
      await layout.flushed();
      await layout.restore(store: store);
      await layout.flushed();
      expect(store.counts, isEmpty);
    });

    test('AREA-11: a drag is written once per gesture', () async {
      final store = CountingStore();
      await layout.restore(store: store);
      for (var i = 0; i < 20; i++) {
        layout.leftWidth = 300 + i.toDouble();
      }
      await layout.flushed();
      expect(store.counts['workspaceLayout'], 1);
      final stored = await store.read('workspaceLayout') as Map;
      expect((stored['areas'] as Map)['notes']['left']['width'], 319);
    });

    test('AREA-12: a restart gets back the area on show, every area\'s panels, '
        'panes and editors, the right panel and the action bar', () async {
      final store = CountingStore();
      await layout.restore(store: store);
      await layout.showEditor(StubEditor(_uri('a.md')));
      layout.splitRight(editor: StubEditor(_uri('b.md')));
      layout
        ..leftWidth = 333
        ..selectLeftTab('outline')
        ..selectBottomTab('output')
        ..bottomHeight = 222
        ..rightWidth = 300
        ..toggleRightPanel()
        ..moveArea('board', 0)
        ..hideArea('board')
        ..selectArea('board');
      stub.counter.increment();
      stub.counter.increment();
      await layout.flushed();

      final next = StubApplication();
      addTearDown(next.dispose);
      await next.controller.restore(store: store);
      final restored = next.controller;
      expect(restored.activeArea.id, 'board');
      expect(next.counter.value, 2);
      expect(restored.areaOrder, ['board', 'notes']);
      expect(restored.hiddenAreas, {'board'});
      expect(restored.isRightShown, isFalse);
      expect(restored.rightWidth, 300);
      restored.selectArea('notes');
      expect(restored.leftWidth, 333);
      expect(restored.leftTabId, 'outline');
      expect(restored.bottomTabId, 'output');
      expect(restored.isBottomShown, isTrue);
      expect(restored.bottomHeight, 222);
      expect(
        [
          for (final pane in restored.panesOf('notes'))
            [for (final e in pane.editors) e.uri.pathSegments.last],
        ],
        [
          ['a.md'],
          ['b.md'],
        ],
      );
      expect(restored.activePaneIndexOf('notes'), 1);
    });

    test('AREA-13: an area the stored layout names that is not registered '
        'keeps its entry unused', () async {
      final store = CountingStore(
        initial: {
          'workspaceLayout': {
            'area': 'gone',
            'areas': {
              'gone': {
                'left': {'width': 500},
              },
            },
          },
        },
      );
      await layout.restore(store: store);
      expect(layout.activeArea.id, 'notes');
      layout.leftWidth = 300;
      await layout.flushed();
      final stored = await store.read('workspaceLayout') as Map;
      expect((stored['areas'] as Map)['gone'], {
        'left': {'width': 500},
      });
    });

    test('AREA-14: a harmonium\'s open and pinned sections are kept per area '
        'and tab', () async {
      final store = CountingStore();
      await layout.restore(store: store);
      final outline = layout.areaById('notes')!.leftTabs[1];
      layout.setHarmonium(
        TomAreaPanel.left,
        outline,
        layout.harmonium(TomAreaPanel.left, outline).pinToggled('figures'),
      );
      await layout.flushed();
      final next = StubApplication();
      addTearDown(next.dispose);
      await next.controller.restore(store: store);
      final layoutBack = next.controller.harmonium(TomAreaPanel.left, outline);
      expect(layoutBack.open, {'headings', 'figures'});
      expect(layoutBack.pinned, {'figures'});
    });

    test('AREA-16: a second restore reads the new store back and writes to '
        'it, the middle panel followed once', () async {
      await layout.restore();
      stub.counter.increment();
      final store = CountingStore(
        initial: {
          'workspaceLayout': {
            'area': 'board',
            'areas': {
              'board': {
                'middle': {'cards': 5},
              },
            },
          },
        },
      );
      await layout.restore(store: store);
      expect(layout.activeArea.id, 'board');
      expect(stub.counter.value, 5);
      stub.counter.increment();
      await layout.flushed();
      expect(store.counts['workspaceLayout'], 1);
      final stored = await store.read('workspaceLayout') as Map;
      expect((stored['areas'] as Map)['board']['middle'], {'cards': 6});
    });

    test('AREA-17: an editor\'s own state is kept with its URI and given '
        'back after a restart', () async {
      final store = CountingStore();
      await layout.restore(store: store);
      final editor = (await layout.openEditorFor(_uri('a.md')))! as StubEditor;
      editor.text.text = 'draft';
      layout.leftWidth = 300; // a gesture that writes the layout
      await layout.flushed();
      final next = StubApplication();
      addTearDown(next.dispose);
      await next.controller.restore(store: store);
      final back = next.controller.panesOf('notes').single.editors.single;
      expect((back as StubEditor).text.text, 'draft');
    });

    test('AREA-18: an area\'s own state is restored before its panes and '
        'written when it changes', () async {
      final calls = <String>[];
      final opened = ValueNotifier<List<String>>(const []);
      addTearDown(opened.dispose);
      TomAreaLayoutController make() => TomAreaLayoutController(
        areas: [
          TomAreaRegistration(
            id: 'notes',
            title: () => 'Notes',
            icon: Icons.note,
            state: TomAreaMiddleState(
              save: () => opened.value,
              restore: (state) async {
                calls.add('state');
                if (state is List) opened.value = state.cast<String>();
              },
              changes: opened,
            ),
          ),
        ],
        editorFor: (uri) async {
          calls.add('editor');
          return StubEditor(uri);
        },
      );
      final store = CountingStore();
      final first = make();
      await first.restore(store: store);
      await first.openEditorFor(_uri('a.md'));
      opened.value = ['a.md'];
      await first.flushed();
      expect(
        ((await store.read('workspaceLayout') as Map)['areas']
            as Map)['notes']['state'],
        ['a.md'],
      );

      // The first application is gone before the second starts.
      first.dispose();
      calls.clear();
      opened.value = const [];
      final second = make();
      addTearDown(second.dispose);
      await second.restore(store: store);
      expect(calls, ['state', 'editor']);
      expect(opened.value, ['a.md']);
    });

    test('AREA-19: removing an editor takes it out at once, without the '
        'close question', () async {
      var asked = 0;
      final asking = TomAreaLayoutController(
        areas: [
          TomAreaRegistration(
            id: 'notes',
            title: () => 'Notes',
            icon: Icons.note,
          ),
        ],
        editorFor: (uri) async => StubEditor(uri),
        confirmClose: (_) async {
          asked++;
          return false;
        },
      );
      addTearDown(asking.dispose);
      await asking.restore();
      final a = (await asking.openEditorFor(_uri('a.md')))!;
      final b = (await asking.openEditorFor(_uri('b.md')))!;
      expect(await asking.closeEditor(b), isFalse);
      expect(asked, 1);

      expect(asking.removeEditor(b), isTrue);
      expect(asked, 1);
      expect(asking.panesOf('notes').single.editors, [a]);
      expect(asking.activeEditor.value, a);
      expect(asking.removeEditor(b), isFalse);
    });

    test('AREA-20: resetting keeps the editor in front of the active pane '
        'in front', () async {
      await layout.restore();
      final a = (await layout.openEditorFor(_uri('a.md')))!;
      final b = (await layout.openEditorFor(_uri('b.md')))!;
      layout.splitRight(editor: b);
      final c = (await layout.openEditorFor(_uri('c.md')))!;
      layout.bringToFront(b);
      layout.resetLayout();
      final pane = layout.panesOf('notes').single;
      expect(pane.editors, [a, b, c]);
      expect(pane.activeEditor, b);
      expect(layout.activeEditor.value, b);
    });

    test('AREA-15: resetting puts every area back to the defaults, keeps the '
        'editors and removes the stored layout', () async {
      final store = CountingStore();
      await layout.restore(store: store);
      final editor = await layout.openEditorFor(_uri('a.md'));
      layout
        ..splitRight(editor: StubEditor(_uri('b.md')))
        ..leftWidth = 500;
      await layout.flushed();
      layout.resetLayout();
      await layout.flushed();
      expect(layout.leftWidth, 280);
      expect(layout.panesOf('notes'), hasLength(1));
      expect(layout.panesOf('notes').single.editors.first, editor);
      expect(await store.read('workspaceLayout'), isNull);
    });
  });

  group('the right panel', () {
    test('RIGHT-H1: a right-panel tab\'s harmonium is global — the same in '
        'every area — and kept with the layout', () async {
      final store = ForgeMemoryStateStore();
      await layout.restore(store: store);
      const tab = TomAreaTab.sections(
        id: 'activity',
        title: _activity,
        icon: Icons.notifications,
        sections: [],
      );
      const pinned = TomHarmoniumLayout(
        open: {'annotations', 'notifications'},
        pinned: {'annotations'},
      );
      layout.setHarmonium(TomAreaPanel.right, tab, pinned);
      layout.selectArea('board');
      expect(layout.harmonium(TomAreaPanel.right, tab), pinned);
      await layout.flushed();

      final next = StubApplication();
      addTearDown(next.dispose);
      await next.controller.restore(store: store);
      expect(next.controller.harmonium(TomAreaPanel.right, tab), pinned);
    });

    test('RIGHT-R1: revealing a right-panel tab shows the panel and brings '
        'the tab to front', () async {
      await layout.restore();
      layout.toggleRightPanel();
      expect(layout.isRightShown, isFalse);
      layout.revealRightTab('activity');
      expect(layout.isRightShown, isTrue);
      expect(layout.rightPanel.frontTabId, 'activity');
      expect(layout.takeRightReveal(), isTrue);
      expect(layout.takeRightReveal(), isFalse, reason: 'answered once');
    });
  });
}

String _activity() => 'Activity';
