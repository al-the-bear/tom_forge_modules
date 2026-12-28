/// 07_woneb21 — a host kit's editor (an office or PDF editor on a file
/// section) shown in a Documents pane:
///
/// - K1: `showKitEditor` puts it in front of the active pane, once;
/// - K2: closed from its tab row, its owner is told (`kitEditorClosed`);
///   taken out by its owner (`removeKitEditor`), nobody is;
/// - K3: a clean one closes unasked; a dirty one asks — Cancel keeps it,
///   Don't save closes it, Save saves through its own save action and
///   closes once it is clean;
/// - K4: Save with it in front saves it, not a document.
library;

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tom_area_layout/tom_area_layout.dart';
import 'package:tom_core_storage/settings.dart';
import 'package:tom_core_storage/testing.dart';
import 'package:tom_forge_core/tom_forge_core.dart' show FileHandlingResult;
import 'package:tom_forge_kit/editor_state.dart' show StandardEditingActions;
import 'package:tom_forge_kit/tom_forge_kit.dart';
import 'package:tom_kdbx_store/tom_kdbx_store.dart';
import 'package:tom_webwork_ui/tom_webwork_ui.dart';

/// An office editor as a host kit would make it: dirty until saved.
class _OfficeEditor extends ForgeEditor {
  _OfficeEditor(String name)
    : uri = Uri.parse('webwork-file:/doc/s1/$name'),
      title = ValueNotifier(name);

  @override
  final Uri uri;

  @override
  final ValueListenable<String> title;

  final dirty = ValueNotifier(false);
  int saves = 0;

  @override
  ValueListenable<String?> get titleExtension => ValueNotifier(null);

  @override
  ValueListenable<bool> get isDirty => dirty;

  @override
  void markClean() => dirty.value = false;

  @override
  IconData get icon => Icons.description;

  @override
  ForgeComponentSizeHints get sizeHints => const ForgeComponentSizeHints();

  @override
  FileHandlingResult canHandle(Uri uri) => FileHandlingResult.reject;

  @override
  Set<String> get supportedActionIds => const {
    StandardEditingActions.saveActionId,
  };

  @override
  bool executeAction(String actionId) {
    if (actionId != StandardEditingActions.saveActionId) return false;
    saves++;
    dirty.value = false;
    return true;
  }

  @override
  Widget buildMain(BuildContext context) =>
      Text('office ${title.value}', key: Key('office-$uri'));

  @override
  Widget buildCopy(BuildContext context) => buildMain(context);
}

/// The tabs over a layout with one Documents area.
WebworkTabs _tabs() {
  final workspace = WebworkWorkspaceController();
  final layout = TomAreaLayoutController(
    areas: [
      TomAreaRegistration(
        id: 'documents',
        title: () => 'Documents',
        icon: Icons.description_outlined,
      ),
    ],
  );
  final tabs = WebworkTabs(layout: layout, workspace: workspace);
  addTearDown(() {
    tabs.dispose();
    layout.dispose();
    workspace.dispose();
  });
  return tabs;
}

WebworkAppState _app() {
  final keys = WebworkKeyController(
    provider: TomKdbxKeyProvider(),
    store: TomInMemoryKeyStore(),
  );
  return WebworkAppState(
    workspace: WebworkWorkspaceController(),
    lifecycle: WebworkLifecycleController(
      keys: keys,
      backends: [TomMemoryStorage(TomMemoryRemote())],
    ),
    keys: keys,
  );
}

void main() {
  test('K1: a kit editor is shown in front of the active pane, once '
      '[1228]', () {
    final tabs = _tabs();
    final letter = _OfficeEditor('letter.docx');
    tabs
      ..showKitEditor(letter)
      ..showKitEditor(letter);
    expect(tabs.kitEditors, [letter]);
    expect(tabs.editorPanes.expand((p) => p).where((e) => e == letter), [
      letter,
    ]);
    expect(tabs.activeEditor, same(letter));
    expect(tabs.activeKitEditor, same(letter));
    expect(tabs.activeItem, isNull, reason: 'it is no Webwork tab');
  });

  test('K2: closed from its tab row its owner is told; taken out by its '
      'owner nobody is [1228]', () async {
    final tabs = _tabs();
    final closed = <ForgeEditor>[];
    tabs.kitEditorClosed = closed.add;
    final letter = _OfficeEditor('letter.docx');
    final scan = _OfficeEditor('scan.pdf');
    tabs
      ..showKitEditor(letter)
      ..showKitEditor(scan);
    expect(await tabs.layout.closeEditor(letter), isTrue);
    expect(closed, [letter]);
    expect(tabs.kitEditors, [scan]);
    tabs.removeKitEditor(scan);
    expect(closed, [letter]);
    expect(tabs.kitEditors, isEmpty);
    expect(tabs.editorPanes.expand((p) => p), isEmpty);
  });

  testWidgets('K3: a dirty kit editor asks before it closes [1228]', (
    tester,
  ) async {
    final editor = _OfficeEditor('letter.docx');
    Future<bool>? answer;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => answer = webworkMayCloseKitEditor(context, editor),
            child: const Text('close'),
          ),
        ),
      ),
    );
    Future<bool> ask(Key button) async {
      await tester.tap(find.text('close'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('webwork-kit-editor-close')), findsOneWidget);
      expect(
        find.text(
          'Save the changes to "letter.docx" before closing it?',
          findRichText: true,
        ),
        findsOneWidget,
      );
      await tester.tap(find.byKey(button));
      await tester.pumpAndSettle();
      return answer!;
    }

    await tester.tap(find.text('close'));
    await tester.pumpAndSettle();
    expect(await answer!, isTrue, reason: 'clean: closes unasked');
    expect(find.byKey(const Key('webwork-kit-editor-close')), findsNothing);

    editor.dirty.value = true;
    expect(await ask(const Key('webwork-kit-editor-close-cancel')), isFalse);
    expect(editor.saves, 0);
    expect(await ask(const Key('webwork-kit-editor-close-discard')), isTrue);
    expect(editor.saves, 0);
    expect(await ask(const Key('webwork-kit-editor-close-save')), isTrue);
    expect(editor.saves, 1);
    expect(editor.dirty.value, isFalse);
  });

  testWidgets('K4: Save with a kit editor in front saves it [1228]', (
    tester,
  ) async {
    final app = _app();
    addTearDown(app.dispose);
    final editor = _OfficeEditor('letter.docx')..dirty.value = true;
    app.tabs.showKitEditor(editor);
    late BuildContext context;
    await tester.pumpWidget(
      MaterialApp(
        home: WebworkAppScope(
          state: app,
          child: Builder(
            builder: (c) {
              context = c;
              return const SizedBox();
            },
          ),
        ),
      ),
    );
    expect(await runWebworkSave(context), isNull);
    expect(editor.saves, 1);
    expect(editor.dirty.value, isFalse);
  });
}
