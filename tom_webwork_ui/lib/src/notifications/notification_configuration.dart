/// The `notifications` settings group (D3 §1.2, D4 §2.10) as a
/// configuration description (C17): the typed settings, their defaults and
/// where each is stored — the group's document in the user settings, read
/// through the settings binding the Configuration area registers
/// (`06_woneb10`) — so the group is one tile there like every other section.
library;

import 'package:material_ui/material_ui.dart' show Icons;
import 'package:tom_calendar_model/tom_calendar_model.dart'
    show CalendarAlertLead;
import 'package:tom_forge_core/tom_forge_core.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';

/// The alerts an appointment without its own comes with: leads `<n>m`,
/// `<n>h`, `<n>d`, at most [CalendarAlertLead.maxAlerts] (D9 §2).
class WebworkAppointmentAlertsSetting extends ForgeStringListSetting {
  const WebworkAppointmentAlertsSetting({
    required super.id,
    required super.storage,
    required super.label,
    super.defaultValue,
    super.help,
  }) : super(itemPattern: r'\d{1,3}[mhd]');

  @override
  ForgeText? validate(List<String> value) {
    final refused = super.validate(value);
    if (refused != null) return refused;
    if (value.length > CalendarAlertLead.maxAlerts) {
      return const ForgeText.id(
        'configuration.webworkNotificationsPanel.appointmentAlertsLimitMessage.text',
        params: {'limit': CalendarAlertLead.maxAlerts},
      );
    }
    return null;
  }
}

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
    title: const ForgeText.id('configuration.webworkNotificationsPanel.title'),
    sections: [
      ForgeSettingsSection(
        id: WebworkNotificationSettings.groupName,
        title: const ForgeText.id(
          'configuration.webworkNotificationsPanel.notificationsSection.title',
        ),
        icon: ForgeIconRef(Icons.notifications_outlined.codePoint),
        settings: [
          // Shown only after a write that did not land (D4 §5).
          ForgeStatusSetting(
            id: 'state',
            label: const ForgeText.id(
              'configuration.webworkNotificationsPanel.stateField.label',
            ),
            status: 'webwork.notifications.state',
            visibleWhen: const ForgeSettingCondition.isTrue('report.unsaved'),
          ),
          ForgeBoolSetting(
            id: 'report.unsaved',
            storage: _at(['report', 'unsaved']),
            label: const ForgeText.id(
              'configuration.webworkNotificationsPanel.reportUnsavedSwitch.label',
            ),
            visibleWhen: const ForgeSettingCondition.equals(
              'report.unsaved',
              'never',
            ),
          ),
          ForgeSettingsGroup(
            id: 'sources',
            collapsed: true,
            title: const ForgeText.id(
              'configuration.webworkNotificationsPanel.notificationsSection.sourcesSection.title',
            ),
            settings: [
              ..._source(
                WebworkNotificationSource.reminders,
                const ForgeText.id(
                  'configuration.webworkNotificationsPanel.remindersPanelSwitch.label',
                ),
                const ForgeText.id(
                  'configuration.webworkNotificationsPanel.remindersSystemSwitch.label',
                ),
              ),
              ..._source(
                WebworkNotificationSource.calendar,
                const ForgeText.id(
                  'configuration.webworkNotificationsPanel.calendarPanelSwitch.label',
                ),
                const ForgeText.id(
                  'configuration.webworkNotificationsPanel.calendarSystemSwitch.label',
                ),
              ),
              ..._source(
                WebworkNotificationSource.team,
                const ForgeText.id(
                  'configuration.webworkNotificationsPanel.teamPanelSwitch.label',
                ),
                const ForgeText.id(
                  'configuration.webworkNotificationsPanel.teamSystemSwitch.label',
                ),
              ),
              ..._source(
                WebworkNotificationSource.ai,
                const ForgeText.id(
                  'configuration.webworkNotificationsPanel.aiPanelSwitch.label',
                ),
                const ForgeText.id(
                  'configuration.webworkNotificationsPanel.aiSystemSwitch.label',
                ),
              ),
              ..._source(
                WebworkNotificationSource.sync,
                const ForgeText.id(
                  'configuration.webworkNotificationsPanel.syncPanelSwitch.label',
                ),
                const ForgeText.id(
                  'configuration.webworkNotificationsPanel.syncSystemSwitch.label',
                ),
              ),
              ..._source(
                WebworkNotificationSource.messages,
                const ForgeText.id(
                  'configuration.webworkNotificationsPanel.messagesPanelSwitch.label',
                ),
                const ForgeText.id(
                  'configuration.webworkNotificationsPanel.messagesSystemSwitch.label',
                ),
              ),
              ..._source(
                WebworkNotificationSource.app,
                const ForgeText.id(
                  'configuration.webworkNotificationsPanel.appPanelSwitch.label',
                ),
                const ForgeText.id(
                  'configuration.webworkNotificationsPanel.appSystemSwitch.label',
                ),
              ),
            ],
          ),
          ForgeSettingsGroup(
            id: 'reminders',
            collapsed: true,
            title: const ForgeText.id(
              'configuration.webworkNotificationsPanel.notificationsSection.remindersSection.title',
            ),
            settings: [
              ForgeStringListSetting(
                id: 'snoozeSteps',
                storage: _at(['snoozeSteps']),
                label: const ForgeText.id(
                  'configuration.webworkNotificationsPanel.snoozeStepsField.label',
                ),
                defaultValue: WebworkNotificationSettings.defaultSnoozeSteps,
                itemPattern: r'^(\d+[mhd]|tomorrow)$',
              ),
              const WebworkAppointmentAlertsSetting(
                id: 'appointmentAlerts',
                storage: ForgeSettingStorage(
                  WebworkNotificationSettings.groupName,
                  path: ['appointmentAlerts'],
                  binding: binding,
                ),
                label: ForgeText.id(
                  'configuration.webworkNotificationsPanel.appointmentAlertsField.label',
                ),
                help: ForgeText.id(
                  'configuration.webworkNotificationsPanel.appointmentAlertsField.helper',
                ),
                defaultValue:
                    WebworkNotificationSettings.defaultAppointmentAlerts,
              ),
              ForgeTimeSetting(
                id: 'dateOnlyTime',
                storage: _at(['dateOnlyTime']),
                label: const ForgeText.id(
                  'configuration.webworkNotificationsPanel.dateOnlyTimeField.label',
                ),
                defaultValue: _time(
                  WebworkNotificationSettings.defaultDateOnlyTime,
                ),
              ),
              ForgeTimeSetting(
                id: 'quietHours.from',
                storage: _at(['quietHours', 'from']),
                label: const ForgeText.id(
                  'configuration.webworkNotificationsPanel.quietHoursFromField.label',
                ),
                defaultValue: _time(22 * 60),
              ),
              ForgeTimeSetting(
                id: 'quietHours.to',
                storage: _at(['quietHours', 'to']),
                label: const ForgeText.id(
                  'configuration.webworkNotificationsPanel.quietHoursToField.label',
                ),
                defaultValue: _time(7 * 60),
              ),
            ],
          ),
          ForgeSettingsGroup(
            id: 'history',
            collapsed: true,
            title: const ForgeText.id(
              'configuration.webworkNotificationsPanel.notificationsSection.historySection.title',
            ),
            settings: [
              ForgeIntSetting(
                id: 'history.days',
                storage: _at(['history', 'days']),
                label: const ForgeText.id(
                  'configuration.webworkNotificationsPanel.historyDaysField.label',
                ),
                defaultValue: WebworkNotificationSettings.defaultHistoryDays,
                min: 1,
              ),
              ForgeIntSetting(
                id: 'history.entries',
                storage: _at(['history', 'entries']),
                label: const ForgeText.id(
                  'configuration.webworkNotificationsPanel.historyEntriesField.label',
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
