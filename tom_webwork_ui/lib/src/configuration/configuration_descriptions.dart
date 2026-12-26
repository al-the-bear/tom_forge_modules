/// Webwork's settings groups as configuration descriptions (D4 §2.1, §5,
/// C17): one description per D3 §1.2 group, each one section, so each is one
/// tile. A group whose values are plain typed settings is described setting
/// by setting and edited by `tom_configuration_ui`'s editors; a group whose
/// controls it has no editor for (a list with add and forget, a key typed
/// twice, a measured cache) is one [WebworkPanelSetting] edited by the
/// group's own panel.
///
/// The values are kept where they are today, through the two bindings of
/// `settings_binding.dart`: the user settings (`webwork.userSettings`, the
/// settings container) and this device's (`webwork.deviceSettings`, the
/// device file).
library;

import 'package:material_ui/material_ui.dart' show Icons;
import 'package:tom_forge_core/tom_forge_core.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';

import '../notifications/notification_configuration.dart';
import 'panel_setting.dart';
import 'settings_binding.dart';

/// The ids of Webwork's descriptions and of the panels the panel settings
/// name.
abstract final class WebworkConfigurationIds {
  static const preferences = 'webwork.preferences';
  static const identity = 'webwork.identity';
  static const notifications = WebworkNotificationConfiguration.descriptionId;
  static const locations = 'webwork.locations';
  static const sync = 'webwork.sync';
  static const collaboration = 'webwork.collaboration';
  static const ai = 'webwork.ai';
  static const scripting = 'webwork.scripting';
  static const agentTools = 'webwork.agentTools';
  static const tokens = 'webwork.tokens';
  static const keys = 'webwork.keys';
  static const appearance = 'webwork.appearance';
  static const formula = 'webwork.formula';
  static const cache = 'webwork.cache';
  static const deviceLocations = 'webwork.deviceLocations';
  static const layout = 'webwork.layout';
  static const aiTrail = 'webwork.aiTrail';
  static const logs = 'webwork.logs';
}

/// The device-binding documents: the device theme and the formula backend.
abstract final class WebworkDeviceDocuments {
  static const appearance = 'appearance';
  static const formula = 'formula';
}

ForgeSettingStorage _user(String group, List<String> path) =>
    ForgeSettingStorage(
      group,
      path: path,
      binding: WebworkSettingsBinding.userSettings,
    );

ForgeSettingStorage _device(String document, List<String> path) =>
    ForgeSettingStorage(
      document,
      path: path,
      binding: WebworkSettingsBinding.deviceSettings,
    );

/// A description of one section holding one panel setting: the group drawn
/// by its own panel. The texts are passed as literals, so the coverage
/// checks see each id.
ForgeConfigurationDescription _panel({
  required String id,
  required String section,
  required ForgeText title,
  required ForgeText sectionTitle,
  required ForgeText fieldLabel,
  required int order,
  required int icon,
}) => ForgeConfigurationDescription(
  id: id,
  title: title,
  sections: [
    ForgeSettingsSection(
      id: section,
      title: sectionTitle,
      icon: ForgeIconRef(icon),
      order: order,
      settings: [
        WebworkPanelSetting(id: section, label: fieldLabel, panel: id),
      ],
    ),
  ],
);

/// The roaming `preferences` group: the theme and the categories a new
/// document starts with (D3 §1.2).
final webworkPreferencesDescription = ForgeConfigurationDescription(
  id: WebworkConfigurationIds.preferences,
  title: const ForgeText.id('configuration.webworkPreferencesPanel.title'),
  sections: [
    ForgeSettingsSection(
      id: 'preferences',
      title: const ForgeText.id(
        'configuration.webworkPreferencesPanel.preferencesSection.title',
      ),
      icon: ForgeIconRef(Icons.palette_outlined.codePoint),
      order: 10,
      settings: [
        ForgeChoiceSetting(
          id: 'themeMode',
          storage: _user(WebworkRoamingPreferences.groupName, ['themeMode']),
          label: const ForgeText.id(
            'configuration.webworkPreferencesPanel.themeModeSelect.label',
          ),
          defaultValue: WebworkThemeMode.system.name,
          choices: const [
            ForgeSettingChoice(
              'system',
              ForgeText.id(
                'configuration.webworkPreferencesPanel.themeSystemOption.label',
              ),
            ),
            ForgeSettingChoice(
              'light',
              ForgeText.id(
                'configuration.webworkPreferencesPanel.themeLightOption.label',
              ),
            ),
            ForgeSettingChoice(
              'dark',
              ForgeText.id(
                'configuration.webworkPreferencesPanel.themeDarkOption.label',
              ),
            ),
          ],
          display: ForgeChoiceDisplay.dropdown,
        ),
        ForgeStringListSetting(
          id: 'defaultCategories',
          storage: _user(WebworkRoamingPreferences.groupName, [
            'defaultCategories',
          ]),
          label: const ForgeText.id(
            'configuration.webworkPreferencesPanel.defaultCategoriesField.label',
          ),
          help: const ForgeText.id(
            'configuration.webworkPreferencesPanel.defaultCategoriesField.helper',
          ),
        ),
      ],
    ),
  ],
);

/// The `identity` group (D3 §1.2): the id stamped on everything the user
/// writes, and the name kept beside it.
final webworkIdentityDescription = ForgeConfigurationDescription(
  id: WebworkConfigurationIds.identity,
  title: const ForgeText.id('configuration.webworkIdentityPanel.title'),
  sections: [
    ForgeSettingsSection(
      id: 'identity',
      title: const ForgeText.id(
        'configuration.webworkIdentityPanel.identitySection.title',
      ),
      icon: ForgeIconRef(Icons.badge_outlined.codePoint),
      order: 10,
      settings: [
        ForgeStringSetting(
          id: 'authorId',
          storage: _user(webworkIdentityGroup, ['authorId']),
          label: const ForgeText.id(
            'configuration.webworkIdentityPanel.authorIdField.label',
          ),
          help: const ForgeText.id(
            'configuration.webworkIdentityPanel.authorIdField.helper',
          ),
        ),
        ForgeStringSetting(
          id: 'displayName',
          storage: _user(webworkIdentityGroup, ['displayName']),
          label: const ForgeText.id(
            'configuration.webworkIdentityPanel.displayNameField.label',
          ),
          help: const ForgeText.id(
            'configuration.webworkIdentityPanel.displayNameField.helper',
          ),
        ),
      ],
    ),
  ],
);

/// The group name the identity is kept under in the user settings.
const webworkIdentityGroup = 'identity';

/// This device's theme, overriding the synced one (D3 §1.1: a device key of
/// its own, never the synced theme repeated).
final webworkAppearanceDescription = ForgeConfigurationDescription(
  id: WebworkConfigurationIds.appearance,
  title: const ForgeText.id('configuration.webworkAppearancePanel.title'),
  sections: [
    ForgeSettingsSection(
      id: 'appearance',
      title: const ForgeText.id(
        'configuration.webworkAppearancePanel.appearanceSection.title',
      ),
      icon: ForgeIconRef(Icons.palette_outlined.codePoint),
      order: 100,
      settings: [
        ForgeChoiceSetting(
          id: 'themeOverride',
          storage: _device(WebworkDeviceDocuments.appearance, [
            'themeOverride',
          ]),
          label: const ForgeText.id(
            'configuration.webworkAppearancePanel.themeOverrideSelect.label',
          ),
          help: const ForgeText.id(
            'configuration.webworkAppearancePanel.themeOverrideSelect.helper',
          ),
          defaultValue: '',
          allowNone: true,
          noneLabel: const ForgeText.id(
            'configuration.webworkAppearancePanel.themeSyncedOption.label',
          ),
          choices: const [
            ForgeSettingChoice(
              'system',
              ForgeText.id(
                'configuration.webworkAppearancePanel.themeSystemOption.label',
              ),
            ),
            ForgeSettingChoice(
              'light',
              ForgeText.id(
                'configuration.webworkAppearancePanel.themeLightOption.label',
              ),
            ),
            ForgeSettingChoice(
              'dark',
              ForgeText.id(
                'configuration.webworkAppearancePanel.themeDarkOption.label',
              ),
            ),
          ],
          display: ForgeChoiceDisplay.dropdown,
        ),
      ],
    ),
  ],
);

/// The formula backend (D34 §4.5), a diagnostic device setting read at the
/// next start.
final webworkFormulaDescription = ForgeConfigurationDescription(
  id: WebworkConfigurationIds.formula,
  title: const ForgeText.id('configuration.webworkFormulaPanel.title'),
  sections: [
    ForgeSettingsSection(
      id: 'formula',
      title: const ForgeText.id(
        'configuration.webworkFormulaPanel.formulaSection.title',
      ),
      icon: ForgeIconRef(Icons.functions.codePoint),
      order: 105,
      settings: [
        ForgeChoiceSetting(
          id: 'backend',
          storage: _device(WebworkDeviceDocuments.formula, ['backend']),
          label: const ForgeText.id(
            'configuration.webworkFormulaPanel.backendSelect.label',
          ),
          help: const ForgeText.id(
            'configuration.webworkFormulaPanel.backendSelect.helper',
          ),
          defaultValue: 'native',
          choices: const [
            ForgeSettingChoice(
              'native',
              ForgeText.id(
                'configuration.webworkFormulaPanel.nativeOption.label',
              ),
            ),
            ForgeSettingChoice(
              'd4rt',
              ForgeText.id(
                'configuration.webworkFormulaPanel.d4rtOption.label',
              ),
            ),
          ],
          display: ForgeChoiceDisplay.dropdown,
        ),
      ],
    ),
  ],
);

/// The groups drawn by their own panels, by id.
final List<ForgeConfigurationDescription> webworkPanelDescriptions = [
  _panel(
    id: WebworkConfigurationIds.locations,
    title: const ForgeText.id('configuration.webworkLocationsPanel.title'),
    sectionTitle: const ForgeText.id(
      'configuration.webworkLocationsPanel.locationsSection.title',
    ),
    fieldLabel: const ForgeText.id(
      'configuration.webworkLocationsPanel.locationsField.label',
    ),
    section: 'locations',
    order: 30,
    icon: Icons.folder_open_outlined.codePoint,
  ),
  _panel(
    id: WebworkConfigurationIds.sync,
    title: const ForgeText.id('configuration.webworkSyncPanel.title'),
    sectionTitle: const ForgeText.id(
      'configuration.webworkSyncPanel.syncSection.title',
    ),
    fieldLabel: const ForgeText.id(
      'configuration.webworkSyncPanel.syncField.label',
    ),
    section: 'sync',
    order: 40,
    icon: Icons.sync.codePoint,
  ),
  _panel(
    id: WebworkConfigurationIds.collaboration,
    title: const ForgeText.id('configuration.webworkCollaborationPanel.title'),
    sectionTitle: const ForgeText.id(
      'configuration.webworkCollaborationPanel.collaborationSection.title',
    ),
    fieldLabel: const ForgeText.id(
      'configuration.webworkCollaborationPanel.collaborationField.label',
    ),
    section: 'collaboration',
    order: 50,
    icon: Icons.forum_outlined.codePoint,
  ),
  _panel(
    id: WebworkConfigurationIds.ai,
    title: const ForgeText.id('configuration.webworkAiPanel.title'),
    sectionTitle: const ForgeText.id(
      'configuration.webworkAiPanel.aiSection.title',
    ),
    fieldLabel: const ForgeText.id(
      'configuration.webworkAiPanel.aiField.label',
    ),
    section: 'ai',
    order: 60,
    icon: Icons.auto_awesome_outlined.codePoint,
  ),
  _panel(
    id: WebworkConfigurationIds.scripting,
    title: const ForgeText.id('configuration.webworkScriptingPanel.title'),
    sectionTitle: const ForgeText.id(
      'configuration.webworkScriptingPanel.scriptingSection.title',
    ),
    fieldLabel: const ForgeText.id(
      'configuration.webworkScriptingPanel.scriptingField.label',
    ),
    section: 'scripting',
    order: 70,
    icon: Icons.code.codePoint,
  ),
  _panel(
    id: WebworkConfigurationIds.agentTools,
    title: const ForgeText.id('configuration.webworkAgentToolsPanel.title'),
    sectionTitle: const ForgeText.id(
      'configuration.webworkAgentToolsPanel.agentToolsSection.title',
    ),
    fieldLabel: const ForgeText.id(
      'configuration.webworkAgentToolsPanel.agentToolsField.label',
    ),
    section: 'agentTools',
    order: 80,
    icon: Icons.smart_toy_outlined.codePoint,
  ),
  _panel(
    id: WebworkConfigurationIds.keys,
    title: const ForgeText.id('configuration.webworkKeysPanel.title'),
    sectionTitle: const ForgeText.id(
      'configuration.webworkKeysPanel.keysSection.title',
    ),
    fieldLabel: const ForgeText.id(
      'configuration.webworkKeysPanel.keysField.label',
    ),
    section: 'keys',
    order: 90,
    icon: Icons.key_outlined.codePoint,
  ),
  _panel(
    id: WebworkConfigurationIds.cache,
    title: const ForgeText.id('configuration.webworkCachePanel.title'),
    sectionTitle: const ForgeText.id(
      'configuration.webworkCachePanel.cacheSection.title',
    ),
    fieldLabel: const ForgeText.id(
      'configuration.webworkCachePanel.cacheField.label',
    ),
    section: 'cache',
    order: 110,
    icon: Icons.storage_outlined.codePoint,
  ),
  _panel(
    id: WebworkConfigurationIds.deviceLocations,
    title: const ForgeText.id(
      'configuration.webworkDeviceLocationsPanel.title',
    ),
    sectionTitle: const ForgeText.id(
      'configuration.webworkDeviceLocationsPanel.deviceLocationsSection.title',
    ),
    fieldLabel: const ForgeText.id(
      'configuration.webworkDeviceLocationsPanel.deviceLocationsField.label',
    ),
    section: 'deviceLocations',
    order: 120,
    icon: Icons.folder_outlined.codePoint,
  ),
  _panel(
    id: WebworkConfigurationIds.layout,
    title: const ForgeText.id('configuration.webworkLayoutPanel.title'),
    sectionTitle: const ForgeText.id(
      'configuration.webworkLayoutPanel.layoutSection.title',
    ),
    fieldLabel: const ForgeText.id(
      'configuration.webworkLayoutPanel.layoutField.label',
    ),
    section: 'layout',
    order: 130,
    icon: Icons.dashboard_outlined.codePoint,
  ),
  _panel(
    id: WebworkConfigurationIds.aiTrail,
    title: const ForgeText.id('configuration.webworkAiTrailPanel.title'),
    sectionTitle: const ForgeText.id(
      'configuration.webworkAiTrailPanel.aiTrailSection.title',
    ),
    fieldLabel: const ForgeText.id(
      'configuration.webworkAiTrailPanel.aiTrailField.label',
    ),
    section: 'aiTrail',
    order: 140,
    icon: Icons.timeline.codePoint,
  ),
  _panel(
    id: WebworkConfigurationIds.logs,
    title: const ForgeText.id('configuration.webworkLogsPanel.title'),
    sectionTitle: const ForgeText.id(
      'configuration.webworkLogsPanel.logsSection.title',
    ),
    fieldLabel: const ForgeText.id(
      'configuration.webworkLogsPanel.logsField.label',
    ),
    section: 'logs',
    order: 150,
    icon: Icons.article_outlined.codePoint,
  ),
  _panel(
    id: WebworkConfigurationIds.tokens,
    title: const ForgeText.id('configuration.webworkTokensPanel.title'),
    sectionTitle: const ForgeText.id(
      'configuration.webworkTokensPanel.tokensSection.title',
    ),
    fieldLabel: const ForgeText.id(
      'configuration.webworkTokensPanel.tokensField.label',
    ),
    section: 'tokens',
    order: 20,
    icon: Icons.vpn_key_outlined.codePoint,
  ),
];

/// Every description Webwork registers with the kit.
List<ForgeConfigurationDescription> get webworkConfigurationDescriptions => [
  webworkPreferencesDescription,
  WebworkNotificationConfiguration.description,
  webworkIdentityDescription,
  webworkAppearanceDescription,
  webworkFormulaDescription,
  ...webworkPanelDescriptions,
];

/// The synced groups the Configuration area shows, in order.
const webworkSyncedConfigurationIds = [
  WebworkConfigurationIds.preferences,
  WebworkConfigurationIds.notifications,
  WebworkConfigurationIds.locations,
  WebworkConfigurationIds.sync,
  WebworkConfigurationIds.collaboration,
  WebworkConfigurationIds.ai,
  WebworkConfigurationIds.scripting,
  WebworkConfigurationIds.agentTools,
  WebworkConfigurationIds.keys,
];

/// The device groups the Configuration area shows, in order.
const webworkDeviceConfigurationIds = [
  WebworkConfigurationIds.appearance,
  WebworkConfigurationIds.formula,
  WebworkConfigurationIds.cache,
  WebworkConfigurationIds.deviceLocations,
  WebworkConfigurationIds.layout,
  WebworkConfigurationIds.aiTrail,
  WebworkConfigurationIds.logs,
];

/// The groups the Account area shows, in order.
const webworkAccountConfigurationIds = [
  WebworkConfigurationIds.identity,
  WebworkConfigurationIds.tokens,
];
