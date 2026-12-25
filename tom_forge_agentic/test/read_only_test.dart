// Read-only by authorization (Forge's page ui_authorization.md, "Read-only
// editors"): the prompt queue and the prompt trail are surface editors, so
// they follow ForgeEditor.authorizationReadOnly themselves; the chat view
// hands its view's grade to tom_agentic_ui's picker and composer.
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_core_agentic/tom_core_agentic.dart';
import 'package:tom_file_system/tom_file_system.dart';
import 'package:tom_forge_agentic/tom_forge_agentic.dart';
import 'package:tom_forge_kit/tom_forge_kit.dart';

/// The queue's controls that change it or send one of its prompts, for the
/// item [id] (and the queue's own Send next).
List<Finder> _changingControls(String id) => [
  find.byKey(const Key('prompt-queue-send-next')),
  find.byKey(Key('prompt-queue-up-$id')),
  find.byKey(Key('prompt-queue-down-$id')),
  find.byKey(Key('prompt-queue-remove-$id')),
];

/// The [T] at or below [finder]: a key on a Tom component names the
/// component, the Flutter widget it draws is below it.
T _under<T extends Widget>(WidgetTester tester, Finder finder) =>
    tester.widget<T>(
      find
          .descendant(
            of: finder,
            matching: find.byWidgetPredicate((w) => w is T),
            matchRoot: true,
          )
          .first,
    );

/// Whether the button [finder] names can be pressed.
bool _enabled(WidgetTester tester, Finder finder) =>
    _under<ButtonStyleButton>(tester, finder).onPressed != null;

bool _iconEnabled(WidgetTester tester, Finder finder) =>
    _under<IconButton>(tester, finder).onPressed != null;

/// The tooltip message over the control [finder] names.
String? _tooltipOf(WidgetTester tester, Finder finder) {
  final tooltip = find.descendant(of: finder, matching: find.byType(Tooltip));
  final over = tooltip.evaluate().isNotEmpty
      ? tooltip
      : find.ancestor(of: finder, matching: find.byType(Tooltip)).first;
  return tester.widget<Tooltip>(over).message;
}

Future<void> _pump(WidgetTester tester, ForgeEditor editor) =>
    tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: Builder(builder: editor.buildMain)),
      ),
    );

void main() {
  late TomMemoryFileSystem fs;
  late PromptTrailController trail;
  late ChatSendCoordinator coordinator;

  setUp(() {
    fs = TomMemoryFileSystem();
    var trailSeq = 0;
    trail = PromptTrailController(
      store: PromptTrailStore.resolveDefault(fs),
      newId: () => 'pair-${trailSeq++}',
      now: () => '2026-12-08T10:00:00Z',
    );
    coordinator = ChatSendCoordinator(
      send: AgentSendController(
        connection: AgentConnectionController(
          store: BridgeChoiceStore.resolveDefault(fs),
        ),
        sessionStore: SpecSessionStore.resolveDefault(fs),
      ),
      trail: trail,
    );
  });

  testWidgets('FAG-RO-1: the prompt queue read-only by authorization shows '
      'its items, its changing controls are greyed out under the '
      'not-permitted tooltip and do nothing; they work again after the '
      'value is false', (tester) async {
    var seq = 0;
    final queue = PromptQueueController(
      coordinator: coordinator,
      store: PromptQueueStore.resolveDefault(fs),
      newId: () => 'q${seq++}',
      now: () => '2026-12-08T10:00:00Z',
    );
    queue
      ..addPrompt('first prompt')
      ..addPrompt('second prompt');
    final editor = PromptQueueEditor(controller: queue)
      ..authorizationReadOnly.value = true;

    await _pump(tester, editor);

    // The content is shown.
    expect(find.text('first prompt'), findsOneWidget);
    expect(find.text('second prompt'), findsOneWidget);
    // Every changing control is inert under the not-permitted tooltip.
    for (final control in _changingControls('q1')) {
      expect(control, findsOneWidget);
      expect(_tooltipOf(tester, control), forgeNotPermittedTooltip());
    }
    expect(
      _enabled(tester, find.byKey(const Key('prompt-queue-send-next'))),
      isFalse,
    );
    for (final control in _changingControls('q1').skip(1)) {
      expect(_iconEnabled(tester, control), isFalse);
    }
    // A tap changes nothing.
    await tester.tap(
      find.byKey(const Key('prompt-queue-up-q1')),
      warnIfMissed: false,
    );
    await tester.tap(
      find.byKey(const Key('prompt-queue-remove-q0')),
      warnIfMissed: false,
    );
    await tester.tap(
      find.byKey(const Key('prompt-queue-send-next')),
      warnIfMissed: false,
    );
    await tester.pump();
    expect(queue.items.map((p) => p.id), ['q0', 'q1']);
    expect(
      queue.items.every((p) => p.status == QueuedPromptStatus.pending),
      isTrue,
    );

    // The grade ends: the controls carry their own tooltips and work.
    editor.authorizationReadOnly.value = false;
    await tester.pump();
    expect(
      _tooltipOf(tester, find.byKey(const Key('prompt-queue-up-q1'))),
      'Move up',
    );
    expect(
      _enabled(tester, find.byKey(const Key('prompt-queue-send-next'))),
      isTrue,
    );
    await tester.tap(find.byKey(const Key('prompt-queue-up-q1')));
    await tester.pump();
    expect(queue.items.map((p) => p.id), ['q1', 'q0']);
    await tester.tap(find.byKey(const Key('prompt-queue-remove-q0')));
    await tester.pump();
    expect(queue.items.map((p) => p.id), ['q1']);
  });

  testWidgets('FAG-RO-2: the prompt trail read-only by authorization shows '
      'its pairs and still opens an exchange to read and copy; it has no '
      'control that changes the trail', (tester) async {
    final id = trail.recordRequest('what is the queue?');
    trail.completeAnswer(id, 'the prompts waiting to be sent');
    final editor = PromptTrailEditor(controller: trail)
      ..authorizationReadOnly.value = true;

    await _pump(tester, editor);

    expect(find.byType(PromptTrailView), findsOneWidget);
    expect(find.textContaining('what is the queue?'), findsOneWidget);
    // The view is drawn below `read`, so whatever it draws narrows by it.
    expect(
      ForgeAuthGrade.of(tester.element(find.byType(PromptTrailView))),
      TomAuthState.read,
    );
    // Reading still works: the exchange opens with selectable text.
    await tester.tap(find.textContaining('what is the queue?'));
    await tester.pumpAndSettle();
    expect(find.text('Exchange'), findsOneWidget);
    expect(
      find.widgetWithText(SelectableText, 'what is the queue?'),
      findsOneWidget,
    );
    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();

    // The grade ends: the view is drawn at full again.
    editor.authorizationReadOnly.value = false;
    await tester.pump();
    expect(
      ForgeAuthGrade.of(tester.element(find.byType(PromptTrailView))),
      TomAuthState.full,
    );
    expect(find.textContaining('what is the queue?'), findsOneWidget);
  });

  testWidgets('FAG-RO-3: the chat view graded read takes no pointer away: '
      'the composer and the picker grey out what changes state under the '
      'not-permitted tooltip, the view still scrolls; graded full the '
      'composer queues', (tester) async {
    var seq = 0;
    final queue = PromptQueueController(
      coordinator: coordinator,
      store: PromptQueueStore.resolveDefault(fs),
      newId: () => 'q${seq++}',
      now: () => '2026-12-08T10:00:00Z',
    );
    final view = AgentChatView(
      controller: coordinator.send.connection,
      sendController: coordinator.send,
      queueController: queue,
      coordinator: coordinator,
    );
    Future<void> pumpGraded(TomAuthState grade) => tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ForgeAuthGrade(
            grade: grade,
            child: Builder(builder: view.buildMain),
          ),
        ),
      ),
    );

    await pumpGraded(TomAuthState.read);
    // No pointer is swallowed any more: nothing above the composer ignores.
    expect(
      find.ancestor(
        of: find.byType(ChatComposerPanel),
        matching: find.byWidgetPredicate(
          (w) => w is IgnorePointer && w.ignoring,
        ),
      ),
      findsNothing,
    );
    // The prompt is read-only and the actions inert under Forge's tooltip.
    final field = tester.widget<TextField>(find.byType(TextField));
    expect(field.readOnly, isTrue);
    expect(
      tester.widget<ChatComposerPanel>(find.byType(ChatComposerPanel)).readOnly,
      isTrue,
    );
    expect(
      tester
          .widget<AgentConnectionPicker>(find.byType(AgentConnectionPicker))
          .readOnly,
      isTrue,
    );
    expect(find.byTooltip(forgeNotPermittedTooltip()), findsWidgets);
    // Scrolling still works.
    await tester.drag(
      find.byType(SingleChildScrollView).first,
      const Offset(0, -200),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);

    await pumpGraded(TomAuthState.full);
    expect(tester.widget<TextField>(find.byType(TextField)).readOnly, isFalse);
    await tester.enterText(find.byType(TextField), 'queue me');
    await tester.pump();
    await tester.tap(find.text('Add to queue'));
    await tester.pump();
    expect(queue.items.map((p) => p.originalText), ['queue me']);
  });
}
