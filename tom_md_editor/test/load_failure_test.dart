/// A provider whose load fails: the editor keeps what it showed, tells its
/// host, and saves nothing to that provider until a load from it succeeds,
/// so a failed load never leads to a save over the provider's document.
library;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_md_editor/tom_md_editor.dart';

/// A provider whose load throws while [failing] is set; it records saves.
class _FlakyProvider implements MdDocumentProvider {
  _FlakyProvider(this.stored);

  String stored;
  bool failing = true;
  final saves = <String>[];

  @override
  Future<String> load() async {
    if (failing) throw StateError('server unavailable');
    return stored;
  }

  @override
  Future<void> save(String markdown) async {
    saves.add(markdown);
    stored = markdown;
  }

  @override
  bool get canSave => true;

  @override
  Stream<String>? get externalChanges => null;

  @override
  MdDocumentMetadata? get metadata => null;
}

void main() {
  group('MD-LOADFAIL a failed load', () {
    test('MD-LOADFAIL-1: reports the failure to onLoadFailed and keeps '
        'the content', () async {
      DocumentLoadFailedEvent? failure;
      var loaded = false;
      final ctrl = MdEditorController(
        initialMarkdown: '# Before\n',
        eventHandlers: MdEditorEventHandlers(
          onLoadFailed: (e) => failure = e,
          onLoaded: (_) => loaded = true,
        ),
      );
      addTearDown(ctrl.dispose);
      final provider = _FlakyProvider('# Server\n');

      await ctrl.loadFromProvider(provider);

      expect(failure, isNotNull);
      expect(failure!.error, isA<StateError>());
      expect(failure!.stackTrace, isNotNull);
      expect(loaded, isFalse);
      expect(ctrl.markdown, '# Before\n');
      expect(ctrl.loadFailedFor(provider), isTrue);
    });

    test(
      'MD-LOADFAIL-2: without onLoadFailed the failure is rethrown',
      () async {
        final ctrl = MdEditorController(initialMarkdown: '# Before\n');
        addTearDown(ctrl.dispose);
        final provider = _FlakyProvider('# Server\n');

        await expectLater(
          ctrl.loadFromProvider(provider),
          throwsA(isA<StateError>()),
        );
        expect(ctrl.markdown, '# Before\n');
        expect(ctrl.loadFailedFor(provider), isTrue);
      },
    );

    test('MD-LOADFAIL-3: nothing is saved to the provider until a load from '
        'it succeeds', () async {
      final ctrl = MdEditorController(
        eventHandlers: MdEditorEventHandlers(onLoadFailed: (_) {}),
      );
      addTearDown(ctrl.dispose);
      final provider = _FlakyProvider('# Server\n');

      await ctrl.loadFromProvider(provider);
      ctrl.replaceContent('# Typed\n');
      await ctrl.saveToProvider(provider);
      expect(provider.saves, isEmpty);
      expect(provider.stored, '# Server\n');

      provider.failing = false;
      await ctrl.loadFromProvider(provider);
      expect(ctrl.loadFailedFor(provider), isFalse);
      expect(ctrl.markdown, '# Server\n');
      ctrl.replaceContent('# Edited\n');
      await ctrl.saveToProvider(provider);
      expect(provider.saves, ['# Edited\n']);
    });

    test('MD-LOADFAIL-4: another provider is saved to as before', () async {
      final ctrl = MdEditorController(
        eventHandlers: MdEditorEventHandlers(onLoadFailed: (_) {}),
      );
      addTearDown(ctrl.dispose);
      await ctrl.loadFromProvider(_FlakyProvider('# Server\n'));
      final other = StringDocumentProvider(markdown: '');
      ctrl.replaceContent('# Other\n');
      await ctrl.saveToProvider(other);
      expect(await other.load(), '# Other\n');
    });

    testWidgets('MD-LOADFAIL-5: the editor with auto-save tells its host and '
        'does not write over the provider\'s document', (tester) async {
      final provider = _FlakyProvider('# Server\n');
      final failures = <DocumentLoadFailedEvent>[];
      final controller = MdEditorController();
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: MdEditor(
              controller: controller,
              documentProvider: provider,
              autoSave: true,
              autoSaveDebounce: const Duration(milliseconds: 10),
              eventHandlers: MdEditorEventHandlers(onLoadFailed: failures.add),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(failures, hasLength(1));

      controller.replaceContent('# Typed\n');
      await tester.pump(const Duration(milliseconds: 50));
      expect(provider.saves, isEmpty);
      expect(provider.stored, '# Server\n');
    });
  });
}
