/// 06_woneb6: the system notifier over `flutter_local_notifications`.
///
/// - N1: the initialization registers the action sets as Apple's categories,
///   names Linux's default action and identifies the application to Windows
///   with a group (so a shown toast can be taken away);
/// - N2: a request's actions reach every platform's details, Apple's as the
///   category it names;
/// - N3: through the plugin on macOS (its platform channel answered here):
///   start initializes and asks, show and cancel reach the platform, and a
///   click or action comes back with the entry's key and the action.
library;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_webwork_desktop/tom_webwork_desktop.dart';
import 'package:tom_webwork_ui/tom_webwork_ui.dart';

const _channel = MethodChannel('dexterous.com/flutter/local_notifications');

const _reminder = WebworkSystemNotificationCategory('reminder', [
  WebworkSystemNotificationAction('complete', 'Complete'),
  WebworkSystemNotificationAction('snooze:0', 'For 5m'),
  WebworkSystemNotificationAction('open', 'Open'),
]);

const _request = WebworkSystemNotificationRequest(
  id: 42,
  title: 'Webwork',
  body: 'Water the roses',
  category: _reminder,
  payload: 'reminder:roses',
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('N1: categories, the default action and the Windows identity', () {
    final settings = webworkNotifierInitialization([
      _reminder,
    ], openLabel: 'Open');
    final category = settings.macOS!.notificationCategories.single;
    expect(category.identifier, 'reminder');
    expect(
      [for (final a in category.actions) a.identifier],
      ['complete', 'snooze:0', 'open'],
    );
    expect(
      [for (final a in category.actions) a.title],
      ['Complete', 'For 5m', 'Open'],
    );
    expect(settings.linux!.defaultActionName, 'Open');
    expect(settings.windows!.appUserModelId, 'Tom.Webwork');
    expect(settings.windows!.groupName, webworkNotificationGroup);
    expect(settings.web, isNotNull);
  });

  test('N2: the actions reach every platform\'s details', () {
    final details = webworkNotifierDetails(_request, channelName: 'Reminders');
    expect(details.macOS!.categoryIdentifier, 'reminder');
    expect(details.iOS!.categoryIdentifier, 'reminder');
    expect(
      [for (final a in details.linux!.actions) a.key],
      ['complete', 'snooze:0', 'open'],
    );
    expect(
      [for (final a in details.windows!.actions) a.arguments],
      ['complete', 'snooze:0', 'open'],
    );
    expect(
      [for (final a in details.windows!.actions) a.content],
      ['Complete', 'For 5m', 'Open'],
    );
    expect(
      [for (final a in details.web!.actions) a.action],
      ['complete', 'snooze:0', 'open'],
    );
    expect(
      [for (final a in details.android!.actions!) a.id],
      ['complete', 'snooze:0', 'open'],
    );
    expect(details.android!.channelId, webworkNotificationChannel);
  });

  test(
    'N3: start, show, cancel and the responses through the plugin',
    () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      MacOSFlutterLocalNotificationsPlugin.registerWith();
      final calls = <MethodCall>[];
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(_channel, (call) async {
        calls.add(call);
        return switch (call.method) {
          'initialize' || 'requestPermissions' => true,
          _ => null,
        };
      });
      addTearDown(() => messenger.setMockMethodCallHandler(_channel, null));

      final responses = <(String, String?)>[];
      final notifier = WebworkLocalSystemNotifier(
        openLabel: 'Open',
        channelName: 'Reminders',
      );
      final permission = await notifier.start(
        categories: const [_reminder],
        onResponse: (payload, action) => responses.add((payload, action)),
      );
      expect(permission, WebworkSystemPermission.granted);
      expect(calls.map((c) => c.method), contains('initialize'));

      await notifier.show(_request);
      final show = calls.lastWhere((c) => c.method == 'show');
      expect((show.arguments as Map)['id'], 42);
      expect((show.arguments as Map)['body'], 'Water the roses');
      expect((show.arguments as Map)['payload'], 'reminder:roses');

      await notifier.cancel(42);
      expect(calls.last.method, 'cancel');

      Future<void> respond(String? actionId, int type) =>
          messenger.handlePlatformMessage(
            _channel.name,
            _channel.codec.encodeMethodCall(
              MethodCall('didReceiveNotificationResponse', {
                'notificationId': 42,
                'actionId': actionId,
                'payload': 'reminder:roses',
                'notificationResponseType': type,
              }),
            ),
            (_) {},
          );
      await respond(null, 0);
      await respond('snooze:0', 1);
      expect(responses, [
        ('reminder:roses', null),
        ('reminder:roses', 'snooze:0'),
      ]);
    },
  );
}
