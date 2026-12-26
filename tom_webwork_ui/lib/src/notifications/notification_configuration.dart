/// The `notifications` settings group (D3 §1.2, D4 §2.10) as a
/// configuration description (C17): the typed settings, their defaults and
/// where each is stored — the group's document in the user settings, read
/// through the settings binding the Configuration area registers
/// (`06_woneb10`) — so the group is one tile there like every other section.
library;

import 'package:material_ui/material_ui.dart' show Icons;
import 'package:tom_forge_core/tom_forge_core.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';

/// The description of the `notifications` group.
abstract final class WebworkNotificationConfiguration {
  /// The description's id.
  static const descriptionId = 'webwork.notifications';

  /// The binding the user settings' groups are read through; the key is the
  /// group's name, the path the key inside its fragment.
  static const binding = 'webwork.userSettings';

  static ForgeSettingStorage _at(List<String> path) => ForgeSettingStorage(
    WebworkNotificationSettings.groupName,
    path: path,
    binding: binding,
  );

  static ForgeTimeOfDay _time(int minutes) =>
      ForgeTimeOfDay(minutes ~/ 60, minutes % 60);

  static List<ForgeSetting<Object>> _source(
    WebworkNotificationSource source,
    ForgeText panel,
    ForgeText system,
  ) => [
    ForgeBoolSetting(
      id: '${source.name}.panel',
      storage: _at(['sources', source.name, 'panel']),
      label: panel,
      defaultValue: true,
    ),
    ForgeBoolSetting(
      id: '${source.name}.system',
      storage: _at(['sources', source.name, 'system']),
      label: system,
      defaultValue: true,
    ),
  ];

  /// The description: one section with the sources, the reminder times,
  /// quiet hours and the history.
  static final description = ForgeConfigurationDescription(
    id: descriptionId,
    title: const ForgeText.id('configuration.notificationsPanel.title'),
    sections: [
      ForgeSettingsSection(
        id: WebworkNotificationSettings.groupName,
        title: const ForgeText.id(
          'configuration.notificationsPanel.notificationsSection.title',
        ),
        icon: ForgeIconRef(Icons.notifications_outlined.codePoint),
        settings: [
          ForgeSettingsGroup(
            id: 'sources',
            title: const ForgeText.id(
              'configuration.notificationsPanel.sourcesSection.title',
            ),
            settings: [
              ..._source(
                WebworkNotificationSource.reminders,
                const ForgeText.id(
                  'configuration.notificationsPanel.remindersPanelSwitch.label',
                ),
                const ForgeText.id(
                  'configuration.notificationsPanel.remindersSystemSwitch.label',
                ),
              ),
              ..._source(
                WebworkNotificationSource.calendar,
                const ForgeText.id(
                  'configuration.notificationsPanel.calendarPanelSwitch.label',
                ),
                const ForgeText.id(
                  'configuration.notificationsPanel.calendarSystemSwitch.label',
                ),
              ),
              ..._source(
                WebworkNotificationSource.team,
                const ForgeText.id(
                  'configuration.notificationsPanel.teamPanelSwitch.label',
                ),
                const ForgeText.id(
                  'configuration.notificationsPanel.teamSystemSwitch.label',
                ),
              ),
              ..._source(
                WebworkNotificationSource.ai,
                const ForgeText.id(
                  'configuration.notificationsPanel.aiPanelSwitch.label',
                ),
                const ForgeText.id(
                  'configuration.notificationsPanel.aiSystemSwitch.label',
                ),
              ),
              ..._source(
                WebworkNotificationSource.sync,
                const ForgeText.id(
                  'configuration.notificationsPanel.syncPanelSwitch.label',
                ),
                const ForgeText.id(
                  'configuration.notificationsPanel.syncSystemSwitch.label',
                ),
              ),
              ..._source(
                WebworkNotificationSource.messages,
                const ForgeText.id(
                  'configuration.notificationsPanel.messagesPanelSwitch.label',
                ),
                const ForgeText.id(
                  'configuration.notificationsPanel.messagesSystemSwitch.label',
                ),
              ),
              ..._source(
                WebworkNotificationSource.app,
                const ForgeText.id(
                  'configuration.notificationsPanel.appPanelSwitch.label',
                ),
                const ForgeText.id(
                  'configuration.notificationsPanel.appSystemSwitch.label',
                ),
              ),
            ],
          ),
          ForgeSettingsGroup(
            id: 'reminders',
            title: const ForgeText.id(
              'configuration.notificationsPanel.remindersSection.title',
            ),
            settings: [
              ForgeStringListSetting(
                id: 'snoozeSteps',
                storage: _at(['snoozeSteps']),
                label: const ForgeText.id(
                  'configuration.notificationsPanel.snoozeStepsField.label',
                ),
                defaultValue: WebworkNotificationSettings.defaultSnoozeSteps,
                itemPattern: r'^(\d+[mhd]|tomorrow)$',
              ),
              ForgeTimeSetting(
                id: 'dateOnlyTime',
                storage: _at(['dateOnlyTime']),
                label: const ForgeText.id(
                  'configuration.notificationsPanel.dateOnlyTimeField.label',
                ),
                defaultValue: _time(
                  WebworkNotificationSettings.defaultDateOnlyTime,
                ),
              ),
              ForgeTimeSetting(
                id: 'quietHours.from',
                storage: _at(['quietHours', 'from']),
                label: const ForgeText.id(
                  'configuration.notificationsPanel.quietFromField.label',
                ),
                defaultValue: _time(22 * 60),
              ),
              ForgeTimeSetting(
                id: 'quietHours.to',
                storage: _at(['quietHours', 'to']),
                label: const ForgeText.id(
                  'configuration.notificationsPanel.quietToField.label',
                ),
                defaultValue: _time(7 * 60),
              ),
            ],
          ),
          ForgeSettingsGroup(
            id: 'history',
            title: const ForgeText.id(
              'configuration.notificationsPanel.historySection.title',
            ),
            settings: [
              ForgeIntSetting(
                id: 'history.days',
                storage: _at(['history', 'days']),
                label: const ForgeText.id(
                  'configuration.notificationsPanel.historyDaysField.label',
                ),
                defaultValue: WebworkNotificationSettings.defaultHistoryDays,
                min: 1,
              ),
              ForgeIntSetting(
                id: 'history.entries',
                storage: _at(['history', 'entries']),
                label: const ForgeText.id(
                  'configuration.notificationsPanel.historyEntriesField.label',
                ),
                defaultValue: WebworkNotificationSettings.defaultHistoryEntries,
                min: 1,
              ),
            ],
          ),
        ],
      ),
    ],
  );
}
