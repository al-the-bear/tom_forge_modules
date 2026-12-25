// UI authorization of configuration tiles and their settings (the workspace
// guideline ui_authorization.md, Forge's page beside it): a tile is the
// element `configuration.<description>Panel` of the module that contributed
// it, each setting a child named by its id and control. `none` is not
// shown, `disabled` is shown inactive without its value, `read` shows the
// value without editing.
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_configuration_ui/tom_configuration_ui.dart';
import 'package:tom_forge_core/tom_forge_core.dart';
import 'package:tom_forge_kit/tom_forge_kit.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

import 'support/library_texts.dart';

ForgeBoolSetting _flag(String id, String label) => ForgeBoolSetting(
  id: id,
  storage: ForgeSettingStorage('graded.$id'),
  label: ForgeText.literal(label),
);

final _open = _flag('open', 'Open flag');
final _hidden = _flag('hidden', 'Hidden flag');
final _locked = _flag('locked', 'Locked flag');
final _shown = _flag('shown', 'Shown flag');

ForgeConfigurationDescription _description(
  String id,
  String title,
  List<ForgeSetting<Object>> settings,
) => ForgeConfigurationDescription(
  id: id,
  title: ForgeText.literal(title),
  sections: [
    ForgeSettingsSection(
      id: id,
      title: ForgeText.literal(title),
      settings: settings,
    ),
  ],
);

final _editing = _description('editing', 'Editing', [
  _open,
  _hidden,
  _locked,
  _shown,
]);
final _secret = _description('secret', 'Secret', [_flag('s', 'Secret flag')]);
final _frozen = _description('frozen', 'Frozen', [_flag('f', 'Frozen flag')]);
final _archive = _description('archive', 'Archive', [
  _flag('a', 'Archive flag'),
]);

/// A description with two sections, the first holding a group.
final _grouped = ForgeConfigurationDescription(
  id: 'grouped',
  title: ForgeText.literal('Grouped'),
  sections: [
    ForgeSettingsSection(
      id: 'main',
      title: ForgeText.literal('Main'),
      settings: [
        _flag('plain', 'Plain flag'),
        ForgeSettingsGroup(
          id: 'advanced',
          title: ForgeText.literal('Advanced'),
          settings: [_flag('deep', 'Deep flag')],
        ),
        ForgeSettingsGroup(
          id: 'expert',
          title: ForgeText.literal('Expert'),
          settings: [_flag('deeper', 'Deeper flag')],
        ),
      ],
    ),
    ForgeSettingsSection(
      id: 'other',
      title: ForgeText.literal('Other'),
      settings: [_flag('elsewhere', 'Elsewhere flag')],
    ),
  ],
);

/// The descriptions' module is mounted under `left`.
const _grades = {
  'left.configuration.editingPanel.hiddenSwitch': TomAuthState.none,
  'left.configuration.editingPanel.lockedSwitch': TomAuthState.disabled,
  'left.configuration.editingPanel.shownSwitch': TomAuthState.read,
  'left.configuration.secretPanel': TomAuthState.none,
  'left.configuration.frozenPanel': TomAuthState.disabled,
  'left.configuration.archivePanel': TomAuthState.read,
};

Finder _graded(String settingId) =>
    find.byKey(ValueKey('forge.configuration.graded.$settingId'));

Finder _switchOf(String label) => find.descendant(
  of: find.ancestor(of: find.text(label), matching: find.byType(Row)).first,
  matching: find.byType(Switch),
);

void main() {
  late ForgeConfigurationValues values;

  setUp(() {
    installTexts(libraryTexts({
      'actions': {
        'notPermittedTooltip': {'tooltip': 'Not permitted'},
      },
    }));
  });
  tearDown(clearTexts);

  Future<void> pump(WidgetTester tester) async {
    tester.view.physicalSize = const Size(900, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final left = runInScopePath('left', () => ForgeTextScope());
    values = ForgeConfigurationValues(
      ForgeMemoryStateStore(),
      descriptions: [_editing, _secret, _frozen, _archive, _grouped],
      textScopes: {
        for (final id in const [
          'editing',
          'secret',
          'frozen',
          'archive',
          'grouped',
        ])
          id: left,
      },
    );
    addTearDown(values.dispose);
    await tester.runAsync(values.load);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ForgeConfigurationScope(
            values: values,
            child: ListView(children: forgeConfigurationTiles(values)),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('without grades every tile and setting is shown and editable', (
    tester,
  ) async {
    await pump(tester);
    for (final label in const [
      'Open flag',
      'Hidden flag',
      'Locked flag',
      'Shown flag',
      'Secret flag',
      'Frozen flag',
      'Archive flag',
    ]) {
      expect(find.text(label), findsOneWidget, reason: label);
    }
    expect(_graded('locked'), findsNothing);
    await tester.tap(_switchOf('Shown flag'));
    await tester.pumpAndSettle();
    expect(values.valueOf(_shown), isTrue);
  });

  testWidgets('settings: none is not shown, disabled shows the label '
      'without the value, read shows the value without editing', (
    tester,
  ) async {
    await withAuthGrades(_grades, () async {
      await pump(tester);

      // Full: as ever.
      await tester.tap(_switchOf('Open flag'));
      await tester.pumpAndSettle();
      expect(values.valueOf(_open), isTrue);

      // None.
      expect(find.text('Hidden flag'), findsNothing);

      // Disabled: the label alone, under the not-permitted tooltip.
      expect(find.text('Locked flag'), findsOneWidget);
      expect(
        find.descendant(of: _graded('locked'), matching: find.byType(Switch)),
        findsNothing,
      );
      expect(
        tester
            .widget<Tooltip>(
              find.descendant(
                of: _graded('locked'),
                matching: find.byType(Tooltip),
              ),
            )
            .message,
        'Not permitted',
      );

      // Read: the control is there and inert.
      final shownSwitch = find.descendant(
        of: _graded('shown'),
        matching: find.byType(Switch),
      );
      expect(shownSwitch, findsOneWidget);
      await tester.tap(shownSwitch, warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(values.valueOf(_shown), isFalse);
    });
  });

  testWidgets('tiles: none is not built, disabled and read narrow every '
      'setting of theirs', (tester) async {
    await withAuthGrades(_grades, () async {
      await pump(tester);

      // None: neither the tile's header nor its settings.
      expect(find.text('Secret'), findsNothing);
      expect(find.text('Secret flag'), findsNothing);

      // Disabled: the tile with its settings inactive, no values.
      expect(find.text('Frozen'), findsOneWidget);
      expect(find.text('Frozen flag'), findsOneWidget);
      expect(
        find.descendant(of: _graded('f'), matching: find.byType(Switch)),
        findsNothing,
      );

      // Read: the values, not editable.
      expect(find.text('Archive'), findsOneWidget);
      final archiveSwitch = find.descendant(
        of: _graded('a'),
        matching: find.byType(Switch),
      );
      expect(archiveSwitch, findsOneWidget);
      await tester.tap(archiveSwitch, warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(
        values.valueOf(_archive.settings.single as ForgeBoolSetting),
        isFalse,
      );
    });
  });

  testWidgets('sections and groups: a section of grade none is no tile, a '
      'group of grade none is left out with its settings, a read group '
      'narrows its settings', (tester) async {
    await withAuthGrades(
      const {
        'left.configuration.groupedPanel.otherSection': TomAuthState.none,
        'left.configuration.groupedPanel.mainSection.advancedSection':
            TomAuthState.none,
        'left.configuration.groupedPanel.mainSection.expertSection':
            TomAuthState.read,
      },
      () async {
        await pump(tester);
        expect(find.text('Main'), findsOneWidget);
        expect(find.text('Plain flag'), findsOneWidget);
        expect(find.text('Other'), findsNothing);
        expect(find.text('Elsewhere flag'), findsNothing);
        expect(find.text('Advanced'), findsNothing);
        expect(find.text('Deep flag'), findsNothing);
        expect(find.text('Expert'), findsOneWidget);
        expect(
          find.descendant(of: _graded('deeper'), matching: find.byType(Switch)),
          findsOneWidget,
        );
      },
    );
  });
}
