/// The session's configuration (D4 §2.1, C17): Webwork's descriptions over
/// the two settings bindings, the values service the tiles edit with the
/// hooks the settings name, the editor registry with the panels of the
/// groups `tom_configuration_ui` has no editor for, and the kit module that
/// registers all of it with the kit.
library;

import 'package:material_ui/material_ui.dart';
import 'package:tom_core_storage/settings.dart' show TomIdentity;
import 'package:tom_configuration_ui/tom_configuration_ui.dart';
import 'package:tom_forge_core/tom_forge_core.dart';
import 'package:tom_forge_kit/tom_forge_kit.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';

import '../area_documents/area_documents.dart'
    show WebworkAreaDocumentsSettingsSection;
import '../content/attachment.dart' show webworkUiScope;
import '../shell/app_state.dart';
import '../shell/panels/account_settings_sections.dart';
import '../shell/panels/location_settings_sections.dart';
import '../shell/panels/settings_panel.dart';
import '../shell/shell_actions.dart' show WebworkLocationBrowser;
import 'configuration_descriptions.dart';
import 'configuration_group_wiring.dart';
import 'external_tools_section.dart';
import 'panel_setting.dart';
import 'settings_binding.dart';

/// The text scope Webwork's descriptions are read under.
ForgeTextScope webworkConfigurationTextScope() =>
    ForgeTextScope(webworkUiScope());

/// The panels of the groups drawn by their own widgets, by panel id.
final Map<String, WidgetBuilder> webworkConfigurationPanels = {
  WebworkConfigurationIds.locations: (_) =>
      const WebworkLocationsSettingsSection(),
  WebworkConfigurationIds.collaboration: (_) =>
      const WebworkCollaborationSettingsSection(),
  WebworkConfigurationIds.keys: (_) => const WebworkKeysSettingsSection(),
  WebworkConfigurationIds.tokens: (_) => const WebworkTokensSettingsSection(),
  WebworkConfigurationIds.deviceLocations: (_) =>
      const WebworkDeviceLocationsSettingsSection(),
  WebworkConfigurationIds.areaDocuments: (_) =>
      const WebworkAreaDocumentsSettingsSection(),
  WebworkConfigurationIds.externalTools: (_) =>
      const WebworkExternalToolsSettingsSection(),
};

/// The editors of Webwork's tiles: the standard ones and the panels.
ForgeSettingEditorRegistry webworkConfigurationEditors() =>
    ForgeSettingEditorRegistry.standard().copy()..register(
      webworkPanelSettingKind,
      webworkPanelEditor(webworkConfigurationPanels),
    );

/// The icons Webwork's sections name, as constants (the tiles draw icons
/// from constants only).
IconData? webworkConfigurationIcon(ForgeIconRef icon) {
  for (final candidate in const [
    Icons.palette_outlined,
    Icons.build_outlined,
    Icons.badge_outlined,
    Icons.computer_outlined,
    Icons.folder_open_outlined,
    Icons.sync,
    Icons.forum_outlined,
    Icons.auto_awesome_outlined,
    Icons.code,
    Icons.smart_toy_outlined,
    Icons.key_outlined,
    Icons.storage_outlined,
    Icons.folder_outlined,
    Icons.dashboard_outlined,
    Icons.timeline,
    Icons.functions,
    Icons.article_outlined,
    Icons.vpn_key_outlined,
    Icons.notifications_outlined,
    Icons.inventory_2_outlined,
    Icons.manage_search,
  ]) {
    if (candidate.codePoint == icon.codePoint) return candidate;
  }
  return forgeMaterialIconFor(icon);
}

/// The session's configuration: the bindings over the app state's settings
/// controllers and the values service over them.
class WebworkConfiguration {
  WebworkConfiguration(this.app);

  final WebworkAppState app;

  /// The adapters, hooks and write outcomes of the typed groups.
  late final WebworkConfigurationGroups groups = WebworkConfigurationGroups(
    app,
  );

  /// The user settings' groups, kept in the settings container.
  late final WebworkSettingsBinding userBinding = WebworkSettingsBinding(
    WebworkSettingsBinding.userSettings,
    {
      WebworkRoamingPreferences.groupName: WebworkSettingsGroupAdapter(
        read: () => {
          ...app.preferences.preferences.toMap(),
          ..._report(WebworkRoamingPreferences.groupName),
        },
        write: (document) async {
          final landed = await app.preferences.apply(
            WebworkRoamingPreferences.fromMap(_ownValues(document)),
          );
          groups.recordSaved(WebworkRoamingPreferences.groupName, landed);
        },
        changes: Listenable.merge([app.preferences, groups.outcomes]),
      ),
      webworkIdentityGroup: WebworkSettingsGroupAdapter(
        // What is not set is absent, so the tile reads it as the default
        // (an empty field) with nothing to reset.
        read: () {
          final identity = app.annotations?.identity;
          return {
            if (identity != null && !identity.isUnknown)
              'authorId': identity.authorId,
            if (identity != null && identity.displayName.isNotEmpty)
              'displayName': identity.displayName,
            ..._report(webworkIdentityGroup),
          };
        },
        write: (document) async {
          final annotations = app.annotations;
          if (annotations == null) return;
          final id = (document?['authorId'] as String? ?? '').trim();
          final landed = await annotations.applyIdentity(
            TomIdentity(
              displayName: (document?['displayName'] as String? ?? '').trim(),
              // An empty id is the sentinel, never a second spelling of
              // "unknown" (D11 §1.2).
              authorId: id.isEmpty ? TomIdentity.unknownAuthorId : id,
            ),
          );
          groups.recordSaved(webworkIdentityGroup, landed);
        },
        changes: Listenable.merge([?app.annotations, groups.outcomes]),
      ),
      WebworkNotificationSettings.groupName: WebworkSettingsGroupAdapter(
        read: () => {
          ...app.notificationSettings.value.toMap(),
          ..._report(WebworkNotificationSettings.groupName),
        },
        write: (document) async {
          final next = WebworkNotificationSettings.fromMap(
            _withQuietHours(_ownValues(document)),
          );
          app.notificationSettings.value = next;
          if (app.persistNotificationSettings case final persist?) {
            groups.recordSaved(
              WebworkNotificationSettings.groupName,
              await persist(next),
            );
          }
        },
        changes: Listenable.merge([app.notificationSettings, groups.outcomes]),
      ),
      ...groups.userAdapters,
    },
  );

  /// This device's documents, kept in the device file.
  late final WebworkSettingsBinding deviceBinding = WebworkSettingsBinding(
    WebworkSettingsBinding.deviceSettings,
    {
      WebworkDeviceDocuments.appearance: WebworkSettingsGroupAdapter(
        read: () => {
          if (app.device.themeOverride case final mode?)
            'themeOverride': mode.name,
          // The state line shows while this device overrides the synced
          // theme, or after a write that did not land.
          if (app.device.themeOverride != null ||
              groups.isUnsaved(WebworkDeviceDocuments.appearance))
            'report': {'note': true},
        },
        write: (document) async {
          final name = document?['themeOverride'] as String?;
          final landed = await app.device.applyThemeOverride(
            name == null || name.isEmpty ? null : WebworkThemeMode.parse(name),
          );
          groups.recordSaved(WebworkDeviceDocuments.appearance, landed);
        },
        changes: Listenable.merge([app.device, groups.outcomes]),
      ),
      WebworkDeviceDocuments.formula: WebworkSettingsGroupAdapter(
        read: () => {
          if (app.formulaBackend case final choice?) 'backend': choice.selected,
        },
        write: (document) async {
          final choice = app.formulaBackend;
          final id = document?['backend'] as String?;
          if (choice == null || id == null || id == choice.selected) return;
          groups.recordSaved(
            WebworkDeviceDocuments.formula,
            await choice.select(id),
          );
        },
        changes: groups.outcomes,
      ),
      WebworkDeviceDocuments.areaGathering: WebworkSettingsGroupAdapter(
        read: () => {
          for (final area in webworkItemAreaIds)
            area: app.gathering.modeOf(area).name,
        },
        write: (document) async {
          final landed = await app.gathering.applyModes({
            for (final area in webworkItemAreaIds)
              area:
                  WebworkGatheringMode.parse(document?[area]) ??
                  WebworkGatheringMode.loaded,
          });
          groups.recordSaved(WebworkDeviceDocuments.areaGathering, landed);
        },
        changes: Listenable.merge([app.gathering, groups.outcomes]),
      ),
      ...groups.deviceAdapters,
    },
  );

  /// `report.unsaved` while [group]'s last write did not land: its state
  /// line is shown only then.
  Map<String, Object?> _report(String group) => {
    if (groups.isUnsaved(group)) 'report': {'unsaved': true},
  };

  /// The hooks of every description: the typed groups' and the state lines
  /// of the groups adapted here.
  late final ForgeSettingHooks hooks = groups.hooks()
    ..addStatus(
      groups.unsavedStatus(
        'webwork.preferences.state',
        WebworkRoamingPreferences.groupName,
        const ForgeText.id(
          'configuration.webworkPreferencesPanel.unsavedMessage.text',
        ),
      ),
    )
    ..addStatus(
      groups.unsavedStatus(
        'webwork.identity.state',
        webworkIdentityGroup,
        const ForgeText.id(
          'configuration.webworkIdentityPanel.unsavedMessage.text',
        ),
      ),
    )
    ..addStatus(
      groups.unsavedStatus(
        'webwork.notifications.state',
        WebworkNotificationSettings.groupName,
        const ForgeText.id(
          'configuration.webworkNotificationsPanel.unsavedMessage.text',
        ),
      ),
    )
    ..addStatus(
      groups.followedStatus(
        'webwork.appearance.state',
        Listenable.merge([app.device, app.preferences, groups.outcomes]),
        _appearanceState,
      ),
    )
    ..addStatus(
      groups.followedStatus(
        'webwork.areaGathering.state',
        Listenable.merge([app.gathering, groups.outcomes]),
        _gatheringState,
      ),
    )
    ..addStatus(
      groups.followedStatus(
        'webwork.formula.state',
        groups.outcomes,
        _formulaState,
      ),
    );

  /// The override badge (D4 §5): what this device shows, and the synced
  /// theme it overrides; and a write that did not land.
  ForgeStatusInfo _appearanceState() {
    final textScope = webworkConfigurationTextScope();
    final unsaved = groups.isUnsaved(WebworkDeviceDocuments.appearance);
    final device = app.device.themeOverride;
    return ForgeStatusInfo(
      level: unsaved ? ForgeStatusLevel.warning : ForgeStatusLevel.info,
      message: device == null
          ? null
          : ForgeText.id(
              'configuration.webworkAppearancePanel.overrideMessage.text',
              params: {
                'device': _themeName(device),
                'synced': _themeName(app.preferences.preferences.themeMode),
              },
            ),
      items: [
        if (unsaved)
          ForgeStatusItem(
            level: ForgeStatusLevel.warning,
            text: textScope.text(
              'configuration.webworkAppearancePanel.unsavedMessage.text',
            ),
          ),
      ],
    );
  }

  /// The device index's size and the documents it holds, the reading while
  /// it runs, the locked documents it could not read; and a write that did
  /// not land.
  ForgeStatusInfo _gatheringState() {
    final textScope = webworkConfigurationTextScope();
    final gathering = app.gathering;
    final documents = gathering.index.documents.length;
    final locked = gathering.index.locked.length;
    final unsaved = groups.isUnsaved(WebworkDeviceDocuments.areaGathering);
    return ForgeStatusInfo(
      level: unsaved ? ForgeStatusLevel.warning : ForgeStatusLevel.info,
      items: [
        ForgeStatusItem(
          level: ForgeStatusLevel.info,
          text: textScope.texts.count(
            'gathering.indexSizeMessage',
            documents,
            params: {
              'count': documents,
              'size': textScope.text(
                'gathering.kilobytesText.label',
                params: {
                  'count': (gathering.indexSize / 1024).toStringAsFixed(1),
                },
              ),
            },
          ),
        ),
        if (gathering.reading)
          ForgeStatusItem(
            level: ForgeStatusLevel.info,
            text: textScope.text('gathering.readingText.label'),
          ),
        if (locked > 0)
          ForgeStatusItem(
            level: ForgeStatusLevel.info,
            text: textScope.texts.count(
              'gathering.lockedMessage',
              locked,
              params: {'count': locked},
            ),
          ),
        if (unsaved)
          ForgeStatusItem(
            level: ForgeStatusLevel.warning,
            text: textScope.text(
              'configuration.webworkAreaGatheringPanel.unsavedMessage.text',
            ),
          ),
      ],
    );
  }

  static ForgeText _themeName(WebworkThemeMode mode) => switch (mode) {
    WebworkThemeMode.system => const ForgeText.id(
      'configuration.webworkAppearancePanel.themeSystemOption.label',
    ),
    WebworkThemeMode.light => const ForgeText.id(
      'configuration.webworkAppearancePanel.themeLightOption.label',
    ),
    WebworkThemeMode.dark => const ForgeText.id(
      'configuration.webworkAppearancePanel.themeDarkOption.label',
    ),
  };

  /// The backend this session evaluates with, the one the next start will,
  /// and a choice that was not saved (D34 §4.5).
  ForgeStatusInfo _formulaState() {
    final textScope = webworkConfigurationTextScope();
    final choice = app.formulaBackend;
    if (choice == null) return ForgeStatusInfo.unknown;
    final unsaved = groups.isUnsaved(WebworkDeviceDocuments.formula);
    return ForgeStatusInfo(
      level: unsaved ? ForgeStatusLevel.warning : ForgeStatusLevel.info,
      message: ForgeText.id(
        'configuration.webworkFormulaPanel.sessionMessage.text',
        params: {'backend': _backendName(choice.active)},
      ),
      items: [
        if (choice.selected != choice.active)
          ForgeStatusItem(
            level: ForgeStatusLevel.info,
            text: textScope.text(
              'configuration.webworkFormulaPanel.nextStartMessage.text',
              params: {'backend': _backendName(choice.selected)},
            ),
          ),
        if (unsaved)
          ForgeStatusItem(
            level: ForgeStatusLevel.warning,
            text: textScope.text(
              'configuration.webworkFormulaPanel.unsavedMessage.text',
            ),
          ),
      ],
    );
  }

  static ForgeText _backendName(String id) => id == 'd4rt'
      ? const ForgeText.id('configuration.webworkFormulaPanel.d4rtOption.label')
      : const ForgeText.id(
          'configuration.webworkFormulaPanel.nativeOption.label',
        );

  /// The values the tiles edit, over the kit's state store and both
  /// bindings.
  late final ForgeConfigurationValues values = _makeValues();
  bool _valuesMade = false;

  ForgeConfigurationValues _makeValues() {
    _valuesMade = true;
    return ForgeConfigurationValues(
      app.kitApi.stateStore,
      descriptions: webworkConfigurationDescriptions,
      bindings: [userBinding, deviceBinding],
      hooks: hooks,
      textScopes: {
        for (final description in webworkConfigurationDescriptions)
          description.id: webworkConfigurationTextScope(),
      },
    );
  }

  Future<void>? _loading;

  /// Reads the values once; the panels wait for it.
  Future<void> load() => _loading ??= values.load();

  /// The description [id], or null.
  ForgeConfigurationDescription? descriptionOf(String id) {
    for (final description in webworkConfigurationDescriptions) {
      if (description.id == id) return description;
    }
    return null;
  }

  /// Whether group [id] has anything to configure on this build: a group
  /// with nothing to configure is absent rather than empty (D4 §5).
  bool isAvailable(String id) => switch (id) {
    WebworkConfigurationIds.identity ||
    WebworkConfigurationIds.collaboration => app.annotations != null,
    WebworkConfigurationIds.locations ||
    WebworkConfigurationIds.deviceLocations =>
      app.actions is WebworkLocationBrowser,
    WebworkConfigurationIds.tokens => app.tokens != null,
    WebworkConfigurationIds.keys => app.lifecycle.store.codecs.any(
      (codec) => codec.handles(WebworkDocumentFormat.kdbx),
    ),
    WebworkConfigurationIds.ai => app.ai.discoverWorkspaces != null,
    WebworkConfigurationIds.sync => true,
    WebworkConfigurationIds.scripting => app.scripts.isAvailable,
    WebworkConfigurationIds.cache => app.cache != null,
    WebworkConfigurationIds.aiTrail => app.aiTrail.isAvailable,
    WebworkConfigurationIds.logs => app.diagnosticsLog != null,
    WebworkConfigurationIds.appearance =>
      app.device.persistThemeOverride != null,
    WebworkConfigurationIds.formula => app.formulaBackend != null,
    _ => true,
  };

  /// Releases the bindings and the values service.
  void dispose() {
    userBinding.dispose();
    deviceBinding.dispose();
    if (_valuesMade) values.dispose();
    groups.dispose();
  }
}

/// [document] without the keys the tiles only read (`report`, `available`).
Map<String, Object?> _ownValues(Map<String, Object?>? document) => {
  for (final MapEntry(:key, :value) in (document ?? const {}).entries)
    if (key != 'report' && key != 'available') key: value,
};

/// Quiet hours are a pair: a document naming one end takes the default of
/// the other, so a tile can set one time at a time.
Map<String, Object?> _withQuietHours(Map<String, Object?> document) {
  final quiet = document['quietHours'];
  if (quiet is! Map) return document;
  return {
    ...document,
    'quietHours': {'from': '22:00', 'to': '07:00', ...quiet},
  };
}

/// The kit module that registers Webwork's descriptions and bindings, so
/// whatever reads the kit's configuration (Forge's configuration page in
/// Webforge, the command search) finds them.
class WebworkConfigurationModule extends ForgeKitModule
    implements ForgeModuleExtrasProvider {
  WebworkConfigurationModule(this.configuration);

  final WebworkConfiguration configuration;

  final ForgeTextScope _scope = webworkConfigurationTextScope();

  @override
  ForgeTextScope get textScope => _scope;

  @override
  String get displayName {
    final textScope = _scope;
    return textScope.text('configuration.moduleNameText.label');
  }

  @override
  void activate(ForgeKitApi api) {}

  @override
  void deactivate() {}

  @override
  List<ForgeEditor> get editors => const [];

  @override
  List<ForgeView> get views => const [];

  @override
  List<ForgeAction> get actions => const [];

  @override
  List<ForgeShortcutBinding> get shortcuts => const [];

  @override
  List<ForgeModuleExtra> get ownExtras => [
    ForgeConfigurationDescriptionsExtra(webworkConfigurationDescriptions),
    ForgeConfigurationBindingsExtra([
      configuration.userBinding,
      configuration.deviceBinding,
    ]),
    ForgeConfigurationHooksExtra(configuration.hooks),
  ];
}
