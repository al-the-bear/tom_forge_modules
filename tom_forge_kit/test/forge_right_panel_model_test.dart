/// The right panel an application keeps across its areas: the global tabs
/// stay, the active area adds its own; a global tab gets a badge when
/// something arrives while an area's tab is in front; an area's tab and its
/// subpanels start collapsed the first time the area opens, and the layout is
/// remembered per area.
library;

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_forge_kit/tom_forge_kit.dart';

class _View extends ForgeView {
  _View(String title) : title = ValueNotifier(title);

  @override
  final ValueNotifier<String> title;

  @override
  ValueListenable<String?> get titleExtension => ValueNotifier(null);

  @override
  IconData get icon => Icons.circle;

  @override
  ForgeComponentSizeHints get sizeHints => const ForgeComponentSizeHints();

  @override
  Widget buildMain(BuildContext context) => Text(title.value);

  @override
  Widget buildCopy(BuildContext context) => buildMain(context);
}

ForgeRightPanelTab _tab(String id, List<String> subpanels) =>
    ForgeRightPanelTab(
      id: id,
      title: id,
      icon: Icons.tab,
      subpanels: [
        for (final s in subpanels)
          ForgeRightPanelSubpanel(id: s, view: _View(s)),
      ],
    );

ForgeRightPanelModel _model({ForgeStateStore? store}) {
  final model =
      ForgeRightPanelModel(
          globalTabs: [
            _tab('notifications', ['inbox']),
            _tab('messages', ['threads', 'people']),
          ],
          store: store,
        )
        ..setAreaTabs('review', [
          _tab('review', ['outline', 'items']),
        ])
        ..setAreaTabs('todos', [
          _tab('todo', ['details']),
        ]);
  return model;
}

List<String> _ids(ForgeRightPanelModel m) => [for (final t in m.tabs) t.id];

void main() {
  group('FRP: area tabs beside the global tabs', () {
    test('FRP-1: without an area only the global tabs show; an area adds its '
        'tabs after them while it is active, and they go with it', () {
      final m = _model();
      expect(_ids(m), ['notifications', 'messages']);
      expect(m.frontTabId, 'notifications');

      m.activateArea('review');
      expect(_ids(m), ['notifications', 'messages', 'review']);
      m.activateArea('todos');
      expect(_ids(m), ['notifications', 'messages', 'todo']);
      m.activateArea(null);
      expect(_ids(m), ['notifications', 'messages']);
    });

    test('FRP-2: the area tabs change while the area is active show at '
        'once; a tab id used twice is refused', () {
      final m = _model()..activateArea('review');
      m.setAreaTabs('review', [
        _tab('review', ['outline']),
        _tab('x', []),
      ]);
      expect(_ids(m), ['notifications', 'messages', 'review', 'x']);
      expect(
        () => m.setAreaTabs('todos', [_tab('messages', [])]),
        throwsArgumentError,
      );
    });

    test('FRP-3: when the area goes, an area tab in front gives way to the '
        'first global tab', () {
      final m = _model()..activateArea('review');
      m.bringToFront('review');
      expect(m.frontTabId, 'review');
      m.activateArea(null);
      expect(m.frontTabId, 'notifications');
    });
  });

  group('FRP: badges on the global tabs', () {
    test('FRP-4: an arrival on a global tab while an area tab is in front '
        'badges it; bringing it to front clears the badge', () {
      final m = _model()..activateArea('review');
      m.bringToFront('review');
      m.notifyArrival('notifications');
      m.notifyArrival('notifications');
      m.notifyArrival('messages');
      expect(m.badge('notifications').value, 2);
      expect(m.badge('messages').value, 1);

      m.bringToFront('notifications');
      expect(m.badge('notifications').value, 0);
      expect(m.badge('messages').value, 1);
    });

    test('FRP-5: no badge while a global tab is in front; an area tab takes '
        'no badge', () {
      final m = _model()..activateArea('review');
      m.notifyArrival('messages');
      expect(m.frontTabId, 'notifications');
      expect(m.badge('messages').value, 0);
      expect(() => m.badge('review'), throwsArgumentError);
      m.notifyArrival('review');
    });

    test('FRP-6: a badged tab that comes to front because the area went is '
        'cleared', () {
      final m = _model()..activateArea('review');
      m.bringToFront('review');
      m.notifyArrival('notifications');
      m.activateArea(null);
      expect(m.frontTabId, 'notifications');
      expect(m.badge('notifications').value, 0);
    });
  });

  group('FRP: the layout per area', () {
    test('FRP-7: the first time an area opens its tab stays behind and its '
        'subpanels are closed; the global tabs keep what they showed', () {
      final m = _model();
      m.bringToFront('messages');
      m.setSubpanelOpen('messages', 'people', false);
      expect(m.isSubpanelOpen('messages', 'threads'), isTrue);

      m.activateArea('review');
      expect(m.frontTabId, 'messages');
      expect(m.isSubpanelOpen('review', 'outline'), isFalse);
      expect(m.isSubpanelOpen('review', 'items'), isFalse);
      expect(m.isSubpanelOpen('messages', 'threads'), isTrue);
      expect(m.isSubpanelOpen('messages', 'people'), isFalse);
    });

    test('FRP-8: each area keeps its own front tab, open subpanels and '
        'sizes', () {
      final m = _model()..activateArea('review');
      m.bringToFront('review');
      m.setSubpanelOpen('review', 'items', true);
      m.setSubpanelSize('review', 'items', 333);

      m.activateArea('todos');
      expect(m.frontTabId, 'notifications');
      m.bringToFront('todo');
      m.setSubpanelOpen('todo', 'details', true);

      m.activateArea('review');
      expect(m.frontTabId, 'review');
      expect(m.isSubpanelOpen('review', 'items'), isTrue);
      expect(m.isSubpanelOpen('review', 'outline'), isFalse);
      expect(m.subpanelSize('review', 'items'), 333);

      m.activateArea('todos');
      expect(m.frontTabId, 'todo');
      expect(m.isSubpanelOpen('todo', 'details'), isTrue);
    });

    test(
      'FRP-9: the layouts are stored through the state store and come '
      'back on restore, not before; nothing is written before restore',
      () async {
        final store = ForgeMemoryStateStore();
        final m = _model(store: store);
        m.activateArea('review');
        m.bringToFront('review');
        await store.flushed();
        expect(await store.read(ForgeRightPanelModel.defaultStoreKey), isNull);

        await m.restore();
        m.bringToFront('review');
        m.setSubpanelOpen('review', 'outline', true);
        m.setSubpanelSize('review', 'outline', 120);
        await Future<void>.delayed(Duration.zero);
        await store.flushed();
        expect(
          await store.read(ForgeRightPanelModel.defaultStoreKey),
          isA<Map<String, Object?>>(),
        );

        final again = _model(store: store);
        await again.restore();
        again.activateArea('review');
        expect(again.frontTabId, 'review');
        expect(again.isSubpanelOpen('review', 'outline'), isTrue);
        expect(again.subpanelSize('review', 'outline'), 120);
      },
    );

    test(
      'FRP-10: a stored document that is not a layout map is ignored',
      () async {
        final store = ForgeMemoryStateStore();
        await store.write(ForgeRightPanelModel.defaultStoreKey, 'garbage');
        final m = _model(store: store);
        await m.restore();
        expect(m.frontTabId, 'notifications');
        expect(m.isSubpanelOpen('notifications', 'inbox'), isTrue);
      },
    );
  });

  test('FRP-11: the model notifies its listeners on every change', () {
    final m = _model();
    var calls = 0;
    m.addListener(() => calls++);
    m
      ..activateArea('review')
      ..bringToFront('review')
      ..setSubpanelOpen('review', 'items', true)
      ..setSubpanelSize('review', 'items', 200);
    expect(calls, 4);
    m.activateArea('review');
    expect(calls, 4);
  });

  test('FRP-12: a model disposed while its restore reads does nothing more',
      () async {
    final store = ForgeMemoryStateStore();
    final m = _model(store: store);
    final restoring = m.restore();
    m.dispose();
    // Before the fix, the restore notified the disposed model and threw.
    await restoring;
  });
}
