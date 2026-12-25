/// A provider whose save fails: the editor tells its host and the document
/// stays dirty, so a failed save is never taken for a saved document.
library;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_md_editor/tom_md_editor.dart';

/// A provider whose save throws while [failing] is set; it records saves.
class _FailingSaveProvider implements MdDocumentProvider {
  bool failing = true;
  final saves = <String>[];

  @override
  Future<String> load() async => '# Server\n';

  @override
  Future<void> save(String markdown) async {
    if (failing) throw StateError('server refused the save');
    saves.add(markdown);
  }

  @override
  bool get canSave => true;

  @override
  Stream<String>? get externalChanges => null;

  @override
  MdDocumentMetadata? get metadata => null;
}

void main() {
  group('MD-SAVEFAIL a failed save', () {
    test('MD-SAVEFAIL-1: reports the failure to onSaveFailed; the document '
        'stays dirty and onSaved is not fired', () async {
      DocumentSaveFailedEvent? failure;
      var saved = false;
      final ctrl = MdEditorController(
        initialMarkdown: '# Doc\n',
        eventHandlers: MdEditorEventHandlers(
          onSaveFailed: (e) => failure = e,
          onSaved: (_) => saved = true,
        ),
      );
      addTearDown(ctrl.dispose);
      ctrl.applyEdit('# Doc\n\nEdited.\n');
      expect(ctrl.isDirty.value, isTrue);

      await ctrl.saveToProvider(_FailingSaveProvider());

      expect(failure, isNotNull);
      expect(failure!.error, isA<StateError>());
      expect(failure!.stackTrace, isNotNull);
      expect(saved, isFalse);
      expect(ctrl.isDirty.value, isTrue);
    });

    test('MD-SAVEFAIL-2: without onSaveFailed the failure is rethrown and the '
        'document stays dirty', () async {
      final ctrl = MdEditorController(initialMarkdown: '# Doc\n');
      addTearDown(ctrl.dispose);
      ctrl.applyEdit('# Doc\n\nEdited.\n');

      await expectLater(
        ctrl.saveToProvider(_FailingSaveProvider()),
        throwsA(isA<StateError>()),
      );
      expect(ctrl.isDirty.value, isTrue);
    });

    test(
      'MD-SAVEFAIL-3: a save that succeeds later clears the dirty state',
      () async {
        final failures = <DocumentSaveFailedEvent>[];
        final ctrl = MdEditorController(
          initialMarkdown: '# Doc\n',
          eventHandlers: MdEditorEventHandlers(onSaveFailed: failures.add),
        );
        addTearDown(ctrl.dispose);
        final provider = _FailingSaveProvider();
        ctrl.applyEdit('# Doc\n\nEdited.\n');
        await ctrl.saveToProvider(provider);
        expect(failures, hasLength(1));

        provider.failing = false;
        await ctrl.saveToProvider(provider);
        expect(failures, hasLength(1));
        expect(provider.saves, ['# Doc\n\nEdited.\n']);
        expect(ctrl.isDirty.value, isFalse);
      },
    );

    test(
      'MD-SAVEFAIL-4: a save refused by onBeforeSave '
      '(MdOperationBlockedException) is rethrown, not reported as failed',
      () async {
        final failures = <DocumentSaveFailedEvent>[];
        final ctrl = MdEditorController(
          initialMarkdown: '# Doc\n',
          eventHandlers: MdEditorEventHandlers(
            onSaveFailed: failures.add,
            onBeforeSave: (_) async =>
                throw const MdOperationBlockedException(message: 'no'),
          ),
        );
        addTearDown(ctrl.dispose);
        await expectLater(
          ctrl.saveToProvider(_FailingSaveProvider()),
          throwsA(isA<MdOperationBlockedException>()),
        );
        expect(failures, isEmpty);
      },
    );

    for (final withHandler in [true, false]) {
      testWidgets('MD-SAVEFAIL-5: auto-save that fails '
          '${withHandler ? 'tells the host' : 'without a handler raises no '
                    'unhandled error'}; the document stays dirty', (
        tester,
      ) async {
        final provider = _FailingSaveProvider();
        final failures = <DocumentSaveFailedEvent>[];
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
                eventHandlers: withHandler
                    ? MdEditorEventHandlers(onSaveFailed: failures.add)
                    : null,
              ),
            ),
          ),
        );
        await tester.pump();

        controller.applyEdit('# Server\n\nTyped.\n');
        await tester.pump(const Duration(milliseconds: 50));
        await tester.pump();

        expect(tester.takeException(), isNull);
        expect(failures, hasLength(withHandler ? 1 : 0));
        expect(provider.saves, isEmpty);
        expect(controller.isDirty.value, isTrue);
      });
    }
  });
}
