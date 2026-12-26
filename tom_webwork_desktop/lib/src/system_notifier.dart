/// The platform's notifications for Webwork's system notifications (D4
/// §2.10, "Outside the window"), over `flutter_local_notifications`: the
/// operating system's on macOS, Windows and Linux (and iOS and Android), the
/// browser's Notification API on the web, where the plugin registers its own
/// service worker so action buttons reach the page.
///
/// Both roots bind it (`WebworkAppState.bindSystemNotifier`); what rings and
/// what an action does is the shell's (`WebworkSystemNotifications`).
library;

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:tom_webwork_ui/tom_webwork_ui.dart';

/// What identifies the application to the platform's notifications.
@immutable
class WebworkNotifierIdentity {
  const WebworkNotifierIdentity({
    required this.appName,
    required this.appUserModelId,
    required this.guid,
  });

  /// Webwork's own.
  static const webwork = WebworkNotifierIdentity(
    appName: 'Webwork',
    appUserModelId: 'Tom.Webwork',
    guid: '6f1d3a52-8b0e-4c7a-9e14-2b5d7c9a0e31',
  );

  /// Webforge's: a separate application to Windows.
  static const webforge = WebworkNotifierIdentity(
    appName: 'Webforge',
    appUserModelId: 'Tom.Webforge',
    guid: 'b2c84e17-5d6a-4f39-8a07-c1e93d4f6b28',
  );

  /// The name a toast shows (Windows).
  final String appName;

  /// The Windows application user model id.
  final String appUserModelId;

  /// The Windows toast activator's COM class id.
  final String guid;
}

/// The Windows group every notification is shown in: without package
/// identity, a shown toast can only be removed by its group.
const webworkNotificationGroup = 'webwork';

/// The platform's initialization settings for [categories]: Apple's
/// platforms register the action sets as categories here, and ask for the
/// permission once; Linux names its default action; Windows identifies the
/// application.
InitializationSettings webworkNotifierInitialization(
  List<WebworkSystemNotificationCategory> categories, {
  required String openLabel,
  WebworkNotifierIdentity identity = WebworkNotifierIdentity.webwork,
}) {
  final darwin = DarwinInitializationSettings(
    notificationCategories: [
      for (final category in categories)
        DarwinNotificationCategory(
          category.id,
          actions: [
            for (final action in category.actions)
              DarwinNotificationAction.plain(
                action.id,
                action.label,
                options: {DarwinNotificationActionOption.foreground},
              ),
          ],
        ),
    ],
  );
  return InitializationSettings(
    macOS: darwin,
    iOS: darwin,
    android: const AndroidInitializationSettings('@mipmap/ic_launcher'),
    linux: LinuxInitializationSettings(defaultActionName: openLabel),
    windows: WindowsInitializationSettings(
      appName: identity.appName,
      appUserModelId: identity.appUserModelId,
      guid: identity.guid,
      groupName: webworkNotificationGroup,
    ),
    web: const WebInitializationSettings(),
  );
}

/// The Android channel the reminders and appointments ring on.
const webworkNotificationChannel = 'webwork.reminders';

/// The platform details of [request]: its actions directly where the
/// platform takes them per notification (Linux, Windows, the browser,
/// Android), its category where they were registered (Apple's).
NotificationDetails webworkNotifierDetails(
  WebworkSystemNotificationRequest request, {
  required String channelName,
}) {
  final actions = request.category.actions;
  return NotificationDetails(
    macOS: DarwinNotificationDetails(categoryIdentifier: request.category.id),
    iOS: DarwinNotificationDetails(categoryIdentifier: request.category.id),
    android: AndroidNotificationDetails(
      webworkNotificationChannel,
      channelName,
      importance: Importance.high,
      priority: Priority.high,
      actions: [
        for (final action in actions)
          AndroidNotificationAction(
            action.id,
            action.label,
            showsUserInterface: true,
          ),
      ],
    ),
    linux: LinuxNotificationDetails(
      actions: [
        for (final action in actions)
          LinuxNotificationAction(key: action.id, label: action.label),
      ],
    ),
    windows: WindowsNotificationDetails(
      actions: [
        for (final action in actions)
          WindowsAction(content: action.label, arguments: action.id),
      ],
    ),
    web: WebNotificationDetails(
      actions: [
        for (final action in actions)
          WebNotificationAction(action: action.id, title: action.label),
      ],
    ),
  );
}

/// The action a response names, or null for a click on the notification
/// itself (a platform's default action included).
String? webworkNotifierActionOf(NotificationResponse response) {
  final id = response.actionId;
  if (id == null || id.isEmpty || id == 'default') return null;
  return id;
}

/// [WebworkSystemNotifier] over `flutter_local_notifications`.
class WebworkLocalSystemNotifier implements WebworkSystemNotifier {
  WebworkLocalSystemNotifier({
    this.openLabel,
    this.channelName,
    this.identity = WebworkNotifierIdentity.webwork,
    FlutterLocalNotificationsPlugin? plugin,
  }) : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  /// The default action's name (Linux) — the shell's Open; null: the
  /// shell's text, read when it starts.
  final String? openLabel;

  /// The Android channel's name, as the system settings show it; null: the
  /// shell's text, read when it starts.
  final String? channelName;
  final WebworkNotifierIdentity identity;
  final FlutterLocalNotificationsPlugin _plugin;

  @override
  Future<WebworkSystemPermission> start({
    required List<WebworkSystemNotificationCategory> categories,
    required WebworkSystemNotificationResponse onResponse,
  }) async {
    final bool? started;
    try {
      started = await _plugin.initialize(
        settings: webworkNotifierInitialization(
          categories,
          openLabel: openLabel ?? webworkSystemNotifierLabels().open,
          identity: identity,
        ),
        onDidReceiveNotificationResponse: (response) => onResponse(
          response.payload ?? '',
          webworkNotifierActionOf(response),
        ),
      );
    } on Object {
      // A platform without notifications (or a browser without service
      // workers): the panel is all there is.
      return WebworkSystemPermission.unsupported;
    }
    if (started == false) return WebworkSystemPermission.unsupported;
    // A start from a click on a notification while Webwork was closed.
    final launch = await _plugin.getNotificationAppLaunchDetails();
    final response = launch?.notificationResponse;
    if ((launch?.didNotificationLaunchApp ?? false) && response != null) {
      onResponse(response.payload ?? '', webworkNotifierActionOf(response));
    }
    return _permission(ask: false);
  }

  @override
  Future<WebworkSystemPermission> requestPermission() => _permission(ask: true);

  /// The permission now; [ask] asks where the platform asks (Apple's on
  /// start, the browser only from a click).
  Future<WebworkSystemPermission> _permission({required bool ask}) async {
    if (kIsWeb) {
      final web = _plugin
          .resolvePlatformSpecificImplementation<
            WebFlutterLocalNotificationsPlugin
          >();
      if (web == null) return WebworkSystemPermission.unsupported;
      if (ask) await web.requestNotificationsPermission();
      return switch (web.permissionStatus) {
        WebNotificationPermission.granted => WebworkSystemPermission.granted,
        WebNotificationPermission.denied => WebworkSystemPermission.denied,
        _ => WebworkSystemPermission.prompt,
      };
    }
    final bool? granted = switch (defaultTargetPlatform) {
      TargetPlatform.macOS =>
        await _plugin
            .resolvePlatformSpecificImplementation<
              MacOSFlutterLocalNotificationsPlugin
            >()
            ?.requestPermissions(alert: true, sound: true),
      TargetPlatform.iOS =>
        await _plugin
            .resolvePlatformSpecificImplementation<
              IOSFlutterLocalNotificationsPlugin
            >()
            ?.requestPermissions(alert: true, sound: true),
      TargetPlatform.android =>
        await _plugin
            .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin
            >()
            ?.requestNotificationsPermission(),
      // Linux and Windows ask nothing of an application.
      _ => true,
    };
    return granted ?? false
        ? WebworkSystemPermission.granted
        : WebworkSystemPermission.denied;
  }

  @override
  Future<void> show(WebworkSystemNotificationRequest request) => _plugin.show(
    id: request.id,
    title: request.title,
    body: request.body,
    payload: request.payload,
    notificationDetails: webworkNotifierDetails(
      request,
      channelName: channelName ?? webworkSystemNotifierLabels().channel,
    ),
  );

  @override
  Future<void> cancel(int id) => _plugin.cancel(id: id);
}
