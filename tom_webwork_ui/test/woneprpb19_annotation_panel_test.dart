/// woneprpb19 — the D11 §8 annotation panel: the authoring surface for the
/// three annotation kinds on the selected section.
///
/// woneprp6/woneprpb18 made annotations storable, mergeable, shareable and
/// *listable*; none of that made them writable by a human. Comments are the
/// kind that needs this most: a todo has the board and the checklist, an
/// appointment has the calendar, a comment has nothing else at all.
///
/// The tests are written against the panel's contract rather than its layout,
/// because two of the rules here are ones a plausible implementation gets wrong
/// in exactly the same way: "resolved collapses, never deletes" (D11 §1.2) and
/// "an orphaned anchor degrades in presentation only" (D11 §7.2, D2 §4.2). A
/// panel is precisely where somebody would be tempted to tidy either away.
///
/// The todo and appointment editors are **injected** (seam S26 forbids
/// `tom_webwork_ui` depending on `tom_webwork_todos` / `_calendars`), so these
/// tests register stubs and assert the panel's half of the contract. That the
/// production editors satisfy the other half is asserted in
/// `tom_webwork_app/test/woneprpb19_annotation_editor_wiring_test.dart`.
library;

import 'package:tom_calendar_model/tom_calendar_model.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/rendered_text.dart';

import 'package:tom_core_storage/settings.dart';
import 'package:tom_core_storage/io.dart';
import 'package:tom_kdbx_store/tom_kdbx_store.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';
import 'package:tom_webwork_ui/tom_webwork_ui.dart';
import 'package:tom_todo_model/tom_todo_model.dart';

const idRoot = '00000000-0000-4000-8000-000000000001';
const idText = '00000000-0000-4000-8000-000000000002';
const idPassword = '00000000-0000-4000-8000-000000000003';
const locator = '/docs/handbook.webwork.kdbx';

/// A store that keeps its buckets in memory but is otherwise the real
/// [TomAnnotationStoreBase] — the same nine mutators, the same change
/// stream, the same duplicate/missing gates. The panel must not depend on
/// which container form is underneath (D11 §9: "both backends").
final class _MemoryStore extends TomAnnotationStoreBase {
  _MemoryStore(this.scope);

  @override
  final TomAnnotationScope scope;

  int persists = 0;

  @override
  Future<void> loadAll() async {}

  @override
  Future<void> persist(Set<String> sections) async {
    persists++;
  }

  /// Nothing to retire: an in-memory store has no durable source.
  @override
  Future<void> retireSource() async {}
}

WebworkDocument _doc() {
  final d = WebworkDocument.of(
    rootId: idRoot,
    sections: [
      WebworkSection(
        id: idRoot,
        headline: 'Root',
        type: WebworkBodyKind.container,
        children: [
          const WebworkChild(ref: WebworkRef(sectionId: idText)),
          const WebworkChild(ref: WebworkRef(sectionId: idPassword)),
        ],
      ),
      WebworkSection(
        id: idText,
        headline: 'Chapter 1',
        type: WebworkBodyKind.richtext,
      ),
      WebworkSection(
        id: idPassword,
        headline: 'Router login',
        type: WebworkBodyKind.password,
      ),
    ],
  );
  return d;
}

/// A stand-in for the D8 §4 row editor `tom_webwork_todos` registers: a title
/// field and a done checkbox over the same value-in / value-out contract.
Widget _stubTodoRow(BuildContext context, TomAnnotationTodoContext data) {
  final todo = data.todo;
  return Row(
    children: [
      Checkbox(
        key: Key('webwork-annotated-todo-done-${todo.id}'),
        value: todo.isDone,
        onChanged: data.readOnly
            ? null
            : (_) => data.onChanged(
                todo.copy()
                  ..status = todo.isDone
                      ? TomTodoStatus.notStarted
                      : TomTodoStatus.completed,
              ),
      ),
      Expanded(
        child: TextFormField(
          key: Key('webwork-annotated-todo-title-${todo.id}'),
          initialValue: todo.headline,
          onFieldSubmitted: (text) =>
              data.onChanged(todo.copy()..headline = text),
        ),
      ),
    ],
  );
}

/// The app state a panel test needs: one open document, one live store.
({WebworkAppState app, _MemoryStore store}) _harness({
  bool todoEditor = true,
  bool openDocument = true,
}) {
  final store = _MemoryStore(webworkAnnotationScopeFor(locator));
  final keys = WebworkKeyController(
    provider: TomKdbxKeyProvider(),
    store: TomInMemoryKeyStore(),
  );
  final controller = TomAnnotationController(
    scopeFor: webworkAnnotationScopeFor,
    settings: TomCollaborationSettings(),
    createStore: (scope, backend, form) => TomAnnotationStoreResult(store),
  );
  final app = WebworkAppState(
    workspace: WebworkWorkspaceController(),
    lifecycle: WebworkLifecycleController(
      keys: keys,
      backends: const [TomLocalFileSystemStorage()],
    ),
    keys: keys,
    annotations: controller,
  );
  if (todoEditor) app.annotationEditors.todoBuilder = _stubTodoRow;
  if (openDocument) {
    app.workspace.openDocument(
      WebworkOpenDocument(locator: locator, document: _doc()),
    );
  }
  return (app: app, store: store);
}

Widget _host(WebworkAppState state, {String sectionId = idText}) => MaterialApp(
  home: WebworkAppScope(
    state: state,
    child: Scaffold(
      body: SafeArea(
        child: SizedBox(
          width: 360,
          child: WebworkSectionAnnotationPanel(
            documentLocator: locator,
            sectionId: sectionId,
          ),
        ),
      ),
    ),
  ),
);

Future<void> _open(
  WidgetTester tester,
  WebworkAppState app, {
  String sectionId = idText,
}) async {
  await tester.pumpWidget(_host(app, sectionId: sectionId));
  await tester.pumpAndSettle();
}

Future<void> _writeComment(WidgetTester tester, String body) async {
  await tester.enterText(find.byKey(const Key('tom-comment-draft')), body);
  await tester.tap(find.byKey(const Key('tom-comment-submit')));
  await tester.pumpAndSettle();
}

TomComment _comment(
  String id, {
  String body = 'a remark',
  String? replyTo,
  bool resolved = false,
  String? blockId,
}) => TomComment(
  id: id,
  created: DateTime.utc(2026, 1, 1),
  author: 'alexis',
  body: body,
  replyTo: replyTo,
  resolved: resolved,
  blockId: blockId,
);

TomAnnotatedTodo _todo(String id, String title) => TomAnnotatedTodo(
  item: TomItem(
    id: id,
    headline: title,
    created: DateTime.utc(2026, 1, 1),
    author: 'alexis',
  ),
);

void main() {
  group('comments (D11 §1.2)', () {
    testWidgets('a comment can be added from the panel', (tester) async {
      final h = _harness();
      await _open(tester, h.app);

      await tester.tap(find.byKey(const Key('tom-annotation-add-comment')));
      await tester.pumpAndSettle();
      await _writeComment(tester, 'needs a citation');

      final bucket = h.store.annotationsFor(idText);
      expect(bucket.comments, hasLength(1));
      expect(bucket.comments.single.body, 'needs a citation');
      expect(find.text('needs a citation'), findsOneWidget);
      h.app.dispose();
    });

    testWidgets('a comment can be edited in place', (tester) async {
      final h = _harness();
      await h.store.addComment(idText, _comment('c1', body: 'origianl'));
      await _open(tester, h.app);

      await tester.tap(find.byKey(const Key('tom-comment-edit-c1')));
      await tester.pumpAndSettle();
      await _writeComment(tester, 'original');

      final comment = h.store.annotationsFor(idText).comments.single;
      expect(comment.body, 'original');
      expect(comment.id, 'c1', reason: 'an edit keeps the identity');
      expect(
        comment.updated,
        isNotNull,
        reason: 'D11 §1.2: an edit stamps updated',
      );
      h.app.dispose();
    });

    testWidgets('a comment can be deleted', (tester) async {
      final h = _harness();
      await h.store.addComment(idText, _comment('c1'));
      await _open(tester, h.app);

      await tester.tap(find.byKey(const Key('tom-comment-delete-c1')));
      await tester.pumpAndSettle();

      expect(h.store.annotationsFor(idText).comments, isEmpty);
      h.app.dispose();
    });

    testWidgets('resolving collapses the comment — it is never deleted', (
      tester,
    ) async {
      final h = _harness();
      await h.store.addComment(idText, _comment('c1', body: 'is this right?'));
      await _open(tester, h.app);

      await tester.tap(find.byKey(const Key('tom-comment-resolve-c1')));
      await tester.pumpAndSettle();

      // Still stored, and flagged — resolution is a state, not a removal.
      expect(h.store.annotationsFor(idText).comments.single.resolved, isTrue);
      // Collapsed in the panel: the body is hidden behind a resolved group,
      // but the comment is still represented.
      expect(find.text('is this right?'), findsNothing);
      expect(find.byKey(const Key('tom-resolved-comments')), findsOneWidget);

      // Expanding brings it back — "collapsed" has to be reversible or it is
      // indistinguishable from a deletion the user cannot undo.
      await tester.tap(find.byKey(const Key('tom-resolved-comments')));
      await tester.pumpAndSettle();
      expect(find.text('is this right?'), findsOneWidget);
      h.app.dispose();
    });

    testWidgets('a reply is rendered under its parent, one level deep', (
      tester,
    ) async {
      final h = _harness();
      await h.store.addComment(idText, _comment('c1', body: 'parent'));
      await h.store.addComment(
        idText,
        _comment('c2', body: 'child', replyTo: 'c1'),
      );
      await _open(tester, h.app);

      expect(find.byKey(const Key('tom-comment-c1')), findsOneWidget);
      expect(find.byKey(const Key('tom-comment-reply-c2')), findsOneWidget);

      // A reply to a reply is flattened onto the same one level (D11 §1.2: the
      // thread is flat, one level) — under the *root* of the thread.
      await h.store.addComment(
        idText,
        _comment('c3', body: 'grandchild', replyTo: 'c2'),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('tom-comment-reply-c3')), findsOneWidget);
      h.app.dispose();
    });

    testWidgets('a reply whose parent is gone degrades to top level', (
      tester,
    ) async {
      final h = _harness();
      await h.store.addComment(
        idText,
        _comment('c2', body: 'orphan', replyTo: 'gone'),
      );
      await _open(tester, h.app);

      // Rendered as a root comment, not dropped: §7.2 and D2 §4.2 both forbid
      // deleting on an anchor that no longer resolves.
      expect(find.byKey(const Key('tom-comment-c2')), findsOneWidget);
      expect(find.text('orphan'), findsOneWidget);
      expect(h.store.annotationsFor(idText).comments, hasLength(1));
      expect(
        h.store.annotationsFor(idText).comments.single.replyTo,
        'gone',
        reason: 'the panel degrades the rendering, never the stored value',
      );
      h.app.dispose();
    });

    testWidgets('a reply can be written from the panel', (tester) async {
      final h = _harness();
      await h.store.addComment(idText, _comment('c1', body: 'parent'));
      await _open(tester, h.app);

      await tester.tap(find.byKey(const Key('tom-comment-reply-to-c1')));
      await tester.pumpAndSettle();
      await _writeComment(tester, 'answered');

      final replies = h.store
          .annotationsFor(idText)
          .comments
          .where((c) => c.replyTo != null);
      expect(replies, hasLength(1));
      expect(replies.single.replyTo, 'c1');
      expect(replies.single.body, 'answered');
      h.app.dispose();
    });
  });

  group('block anchoring (D2 §4.1)', () {
    testWidgets('a comment anchors to the selected block when there is one', (
      tester,
    ) async {
      final h = _harness();
      h.app.setBlockSelection(
        const WebworkBlockSelection(
          documentLocator: locator,
          sectionId: idText,
          blockId: 'block-7',
        ),
      );
      await _open(tester, h.app);

      await tester.tap(find.byKey(const Key('tom-annotation-add-comment')));
      await tester.pumpAndSettle();
      await _writeComment(tester, 'on this block');

      expect(h.store.annotationsFor(idText).comments.single.blockId, 'block-7');
      h.app.dispose();
    });

    testWidgets('a comment anchors at section level with no selection', (
      tester,
    ) async {
      final h = _harness();
      await _open(tester, h.app);

      await tester.tap(find.byKey(const Key('tom-annotation-add-comment')));
      await tester.pumpAndSettle();
      await _writeComment(tester, 'on the section');

      expect(h.store.annotationsFor(idText).comments.single.blockId, isNull);
      h.app.dispose();
    });

    testWidgets('a selection in another section does not leak into this one', (
      tester,
    ) async {
      final h = _harness();
      h.app.setBlockSelection(
        const WebworkBlockSelection(
          documentLocator: locator,
          sectionId: idRoot,
          blockId: 'block-9',
        ),
      );
      await _open(tester, h.app);

      await tester.tap(find.byKey(const Key('tom-annotation-add-comment')));
      await tester.pumpAndSettle();
      await _writeComment(tester, 'wrong section');

      expect(h.store.annotationsFor(idText).comments.single.blockId, isNull);
      h.app.dispose();
    });

    testWidgets('an orphaned block anchor renders degraded, not deleted', (
      tester,
    ) async {
      final h = _harness();
      await h.store.addComment(
        idText,
        _comment('c1', body: 'on a vanished block', blockId: 'block-gone'),
      );
      // The section knows which block ids it holds; this one holds none, so
      // every block anchor on it is orphaned.
      await _open(tester, h.app);

      expect(find.byKey(const Key('tom-anchor-orphaned-c1')), findsOneWidget);
      expect(find.text('on a vanished block'), findsOneWidget);
      expect(
        h.store.annotationsFor(idText).comments.single.blockId,
        'block-gone',
      );
      h.app.dispose();
    });
  });

  group('todos (D11 §1.3)', () {
    testWidgets('an anchored todo can be added, edited and removed', (
      tester,
    ) async {
      final h = _harness();
      await _open(tester, h.app);

      await tester.tap(find.byKey(const Key('tom-annotation-add-todo')));
      await tester.pumpAndSettle();
      expect(h.store.annotationsFor(idText).todos, hasLength(1));

      final id = h.store.annotationsFor(idText).todos.single.id;
      await tester.enterText(
        find.byKey(Key('webwork-annotated-todo-title-$id')),
        'chase the reviewer',
      );
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(
        h.store.annotationsFor(idText).todos.single.item.headline,
        'chase the reviewer',
      );

      await tester.tap(find.byKey(Key('tom-annotated-todo-delete-$id')));
      await tester.pumpAndSettle();
      expect(h.store.annotationsFor(idText).todos, isEmpty);
      h.app.dispose();
    });

    testWidgets('completing an anchored todo writes through the store', (
      tester,
    ) async {
      final h = _harness();
      await h.store.addTodo(idText, _todo('t1', 'review part 8'));
      await _open(tester, h.app);

      await tester.tap(find.byKey(const Key('webwork-annotated-todo-done-t1')));
      await tester.pumpAndSettle();

      expect(
        h.store.annotationsFor(idText).todos.single.item.status,
        TomTodoStatus.completed,
      );
      // The provenance records the edit; the payload identity does not change.
      expect(
        h.store.annotationsFor(idText).todos.single.item.updated,
        isNotNull,
      );
      h.app.dispose();
    });

    testWidgets('with no registered editor the todo is still shown', (
      tester,
    ) async {
      // The real editor lives in `tom_webwork_todos`, which `tom_webwork_ui`
      // may not depend on (S26). A build that wired none must still show the
      // todo — silently hiding an annotation is the one thing D11 §7.2 rules
      // out.
      final h = _harness(todoEditor: false);
      await h.store.addTodo(idText, _todo('t1', 'review part 8'));
      await _open(tester, h.app);

      expect(find.text('review part 8'), findsOneWidget);
      final add = innerWidget<IconButton>(
        tester,
        find.byKey(const Key('tom-annotation-add-todo')),
      );
      expect(
        add.onPressed,
        isNull,
        reason: 'nothing can edit the todo it would create',
      );
      h.app.dispose();
    });
  });

  group('appointments (D11 §1.4)', () {
    testWidgets('the D9 editor is what opens — the panel builds no form', (
      tester,
    ) async {
      final h = _harness();
      var asked = 0;
      h.app.annotationEditors.appointmentEditor = (context, initial) async {
        asked++;
        return initial..title = 'standup';
      };
      await _open(tester, h.app);

      await tester.tap(find.byKey(const Key('tom-annotation-add-appointment')));
      await tester.pumpAndSettle();

      expect(asked, 1);
      expect(h.store.annotationsFor(idText).appointments, hasLength(1));
      expect(
        h.store.annotationsFor(idText).appointments.single.title,
        'standup',
      );
      h.app.dispose();
    });

    testWidgets('an appointment can be edited and deleted', (tester) async {
      final h = _harness();
      final start = DateTime.utc(2026, 3, 4, 9);
      await h.store.addAppointment(
        idText,
        CalendarAppointment(
          id: 'a1',
          title: 'review',
          start: start,
          end: start.add(const Duration(hours: 1)),
        ),
      );
      h.app.annotationEditors.appointmentEditor = (context, initial) async =>
          initial..title = 'review (moved)';
      await _open(tester, h.app);

      await tester.tap(find.byKey(const Key('tom-appointment-edit-a1')));
      await tester.pumpAndSettle();
      expect(
        h.store.annotationsFor(idText).appointments.single.title,
        'review (moved)',
      );

      await tester.tap(find.byKey(const Key('tom-appointment-delete-a1')));
      await tester.pumpAndSettle();
      expect(h.store.annotationsFor(idText).appointments, isEmpty);
      h.app.dispose();
    });

    testWidgets('a cancelled editor writes nothing', (tester) async {
      final h = _harness();
      h.app.annotationEditors.appointmentEditor = (context, initial) async =>
          null;
      await _open(tester, h.app);

      await tester.tap(find.byKey(const Key('tom-annotation-add-appointment')));
      await tester.pumpAndSettle();

      expect(h.store.annotationsFor(idText).appointments, isEmpty);
      h.app.dispose();
    });

    testWidgets('with no registered editor the add button is disabled', (
      tester,
    ) async {
      final h = _harness();
      await _open(tester, h.app);
      final button = innerWidget<IconButton>(
        tester,
        find.byKey(const Key('tom-annotation-add-appointment')),
      );
      expect(button.onPressed, isNull);
      h.app.dispose();
    });
  });

  group('password sections (D10 §7, D11 §8)', () {
    testWidgets('a password section offers no block anchor', (tester) async {
      final h = _harness();
      h.app.setBlockSelection(
        const WebworkBlockSelection(
          documentLocator: locator,
          sectionId: idPassword,
          blockId: 'field-password',
        ),
      );
      await _open(tester, h.app, sectionId: idPassword);

      await tester.tap(find.byKey(const Key('tom-annotation-add-comment')));
      await tester.pumpAndSettle();
      await _writeComment(tester, 'rotate this');

      expect(
        h.store.annotationsFor(idPassword).comments.single.blockId,
        isNull,
        reason: 'D11 §8: passwords get section-level annotations only',
      );
      h.app.dispose();
    });

    testWidgets('a password section never offers field contents for quoting', (
      tester,
    ) async {
      final h = _harness();
      final document = h.app.workspace.documents[locator]!;
      // Through the D2 §2.3 API rather than into the body map — a section's
      // `content` is unmodifiable, and giving a password fields is exactly the
      // kind of write the one-write-path rule exists to route.
      document.updateContent(idPassword, {
        ...document.sections[idPassword]!.content,
        'UserName': 'admin',
        'Password': 'hunter2',
      });
      await _open(tester, h.app, sectionId: idPassword);

      await tester.tap(find.byKey(const Key('tom-annotation-add-comment')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('tom-annotation-quote')), findsNothing);
      expect(find.textContaining('hunter2'), findsNothing);
      expect(find.textContaining('admin'), findsNothing);
      h.app.dispose();
    });

    testWidgets('a text section does offer the quote affordance', (
      tester,
    ) async {
      // The password restriction has to be a *restriction*, not the absence of
      // a feature — otherwise the test above passes forever by accident.
      final h = _harness();
      h.app.setBlockSelection(
        const WebworkBlockSelection(
          documentLocator: locator,
          sectionId: idText,
          blockId: 'block-7',
        ),
      );
      await _open(tester, h.app);

      await tester.tap(find.byKey(const Key('tom-annotation-add-comment')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('tom-annotation-quote')), findsOneWidget);
      h.app.dispose();
    });
  });

  group('panel lifecycle', () {
    testWidgets('with no store configured the panel says so', (tester) async {
      final keys = WebworkKeyController(
        provider: TomKdbxKeyProvider(),
        store: TomInMemoryKeyStore(),
      );
      final app = WebworkAppState(
        workspace: WebworkWorkspaceController(),
        lifecycle: WebworkLifecycleController(
          keys: keys,
          backends: const [TomLocalFileSystemStorage()],
        ),
        keys: keys,
      );
      app.workspace.openDocument(
        WebworkOpenDocument(locator: locator, document: _doc()),
      );
      await _open(tester, app);

      expect(find.byKey(const Key('tom-annotation-add-comment')), findsNothing);
      app.dispose();
    });

    testWidgets('every write is flushed to the backend', (tester) async {
      // A comment that only ever reached memory is a comment the user believes
      // they filed and nobody will ever see (D11 §7.3 journals, it does not
      // drop).
      final h = _harness();
      await _open(tester, h.app);
      final before = h.store.persists;

      await tester.tap(find.byKey(const Key('tom-annotation-add-comment')));
      await tester.pumpAndSettle();
      await _writeComment(tester, 'x');

      expect(h.store.persists, greaterThan(before));
      h.app.dispose();
    });
  });

  group('shell placement (D4 §5)', () {
    // The panel is reachable from the shell or it does not exist as far as a
    // user is concerned. Two different questions — "what does *this* section
    // carry" (write) and "what in this folder is annotated at all" (read) —
    // have two places: the section panel in the right panel's Activity tab
    // (D4 §2.10), the folder index in the Collaboration area.
    Future<void> pumpShell(WidgetTester tester, WebworkAppState app) async {
      tester.view.physicalSize = const Size(1600, 1200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          home: WebworkAppScope(
            state: app,
            child: const Scaffold(body: SafeArea(child: WebworkShell())),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('the right panel annotates the active section; the '
        'collaboration area keeps the folder index', (tester) async {
      final h = _harness();
      h.app.tabs.openSection(locator: locator, sectionId: idText);
      webworkShowDocumentsTab(h.app, WebworkAreaIds.collaborationTab);
      h.app.revealActivity(annotations: true);
      await pumpShell(tester, h.app);

      final inActivity = find.descendant(
        of: find.byType(WebworkActivityAnnotations),
        matching: find.byType(WebworkSectionAnnotationPanel),
      );
      expect(inActivity, findsOneWidget);
      expect(
        tester.widget<WebworkSectionAnnotationPanel>(inActivity).sectionId,
        idText,
      );
      // The folder-wide index stays in the Collaboration area — the only
      // surface that can answer the cross-section question — and the section
      // panel is not repeated there.
      expect(find.byType(WebworkCollaborationPanel), findsOneWidget);
      expect(find.byType(WebworkSectionAnnotationPanel), findsOneWidget);
      h.app.dispose();
    });

    testWidgets('the phone drawer carries the Collaboration area', (
      tester,
    ) async {
      final h = _harness();
      h.app.tabs.openSection(locator: locator, sectionId: idText);
      tester.view.physicalSize = const Size(400, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          home: WebworkAppScope(
            state: h.app,
            child: const Scaffold(body: SafeArea(child: WebworkShell())),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(Icons.menu));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.forum_outlined));
      await tester.pumpAndSettle();

      // The folder index; the section panel is the right panel's, which the
      // phone reaches through its own inbox.
      expect(find.byType(WebworkCollaborationPanel), findsOneWidget);
      h.app.dispose();
    });

    testWidgets('with no section open only the folder index is shown', (
      tester,
    ) async {
      final h = _harness(openDocument: false);
      webworkShowDocumentsTab(h.app, WebworkAreaIds.collaborationTab);
      await pumpShell(tester, h.app);

      expect(find.byType(WebworkSectionAnnotationPanel), findsNothing);
      expect(find.byType(WebworkCollaborationPanel), findsOneWidget);
      h.app.dispose();
    });
  });
}
