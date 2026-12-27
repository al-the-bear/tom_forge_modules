/// Advice on a value while it is typed (`ForgeSetting.advisor`): the text,
/// multiline text, string-list and string-map editors show the advisor's
/// answer under their input as the user types, without refusing or writing
/// the value.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tom_configuration_ui/tom_configuration_ui.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart'
    show TomTextResourceProvider;
import 'package:tom_forge_core/tom_forge_core.dart';
import 'package:tom_forge_kit/tom_forge_kit.dart';

import 'support/library_texts.dart';

const _advisorId = 'demo.plaintext';

const _locator = ForgeStringSetting(
  id: 'locator',
  storage: ForgeSettingStorage('demo.advice', path: ['locator']),
  label: ForgeText.literal('Locator'),
  advisor: _advisorId,
);

const _notes = ForgeStringSetting(
  id: 'notes',
  storage: ForgeSettingStorage('demo.advice', path: ['notes']),
  label: ForgeText.literal('Notes'),
  multiline: true,
  advisor: _advisorId,
);

const _targets = ForgeStringListSetting(
  id: 'targets',
  storage: ForgeSettingStorage('demo.advice', path: ['targets']),
  label: ForgeText.literal('Targets'),
  advisor: _advisorId,
);

const _remotes = ForgeStringMapSetting(
  id: 'remotes',
  storage: ForgeSettingStorage('demo.advice', path: ['remotes']),
  label: ForgeText.literal('Remotes'),
  allowEmptyValues: true,
  advisor: _advisorId,
);

const _plain = ForgeStringSetting(
  id: 'plain',
  storage: ForgeSettingStorage('demo.advice', path: ['plain']),
  label: ForgeText.literal('No advisor'),
);

final _description = ForgeConfigurationDescription(
  id: 'demo.advice',
  title: const ForgeText.literal('Advice'),
  sections: [
    ForgeSettingsSection(
      id: 'advice',
      title: const ForgeText.literal('Advice'),
      settings: const [_locator, _notes, _targets, _remotes, _plain],
    ),
  ],
);

Finder _entry(ForgeSetting<Object> setting) => find.byKey(
  ValueKey('forge.configuration.setting.${forgeSettingEntryKey(setting)}'),
);

Finder _advice(ForgeSetting<Object> setting) =>
    find.byKey(ValueKey('forge.configuration.advice.${setting.id}'));

Finder _field(ForgeSetting<Object> setting, {int at = 0}) => find
    .descendant(of: _entry(setting), matching: find.byType(TextField))
    .at(at);

void main() {
  setUp(
    () => TomTextResourceProvider.setAppResourceProvider(
      TomTextResourceProvider.from(libraryTexts()),
    ),
  );
  tearDown(TomTextResourceProvider.clearAppResourceProvider);

  testWidgets('the editors show the advice while a value is typed, and '
      'nothing is refused or written by it', (tester) async {
    tester.view.physicalSize = const Size(1000, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final asked = <(String, Object?, String?)>[];
    final values = ForgeConfigurationValues(
      ForgeMemoryStateStore(),
      descriptions: [_description],
      hooks: ForgeSettingHooks(
        advisors: [
          ForgeCallbackAdvisor(
            id: _advisorId,
            onAdvise: (context, draft) {
              asked.add((context.setting.id, draft, context.key));
              final typed = context.key ?? (draft is String ? draft : '');
              return typed.endsWith('.yaml')
                  ? const ForgeStatusInfo(
                      level: ForgeStatusLevel.warning,
                      message: ForgeText.literal(
                        'A plaintext bundle: anyone who can read the '
                        'repository can read it',
                      ),
                    )
                  : null;
            },
          ),
        ],
      ),
    );
    addTearDown(values.dispose);
    expect(_description.problems(hooks: values.hooks), isEmpty);
    await tester.runAsync(values.load);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ForgeConfigurationScope(
            values: values,
            child: SingleChildScrollView(
              child: ForgeConfigurationTile.of(
                ForgeConfigurationSectionRef(
                  _description,
                  _description.sections.single,
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    for (final ForgeSetting<Object> setting in [
      _locator,
      _notes,
      _targets,
      _remotes,
      _plain,
    ]) {
      expect(_advice(setting), findsNothing, reason: setting.id);
    }

    // A single-line text: the advice follows the text as it is typed.
    await tester.enterText(_field(_locator), 'git@host:team/notes.yaml');
    await tester.pump();
    expect(_advice(_locator), findsOneWidget);
    expect(
      find.descendant(
        of: _advice(_locator),
        matching: find.textContaining('plaintext bundle'),
      ),
      findsOneWidget,
    );
    await tester.enterText(_field(_locator), 'git@host:team/notes.kdbx');
    await tester.pump();
    expect(_advice(_locator), findsNothing);

    // A multiline text.
    await tester.enterText(_field(_notes), 'see backup.yaml');
    await tester.pump();
    expect(_advice(_notes), findsOneWidget);

    // A string list: the item typed in the add field, not yet added.
    await tester.enterText(_field(_targets), 'sync/plain.yaml');
    await tester.pump();
    expect(_advice(_targets), findsOneWidget);
    expect(asked.last.$1, 'targets');
    expect(asked.last.$2, ['sync/plain.yaml']);
    expect(asked.last.$3, 'sync/plain.yaml');
    expect(values.valueOf(_targets), isEmpty);
    await tester.enterText(_field(_targets), '');
    await tester.pump();
    expect(_advice(_targets), findsNothing);

    // A string map: the key typed for a new entry, then a value typed.
    await tester.enterText(_field(_remotes), 'mirror.yaml');
    await tester.pump();
    expect(_advice(_remotes), findsOneWidget);
    expect(asked.last.$3, 'mirror.yaml');
    expect(values.valueOf(_remotes), isEmpty);
    await tester.enterText(_field(_remotes), 'mirror');
    await tester.tap(
      find.byKey(const ValueKey('forge.configuration.map.remotes.add')),
    );
    await tester.pumpAndSettle();
    await tester.runAsync(values.flushed);
    await tester.pumpAndSettle();
    expect(values.valueOf(_remotes), {'mirror': ''});
    expect(_advice(_remotes), findsNothing);
    // The entry's value field comes first, the new-key field after it.
    await tester.enterText(_field(_remotes), 'https://example/x');
    await tester.pump();
    expect(asked.last.$3, 'mirror');
    expect(_advice(_remotes), findsNothing);

    // The advice never refused anything: no error text under the fields.
    expect(find.textContaining('not valid'), findsNothing);
    expect(_advice(_plain), findsNothing);
  });
}
