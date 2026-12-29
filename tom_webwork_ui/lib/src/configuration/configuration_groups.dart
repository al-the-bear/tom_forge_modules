/// The settings groups `tom_configuration_ui` edits setting by setting
/// (06_woneb17, D4 §5): sync, AI, scripting, agents, the AI trail, the log,
/// the cache and the layout reset. Generated from one table so every text id
/// is written out (the coverage checks read literals); edit the table in
/// the todo's script or here, keeping ids and texts together.
///
/// Each group's first entry is its state line (`state`): what the group is
/// doing, and "Applied, but not saved" after a write that did not land.
/// A setting this build has nothing behind is hidden through a fact the
/// group's adapter reports (`available.<x>`, never shown itself).
library;

import 'package:material_ui/material_ui.dart' show Icons;
import 'package:tom_forge_core/tom_forge_core.dart';

import 'settings_binding.dart';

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

/// Sync.
final webworkSyncDescription = ForgeConfigurationDescription(
  id: 'webwork.sync',
  title: const ForgeText.id('configuration.webworkSyncPanel.title'),
  sections: [
    ForgeSettingsSection(
      id: 'sync',
      title: const ForgeText.id(
        'configuration.webworkSyncPanel.syncSection.title',
      ),
      icon: ForgeIconRef(Icons.sync.codePoint),
      order: 40,
      settings: [
        ForgeStatusSetting(
          id: 'state',
          label: const ForgeText.id(
            'configuration.webworkSyncPanel.stateField.label',
          ),
          status: 'webwork.sync.state',
        ),
        ForgeBoolSetting(
          id: 'enabled',
          storage: _user('sync', ['enabled']),
          label: const ForgeText.id(
            'configuration.webworkSyncPanel.enabledSwitch.label',
          ),
          help: const ForgeText.id(
            'configuration.webworkSyncPanel.enabledSwitch.subtitle',
          ),
          defaultValue: true,
          visibleWhen: const ForgeSettingCondition.isTrue('available.sync'),
        ),
        ForgeIntSetting(
          id: 'pollInterval',
          storage: _user('sync', ['pollInterval']),
          label: const ForgeText.id(
            'configuration.webworkSyncPanel.pollIntervalField.label',
          ),
          help: const ForgeText.id(
            'configuration.webworkSyncPanel.pollIntervalField.helper',
          ),
          defaultValue: 300,
          min: 1,
          unit: const ForgeText.id('configuration.units.secondsText.label'),
          visibleWhen: const ForgeSettingCondition.isTrue('available.sync'),
        ),
        ForgeStringListSetting(
          id: 'targets',
          storage: _user('sync', ['targets']),
          label: const ForgeText.id(
            'configuration.webworkSyncPanel.targetsField.label',
          ),
          help: const ForgeText.id(
            'configuration.webworkSyncPanel.targetsField.helper',
          ),
          // D28 §10, said under the field while a locator is typed.
          advisor: 'webwork.sync.plaintextTarget',
          visibleWhen: const ForgeSettingCondition.isTrue('available.sync'),
        ),
        ForgeStringMapSetting(
          id: 'directions',
          storage: _user('sync', ['directions']),
          label: const ForgeText.id(
            'configuration.webworkSyncPanel.directionsField.label',
          ),
          help: const ForgeText.id(
            'configuration.webworkSyncPanel.directionsField.helper',
          ),
          keyLabel: const ForgeText.id(
            'configuration.webworkSyncPanel.directionsKeyText.label',
          ),
          valueLabel: const ForgeText.id(
            'configuration.webworkSyncPanel.directionsValueText.label',
          ),
          valueChoices: [
            ForgeSettingChoice(
              'twoWay',
              ForgeText.id(
                'configuration.webworkSyncPanel.directionsTwoWayOption.label',
              ),
            ),
            ForgeSettingChoice(
              'pullOnly',
              ForgeText.id(
                'configuration.webworkSyncPanel.directionsPullOnlyOption.label',
              ),
            ),
            ForgeSettingChoice(
              'pushOnly',
              ForgeText.id(
                'configuration.webworkSyncPanel.directionsPushOnlyOption.label',
              ),
            ),
          ],
          visibleWhen: const ForgeSettingCondition.isTrue('available.sync'),
        ),
        ForgeSettingsGroup(
          id: 'backoff',
          title: const ForgeText.id(
            'configuration.webworkSyncPanel.syncSection.backoffSection.title',
          ),
          collapsed: true,
          settings: [
            ForgeIntSetting(
              id: 'backoff.throttle',
              storage: _user('sync', ['backoff', 'throttle']),
              label: const ForgeText.id(
                'configuration.webworkSyncPanel.backoffThrottleField.label',
              ),
              help: const ForgeText.id(
                'configuration.webworkSyncPanel.backoffThrottleField.helper',
              ),
              defaultValue: 60,
              min: 1,
              unit: const ForgeText.id('configuration.units.secondsText.label'),
              visibleWhen: const ForgeSettingCondition.isTrue('available.sync'),
            ),
            ForgeIntSetting(
              id: 'backoff.block',
              storage: _user('sync', ['backoff', 'block']),
              label: const ForgeText.id(
                'configuration.webworkSyncPanel.backoffBlockField.label',
              ),
              help: const ForgeText.id(
                'configuration.webworkSyncPanel.backoffBlockField.helper',
              ),
              defaultValue: 300,
              min: 60,
              unit: const ForgeText.id('configuration.units.minutesText.label'),
              scale: 60,
              visibleWhen: const ForgeSettingCondition.isTrue('available.sync'),
            ),
            ForgeIntSetting(
              id: 'backoff.jitter',
              storage: _user('sync', ['backoff', 'jitter']),
              label: const ForgeText.id(
                'configuration.webworkSyncPanel.backoffJitterField.label',
              ),
              help: const ForgeText.id(
                'configuration.webworkSyncPanel.backoffJitterField.helper',
              ),
              defaultValue: 25,
              min: 0,
              max: 100,
              unit: const ForgeText.id('configuration.units.percentText.label'),
              visibleWhen: const ForgeSettingCondition.isTrue('available.sync'),
            ),
          ],
        ),
        ForgeBoolSetting(
          id: 'available.sync',
          storage: _user('sync', ['available', 'sync']),
          label: const ForgeText.id(
            'configuration.webworkSyncPanel.availableSyncSwitch.label',
          ),
          defaultValue: false,
          visibleWhen: const ForgeSettingCondition.equals(
            'available.sync',
            'never',
          ),
        ),
      ],
    ),
  ],
);

/// AI.
final webworkAiDescription = ForgeConfigurationDescription(
  id: 'webwork.ai',
  title: const ForgeText.id('configuration.webworkAiPanel.title'),
  sections: [
    ForgeSettingsSection(
      id: 'ai',
      title: const ForgeText.id('configuration.webworkAiPanel.aiSection.title'),
      icon: ForgeIconRef(Icons.auto_awesome_outlined.codePoint),
      order: 60,
      settings: [
        ForgeStatusSetting(
          id: 'state',
          label: const ForgeText.id(
            'configuration.webworkAiPanel.stateField.label',
          ),
          status: 'webwork.ai.state',
        ),
        ForgeBoolSetting(
          id: 'enabled',
          storage: _user('ai', ['enabled']),
          label: const ForgeText.id(
            'configuration.webworkAiPanel.enabledSwitch.label',
          ),
          help: const ForgeText.id(
            'configuration.webworkAiPanel.enabledSwitch.subtitle',
          ),
          defaultValue: true,
        ),
        ForgeBoolSetting(
          id: 'semanticSearch',
          storage: _user('ai', ['semanticSearch']),
          label: const ForgeText.id(
            'configuration.webworkAiPanel.semanticSearchSwitch.label',
          ),
          help: const ForgeText.id(
            'configuration.webworkAiPanel.semanticSearchSwitch.subtitle',
          ),
          defaultValue: false,
        ),
        ForgeStringMapSetting(
          id: 'folders',
          storage: _user('ai', ['folders']),
          label: const ForgeText.id(
            'configuration.webworkAiPanel.foldersField.label',
          ),
          help: const ForgeText.id(
            'configuration.webworkAiPanel.foldersField.helper',
          ),
          keyLabel: const ForgeText.id(
            'configuration.webworkAiPanel.foldersKeyText.label',
          ),
          valueLabel: const ForgeText.id(
            'configuration.webworkAiPanel.foldersValueText.label',
          ),
          valueChoices: [
            ForgeSettingChoice(
              'on',
              ForgeText.id(
                'configuration.webworkAiPanel.foldersOnOption.label',
              ),
            ),
            ForgeSettingChoice(
              'off',
              ForgeText.id(
                'configuration.webworkAiPanel.foldersOffOption.label',
              ),
            ),
          ],
        ),
        ForgeChoiceSetting(
          id: 'hostedWorkspace',
          storage: _user('ai', ['hostedWorkspace']),
          label: const ForgeText.id(
            'configuration.webworkAiPanel.hostedWorkspaceSelect.label',
          ),
          help: const ForgeText.id(
            'configuration.webworkAiPanel.hostedWorkspaceSelect.helper',
          ),
          defaultValue: '',
          allowNone: true,
          noneLabel: const ForgeText.id(
            'configuration.webworkAiPanel.hostedWorkspaceNoneOption.label',
          ),
          choicesProvider: 'webwork.ai.windows',
          display: ForgeChoiceDisplay.dropdown,
          actions: ['webwork.ai.rescan'],
        ),
        ForgeToolPathSetting(
          id: 'nodePath',
          storage: _user('ai', ['nodePath']),
          label: const ForgeText.id(
            'configuration.webworkAiPanel.nodePathField.label',
          ),
          help: const ForgeText.id(
            'configuration.webworkAiPanel.nodePathField.helper',
          ),
          detector: 'webwork.ai.node',
          // Searched on request, as before: a check when shown would run the
          // search every time the tile appears.
          checkWhenShown: false,
          visibleWhen: const ForgeSettingCondition.isTrue('available.node'),
        ),
        ForgeBoolSetting(
          id: 'available.node',
          storage: _user('ai', ['available', 'node']),
          label: const ForgeText.id(
            'configuration.webworkAiPanel.availableNodeSwitch.label',
          ),
          defaultValue: false,
          visibleWhen: const ForgeSettingCondition.equals(
            'available.node',
            'never',
          ),
        ),
      ],
    ),
  ],
);

/// Scripting.
final webworkScriptingDescription = ForgeConfigurationDescription(
  id: 'webwork.scripting',
  title: const ForgeText.id('configuration.webworkScriptingPanel.title'),
  sections: [
    ForgeSettingsSection(
      id: 'scripting',
      title: const ForgeText.id(
        'configuration.webworkScriptingPanel.scriptingSection.title',
      ),
      icon: ForgeIconRef(Icons.code.codePoint),
      order: 70,
      settings: [
        ForgeStatusSetting(
          id: 'state',
          label: const ForgeText.id(
            'configuration.webworkScriptingPanel.stateField.label',
          ),
          status: 'webwork.scripting.state',
        ),
        ForgeSettingsGroup(
          id: 'full',
          title: const ForgeText.id(
            'configuration.webworkScriptingPanel.scriptingSection.fullSection.title',
          ),
          collapsed: false,
          settings: [
            ForgeBoolSetting(
              id: 'full.agentsApi',
              storage: _user('scripting', ['full', 'agentsApi']),
              label: const ForgeText.id(
                'configuration.webworkScriptingPanel.fullAgentsApiSwitch.label',
              ),
              defaultValue: true,
            ),
            ForgeBoolSetting(
              id: 'full.allowSave',
              storage: _user('scripting', ['full', 'allowSave']),
              label: const ForgeText.id(
                'configuration.webworkScriptingPanel.fullAllowSaveSwitch.label',
              ),
              defaultValue: true,
            ),
            ForgeBoolSetting(
              id: 'full.dcliBridges',
              storage: _user('scripting', ['full', 'dcliBridges']),
              label: const ForgeText.id(
                'configuration.webworkScriptingPanel.fullDcliBridgesSwitch.label',
              ),
              defaultValue: true,
            ),
            ForgeIntSetting(
              id: 'full.timeout',
              storage: _user('scripting', ['full', 'timeout']),
              label: const ForgeText.id(
                'configuration.webworkScriptingPanel.fullTimeoutField.label',
              ),
              help: const ForgeText.id(
                'configuration.webworkScriptingPanel.fullTimeoutField.helper',
              ),
              defaultValue: 30,
              min: 1,
              max: 30,
              unit: const ForgeText.id('configuration.units.secondsText.label'),
            ),
          ],
        ),
        ForgeSettingsGroup(
          id: 'agent',
          title: const ForgeText.id(
            'configuration.webworkScriptingPanel.scriptingSection.agentSection.title',
          ),
          collapsed: false,
          settings: [
            ForgeBoolSetting(
              id: 'agent.agentsApi',
              storage: _user('scripting', ['agent', 'agentsApi']),
              label: const ForgeText.id(
                'configuration.webworkScriptingPanel.agentAgentsApiSwitch.label',
              ),
              help: const ForgeText.id(
                'configuration.webworkScriptingPanel.agentAgentsApiSwitch.subtitle',
              ),
              defaultValue: false,
              enabledWhen: const ForgeSettingCondition.isTrue(
                'agent.agentsApi',
              ),
            ),
            ForgeBoolSetting(
              id: 'agent.allowSave',
              storage: _user('scripting', ['agent', 'allowSave']),
              label: const ForgeText.id(
                'configuration.webworkScriptingPanel.agentAllowSaveSwitch.label',
              ),
              help: const ForgeText.id(
                'configuration.webworkScriptingPanel.agentAllowSaveSwitch.subtitle',
              ),
              defaultValue: false,
              enabledWhen: const ForgeSettingCondition.isTrue(
                'agent.allowSave',
              ),
            ),
            ForgeBoolSetting(
              id: 'agent.dcliBridges',
              storage: _user('scripting', ['agent', 'dcliBridges']),
              label: const ForgeText.id(
                'configuration.webworkScriptingPanel.agentDcliBridgesSwitch.label',
              ),
              help: const ForgeText.id(
                'configuration.webworkScriptingPanel.agentDcliBridgesSwitch.subtitle',
              ),
              defaultValue: false,
              enabledWhen: const ForgeSettingCondition.isTrue(
                'agent.dcliBridges',
              ),
            ),
            ForgeIntSetting(
              id: 'agent.timeout',
              storage: _user('scripting', ['agent', 'timeout']),
              label: const ForgeText.id(
                'configuration.webworkScriptingPanel.agentTimeoutField.label',
              ),
              help: const ForgeText.id(
                'configuration.webworkScriptingPanel.agentTimeoutField.helper',
              ),
              defaultValue: 10,
              min: 1,
              max: 10,
              unit: const ForgeText.id('configuration.units.secondsText.label'),
            ),
          ],
        ),
      ],
    ),
  ],
);

/// Agents.
final webworkAgentToolsDescription = ForgeConfigurationDescription(
  id: 'webwork.agentTools',
  title: const ForgeText.id('configuration.webworkAgentToolsPanel.title'),
  sections: [
    ForgeSettingsSection(
      id: 'agentTools',
      title: const ForgeText.id(
        'configuration.webworkAgentToolsPanel.agentToolsSection.title',
      ),
      icon: ForgeIconRef(Icons.smart_toy_outlined.codePoint),
      order: 80,
      settings: [
        ForgeStatusSetting(
          id: 'state',
          label: const ForgeText.id(
            'configuration.webworkAgentToolsPanel.stateField.label',
          ),
          status: 'webwork.agentTools.state',
        ),
        ForgeBoolSetting(
          id: 'enabled',
          storage: _user('agentTools', ['enabled']),
          label: const ForgeText.id(
            'configuration.webworkAgentToolsPanel.enabledSwitch.label',
          ),
          help: const ForgeText.id(
            'configuration.webworkAgentToolsPanel.enabledSwitch.subtitle',
          ),
          defaultValue: true,
        ),
        ForgeBoolSetting(
          id: 'allowWrite',
          storage: _user('agentTools', ['allowWrite']),
          label: const ForgeText.id(
            'configuration.webworkAgentToolsPanel.allowWriteSwitch.label',
          ),
          help: const ForgeText.id(
            'configuration.webworkAgentToolsPanel.allowWriteSwitch.subtitle',
          ),
          defaultValue: true,
          enabledWhen: const ForgeSettingCondition.isTrue('enabled'),
        ),
        ForgeStringListSetting(
          id: 'allowedTypes',
          storage: _user('agentTools', ['allowedTypes']),
          label: const ForgeText.id(
            'configuration.webworkAgentToolsPanel.allowedTypesField.label',
          ),
          help: const ForgeText.id(
            'configuration.webworkAgentToolsPanel.allowedTypesField.helper',
          ),
          choices: [
            ForgeSettingChoice(
              'richtext',
              ForgeText.id(
                'configuration.webworkAgentToolsPanel.allowedTypesRichtextOption.label',
              ),
            ),
            ForgeSettingChoice(
              'md',
              ForgeText.id(
                'configuration.webworkAgentToolsPanel.allowedTypesMdOption.label',
              ),
            ),
            ForgeSettingChoice(
              'spreadsheet',
              ForgeText.id(
                'configuration.webworkAgentToolsPanel.allowedTypesSpreadsheetOption.label',
              ),
            ),
            ForgeSettingChoice(
              'list',
              ForgeText.id(
                'configuration.webworkAgentToolsPanel.allowedTypesListOption.label',
              ),
            ),
            ForgeSettingChoice(
              'kanban',
              ForgeText.id(
                'configuration.webworkAgentToolsPanel.allowedTypesKanbanOption.label',
              ),
            ),
            ForgeSettingChoice(
              'calendar',
              ForgeText.id(
                'configuration.webworkAgentToolsPanel.allowedTypesCalendarOption.label',
              ),
            ),
            ForgeSettingChoice(
              'dataset',
              ForgeText.id(
                'configuration.webworkAgentToolsPanel.allowedTypesDatasetOption.label',
              ),
            ),
            ForgeSettingChoice(
              'script',
              ForgeText.id(
                'configuration.webworkAgentToolsPanel.allowedTypesScriptOption.label',
              ),
            ),
            ForgeSettingChoice(
              'journal',
              ForgeText.id(
                'configuration.webworkAgentToolsPanel.allowedTypesJournalOption.label',
              ),
            ),
            ForgeSettingChoice(
              'mindmap',
              ForgeText.id(
                'configuration.webworkAgentToolsPanel.allowedTypesMindmapOption.label',
              ),
            ),
            ForgeSettingChoice(
              'smartlist',
              ForgeText.id(
                'configuration.webworkAgentToolsPanel.allowedTypesSmartlistOption.label',
              ),
            ),
            ForgeSettingChoice(
              'contacts',
              ForgeText.id(
                'configuration.webworkAgentToolsPanel.allowedTypesContactsOption.label',
              ),
            ),
            ForgeSettingChoice(
              'container',
              ForgeText.id(
                'configuration.webworkAgentToolsPanel.allowedTypesContainerOption.label',
              ),
            ),
          ],
          defaultValue: const [
            'richtext',
            'md',
            'spreadsheet',
            'list',
            'kanban',
            'calendar',
            'dataset',
            'script',
            'journal',
            'mindmap',
            'smartlist',
            'contacts',
            'container',
          ],
          enabledWhen: const ForgeSettingCondition.isTrue('enabled'),
        ),
        ForgeIntSetting(
          id: 'scriptSteps',
          storage: _user('agentTools', ['scriptSteps']),
          label: const ForgeText.id(
            'configuration.webworkAgentToolsPanel.scriptStepsField.label',
          ),
          help: const ForgeText.id(
            'configuration.webworkAgentToolsPanel.scriptStepsField.helper',
          ),
          defaultValue: 1000,
          min: 1,
          visibleWhen: const ForgeSettingCondition.isTrue('available.scripts'),
        ),
        ForgeIntSetting(
          id: 'scriptSeconds',
          storage: _user('agentTools', ['scriptSeconds']),
          label: const ForgeText.id(
            'configuration.webworkAgentToolsPanel.scriptSecondsField.label',
          ),
          defaultValue: 30,
          min: 1,
          unit: const ForgeText.id('configuration.units.secondsText.label'),
          visibleWhen: const ForgeSettingCondition.isTrue('available.scripts'),
        ),
        ForgeIntSetting(
          id: 'auditDays',
          storage: _user('agentTools', ['auditDays']),
          label: const ForgeText.id(
            'configuration.webworkAgentToolsPanel.auditDaysField.label',
          ),
          defaultValue: 90,
          min: 1,
          unit: const ForgeText.id('configuration.units.daysText.label'),
        ),
        ForgeActionSetting(
          id: 'viewAudit',
          label: const ForgeText.id(
            'configuration.webworkAgentToolsPanel.viewAuditButton.label',
          ),
          action: 'webwork.agentTools.viewAudit',
        ),
        ForgeBoolSetting(
          id: 'available.scripts',
          storage: _user('agentTools', ['available', 'scripts']),
          label: const ForgeText.id(
            'configuration.webworkAgentToolsPanel.availableScriptsSwitch.label',
          ),
          defaultValue: false,
          visibleWhen: const ForgeSettingCondition.equals(
            'available.scripts',
            'never',
          ),
        ),
      ],
    ),
  ],
);

/// AI trail.
final webworkAiTrailDescription = ForgeConfigurationDescription(
  id: 'webwork.aiTrail',
  title: const ForgeText.id('configuration.webworkAiTrailPanel.title'),
  sections: [
    ForgeSettingsSection(
      id: 'aiTrail',
      title: const ForgeText.id(
        'configuration.webworkAiTrailPanel.aiTrailSection.title',
      ),
      icon: ForgeIconRef(Icons.timeline.codePoint),
      order: 140,
      settings: [
        ForgeStatusSetting(
          id: 'state',
          label: const ForgeText.id(
            'configuration.webworkAiTrailPanel.stateField.label',
          ),
          status: 'webwork.aiTrail.state',
        ),
        ForgeBoolSetting(
          id: 'autoOpen',
          storage: _device('aiTrail', ['autoOpen']),
          label: const ForgeText.id(
            'configuration.webworkAiTrailPanel.autoOpenSwitch.label',
          ),
          help: const ForgeText.id(
            'configuration.webworkAiTrailPanel.autoOpenSwitch.subtitle',
          ),
          defaultValue: true,
        ),
        ForgePathSetting(
          id: 'directory',
          storage: _device('aiTrail', ['directory']),
          label: const ForgeText.id(
            'configuration.webworkAiTrailPanel.directoryField.label',
          ),
          help: const ForgeText.id(
            'configuration.webworkAiTrailPanel.directoryField.helper',
          ),
          pathKind: ForgePathKind.folder,
          visibleWhen: const ForgeSettingCondition.isTrue(
            'available.directory',
          ),
        ),
        ForgeBoolSetting(
          id: 'available.directory',
          storage: _device('aiTrail', ['available', 'directory']),
          label: const ForgeText.id(
            'configuration.webworkAiTrailPanel.availableDirectorySwitch.label',
          ),
          defaultValue: false,
          visibleWhen: const ForgeSettingCondition.equals(
            'available.directory',
            'never',
          ),
        ),
      ],
    ),
  ],
);

/// Log.
final webworkLogsDescription = ForgeConfigurationDescription(
  id: 'webwork.logs',
  title: const ForgeText.id('configuration.webworkLogsPanel.title'),
  sections: [
    ForgeSettingsSection(
      id: 'logs',
      title: const ForgeText.id(
        'configuration.webworkLogsPanel.logsSection.title',
      ),
      icon: ForgeIconRef(Icons.article_outlined.codePoint),
      order: 150,
      settings: [
        ForgeStatusSetting(
          id: 'state',
          label: const ForgeText.id(
            'configuration.webworkLogsPanel.stateField.label',
          ),
          status: 'webwork.logs.state',
        ),
        ForgeChoiceSetting(
          id: 'level',
          storage: _device('logs', ['level']),
          label: const ForgeText.id(
            'configuration.webworkLogsPanel.levelSelect.label',
          ),
          help: const ForgeText.id(
            'configuration.webworkLogsPanel.levelSelect.helper',
          ),
          defaultValue: 'info',
          choices: [
            ForgeSettingChoice(
              'error',
              ForgeText.id(
                'configuration.webworkLogsPanel.levelErrorOption.label',
              ),
            ),
            ForgeSettingChoice(
              'warn',
              ForgeText.id(
                'configuration.webworkLogsPanel.levelWarnOption.label',
              ),
            ),
            ForgeSettingChoice(
              'info',
              ForgeText.id(
                'configuration.webworkLogsPanel.levelInfoOption.label',
              ),
            ),
            ForgeSettingChoice(
              'debug',
              ForgeText.id(
                'configuration.webworkLogsPanel.levelDebugOption.label',
              ),
            ),
          ],
          display: ForgeChoiceDisplay.dropdown,
        ),
        ForgeActionSetting(
          id: 'reveal',
          label: const ForgeText.id(
            'configuration.webworkLogsPanel.revealButton.label',
          ),
          action: 'webwork.logs.reveal',
        ),
      ],
    ),
  ],
);

/// Cache.
final webworkCacheDescription = ForgeConfigurationDescription(
  id: 'webwork.cache',
  title: const ForgeText.id('configuration.webworkCachePanel.title'),
  sections: [
    ForgeSettingsSection(
      id: 'cache',
      title: const ForgeText.id(
        'configuration.webworkCachePanel.cacheSection.title',
      ),
      icon: ForgeIconRef(Icons.storage_outlined.codePoint),
      order: 110,
      settings: [
        ForgeStatusSetting(
          id: 'state',
          label: const ForgeText.id(
            'configuration.webworkCachePanel.stateField.label',
          ),
          status: 'webwork.cache.state',
        ),
        ForgeIntSetting(
          id: 'quota',
          storage: _device('cache', ['quota']),
          label: const ForgeText.id(
            'configuration.webworkCachePanel.quotaField.label',
          ),
          help: const ForgeText.id(
            'configuration.webworkCachePanel.quotaField.helper',
          ),
          defaultValue: 1073741824,
          min: 1048576,
          unit: const ForgeText.id('configuration.units.mebibytesText.label'),
          scale: 1048576,
        ),
        ForgeBoolSetting(
          id: 'encrypted',
          storage: _device('cache', ['encrypted']),
          label: const ForgeText.id(
            'configuration.webworkCachePanel.encryptedSwitch.label',
          ),
          help: const ForgeText.id(
            'configuration.webworkCachePanel.encryptedSwitch.subtitle',
          ),
          defaultValue: false,
        ),
        ForgeActionSetting(
          id: 'clear',
          label: const ForgeText.id(
            'configuration.webworkCachePanel.clearButton.label',
          ),
          help: const ForgeText.id(
            'configuration.webworkCachePanel.clearButton.tooltip',
          ),
          action: 'webwork.cache.clear',
          enabledWhen: const ForgeSettingCondition.isTrue('available.clear'),
        ),
        ForgeBoolSetting(
          id: 'available.clear',
          storage: _device('cache', ['available', 'clear']),
          label: const ForgeText.id(
            'configuration.webworkCachePanel.availableClearSwitch.label',
          ),
          defaultValue: false,
          visibleWhen: const ForgeSettingCondition.equals(
            'available.clear',
            'never',
          ),
        ),
      ],
    ),
  ],
);

/// Layout.
final webworkLayoutDescription = ForgeConfigurationDescription(
  id: 'webwork.layout',
  title: const ForgeText.id('configuration.webworkLayoutPanel.title'),
  sections: [
    ForgeSettingsSection(
      id: 'layout',
      title: const ForgeText.id(
        'configuration.webworkLayoutPanel.layoutSection.title',
      ),
      icon: ForgeIconRef(Icons.dashboard_outlined.codePoint),
      order: 130,
      settings: [
        ForgeActionSetting(
          id: 'reset',
          label: const ForgeText.id(
            'configuration.webworkLayoutPanel.resetButton.label',
          ),
          help: const ForgeText.id(
            'configuration.webworkLayoutPanel.resetButton.tooltip',
          ),
          action: 'webwork.layout.reset',
        ),
      ],
    ),
  ],
);
