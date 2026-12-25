/// 06_woneb1, 06_woneb13 — the area layout's state store over the device
/// settings file (D4 §2.7): the layout in `workspaceLayout`, the editing
/// area's older entries read into its form, `areaBar` and the right panel's
/// layouts as keys of their own, a layout stored before the area layout read
/// as the Documents area, and the layout back after a restart.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:tom_core_storage/settings.dart';
import 'package:tom_core_storage/testing.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';
import 'package:tom_webwork_desktop/tom_webwork_desktop.dart';

void main() {
  late TomMemoryRemote remote;

  Future<TomDeviceSettings> device() async {
    final settings = TomDeviceSettings(
      locator: 'mem:/${WebworkDeviceKeys.fileName}',
      storage: TomMemoryStorage(remote),
    );
    await settings.load();
    return settings;
  }

  WebworkDeviceLayoutStore storeOver(TomDeviceSettings settings) =>
      WebworkDeviceLayoutStore(
        settings,
        save: (message) async {
          await settings.save(message: message);
          return true;
        },
      );

  setUp(() => remote = TomMemoryRemote());

  test('WONEB1-D1: the editing area\'s old entries read into the area '
      'layout\'s form; the layout\'s write replaces them, and a write that '
      'changes nothing is not saved', () async {
    final settings = await device();
    settings.workspaceLayout = {
      'documents': ['mem:/a.webwork'],
      'panes': <Object?>[],
      'activePane': 0,
      'area': 'documents',
      'areas': {
        'documents': {
          'left': {'width': 300},
        },
      },
    };
    var saves = 0;
    final store = WebworkDeviceLayoutStore(
      settings,
      save: (message) async {
        saves++;
        await settings.save(message: message);
        return true;
      },
    );
    final read = await store.read('workspaceLayout') as Map;
    expect(read.keys, isNot(contains('documents')));
    expect((read['areas'] as Map)['documents'], {
      'left': {'width': 300},
      'state': {
        'documents': ['mem:/a.webwork'],
      },
    });

    await store.write('workspaceLayout', read);
    await store.flushed();
    final reread = await device();
    expect(reread.workspaceLayout, read);
    expect(saves, 1);

    // The same document again: nothing to save.
    await store.write('workspaceLayout', read);
    await store.flushed();
    expect(saves, 1);

    // A null document removes the layout.
    await storeOver(reread).write('workspaceLayout', null);
    expect(reread.workspaceLayout, isNull);
  });

  test('WONEB1-D2: the action bar and the right panel are keys of their own',
      () async {
    final settings = await device();
    final store = storeOver(settings);
    await store.write('areaBar', {
      'order': ['documents'],
      'hidden': <Object?>[],
    });
    await store.write('forge.rightPanel.layouts', {'': {'frontTab': 'x'}});
    await store.flushed();
    final reread = await device();
    expect(reread[WebworkDeviceKeys.areaBarKey], {
      'order': ['documents'],
      'hidden': <Object?>[],
    });
    expect(await storeOver(reread).read('forge.rightPanel.layouts'), {
      '': {'frontTab': 'x'},
    });
    expect(
      await storeOver(reread).keys(prefix: 'forge.'),
      ['forge.rightPanel.layouts'],
    );
  });

  test('WONEB1-D3: a layout stored before the area layout reads as the '
      'Documents area with the old side panel width; the layout\'s first '
      'write drops the old key', () async {
    final settings = await device();
    settings
      ..sidePanelWidth = 333
      ..workspaceLayout = {
        'documents': ['mem:/a.webwork'],
        'panes': <Object?>[],
        'activePane': 0,
      };
    final store = storeOver(settings);
    final read = await store.read('workspaceLayout') as Map;
    expect(read['area'], 'documents');
    expect(read['areas'], {
      'documents': {
        'left': {'width': 333.0},
        'state': {
          'documents': ['mem:/a.webwork'],
        },
      },
    });

    await store.write('workspaceLayout', {
      'area': 'documents',
      'areas': {
        'documents': {
          'left': {'width': 333.0},
        },
      },
    });
    await store.flushed();
    expect(settings.sidePanelWidth, isNull);
  });

  test('WONEB1-D4: the layout reset clears the right panel\'s layouts but '
      'keeps the action bar', () async {
    final settings = await device();
    settings
      ..[WebworkDeviceKeys.areaBarKey] = {'order': ['documents']}
      ..[WebworkDeviceKeys.rightPanelLayoutsKey] = {'': {}}
      ..workspaceLayout = {'area': 'documents'};
    settings.clearLayout();
    expect(settings[WebworkDeviceKeys.rightPanelLayoutsKey], isNull);
    expect(settings.workspaceLayout, isNull);
    expect(settings[WebworkDeviceKeys.areaBarKey], {
      'order': ['documents'],
    });
  });
}
