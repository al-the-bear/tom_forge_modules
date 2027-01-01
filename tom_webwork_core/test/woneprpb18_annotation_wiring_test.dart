/// woneprpb18 — the core half of "reach the annotation store from the app".
///
/// Four gaps this file pins, each of which blocked the shell from constructing
/// a store at all:
///
/// 1. **Scope derivation.** D11 §4.1 says a store serves the document's
///    *containing folder*, but nothing turned a document locator into one.
/// 2. **The persisted backend preference.** D11 §5 selects "with the
///    per-location setting", and the `collaboration` settings group held only
///    the container form — so the setting the selection reads did not exist.
/// 3. **`offlineFailures` on the interface.** D11 §7.3 lets `flush()` succeed
///    after journalling, so the failure has to be readable; it lived on the
///    GitHub class alone, which D2 §4.2 forbids a consumer from naming.
/// 4. **Anchored todos on the board.** D8 §6.2's "non-todo sections have no
///    items" rule is about *body* items; a collaboration todo hangs off any
///    section, and applying the body rule to it hid every one of them.
library;

import 'package:test/test.dart';
import 'package:tom_core_storage/tom_core_storage.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';
import 'package:tom_todo_model/tom_todo_model.dart';
import 'package:tom_board/tom_board.dart';

const _sectionA = '11111111-1111-4111-8111-111111111111';
const _boardId = '33333333-3333-4333-8333-333333333333';

void main() {
  group('woneprpb18 scope derivation (D11 §4.1)', () {
    test('a single-file document scopes to the folder holding it', () {
      expect(
        webworkAnnotationScopeFor('/Users/a/docs/handbook.webwork.kdbx').folder,
        '/Users/a/docs',
      );
      expect(
        webworkAnnotationScopeFor('/Users/a/docs/handbook.webwork.zip').folder,
        '/Users/a/docs',
      );
    });

    test('a directory bundle scopes to its PARENT, not to itself', () {
      // The bundle directory *is* the document; its sibling documents live
      // beside it, so the shared collaboration file does too.
      expect(
        webworkAnnotationScopeFor('/Users/a/docs/handbook.webwork').folder,
        '/Users/a/docs',
      );
      expect(
        webworkAnnotationScopeFor('/Users/a/docs/handbook.webwork/').folder,
        '/Users/a/docs',
      );
    });

    test(
      'a github locator keeps its scheme and drops the last path segment',
      () {
        expect(
          webworkAnnotationScopeFor(
            'github:al-the-bear/docs/notes/handbook.webwork.kdbx',
          ).folder,
          'github:al-the-bear/docs/notes',
        );
        expect(
          webworkAnnotationScopeFor(
            'github:al-the-bear/docs@main/handbook.webwork.kdbx',
          ).folder,
          'github:al-the-bear/docs@main',
        );
      },
    );

    test('WONEPRPB18-1: a Windows path is cut at its last separator, `\\` or '
        '`/`; a drive root stays the root', () {
      // Cut at `/` alone, a Windows document had no separator and every
      // folder on the machine shared the scope `.` (qim_fleet-1).
      expect(
        webworkAnnotationScopeFor(
          r'C:\Users\a\docs\handbook.webwork.kdbx',
        ).folder,
        r'C:\Users\a\docs',
      );
      expect(
        webworkAnnotationScopeFor(r'C:\Users\a\docs\handbook.webwork\').folder,
        r'C:\Users\a\docs',
      );
      expect(
        webworkAnnotationScopeFor(
          r'C:\Users\a/ztmp\docs/handbook.webwork.zip',
        ).folder,
        r'C:\Users\a/ztmp\docs',
      );
      expect(
        webworkAnnotationScopeFor(r'\\server\share\h.webwork.zip').folder,
        r'\\server\share',
      );
      expect(webworkAnnotationScopeFor(r'C:\h.webwork.zip').folder, r'C:\');
      // Elsewhere a backslash is a character of a name, not a separator.
      expect(
        webworkAnnotationScopeFor(r'/Users/a/odd\name.webwork.zip').folder,
        '/Users/a',
      );
    });

    test('two documents in one folder derive the SAME scope', () {
      final a = webworkAnnotationScopeFor('/d/one.webwork.kdbx');
      final b = webworkAnnotationScopeFor('/d/two.webwork.zip');
      expect(a, b);
      expect({a, b}, hasLength(1)); // usable as a registry key
    });
  });

  group('woneprpb18 github repo extraction', () {
    test(
      'reads owner/repo/branch off a folder scope with no document path',
      () {
        final repo = tomGitHubRepoOf(
          const TomAnnotationScope(
            names: webworkCollaborationNames,
            'github:al-the-bear/docs',
          ),
        );
        expect(repo, isNotNull);
        expect(repo!.owner, 'al-the-bear');
        expect(repo.repo, 'docs');
        expect(repo.branch, isNull);
      },
    );

    test('reads them off a folder scope that still has a path', () {
      final repo = tomGitHubRepoOf(
        const TomAnnotationScope(
          names: webworkCollaborationNames,
          'github:al-the-bear/docs@main/notes',
        ),
      );
      expect(repo!.owner, 'al-the-bear');
      expect(repo.repo, 'docs');
      expect(repo.branch, 'main');
    });

    test('is null for a local scope', () {
      expect(
        tomGitHubRepoOf(
          const TomAnnotationScope(
            names: webworkCollaborationNames,
            '/Users/a/docs',
          ),
        ),
        isNull,
      );
    });
  });

  group('woneprpb18 collaboration backend setting (D11 §5, D3 §1.2)', () {
    test('round-trips through the fragment', () {
      final settings = TomCollaborationSettings()
          .withBackend('github:al-the-bear', TomAnnotationBackend.sidecar)
          .withForm('/Users/a', TomCollaborationForm.kdbx);
      final decoded = TomCollaborationSettings.decode(settings.encode());
      expect(
        decoded.backendFor('github:al-the-bear/docs'),
        TomAnnotationBackend.sidecar,
      );
      expect(decoded.formFor('/Users/a/docs'), TomCollaborationForm.kdbx);
    });

    test('longest-prefix wins, exactly as the form map does', () {
      final settings = TomCollaborationSettings()
          .withBackend('github:al-the-bear', TomAnnotationBackend.sidecar)
          .withBackend(
            'github:al-the-bear/docs',
            TomAnnotationBackend.githubIssues,
          );
      expect(
        settings.backendFor('github:al-the-bear/docs/notes'),
        TomAnnotationBackend.githubIssues,
      );
      expect(
        settings.backendFor('github:al-the-bear/other'),
        TomAnnotationBackend.sidecar,
      );
    });

    test('a null backend removes the entry', () {
      final settings = TomCollaborationSettings()
          .withBackend('/a', TomAnnotationBackend.sidecar)
          .withBackend('/a', null);
      expect(settings.backends, isEmpty);
      expect(settings.encode(), '');
    });

    test('an unknown backend name is a format error, not a default', () {
      expect(
        () => TomCollaborationSettings.decode('backend:\n  "/a": carrier\n'),
        throwsA(isA<TomCollaborationSettingsException>()),
      );
    });

    test('the settings feed tomResolveAnnotationBackend', () {
      const scope = TomAnnotationScope(
        names: webworkCollaborationNames,
        'github:al-the-bear/docs/notes',
      );
      final settings = TomCollaborationSettings().withBackend(
        'github:al-the-bear',
        TomAnnotationBackend.sidecar,
      );
      expect(
        tomResolveAnnotationBackend(
          scope,
          configured: settings.backendFor(scope.folder),
        ),
        TomAnnotationBackend.sidecar,
      );
      // With nothing configured a GitHub scope defaults to its issues backend.
      expect(
        tomResolveAnnotationBackend(scope),
        TomAnnotationBackend.githubIssues,
      );
    });
  });

  group('woneprpb18 offlineFailures is on the interface (D11 §7.3)', () {
    test('every store exposes it, and the sidecar\'s is empty', () async {
      final medium = TomMemoryBundleMedium();
      final TomAnnotationStore store = TomSidecarAnnotationStore(
        medium: medium,
        scope: const TomAnnotationScope(
          names: webworkCollaborationNames,
          '/folder',
        ),
      );
      await store.load();
      expect(store.offlineFailures, isEmpty);
      await store.dispose();
    });
  });

  group('woneprpb18 the board projects anchored todos (D8 §6.2 / D11 §8)', () {
    late WebworkDocument document;
    late TomSidecarAnnotationStore store;

    setUp(() async {
      document = WebworkDocument(rootId: _sectionA)
        ..attachSection(
          WebworkSection(
            id: _sectionA,
            headline: 'Handbook',
            type: WebworkBodyKind.richtext,
            children: const [
              WebworkChild(ref: WebworkRef(sectionId: _boardId)),
            ],
          ),
        )
        ..attachSection(
          WebworkSection(
            id: _boardId,
            headline: 'Board',
            type: WebworkBodyKind.kanban,
            content: {
              'columns': [
                {
                  'name': 'Open',
                  'match': {'status': 'not-started'},
                },
              ],
            },
          ),
        );

      store = TomSidecarAnnotationStore(
        medium: TomMemoryBundleMedium(),
        scope: const TomAnnotationScope(
          names: webworkCollaborationNames,
          '/folder',
        ),
      );
      await store.load();
      await store.addTodo(
        _sectionA,
        TomAnnotatedTodo(
          item: TomItem(
            id: 'a1',
            headline: 'Review the intro',
            status: TomTodoStatus.notStarted,
            created: DateTime.utc(2026, 1, 1),
            author: 'alexis',
          ),
        ),
      );
    });

    tearDown(() => store.dispose());

    test('an anchored todo on a TEXT section still becomes a card', () {
      final projection = webworkBoardProjection(
        document: document,
        boardSection: document.sections[_boardId]!,
        annotations: store,
      );
      final cards = projection.columns.single.cards;
      expect(cards.map((c) => c.title), contains('Review the intro'));
      final card = cards.firstWhere((c) => c.title == 'Review the intro');
      expect(card.kind, BoardCardKind.item);
      expect(card.sectionId, _sectionA);
      expect(card.itemId, 'a1');
    });

    test('without the store the same board shows nothing', () {
      final projection = webworkBoardProjection(
        document: document,
        boardSection: document.sections[_boardId]!,
      );
      expect(projection.columns.single.cards, isEmpty);
    });

    test('a manual column resolves an anchored todo rather than degrading '
        'it to a placeholder', () {
      final board = document.sections[_boardId]!;
      const codec = WebworkBoardCodec();
      final model = codec.boardFromSection(board);
      model.columns.add(
        BoardColumn.manual(name: 'Pinned')
          ..order.add(const BoardAnchor(recordId: _sectionA, itemId: 'a1')),
      );
      codec.storeBoardInSection(board, model);

      final projection = webworkBoardProjection(
        document: document,
        boardSection: board,
        annotations: store,
      );
      final pinned = projection.columns.last.cards.single;
      expect(pinned.kind, BoardCardKind.item);
      expect(pinned.title, 'Review the intro');
      // D8 §6.4: pinning removes it from every condition column of the same
      // board.
      expect(projection.columns.first.cards, isEmpty);
    });
  });
}
