// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

/// The suite's single-section Webwork documents module beside an extension
/// that claims Webwork documents too (Webforge's Webwork module):
///
/// - SSD-1: it is registered among Forge's own modules, before the
///   extensions', and the editor picker offers a single-section document's
///   body type both the kind and the extension's own editor (the user's
///   default decides);
/// - SSD-2: a document of more than one section is handed on to the
///   extension, without the module's notice;
/// - SSD-3: without an extension that takes it, such a document is said so.
///
/// Composed on the real clock (`test`): the office module detects
/// LibreOffice with short processes when it is activated.
library;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_document_format/tom_document_format.dart';
import 'package:tom_forge_suite/forge_suite.dart';
import 'package:tom_forge_shell/tom_forge_shell.dart';
import 'package:tom_forge_terminal/tom_forge_terminal.dart'
    show forgeTerminalComponents;

final _now = DateTime.utc(2026, 12, 30, 10);

/// An extension's module that claims every Webwork document and offers its
/// own editor for spreadsheet sections, as Webwork's module does.
class _Webwork extends ForgeModule {
  final List<Uri> opened = [];

  @override
  String get displayName => 'Webwork stand-in';

  @override
  void activate(ForgeShellApi shell) {}

  @override
  void deactivate() {}

  @override
  List<ForgeEditor> get editors => const [];

  @override
  List<ForgeView> get views => const [];

  @override
  List<ForgeAction> get actions => const [];

  @override
  List<ForgeShortcutBinding> get shortcuts => const [];

  @override
  bool openUri(Uri uri, {int? middlePanelIndex}) {
    if (!uri.path.contains('.webwork')) return false;
    opened.add(uri);
    return true;
  }

  @override
  List<ForgeKitEditorChoice> get contentTypeEditorChoices => [
    ForgeKitEditorChoice(
      id: 'webwork.spreadsheet',
      label: 'Webwork spreadsheet',
      icon: const IconData(0xe001),
      contentTypes: const [TomDocumentBodyTypes.spreadsheet],
      open: (_) {},
    ),
  ];
}

TomDocumentParts _sheet({bool twoSections = false}) {
  final parts = TomSingleSectionDocument.create(
    rootId: 'root',
    sectionId: 'sheet-1',
    title: 'Stock',
    bodyType: TomDocumentBodyTypes.spreadsheet,
    body: const {'cells': <String, Object?>{}},
    now: _now,
  ).parts;
  if (!twoSections) return parts;
  return parts.withRecords([
    {
      'id': 'root',
      'item_types': <Object?>[],
      'title': 'Stock',
      'created': '2026-12-30T10:00:00Z',
      'updated': '2026-12-30T10:00:00Z',
      'children': [
        {r'$ref': '#sheet-1'},
        {r'$ref': '#sheet-2'},
      ],
    },
    {
      'id': 'sheet-2',
      'item_types': <Object?>[],
      'title': 'More',
      'created': '2026-12-30T10:00:00Z',
      'updated': '2026-12-30T10:00:00Z',
      'body_type': TomDocumentBodyTypes.spreadsheet,
    },
  ]);
}

Future<(DefaultShellApi, ForgeSuite)> _compose(_Webwork? webwork) async {
  final shell = DefaultShellApi.withDefaults(
    fileSystemSeed: const {},
    appName: 'section documents',
    navigatorKey: GlobalKey<NavigatorState>(),
    stateStore: ForgeMemoryStateStore(),
    components: forgeInScope('tom_forge_terminal', forgeTerminalComponents),
  );
  addTearDown(shell.dispose);
  final suite = await composeForgeSuite(
    shell: shell,
    workspaceRoot: '/',
    restoreApplications: false,
    extensions: [
      if (webwork != null) ForgeSuiteExtension(modules: (_) => [webwork]),
    ],
  );
  return (shell, suite);
}

Future<void> _until(bool Function() done) async {
  for (var i = 0; i < 200 && !done(); i++) {
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('SSD-1: before the extensions\' modules, and the picker offers the '
      'kind and the extension\'s editor by body type', () async {
    final webwork = _Webwork();
    final (shell, suite) = await _compose(webwork);
    final modules = shell.modules.allKitModules.toList();
    expect(
      modules.indexOf(suite.sectionDocumentsModule),
      lessThan(modules.indexOf(webwork)),
    );

    final answer = await shell.editorPicker.choicesFor(
      ForgeContentItem(
        Uri.file('/stock.webwork.zip'),
        contentType: TomDocumentBodyTypes.spreadsheet,
      ),
    );
    expect(
      answer.choices.map((c) => c.id),
      containsAll(['sheetDocument', 'webwork.spreadsheet']),
    );
  });

  test('SSD-2: a document of two sections goes to the extension, without '
      'the notice', () async {
    final webwork = _Webwork();
    final (shell, _) = await _compose(webwork);
    final uri = Uri.file('/two.webwork.zip');
    await shell.fileSystem.write(
      uri,
      await const TomBundleDocumentFormat().writeZip(
        null,
        _sheet(twoSections: true),
      ),
    );

    expect(await shell.openFile(uri), isTrue);
    await _until(() => webwork.opened.isNotEmpty);
    expect(webwork.opened, [uri]);
    final notices = shell.notifications as DefaultNotificationManager;
    expect(notices.history.value, isEmpty);
  });

  test('SSD-3: without an extension that takes it, a document of two '
      'sections is said so', () async {
    final (shell, _) = await _compose(null);
    final uri = Uri.file('/two.webwork.zip');
    await shell.fileSystem.write(
      uri,
      await const TomBundleDocumentFormat().writeZip(
        null,
        _sheet(twoSections: true),
      ),
    );
    final notices = shell.notifications as DefaultNotificationManager;

    expect(await shell.openFile(uri), isTrue);
    await _until(() => notices.history.value.isNotEmpty);
    // This test loads no text resources: the notice reads as its text id.
    expect(
      notices.history.value.single.message,
      contains('notSingleSectionMessage'),
    );
  });
}
