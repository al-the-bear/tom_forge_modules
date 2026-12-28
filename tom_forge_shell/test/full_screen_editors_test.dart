// An editor shown while a full-screen application is in front belongs to
// that application (`FullScreenLayout`, `ForgeEditorHost.showEditor`): it is
// one of its open editors, kept across application switches with its other
// editors, never placed in the panel shell's middle panels, closed through
// the editor host, and asked about at quit. Webforge relies on it: Forge's
// office and PDF editors open inside the Webwork full-screen application.

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tom_forge_core/tom_forge_core.dart' show FileHandlingResult;
import 'package:tom_forge_shell/tom_forge_shell.dart';

/// An editor of one document that can be made dirty.
class _Editor extends ForgeEditor {
  _Editor(String path) : uri = Uri.file(path);

  @override
  final Uri uri;

  final ValueNotifier<bool> _dirty = ValueNotifier(false);

  void edit() => _dirty.value = true;

  @override
  ValueListenable<bool> get isDirty => _dirty;

  @override
  void markClean() => _dirty.value = false;

  @override
  String? getContent() => '';

  @override
  ValueListenable<String> get title => ValueNotifier(uri.pathSegments.last);

  @override
  ValueListenable<String?> get titleExtension => ValueNotifier(null);

  @override
  IconData get icon => Icons.note;

  @override
  ForgeComponentSizeHints get sizeHints => const ForgeComponentSizeHints();

  @override
  Widget buildMain(BuildContext context) => const SizedBox();

  @override
  Widget buildCopy(BuildContext context) => const SizedBox();

  @override
  FileHandlingResult canHandle(Uri uri) => FileHandlingResult.reject;

  @override
  Set<String> get supportedActionIds => const {};

  @override
  bool isActionEnabled(String actionId) => false;

  @override
  bool executeAction(String actionId) => false;
}

/// The full-screen application's own view.
class _View extends ForgeView {
  @override
  ValueListenable<String> get title => ValueNotifier('Documents');
  @override
  ValueListenable<String?> get titleExtension => ValueNotifier(null);
  @override
  IconData get icon => Icons.article;
  @override
  ForgeComponentSizeHints get sizeHints => const ForgeComponentSizeHints();
  @override
  Widget buildMain(BuildContext context) => const SizedBox();
  @override
  Widget buildCopy(BuildContext context) => const SizedBox();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late DefaultShellApi shell;
  late DefaultLayoutController layout;
  late ForgeApplicationRegistry applications;

  setUp(() {
    shell = DefaultShellApi.withDefaults(
      fileSystemSeed: const {},
      appName: 'full-screen editors',
      navigatorKey: GlobalKey<NavigatorState>(),
      stateStore: ForgeMemoryStateStore(),
    );
    layout = shell.layout as DefaultLayoutController;
    applications = shell.applications;
    applications.add(
      ForgeApplication(id: 'panels', title: 'Panels'),
      activate: true,
    );
    applications.add(
      ForgeApplication(
        id: 'full',
        title: 'Full screen',
        layout: FullScreenLayout(view: _View()),
      ),
    );
  });

  tearDown(() => shell.dispose());

  bool inMiddlePanels(ForgeEditor editor) =>
      layout.middlePanels.value.any((group) => group.contains(editor));

  test('an editor shown while a full-screen application is in front is its '
      'open editor, not a tab of the panels', () async {
    final panelEditor = _Editor('/panel.kit');
    await shell.editorHost.showEditor(panelEditor);
    applications.activate('full');

    final editor = _Editor('/section.odt');
    await shell.editorHost.showEditor(editor);

    expect(shell.systemState.openEditors, [editor]);
    expect(shell.systemState.activeEditor, same(editor));
    expect(inMiddlePanels(editor), isFalse);
    expect(inMiddlePanels(panelEditor), isTrue);
  });

  test('it is kept across switches with the application\'s other editors, '
      'and the panel application never shows it', () async {
    final panelEditor = _Editor('/panel.kit');
    await shell.editorHost.showEditor(panelEditor);
    applications.activate('full');
    final first = _Editor('/first.odt');
    final second = _Editor('/second.pdf');
    await shell.editorHost.showEditor(first);
    await shell.editorHost.showEditor(second);

    applications.activate('panels');

    expect(shell.systemState.openEditors, [panelEditor]);
    expect(inMiddlePanels(first), isFalse);
    expect(inMiddlePanels(second), isFalse);
    expect(inMiddlePanels(panelEditor), isTrue);

    applications.activate('full');

    expect(shell.systemState.openEditors, [first, second]);
    expect(shell.systemState.activeEditor, same(second));
    expect(inMiddlePanels(first), isFalse);
  });

  test(
    'an unsaved one is kept while many other applications are visited',
    () async {
      applications.activate('full');
      final editor = _Editor('/section.odt');
      await shell.editorHost.showEditor(editor);
      editor.edit();
      // More applications than the system state keeps states for (10).
      for (var i = 0; i < 12; i++) {
        applications.add(ForgeApplication(id: 'other$i', title: 'Other $i'));
        applications.activate('other$i');
      }

      applications.activate('full');

      expect(shell.systemState.openEditors, [editor]);
    },
  );

  test('it is closed through the editor host, leaving the panels as they '
      'were', () async {
    final panelEditor = _Editor('/panel.kit');
    await shell.editorHost.showEditor(panelEditor);
    layout.splitMiddlePanel();
    final groups = layout.middlePanels.value.length;
    applications.activate('full');
    final editor = _Editor('/section.odt');
    await shell.editorHost.showEditor(editor);

    expect(await shell.editorHost.closeEditor(editor), isTrue);

    expect(shell.systemState.openEditors, isEmpty);
    expect(await shell.editorHost.closeEditor(editor), isFalse);
    applications.activate('panels');
    expect(shell.systemState.openEditors, [panelEditor]);
    expect(layout.middlePanels.value, hasLength(groups));
  });

  test('quitting with it unsaved names it under its application, also while '
      'another application is in front', () async {
    applications.activate('full');
    final editor = _Editor('/section.odt');
    await shell.editorHost.showEditor(editor);
    editor.edit();
    applications.activate('panels');

    final asked = <List<ForgeQuitObjection>>[];
    applications.confirmQuit = (objections) async {
      asked.add(objections);
      return false;
    };

    expect(await applications.quit(), isFalse);
    expect(asked, hasLength(1));
    final objection = asked.single.single;
    expect(objection.application.id, 'full');
    expect(objection.unsavedEditors, [editor]);
  });
}
