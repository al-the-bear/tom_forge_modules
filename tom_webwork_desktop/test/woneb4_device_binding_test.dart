/// 06_woneb4: what the device binding brings back of a session (D4 §4.3):
/// the AI session whose trail the panel showed — the run the user left —
/// and the autosave interval, both from the device file.
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tom_core_storage/io.dart';
import 'package:tom_core_storage/settings.dart';
import 'package:tom_kdbx_store/tom_kdbx_store.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';
import 'package:tom_webwork_desktop/tom_webwork_desktop.dart';
import 'package:tom_webwork_ui/tom_webwork_ui.dart';

TomDeviceSettings deviceIn(Directory root) => TomDeviceSettings(
  locator: '${root.path}/${WebworkDeviceKeys.fileName}',
  storage: const TomLocalFileSystemStorage(),
);

WebworkAppState newApp() {
  final keys = WebworkKeyController(
    provider: TomKdbxKeyProvider(),
    store: TomInMemoryKeyStore(),
  );
  return WebworkAppState(
    workspace: WebworkWorkspaceController(),
    lifecycle: WebworkLifecycleController(keys: keys, backends: const []),
    keys: keys,
  );
}

void main() {
  testWidgets('WONEB4-D1: the AI session the trail showed and the autosave '
      'interval come back, and a new session shown is written', (
    tester,
  ) async {
    final root = Directory.systemTemp.createTempSync('woneb4_binding');
    addTearDown(() => root.deleteSync(recursive: true));
    await tester.runAsync(() async {
      final first = deviceIn(root);
      await first.load();
      first
        ..setAiTrailPanel(open: true, height: 240)
        ..aiTrailSession = 'chat'
        ..autosaveInterval = const Duration(seconds: 9);
      await first.save(message: 'seed');
    });

    final app = newApp();
    addTearDown(app.dispose);
    final binding = WebworkDesktopDeviceBinding(
      app: app,
      resolveTrailDirectory: (setting) => webworkResolveAiTrailDirectory(
        setting: setting,
        workingDirectory: null,
        dataDirectory: root.path,
      ),
    );
    await tester.runAsync(() async {
      final device = deviceIn(root);
      await device.load();
      await binding.bind(device);
    });
    expect(app.aiTrail.selected, 'chat');
    expect(app.device.autosaveInterval, const Duration(seconds: 9));

    app.aiTrail.select('default');
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 50));
      final reread = deviceIn(root);
      await reread.load();
      expect(reread.aiTrailSession, 'default');
      expect(reread.aiTrailPanelHeight, 240, reason: 'the panel is kept');
    });
  });
}
