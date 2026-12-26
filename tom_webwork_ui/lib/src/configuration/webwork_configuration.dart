/// The session's configuration (D4 §2.1, C17): Webwork's descriptions over
/// the two settings bindings, the values service the tiles edit, the editor
/// registry with the panels of the groups `tom_configuration_ui` has no
/// editor for, and the kit module that registers all of it with the kit.
library;

import 'package:material_ui/material_ui.dart';
import 'package:tom_core_storage/settings.dart' show TomIdentity;
import 'package:tom_configuration_ui/tom_configuration_ui.dart';
import 'package:tom_forge_core/tom_forge_core.dart';
import 'package:tom_forge_kit/tom_forge_kit.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';

import '../content/attachment.dart' show webworkUiScope;
import '../shell/app_state.dart';
import '../shell/panels/account_settings_sections.dart';
import '../shell/panels/agent_tools_settings_section.dart';
import '../shell/panels/cache_settings_section.dart';
import '../shell/panels/device_settings_sections.dart';
import '../shell/panels/location_settings_sections.dart';
import '../shell/panels/scripting_settings_section.dart';
import '../shell/panels/settings_panel.dart';
import '../shell/shell_actions.dart' show WebworkLocationBrowser;
import 'configuration_descriptions.dart';
import 'panel_setting.dart';
import 'settings_binding.dart';

/// The text scope Webwork's descriptions are read under.
ForgeTextScope webworkConfigurationTextScope() =>
    ForgeTextScope(webworkUiScope());

/// The panels of the groups drawn by their own widgets, by panel id.
final Map<String, WidgetBuilder> webworkConfigurationPanels = {
  WebworkConfigurationIds.locations: (_) =>
      const WebworkLocationsSettingsSection(),
  WebworkConfigurationIds.sync: (_) => const WebworkSyncSettingsSection(),
  WebworkConfigurationIds.collaboration: (_) =>
      const WebworkCollaborationSettingsSection(),
  WebworkConfigurationIds.ai: (_) => const WebworkAiSettingsSection(),
  WebworkConfigurationIds.scripting: (_) =>
      const WebworkScriptingSettingsSection(),
  WebworkConfigurationIds.agentTools: (_) =>
      const WebworkAgentToolsSettingsSection(),
  WebworkConfigurationIds.keys: (_) => const WebworkKeysSettingsSection(),
  WebworkConfigurationIds.tokens: (_) => const WebworkTokensSettingsSection(),
  WebworkConfigurationIds.cache: (_) => const WebworkCacheSettingsSection(),
  WebworkConfigurationIds.deviceLocations: (_) =>
      const WebworkDeviceLocationsSettingsSection(),
  WebworkConfigurationIds.layout: (_) => const WebworkLayoutSettingsSection(),
  WebworkConfigurationIds.aiTrail: (_) => const WebworkAiTrailSettingsSection(),
  WebworkConfigurationIds.logs: (_) =>
      const WebworkDiagnosticsSettingsSection(),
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

  /// The user settings' groups, kept in the settings container.
  late final WebworkSettingsBinding userBinding = WebworkSettingsBinding(
    WebworkSettingsBinding.userSettings,
    {
      WebworkRoamingPreferences.groupName: WebworkSettingsGroupAdapter(
        read: () => app.preferences.preferences.toMap(),
        write: (document) async {
          await app.preferences.apply(
            WebworkRoamingPreferences.fromMap(document ?? const {}),
          );
        },
        changes: app.preferences,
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
          };
        },
        write: (document) async {
          final annotations = app.annotations;
          if (annotations == null) return;
          final id = (document?['authorId'] as String? ?? '').trim();
          await annotations.applyIdentity(
            TomIdentity(
              displayName: (document?['displayName'] as String? ?? '').trim(),
              // An empty id is the sentinel, never a second spelling of
              // "unknown" (D11 §1.2).
              authorId: id.isEmpty ? TomIdentity.unknownAuthorId : id,
            ),
          );
        },
        changes: app.annotations,
      ),
      WebworkNotificationSettings.groupName: WebworkSettingsGroupAdapter(
        read: () => app.notificationSettings.value.toMap(),
        write: (document) async {
          final next = WebworkNotificationSettings.fromMap(
            _withQuietHours(document ?? const {}),
          );
          app.notificationSettings.value = next;
          await app.persistNotificationSettings?.call(next);
        },
        changes: app.notificationSettings,
      ),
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
        },
        write: (document) async {
          final name = document?['themeOverride'] as String?;
          await app.device.applyThemeOverride(
            name == null || name.isEmpty ? null : WebworkThemeMode.parse(name),
          );
        },
        changes: app.device,
      ),
      WebworkDeviceDocuments.formula: WebworkSettingsGroupAdapter(
        read: () => {
          if (app.formulaBackend case final choice?) 'backend': choice.selected,
        },
        write: (document) async {
          final choice = app.formulaBackend;
          final id = document?['backend'] as String?;
          if (choice == null || id == null) return;
          await choice.select(id);
        },
      ),
    },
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
  }
}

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
  ];
}
