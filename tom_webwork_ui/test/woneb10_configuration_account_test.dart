/// 06_woneb10: the Configuration and Account areas (D4 §2.1, §5, C17).
///
/// - C1: Configuration shows the settings groups as tiles in one column in
///   the left panel only — the synced groups, this device's, the area
///   documents and the active document's properties — and the middle panel
///   keeps what it showed; no settings page opens;
/// - C2: the kit has Webwork's descriptions and bindings;
/// - C3: a typed setting writes through the group's controller: the theme,
///   the default categories, the author id, a notification switch, the
///   device theme;
/// - C4: a group with nothing to configure has no tile;
/// - A1: Account shows identity, tokens, the sign-in and the teams to come;
/// - G1: the tiles and the button follow their grades.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tom_forge_core/tom_forge_core.dart' show ForgeSetting;
import 'package:tom_core_storage/settings.dart';
import 'package:tom_core_storage/testing.dart';
import 'package:tom_forge_kit/tom_forge_kit.dart';
import 'package:tom_kdbx_store/tom_kdbx_store.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';
import 'package:tom_webwork_ui/tom_webwork_ui.dart';

const locator = 'mem:/data/notes.webwork';
const idRoot = '0b0a0000-0000-4000-9000-000000000001';

final class _Store extends TomAnnotationStoreBase {
  _Store(this.scope);

  @override
  final TomAnnotationScope scope;

  @override
  Future<void> loadAll() async {}

  @override
  Future<void> persist(Set<String> sections) async {}

  @override
  Future<void> retireSource() async {}
}

class Harness {
  Harness() {
    app.preferences.persist = (value) async {
      preferences.add(value);
      return true;
    };
    app.persistNotificationSettings = (value) async {
      notifications.add(value);
      return true;
    };
    app.device.persistThemeOverride = (mode) async {
      themes.add(mode);
      return true;
    };
  }

  final preferences = <WebworkRoamingPreferences>[];
  final notifications = <WebworkNotificationSettings>[];
  final themes = <WebworkThemeMode?>[];
  final identities = <TomIdentity>[];

  late final WebworkAppState app = () {
    final keys = WebworkKeyController(
      provider: TomKdbxKeyProvider(),
      store: TomInMemoryKeyStore(),
    );
    return WebworkAppState(
      workspace: WebworkWorkspaceController(),
      lifecycle: WebworkLifecycleController(
        keys: keys,
        backends: [TomMemoryStorage(TomMemoryRemote())],
      ),
      keys: keys,
      annotations: TomAnnotationController(
        scopeFor: webworkAnnotationScopeFor,
        settings: TomCollaborationSettings(),
        identity: TomIdentity.unknown,
        createStore: (scope, backend, form) =>
            TomAnnotationStoreResult(_Store(scope)),
        persistIdentity: (next) async {
          identities.add(next);
          return true;
        },
      ),
    );
  }();
}

Future<void> pumpShell(WidgetTester tester, WebworkAppState app) async {
  tester.view.physicalSize = const Size(1600, 1000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  addTearDown(app.dispose);
  await tester.pumpWidget(
    MaterialApp(
      home: WebworkAppScope(
        state: app,
        child: const Scaffold(body: SafeArea(child: WebworkShell())),
      ),
    ),
  );
  await tester.runAsync(() => app.areaLayout.restore());
  await tester.pumpAndSettle();
}

void openDocument(WebworkAppState app) {
  app.workspace.openDocument(
    WebworkOpenDocument(
      locator: locator,
      document: WebworkDocument.of(
        rootId: idRoot,
        sections: [
          WebworkSection(
            id: idRoot,
            headline: 'Notes',
            type: WebworkBodyKind.richtext,
            content: const {'text': 'Body.'},
          ),
        ],
      ),
    ),
  );
  app.tabs.openSection(locator: locator, sectionId: idRoot);
}

/// The tile of group [group] (`webwork.<group>`, its one section [group]).
Finder tileOf(String group) =>
    find.byKey(ValueKey('forge.configuration.tile.webwork.$group/$group'));

/// The setting [settingId] of description [descriptionId].
ForgeSetting<Object> settingOf(String descriptionId, String settingId) =>
    webworkConfigurationDescriptions
        .singleWhere((d) => d.id == descriptionId)
        .settings
        .singleWhere((s) => s.id == settingId);

/// Drags [panel]'s list until [target] is built (a list builds only what
/// is near the screen).
Future<void> reveal(WidgetTester tester, Finder panel, Finder target) async {
  for (var i = 0; i < 40 && target.evaluate().isEmpty; i++) {
    await tester.drag(panel, const Offset(0, -400));
    await tester.pumpAndSettle();
  }
}

Future<void> showConfiguration(WidgetTester tester, WebworkAppState app) async {
  app.showConfiguration();
  await tester.pump();
  await tester.runAsync(() => app.configuration.load());
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('C1: the groups as tiles in the left panel; the middle panel '
      'keeps what it showed', (tester) async {
    final h = Harness();
    await pumpShell(tester, h.app);
    openDocument(h.app);
    await tester.pumpAndSettle();
    final before = [for (final t in h.app.tabs.tabEditors) t.tab];

    await showConfiguration(tester, h.app);
    expect(find.byKey(WebworkConfigurationPanel.panelKey), findsOneWidget);
    // No settings page in the editing area: the tabs are as they were.
    expect([for (final t in h.app.tabs.tabEditors) t.tab], before);
    expect(find.text('Notes'), findsWidgets);
    final panel = find.byKey(WebworkConfigurationPanel.panelKey);
    // One column: the tiles are stacked, never side by side.
    final preferences = tester.getRect(tileOf('preferences'));
    final notifications = tester.getRect(tileOf('notifications'));
    expect(notifications.left, preferences.left);
    expect(notifications.top, greaterThan(preferences.top));
    for (final id in ['preferences', 'notifications', 'appearance']) {
      final tile = find.descendant(of: panel, matching: tileOf(id));
      await reveal(tester, panel, tile);
      expect(tile, findsOneWidget, reason: id);
    }

    // The active document's properties, at the end.
    final button = find.byKey(WebworkConfigurationPanel.documentPropertiesKey);
    await reveal(tester, panel, button);
    expect(button, findsOneWidget);
  });

  testWidgets('C2: the kit has the descriptions and the bindings', (
    tester,
  ) async {
    final h = Harness();
    await pumpShell(tester, h.app);
    final api = h.app.kitApi;
    expect(
      [for (final d in forgeConfigurationDescriptionsOf(api)) d.id],
      containsAll([
        WebworkConfigurationIds.preferences,
        WebworkConfigurationIds.notifications,
        WebworkConfigurationIds.identity,
        WebworkConfigurationIds.appearance,
        WebworkConfigurationIds.keys,
      ]),
    );
    expect(
      [for (final b in forgeConfigurationBindingsOf(api)) b.id],
      [
        WebworkSettingsBinding.userSettings,
        WebworkSettingsBinding.deviceSettings,
      ],
    );
  });

  testWidgets('C3: typed settings write through their groups', (tester) async {
    final h = Harness();
    await pumpShell(tester, h.app);
    await showConfiguration(tester, h.app);
    final values = h.app.configuration.values;

    await tester.runAsync(() async {
      await values.set(
        settingOf(WebworkConfigurationIds.preferences, 'themeMode'),
        'dark',
      );
      await values.set(
        settingOf(WebworkConfigurationIds.preferences, 'defaultCategories'),
        ['docs', 'api'],
      );
      await values.set(
        settingOf(WebworkConfigurationIds.identity, 'authorId'),
        'alexis',
      );
      await values.set(
        settingOf(WebworkConfigurationIds.notifications, 'reminders.system'),
        false,
      );
      await values.set(
        settingOf(WebworkConfigurationIds.appearance, 'themeOverride'),
        'light',
      );
      await values.flushed();
    });
    await tester.pumpAndSettle();

    expect(h.app.preferences.preferences.themeMode, WebworkThemeMode.dark);
    expect(h.preferences.last.themeMode, WebworkThemeMode.dark);
    expect(
      h.app.preferences.preferences.canonicalCategories,
      containsAll(['docs', 'api']),
    );
    expect(h.app.annotations!.identity.authorId, 'alexis');
    expect(h.identities.last.authorId, 'alexis');
    expect(
      h.app.notificationSettings.value
          .sourceSetting(WebworkNotificationSource.reminders)
          .system,
      isFalse,
    );
    expect(h.notifications, isNotEmpty);
    expect(h.app.device.themeOverride, WebworkThemeMode.light);
    expect(h.themes.last, WebworkThemeMode.light);

    // A change made elsewhere is shown: the tile reads the controller.
    await tester.runAsync(
      () => h.app.preferences.apply(
        h.app.preferences.preferences.copyWith(
          themeMode: WebworkThemeMode.light,
        ),
      ),
    );
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pumpAndSettle();
    expect(
      values.valueOf(
        settingOf(WebworkConfigurationIds.preferences, 'themeMode'),
      ),
      'light',
    );
  });

  testWidgets('C4: a group with nothing to configure has no tile', (
    tester,
  ) async {
    final h = Harness();
    await pumpShell(tester, h.app);
    await showConfiguration(tester, h.app);
    final configuration = h.app.configuration;
    // No script host, no cache, no log, no AI windows, no token keeper.
    for (final id in [
      WebworkConfigurationIds.scripting,
      WebworkConfigurationIds.cache,
      WebworkConfigurationIds.logs,
      WebworkConfigurationIds.ai,
      WebworkConfigurationIds.tokens,
    ]) {
      expect(configuration.isAvailable(id), isFalse, reason: id);
    }
    expect(tileOf('scripting'), findsNothing);
    expect(tileOf('cache'), findsNothing);
  });

  testWidgets('A1: identity, sign-in and the teams to come', (tester) async {
    final h = Harness();
    await pumpShell(tester, h.app);
    h.app.areaLayout.showPinned(TomPinnedAreaKind.account);
    await tester.pump();
    await tester.runAsync(() => h.app.configuration.load());
    await tester.pumpAndSettle();
    expect(find.byKey(WebworkAccountPanel.panelKey), findsOneWidget);
    expect(tileOf('identity'), findsOneWidget);
    expect(find.byKey(WebworkAccountPanel.teamsKey), findsOneWidget);
    // The status line no longer carries the sign-in.
    expect(find.byKey(const Key('tom-sign-in')), findsNothing);
  });

  testWidgets('G1: the tiles and the button follow their grades', (
    tester,
  ) async {
    await withAuthGrades(
      {
        'tom_webwork_ui.configuration.webworkPreferencesPanel':
            TomAuthState.none,
        'tom_webwork_ui.configuration.documentPropertiesButton':
            TomAuthState.disabled,
      },
      () async {
        final h = Harness();
        await pumpShell(tester, h.app);
        openDocument(h.app);
        await tester.pumpAndSettle();
        await showConfiguration(tester, h.app);
        // Graded none: the tile is there and draws nothing.
        expect(tileOf('preferences'), findsOneWidget);
        expect(
          find.descendant(
            of: tileOf('preferences'),
            matching: find.byType(Text),
          ),
          findsNothing,
        );
        final panel = find.byKey(WebworkConfigurationPanel.panelKey);
        final button = find.byKey(
          WebworkConfigurationPanel.documentPropertiesKey,
        );
        await reveal(tester, panel, button);
        expect(tester.widget<OutlinedButton>(button).onPressed, isNull);
      },
    );
  });
}
