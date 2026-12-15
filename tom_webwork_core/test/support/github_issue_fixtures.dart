/// Fixtures of the GitHub Issues annotation store tests: ids, a comment, a
/// todo and an appointment, and a store over the fake GitHub server.
library;

import 'package:tom_calendar_model/tom_calendar_model.dart';
import 'package:http/http.dart' as http;
import 'package:tom_github_api/tom_github_api.dart';

import 'package:tom_github_api/testing.dart';
import 'package:tom_todo_model/tom_todo_model.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';
import 'package:tom_webwork_core/tom_webwork_github.dart';

const idIntro = '7f3c9e21-2222-4a5b-8c6d-000000000002';
const idTasks = '7f3c9e21-3333-4a5b-8c6d-000000000003';
const idComment = 'c0000000-0000-4000-8000-000000000001';
const idComment2 = 'c0000000-0000-4000-8000-000000000002';
const idTodo = 'd0000000-0000-4000-8000-000000000001';
const idTodo2 = 'd0000000-0000-4000-8000-000000000002';
const idAppointment = 'a0000000-0000-4000-8000-000000000001';

const slug = 'al-the-bear/docs';
const archiveSlug = 'al-the-bear/archive';

final t0 = DateTime.utc(2026, 7, 27, 9);
final t1 = DateTime.utc(2026, 7, 27, 10);
final t2 = DateTime.utc(2026, 7, 27, 11);

/// The store's clock. Fixed so "is this appointment still outstanding" is a
/// property of the fixture rather than of when the suite happens to run.
DateTime fixedNow() => DateTime.utc(2026, 7, 27, 12);

TomComment comment({
  String id = idComment,
  String body = 'Looks good.',
  String? blockId,
  String? replyTo,
  bool resolved = false,
  DateTime? updated,
}) => TomComment(
  id: id,
  created: t0,
  updated: updated,
  author: 'alexis',
  blockId: blockId,
  body: body,
  replyTo: replyTo,
  resolved: resolved,
);

/// A todo carrying **every** D8 §2.1 field. The whole argument for the fenced
/// block rather than a checkbox list is that none of these is dropped.
TomAnnotatedTodo fullTodo({
  String id = idTodo,
  String title = 'Draft the migration note',
  TomTodoStatus status = TomTodoStatus.inProgress,
  DateTime? updated,
}) => TomAnnotatedTodo(
  todo: TomItem(
    id: id,
    headline: title,
    description: 'Two paragraphs, no more.',
    status: status,
    priority: TomTodoPriority.high,
    due: DateTime.utc(2026, 8, 3),
    estimate: 'PT2H',
    tags: const ['docs', 'wave1'],
    dependencies: const ['d0000000-0000-4000-8000-000000000099'],
  ),
  envelope: TomAnnotationEnvelope(
    created: t0,
    updated: updated,
    author: 'alexis',
    blockId: 'block-7',
  ),
);

CalendarAppointment appointment({String id = idAppointment, DateTime? end}) =>
    CalendarAppointment(
      id: id,
      title: 'Review call',
      start: DateTime.utc(2026, 8, 4, 14),
      end: end ?? DateTime.utc(2026, 8, 4, 15),
      location: 'Meet',
    );

/// An HTTP client that can be unplugged mid-test.
///
/// Modelled as a transport failure (`ClientException`), not as an HTTP status,
/// because that is exactly the distinction the store makes: a status is GitHub
/// *answering*, and answers are not journalled.
class SwitchableClient extends http.BaseClient {
  SwitchableClient(this.inner);

  final http.Client inner;
  bool offline = false;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    if (offline) {
      return Future.error(
        http.ClientException('the network is unreachable', request.url),
      );
    }
    return inner.send(request);
  }
}

GitHubApiClient apiClient(
  FakeGitHubServer server, {
  http.Client? httpClient,
  GitHubRetryPolicy? retryPolicy,
}) => GitHubApiClient(
  token: 'test-token',
  httpClient: httpClient ?? server.client,
  baseUrl: FakeGitHubServer.baseUrl,
  retryPolicy: retryPolicy ?? GitHubRetryPolicy.none,
  // The fake has no secondary rate limit to earn, so the second-per-
  // mutation the real client paces itself by would only buy wall time.
  minMutativeInterval: Duration.zero,
);

/// A store over [server]. `repoSlug` is separate from the scope so a test can
/// point a second clone at the repository an issue was *transferred into*.
TomGitHubIssueAnnotationStore storeOn(
  FakeGitHubServer server, {
  String repoSlug = slug,
  http.Client? httpClient,
  GitHubRetryPolicy? retryPolicy,
  TomAnnotationJournal? journal,
  String Function(String)? headlineOf,
  Duration listConsistencyWindow = Duration.zero,
}) {
  final parts = repoSlug.split('/');
  return TomGitHubIssueAnnotationStore(
    client: apiClient(server, httpClient: httpClient, retryPolicy: retryPolicy),
    owner: parts[0],
    repo: parts[1],
    scope: TomAnnotationScope(names: webworkCollaborationNames, 'github:$repoSlug/handbook'),
    journal: journal,
    clock: fixedNow,
    headlineOf: headlineOf,
    // Zero unless a test is *about* the index lag: the window is a real
    // `Future.delayed`, so the default would add ten seconds to every fixture
    // that creates an issue.
    listConsistencyWindow: listConsistencyWindow,
  );
}

FakeGitHubServer serverWithRepos([List<String> slugs = const [slug]]) {
  final server = FakeGitHubServer();
  for (final s in slugs) {
    server.repo(s);
  }
  return server;
}

/// The one issue in [repoSlug] — every fixture here annotates a single section.
FakeIssue onlyIssue(FakeGitHubServer server, [String repoSlug = slug]) =>
    server.repo(repoSlug).issues.values.single;


/// [n] section ids of one fixed shape, in order.
List<String> sectionIds(int n) => [
  for (var i = 1; i <= n; i++)
    'c7000000-0000-4a5b-8c6d-${i.toString().padLeft(12, '0')}',
];
