/// wonecmpb25 — the shell's half of the git tier (D3 §2.5): the dialog that
/// builds a `git:` locator from its parts and accepts exactly what the
/// backend's parser accepts, the places and folders a git document registers,
/// the picker's rows, and how the sync line names a git repository.
library;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart' show TomScope;
import 'package:tom_core_storage/settings.dart';
import 'package:tom_webwork_ui/tom_webwork_ui.dart';

const url = 'https://git.example.org/team/notes.git';

/// Opens the git dialog with [initial], returning what it answers once the
/// test has confirmed or cancelled it.
Future<Future<String?>> _open(
  WidgetTester tester, {
  String initial = '',
  bool fixedRepository = false,
  TomGitLocatorKind kind = TomGitLocatorKind.file,
  String? Function(Uri)? remoteProblem,
}) async {
  late Future<String?> answer;
  await tester.pumpWidget(
    MaterialApp(
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () => answer = TomScope.withScope(
            'tom_storage_ui',
            () => showTomGitLocatorDialog(
              context,
              title: 'Open',
              initial: initial,
              fixedRepository: fixedRepository,
              kind: kind,
              kinds: webworkStorageKinds,
              remoteProblem: remoteProblem,
            ),
          ),
          child: const Text('go'),
        ),
      ),
    ),
  );
  await tester.tap(find.text('go'));
  await tester.pumpAndSettle();
  return answer;
}

Future<void> _fill(
  WidgetTester tester, {
  String? repository,
  String? branch,
  String? path,
}) async {
  if (repository != null) {
    await tester.enterText(
      find.byKey(const Key('tom-storage-git-repository')),
      repository,
    );
  }
  if (branch != null) {
    await tester.enterText(
      find.byKey(const Key('tom-storage-git-branch')),
      branch,
    );
  }
  if (path != null) {
    await tester.enterText(find.byKey(const Key('tom-storage-git-path')), path);
  }
  await tester.tap(find.byKey(const Key('tom-storage-git-locator-confirm')));
  await tester.pumpAndSettle();
}

Future<void> _cancel(WidgetTester tester) async {
  await tester.tap(find.text('Cancel'));
  await tester.pumpAndSettle();
}

TextField _field(WidgetTester tester, String key) => tester.widget<TextField>(
  find.descendant(of: find.byKey(Key(key)), matching: find.byType(TextField)),
);

String? _error(WidgetTester tester, String key) =>
    _field(tester, key).decoration!.errorText;

void main() {
  group('WONECMPB25 the git dialog', () {
    testWidgets('WONECMPB25-U1: the three parts become one locator, the '
        'branch only when given', (tester) async {
      var answer = await _open(tester);
      await _fill(tester, repository: url, path: '/plans/q1.webwork.zip');
      expect(await answer, 'git:$url::plans/q1.webwork.zip');

      answer = await _open(tester);
      await _fill(
        tester,
        repository: url,
        branch: 'drafts',
        path: 'q1.webwork.zip',
      );
      expect(await answer, 'git:$url#drafts::q1.webwork.zip');
    });

    testWidgets('WONECMPB25-U2: what the backend\'s parser refuses is refused '
        'beside the field, and the dialog stays open', (tester) async {
      await _open(tester);
      await _fill(tester, repository: 'ftp://x/y', path: 'a.webwork.zip');
      expect(_error(tester, 'tom-storage-git-repository'), contains('http(s)'));
      expect(find.byKey(const Key('tom-storage-git-locator-dialog')), findsOne);
    });

    testWidgets('WONECMPB25-U3: a document must be named, and be a Webwork '
        'document; a place must not name one', (tester) async {
      await _open(tester);
      await _fill(tester, repository: url, path: '');
      expect(_error(tester, 'tom-storage-git-path'), contains('Name the file'));
      await _fill(tester, path: 'notes.txt');
      expect(_error(tester, 'tom-storage-git-path'), contains('.webwork'));
      await _cancel(tester);

      await _open(tester, kind: TomGitLocatorKind.place);
      await _fill(tester, repository: url, path: 'plans/q1.webwork.zip');
      expect(_error(tester, 'tom-storage-git-path'), contains('names a file'));
    });

    testWidgets('WONECMPB25-U4: a host\'s refusal of a repository is shown '
        'beside it', (tester) async {
      await _open(
        tester,
        remoteProblem: (uri) => uri.host == 'git.example.org' ? 'no' : null,
      );
      await _fill(tester, repository: url, path: 'a.webwork.zip');
      expect(_error(tester, 'tom-storage-git-repository'), 'no');
    });

    testWidgets('WONECMPB25-U5: a picked place fills the fields; a folder '
        'repository is shown, not edited, with the note on checked-out '
        'branches', (tester) async {
      await _open(tester, initial: 'git:$url#main::plans');
      String field(String key) => _field(tester, key).controller!.text;
      expect(field('tom-storage-git-repository'), url);
      expect(field('tom-storage-git-branch'), 'main');
      expect(field('tom-storage-git-path'), 'plans');
      expect(find.byKey(const Key('tom-storage-git-local-note')), findsNothing);
      await _cancel(tester);

      await _open(
        tester,
        initial: 'git:file:///Users/me/notes/::',
        fixedRepository: true,
      );
      expect(_field(tester, 'tom-storage-git-repository').readOnly, isTrue);
      expect(find.byKey(const Key('tom-storage-git-local-note')), findsOne);
    });
  });

  group('WONECMPB25 places and folders', () {
    test('WONECMPB25-U6: a place keeps its branch and is named by host and '
        'path, or by the folder\'s name', () {
      final server = tomGitPlaceLocation('git:$url#drafts::plans/');
      expect(server!.locator, 'git:$url#drafts::plans');
      expect(
        server.displayName,
        'git.example.org/team/notes.git (drafts)/plans',
      );

      final local = tomGitPlaceLocation('git:file:///Users/me/notes/::');
      expect(local!.locator, 'git:file:///Users/me/notes/::');
      expect(local.displayName, 'notes');

      expect(tomGitPlaceLocation('github:o/r'), isNull);
    });

    test('WONECMPB25-U7: a document registers the folder it is in, on its '
        'branch; one at the root registers the repository', () {
      expect(
        tomGitFolderLocation('git:$url#b::plans/2026/q1.webwork.zip')!.locator,
        'git:$url#b::plans/2026',
      );
      expect(
        tomGitFolderLocation('git:$url::q1.webwork.zip')!.locator,
        'git:$url::',
      );
    });

    test('WONECMPB25-U8: the steps register each tier\'s folder in its own '
        'terms', () {
      final steps = TomLocationSteps(
        tiers: TomStorageTier.values,
        kinds: webworkStorageKinds,
        local: TomLocalPickers(
          directory: ({String? initialDirectory}) async => null,
          containerFile: ({String? initialDirectory}) async => null,
          folderLocation: (folder) =>
              TomStorageLocation(displayName: 'f', locator: folder),
          parentFolder: (path) => path.substring(0, path.lastIndexOf('/')),
        ),
      );
      expect(steps.folderOf('/a/b/c.webwork.zip')!.locator, '/a/b');
      expect(
        steps.folderOf('github:o/r/x/c.webwork.zip')!.locator,
        'github:o/r/x',
      );
      expect(
        steps.folderOf('git:$url::x/c.webwork.zip')!.locator,
        'git:$url::x',
      );
    });

    test('WONECMPB25-U9: each locator belongs to its tier', () {
      expect(TomStorageTier.of('/a/b.webwork'), TomStorageTier.localFolder);
      expect(TomStorageTier.of('github:o/r/b.webwork'), TomStorageTier.gitHub);
      expect(TomStorageTier.of('git:$url::b.webwork'), TomStorageTier.git);
      expect(
        TomStorageTier.of('git:file:///x/::b.webwork'),
        TomStorageTier.localGit,
      );
    });

    test('WONECMPB25-U10: the sync line groups a git document by its '
        'repository, whatever its branch, and names it as a person would', () {
      expect(
        webworkSyncLocationOf('git:$url#drafts::plans/q1.webwork.zip'),
        'git:$url',
      );
      expect(
        webworkSyncLocationLabel('git:$url'),
        'git.example.org/team/notes.git',
      );
      expect(webworkSyncLocationLabel('git:file:///Users/me/notes/'), 'notes');
    });
  });

  testWidgets('WONECMPB25-U11: the picker offers one row per tier, a git '
      'repository on a server and one on this computer among them', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => TomScope.withScope(
              'tom_storage_ui',
              () => showTomLocationPicker(
                context,
                locations: const [
                  TomStorageLocation(
                    displayName: 'notes (webwork)',
                    locator: 'git:file:///Users/me/notes/#webwork::',
                  ),
                ],
                onForget: (_, _) async => false,
                tiers: TomStorageTier.values,
              ),
            ),
            child: const Text('go'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('go'));
    await tester.pumpAndSettle();
    for (final tier in TomStorageTier.values) {
      expect(find.byKey(Key('tom-storage-elsewhere-${tier.name}')), findsOne);
    }
    expect(find.text('A git repository on a server…'), findsOne);
    expect(find.text('A git repository on this computer…'), findsOne);
    expect(
      find.descendant(
        of: find.byKey(
          const Key(
            'tom-storage-location-git:file:///Users/me/notes/#webwork::',
          ),
        ),
        matching: find.byIcon(Icons.account_tree_outlined),
      ),
      findsOne,
    );
  });
}
