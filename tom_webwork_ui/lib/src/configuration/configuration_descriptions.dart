/// Webwork's settings groups as configuration descriptions (D4 §2.1, §5,
/// C17): one description per D3 §1.2 group, each one section, so each is one
/// tile. A group whose values are plain typed settings is described setting
/// by setting and edited by `tom_configuration_ui`'s editors; a group whose
/// controls it has no editor for (a list with add, rename and forget, a key
/// typed twice, a token, the collaboration backends) is one
/// [WebworkPanelSetting] edited by the group's own panel. The typed groups
/// that have a controller behind them are in `configuration_groups.dart`.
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
import 'configuration_groups.dart';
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
  static const areaDocuments = 'webwork.areaDocuments';
  static const areaGathering = 'webwork.areaGathering';
  static const externalTools = 'webwork.externalTools';
}

/// The device-binding documents: the device theme and the formula backend.
abstract final class WebworkDeviceDocuments {
  static const appearance = 'appearance';
  static const formula = 'formula';
  static const areaGathering = 'areaGathering';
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
        ForgeStatusSetting(
          id: 'state',
          label: const ForgeText.id(
            'configuration.webworkPreferencesPanel.stateField.label',
          ),
          status: 'webwork.preferences.state',
          visibleWhen: const ForgeSettingCondition.isTrue('report.unsaved'),
        ),
        ForgeBoolSetting(
          id: 'report.unsaved',
          storage: _user(WebworkRoamingPreferences.groupName, [
            'report',
            'unsaved',
          ]),
          label: const ForgeText.id(
            'configuration.webworkPreferencesPanel.reportUnsavedSwitch.label',
          ),
          visibleWhen: const ForgeSettingCondition.equals(
            'report.unsaved',
            'never',
          ),
        ),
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
        ForgeStatusSetting(
          id: 'state',
          label: const ForgeText.id(
            'configuration.webworkIdentityPanel.stateField.label',
          ),
          status: 'webwork.identity.state',
          visibleWhen: const ForgeSettingCondition.isTrue('report.unsaved'),
        ),
        ForgeBoolSetting(
          id: 'report.unsaved',
          storage: _user(webworkIdentityGroup, ['report', 'unsaved']),
          label: const ForgeText.id(
            'configuration.webworkIdentityPanel.reportUnsavedSwitch.label',
          ),
          visibleWhen: const ForgeSettingCondition.equals(
            'report.unsaved',
            'never',
          ),
        ),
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
        ForgeStatusSetting(
          id: 'state',
          label: const ForgeText.id(
            'configuration.webworkAppearancePanel.stateField.label',
          ),
          status: 'webwork.appearance.state',
          visibleWhen: const ForgeSettingCondition.isTrue('report.note'),
        ),
        ForgeBoolSetting(
          id: 'report.note',
          storage: _device(WebworkDeviceDocuments.appearance, [
            'report',
            'note',
          ]),
          label: const ForgeText.id(
            'configuration.webworkAppearancePanel.reportNoteSwitch.label',
          ),
          visibleWhen: const ForgeSettingCondition.equals(
            'report.note',
            'never',
          ),
        ),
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
        ForgeStatusSetting(
          id: 'state',
          label: const ForgeText.id(
            'configuration.webworkFormulaPanel.stateField.label',
          ),
          status: 'webwork.formula.state',
        ),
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

/// The device setting of what each item area gathers (D4 §2.1, the device
/// key `areaGathering`): the loaded stores, or every document of the
/// registered locations through the device index, whose size the state line
/// shows.
final webworkAreaGatheringDescription = ForgeConfigurationDescription(
  id: WebworkConfigurationIds.areaGathering,
  title: const ForgeText.id('configuration.webworkAreaGatheringPanel.title'),
  sections: [
    ForgeSettingsSection(
      id: 'areaGathering',
      title: const ForgeText.id(
        'configuration.webworkAreaGatheringPanel.areaGatheringSection.title',
      ),
      icon: ForgeIconRef(Icons.manage_search.codePoint),
      order: 107,
      settings: [
        ForgeStatusSetting(
          id: 'state',
          label: const ForgeText.id(
            'configuration.webworkAreaGatheringPanel.stateField.label',
          ),
          status: 'webwork.areaGathering.state',
        ),
        ForgeChoiceSetting(
          id: 'todos',
          storage: _device(WebworkDeviceDocuments.areaGathering, ['todos']),
          label: const ForgeText.id(
            'configuration.webworkAreaGatheringPanel.todosSelect.label',
          ),
          defaultValue: WebworkGatheringMode.loaded.name,
          choices: const [
            ForgeSettingChoice(
              'loaded',
              ForgeText.id(
                'configuration.webworkAreaGatheringPanel.loadedOption.label',
              ),
            ),
            ForgeSettingChoice(
              'everyDocument',
              ForgeText.id(
                'configuration.webworkAreaGatheringPanel.everyDocumentOption.label',
              ),
            ),
          ],
          display: ForgeChoiceDisplay.dropdown,
        ),
        ForgeChoiceSetting(
          id: 'reminders',
          storage: _device(WebworkDeviceDocuments.areaGathering, ['reminders']),
          label: const ForgeText.id(
            'configuration.webworkAreaGatheringPanel.remindersSelect.label',
          ),
          defaultValue: WebworkGatheringMode.loaded.name,
          choices: const [
            ForgeSettingChoice(
              'loaded',
              ForgeText.id(
                'configuration.webworkAreaGatheringPanel.loadedOption.label',
              ),
            ),
            ForgeSettingChoice(
              'everyDocument',
              ForgeText.id(
                'configuration.webworkAreaGatheringPanel.everyDocumentOption.label',
              ),
            ),
          ],
          display: ForgeChoiceDisplay.dropdown,
        ),
        ForgeChoiceSetting(
          id: 'calendar',
          storage: _device(WebworkDeviceDocuments.areaGathering, ['calendar']),
          label: const ForgeText.id(
            'configuration.webworkAreaGatheringPanel.calendarSelect.label',
          ),
          defaultValue: WebworkGatheringMode.loaded.name,
          choices: const [
            ForgeSettingChoice(
              'loaded',
              ForgeText.id(
                'configuration.webworkAreaGatheringPanel.loadedOption.label',
              ),
            ),
            ForgeSettingChoice(
              'everyDocument',
              ForgeText.id(
                'configuration.webworkAreaGatheringPanel.everyDocumentOption.label',
              ),
            ),
          ],
          display: ForgeChoiceDisplay.dropdown,
        ),
        ForgeChoiceSetting(
          id: 'boards',
          storage: _device(WebworkDeviceDocuments.areaGathering, ['boards']),
          label: const ForgeText.id(
            'configuration.webworkAreaGatheringPanel.boardsSelect.label',
          ),
          defaultValue: WebworkGatheringMode.loaded.name,
          choices: const [
            ForgeSettingChoice(
              'loaded',
              ForgeText.id(
                'configuration.webworkAreaGatheringPanel.loadedOption.label',
              ),
            ),
            ForgeSettingChoice(
              'everyDocument',
              ForgeText.id(
                'configuration.webworkAreaGatheringPanel.everyDocumentOption.label',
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
    id: WebworkConfigurationIds.externalTools,
    title: const ForgeText.id('configuration.webworkExternalToolsPanel.title'),
    sectionTitle: const ForgeText.id(
      'configuration.webworkExternalToolsPanel.externalToolsSection.title',
    ),
    fieldLabel: const ForgeText.id(
      'configuration.webworkExternalToolsPanel.externalToolsField.label',
    ),
    section: 'externalTools',
    order: 125,
    icon: Icons.build_outlined.codePoint,
  ),
  _panel(
    id: WebworkConfigurationIds.areaDocuments,
    title: const ForgeText.id('configuration.webworkAreaDocumentsPanel.title'),
    sectionTitle: const ForgeText.id(
      'configuration.webworkAreaDocumentsPanel.areaDocumentsSection.title',
    ),
    fieldLabel: const ForgeText.id(
      'configuration.webworkAreaDocumentsPanel.areaDocumentsField.label',
    ),
    section: 'areaDocuments',
    order: 130,
    icon: Icons.inventory_2_outlined.codePoint,
  ),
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
  webworkAreaGatheringDescription,
  webworkSyncDescription,
  webworkAiDescription,
  webworkScriptingDescription,
  webworkAgentToolsDescription,
  webworkCacheDescription,
  webworkLayoutDescription,
  webworkAiTrailDescription,
  webworkLogsDescription,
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
  WebworkConfigurationIds.areaGathering,
  WebworkConfigurationIds.cache,
  WebworkConfigurationIds.deviceLocations,
  WebworkConfigurationIds.layout,
  WebworkConfigurationIds.aiTrail,
  WebworkConfigurationIds.logs,
  WebworkConfigurationIds.externalTools,
];

/// The group Configuration ends with: each shortcut area's document (D4
/// §2.1), synced.
const webworkAreaDocumentsConfigurationIds = [
  WebworkConfigurationIds.areaDocuments,
];

/// The groups the Account area shows, in order.
const webworkAccountConfigurationIds = [
  WebworkConfigurationIds.identity,
  WebworkConfigurationIds.tokens,
];
