/// The workspace dialog and the welcome page in the scope they are
/// constructed in (the workspace guidelines i18n.md section 7 and
/// ui_authorization.md section 3): they show the words of the package's
/// resource file, and their elements are graded there — one of grade none,
/// one disabled and one read.
library;

import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_forge_desktop_host/tom_forge_desktop_host.dart';
import 'package:tom_forge_shell/tom_forge_shell.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

/// The scope an application mounts the package under.
const _scope = 'tom_forge_desktop_host';

void main() {
  testWidgets('the workspace dialog shows the package\'s words and checks '
      'the folder in them', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: runInScopePath(_scope, WorkspaceFolderSelector.new),
        ),
      ),
    );
    for (final text in const [
      'Open Workspace',
      'Select a folder to open as your workspace:',
      'Workspace folder',
      'Browse...',
      'Cancel',
      'Open',
    ]) {
      expect(find.text(text), findsOneWidget, reason: text);
    }
    await tester.tap(find.text('Open'));
    await tester.pump();
    expect(find.text('Please enter a folder path'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '/no/such/folder/here');
    await tester.tap(find.text('Open'));
    await tester.pump();
    expect(find.text('Folder does not exist'), findsOneWidget);
  });

  group('the welcome page', () {
    late List<Directory> opened;

    Future<void> pump(WidgetTester tester) async {
      tester.view.physicalSize = const Size(1200, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final preferences = ForgePreferencesService(
        stateStore: ForgeMemoryStateStore(),
      );
      await tester.runAsync(() async {
        await preferences.load();
        await preferences.addRecentWorkspace(Directory.systemTemp.path);
      });
      opened = [];
      await tester.pumpWidget(
        MaterialApp(
          home: runInScopePath(
            _scope,
            () => WorkspaceWelcomePage(
              onFolderSelected: opened.add,
              preferencesService: preferences,
            ),
          ),
        ),
      );
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pumpAndSettle();
    }

    testWidgets('shows the package\'s words', (tester) async {
      await pump(tester);
      for (final text in const [
        'Tom Forge',
        'Visual IDE Shell',
        'Start',
        'Open Folder...',
        'Open a folder as your workspace',
        'Reset UI',
        'Start with a fresh layout (discard panel positions)',
        'Quick Access',
      ]) {
        expect(find.text(text), findsOneWidget, reason: text);
      }
      expect(find.textContaining('(max '), findsOneWidget);
    });

    testWidgets('the quick access limit is the text\'s parameter, rendered '
        'by the text itself', (tester) async {
      await pump(tester);
      final max = ForgePreferencesService(
        stateStore: ForgeMemoryStateStore(),
      ).maxRecentWorkspaces;
      expect(find.text('(max $max)'), findsOneWidget);
    });

    testWidgets('none hides an element, disabled shows it inactive, read '
        'shows it without changing it', (tester) async {
      await withAuthGrades(
        const {
          '$_scope.start.openFolderTile': TomAuthState.none,
          '$_scope.quickAccess.folderTile': TomAuthState.disabled,
          '$_scope.start.resetUiCheckbox': TomAuthState.read,
        },
        () async {
          await pump(tester);
          expect(find.text('Open Folder...'), findsNothing);

          final folder = workspaceFolderName(Directory.systemTemp.path);
          expect(find.text(folder), findsOneWidget);
          expect(find.byTooltip(forgeNotPermittedTooltip()), findsOneWidget);
          await tester.tap(find.text(folder), warnIfMissed: false);
          await tester.pumpAndSettle();
          expect(opened, isEmpty);

          expect(find.text('Reset UI'), findsOneWidget);
          await tester.tap(find.text('Reset UI'), warnIfMissed: false);
          await tester.pumpAndSettle();
          expect(tester.widget<Checkbox>(find.byType(Checkbox)).value, isFalse);
        },
      );
    });
  });

  group('workspaceFolderName', () {
    test('the last segment of a POSIX path, a trailing / ignored', () {
      expect(workspaceFolderName('/home/me/work', windows: false), 'work');
      expect(workspaceFolderName('/home/me/work/', windows: false), 'work');
      expect(workspaceFolderName('/', windows: false), '/');
    });

    test('a Windows path splits at \\ and /', () {
      expect(
        workspaceFolderName(r'C:\Users\me\AppData\Local\Temp', windows: true),
        'Temp',
      );
      expect(
        workspaceFolderName('C:/Code/al_the_bear', windows: true),
        'al_the_bear',
      );
    });
  });
}
