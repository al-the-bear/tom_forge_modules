/// ForgeSharedPreferencesStateStore: each value type stored as the Forge
/// preferences always stored it, and the kit's preferences over it keeping
/// every `forge.*` key and encoding, so an existing user's preferences load
/// unchanged.
library;

import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tom_editors_shared/text_types.dart' show ForgeTextSettings;
import 'package:tom_forge_core/tom_forge_core.dart' show ForgeSearchConfig;
import 'package:tom_forge_kit/tom_forge_kit.dart';
import 'package:tom_forge_kit_preferences/tom_forge_kit_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('ForgeSharedPreferencesStateStore', () {
    setUp(() => SharedPreferences.setMockInitialValues({}));

    test('stores each value type as shared_preferences did', () async {
      final store = ForgeSharedPreferencesStateStore();
      await store.write('forge.b', true);
      await store.write('forge.i', 42);
      await store.write('forge.d', 14.0);
      await store.write('forge.s', 'text');
      await store.write('forge.sl', <String>['x', 'y']);
      await store.write('forge.m', <String, Object?>{'a': 1});
      await store.write('forge.l', [1, 'two']);
      await store.write('other', 'x');
      await store.flushed();

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool('forge.b'), isTrue);
      expect(prefs.getInt('forge.i'), 42);
      expect(prefs.getDouble('forge.d'), 14.0);
      expect(prefs.get('forge.d'), isA<double>());
      expect(prefs.getString('forge.s'), 'text');
      expect(prefs.getStringList('forge.sl'), ['x', 'y']);
      expect(prefs.getString('forge.m'), '{"a":1}');
      expect(prefs.getString('forge.l'), '[1,"two"]');

      expect(await store.read('forge.i'), 42);
      expect(await store.read('forge.sl'), ['x', 'y']);
      expect(await store.read('forge.m'), '{"a":1}');
      expect(await store.keys(prefix: 'forge.'), [
        'forge.b',
        'forge.d',
        'forge.i',
        'forge.l',
        'forge.m',
        'forge.s',
        'forge.sl',
      ]);

      await store.write('forge.s', null);
      expect(prefs.containsKey('forge.s'), isFalse);
    });

    test('the kit preferences keep every key and encoding', () async {
      final preferences = ForgeKitPreferences(
        stateStore: ForgeSharedPreferencesStateStore(),
      );
      await preferences.load();
      preferences
        ..setEditorTextSettings(
          'md',
          const ForgeTextSettings(fontSize: 16, tabSize: 4),
        )
        ..setEditorSpecificConfig('md', <String, dynamic>{'preview': true})
        ..setFileTypeDefaultEditor('TXT', 'plain')
        ..setShortcutOverride(
          'a.find',
          const ForgeShortcutKey(
            key: LogicalKeyboardKey.keyF,
            primaryModifier: true,
          ),
        )
        ..setChordOverride(
          'a.fold',
          const ForgeChordKey(
            firstKey: ForgeShortcutKey(key: LogicalKeyboardKey.keyK),
            secondKey: ForgeShortcutKey(key: LogicalKeyboardKey.keyJ),
          ),
        )
        ..addDeletedBinding('a.gone')
        ..searchConfig = const ForgeSearchConfig(maxFileResults: 9);
      await preferences.setExternalToolPath('pandoc', '/bin/pandoc');
      await preferences.flushed();

      final prefs = await SharedPreferences.getInstance();
      final f = LogicalKeyboardKey.keyF.keyId;
      final k = LogicalKeyboardKey.keyK.keyId;
      final j = LogicalKeyboardKey.keyJ.keyId;
      final key =
          '"primaryModifier":false,"control":false,"shift":false,'
          '"alt":false';
      expect(prefs.getKeys(), {
        'forge.editor.textSettings',
        'forge.editor.specificConfig',
        'forge.files.typeDefaults',
        'forge.shortcuts.overrides',
        'forge.shortcuts.chordOverrides',
        'forge.shortcuts.deletedBindings',
        'forge.search.config',
        'forge.tools.pandoc.path',
      });
      expect(
        prefs.getString('forge.editor.textSettings'),
        jsonEncode({
          'md': {
            'fontFamily': const ForgeTextSettings().fontFamily,
            'uiFontFamily': null,
            'fontSize': 16.0,
            'lineHeight': const ForgeTextSettings().lineHeight,
            'tabSize': 4,
            'insertSpaces': true,
            'showWhitespace': false,
            'wordWrap': true,
            'showLineNumbers': true,
            'highlightCurrentLine': true,
            'maxUndoHistory': const ForgeTextSettings().maxUndoHistory,
          },
        }),
      );
      expect(
        prefs.getString('forge.editor.specificConfig'),
        '{"md":{"preview":true}}',
      );
      expect(prefs.getString('forge.files.typeDefaults'), '{".txt":"plain"}');
      expect(
        prefs.getString('forge.shortcuts.overrides'),
        '{"a.find":{"keyId":$f,"primaryModifier":true,"control":false,'
        '"shift":false,"alt":false}}',
      );
      expect(
        prefs.getString('forge.shortcuts.chordOverrides'),
        '{"a.fold":{"firstKey":{"keyId":$k,$key},'
        '"secondKey":{"keyId":$j,$key}}}',
      );
      expect(prefs.getString('forge.shortcuts.deletedBindings'), '["a.gone"]');
      expect(
        prefs.getString('forge.search.config'),
        jsonEncode(const ForgeSearchConfig(maxFileResults: 9).toJson()),
      );
      expect(prefs.getString('forge.tools.pandoc.path'), '/bin/pandoc');

      await preferences.setExternalToolPath('pandoc', '');
      expect(prefs.containsKey('forge.tools.pandoc.path'), isFalse);
    });

    test('an existing user\'s values load unchanged, the tool paths found '
        'by enumerating the keys', () async {
      SharedPreferences.setMockInitialValues({
        'forge.files.typeDefaults': '{"docx":"office","PDF":"pdf"}',
        'forge.shortcuts.deletedBindings': '["x.y"]',
        'forge.tools.office.path': '/Applications/Office.app',
        'forge.tools.pandoc_3.path': '/opt/pandoc',
        'forge.tools.empty.path': '',
        'forge.tools.Bad.path': '/nope',
        'forge.search.config': 'not json',
      });
      final preferences = ForgeKitPreferences(
        stateStore: ForgeSharedPreferencesStateStore(),
      );
      await preferences.load();
      expect(preferences.fileTypeDefaultEditors, {
        '.docx': 'office',
        '.pdf': 'pdf',
      });
      expect(preferences.deletedBindings, {'x.y'});
      expect(
        preferences.externalToolPath('office'),
        '/Applications/Office.app',
      );
      expect(preferences.externalToolPath('pandoc_3'), '/opt/pandoc');
      expect(preferences.externalToolPath('empty'), isNull);
      expect(preferences.externalToolPath('Bad'), isNull);
      expect(
        preferences.searchConfig.toJson(),
        const ForgeSearchConfig().toJson(),
      );
    });
  });
}
