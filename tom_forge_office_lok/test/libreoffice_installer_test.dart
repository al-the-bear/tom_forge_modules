/// LibreOffice's install help in Forge (DPLD-3): the missing-LibreOffice
/// panel and the External Tools row show `TomLibreOfficeInstallHelp`
/// (tom_tool_installer_ui); a confirmed route runs through
/// `forgeLibreOfficeInstaller` (tom_tool_installer's `TomRouteInstaller`,
/// whose own suite covers elevation, PATH, Stop and the hash check), its
/// output streams into the help, and when it ends detection runs again and
/// the panel, the editor and the row follow. Every process is a fake
/// (`FakeInstallStarter`): no test installs anything.
library;


import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_forge_kit/tom_forge_kit.dart';
import 'package:tom_forge_office_lok/tom_forge_office_lok.dart';
import 'package:tom_forge_office_lok_testing/tom_forge_office_lok_testing.dart';
import 'package:tom_office_editor/tom_office_editor.dart';
import 'package:tom_tool_installer_ui/tom_tool_installer_ui.dart';

const _missing = LibreOfficeInstallation(state: LibreOfficeState.missing);

/// The PATH the test installer runs its commands with on macOS.
const _macPath = '/usr/bin:/bin:/opt/homebrew/bin:/usr/local/bin';

/// The LibreOffice row whose check answers [installation] (the module's
/// help builder is set on it), without a detector.
class _ScriptedTool extends ForgeLibreOfficeTool {
  _ScriptedTool(this.installation);

  LibreOfficeInstallation installation;
  var checks = 0;

  @override
  Future<ForgeToolCopy> check(String? path) async {
    checks++;
    return remember(installation);
  }

  @override
  Future<List<ForgeToolCopy>> autoDetect() async => const [];
}

/// Taps [key] after scrolling it into view.
Future<void> _tap(WidgetTester tester, String key) async {
  final finder = find.byKey(ValueKey(key));
  await tester.ensureVisible(finder);
  await tester.tap(finder);
}

void main() {
  testWidgets('FOFF-INSTALL-1: the missing-LibreOffice panel runs the '
      'Homebrew route after the confirmation: brew install --cask '
      'libreoffice with Homebrew\'s folders on PATH, its output in the '
      'panel; when it exits detection runs again and the tab turns into the '
      'editor', (tester) async {
    final starter = FakeInstallStarter();
    final w = ForgeOfficeLokWorkspace(
      installation: _missing,
      installer: forgeOfficeTestInstaller(starter: starter),
    );
    final a = await w.add('/docs/a.docx');
    await w.module.detection;
    w.module.openUri(a);
    final editor = w.editorOf(a)! as ForgeOfficeEditor;
    await w.show(tester, editor);
    expect(find.text('LibreOffice is not installed.'), findsOneWidget);
    expect(find.text('Install with Homebrew'), findsOneWidget);
    expect(find.text('Open with ZetaOffice'), findsNothing);

    await _tap(tester, 'tool-install-run-macos-brew-cask');
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('tool-install-confirm-dialog')),
      findsOneWidget,
    );
    expect(starter.started, isEmpty, reason: 'nothing runs before the yes');
    await tester.tap(find.byKey(const ValueKey('tool-install-confirm')));
    await tester.pump();
    await tester.pump();

    final brew = starter.started.single;
    expect(brew.executable, '/opt/homebrew/bin/brew');
    expect(brew.arguments, ['install', '--cask', 'libreoffice']);
    expect(brew.environment, {'PATH': _macPath});
    brew.out('==> Downloading https://download.documentfoundation.org/\n');
    brew.err('==> Installing Cask libreoffice\n');
    await tester.pump();
    await tester.pump();
    final output = tester
        .widget<SelectableText>(
          find.byKey(const ValueKey('tool-install-output')),
        )
        .data!;
    expect(output, contains('\$ brew install --cask libreoffice'));
    expect(output, contains('==> Downloading'));
    expect(output, contains('==> Installing Cask libreoffice'));
    expect(w.detections, hasLength(1));

    w.installation = forgeOfficeFoundLibreOffice;
    brew.exit(0);
    await tester.pumpAndSettle();
    expect(w.detections, hasLength(2), reason: 'detection ran again');
    expect(editor.controller.state, TomOfficeEditorState.open);
    expect(
      find.byKey(const ValueKey('forge-office-missing-panel')),
      findsNothing,
    );
    expect(find.byType(TomOfficeEditor), findsOneWidget);
    await w.close(tester);
  });

  testWidgets('FOFF-INSTALL-2: a failed install stays in the panel with its '
      'exit code; Stop kills the running command', (tester) async {
    final starter = FakeInstallStarter();
    final w = ForgeOfficeLokWorkspace(
      installation: _missing,
      installer: forgeOfficeTestInstaller(starter: starter),
    );
    final a = await w.add('/docs/a.xlsx');
    await w.module.detection;
    w.module.openUri(a);
    final editor = w.editorOf(a)! as ForgeOfficeEditor;
    await w.show(tester, editor);

    await _tap(tester, 'tool-install-run-macos-brew-cask');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('tool-install-confirm')));
    await tester.pump();
    await tester.pump();
    final brew = starter.started.single;
    await _tap(tester, 'tool-install-stop');
    await tester.pumpAndSettle();
    expect(brew.killed, isTrue);
    expect(find.textContaining('failed (exit -1): Stopped.'), findsOneWidget);
    expect(w.detections, hasLength(2), reason: 'detection ran again');
    expect(editor.controller.state, TomOfficeEditorState.unavailable);

    starter.onStart = (p) => p.exit(1);
    await _tap(tester, 'tool-install-run-macos-brew-cask');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('tool-install-confirm')));
    await tester.pumpAndSettle();
    expect(starter.started, hasLength(2));
    expect(
      find.textContaining(
        'failed (exit 1): brew install --cask libreoffice exited with 1',
      ),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('forge-office-missing-panel')),
      findsOneWidget,
    );
    await w.close(tester);
  });

  testWidgets('FOFF-TOOL-6: the External Tools row shows the install help '
      'while LibreOffice is missing and not once it is found; an install '
      'from the row checks the row again', (tester) async {
    final tool = _ScriptedTool(_missing);
    final starter = FakeInstallStarter();
    final module = ForgeOfficeLokModule(
      detect: (_) async => tool.installation,
      cleanUpHelpers: () async {},
      libreOfficeTool: tool,
      installer: forgeOfficeTestInstaller(starter: starter),
    );
    await pumpForgeExternalToolsTile(tester, forgeShellExternalToolsOf(module));
    expect(forgeExternalToolHelp('libreoffice'), findsOneWidget);
    expect(find.text('LibreOffice is not installed.'), findsOneWidget);
    expect(find.text('Install with Homebrew'), findsOneWidget);
    expect(find.textContaining('Download: '), findsNothing);
    final checksBefore = tool.checks;

    await _tap(tester, 'tool-install-run-macos-brew-cask');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('tool-install-confirm')));
    await tester.pump();
    await tester.pump();
    final brew = starter.started.single;
    expect(brew.arguments, ['install', '--cask', 'libreoffice']);
    brew.out('==> Moving App \'LibreOffice.app\' to \'/Applications\'\n');
    await tester.pump();
    await tester.pump();
    expect(find.textContaining('Moving App'), findsOneWidget);

    tool.installation = forgeOfficeFoundLibreOffice;
    brew.exit(0);
    await tester.pumpAndSettle();
    expect(tool.checks, greaterThan(checksBefore), reason: 'checked again');
    expect(forgeExternalToolHelp('libreoffice'), findsNothing);
    expect(find.textContaining('Found'), findsOneWidget);
    expect(module.installation, forgeOfficeFoundLibreOffice);
  });

  testWidgets('FOFF-TOOL-7: a found LibreOffice shows no help in the row; a '
      'too old one shows it with its version', (tester) async {
    final tool = _ScriptedTool(forgeOfficeFoundLibreOffice);
    final module = ForgeOfficeLokModule(
      detect: (_) async => tool.installation,
      cleanUpHelpers: () async {},
      libreOfficeTool: tool,
      installer: forgeOfficeTestInstaller(),
    );
    await pumpForgeExternalToolsTile(tester, forgeShellExternalToolsOf(module));
    expect(forgeExternalToolHelp('libreoffice'), findsNothing);
    expect(find.byType(TomLibreOfficeInstallHelp), findsNothing);

    tool.installation = const LibreOfficeInstallation(
      state: LibreOfficeState.tooOld,
      bundlePath: '/Applications/LibreOffice.app',
      version: '24.2.7.2',
    );
    await tester.tap(forgeExternalToolCheck('libreoffice'));
    await tester.pumpAndSettle();
    expect(forgeExternalToolHelp('libreoffice'), findsOneWidget);
    expect(
      find.text('LibreOffice 24.2.7.2 is older than 26.8.3.1.'),
      findsOneWidget,
    );
  });
}
