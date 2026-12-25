/// 06_woneb14: the icon bar on the shared action bar, the action table's
/// entries as kit actions (D4 §2.4, D12 §3.3).
///
/// What these pin:
///
/// - every entry of the table the standalone shell offers is a kit action,
///   titled and graded under the declaring package's scope (K1);
/// - the icon bar is the table's groups in D4 §2.4's order, the per-type
///   file actions only with the type that can mean them (K2);
/// - an action that does not apply is present and disabled with the reason
///   as its tooltip; the source toggle is drawn pressed while it is on (K3);
/// - undo and redo are the kit's standard editing actions, routed to the
///   active tab's D2 history, by the button and by key (K4);
/// - every frame action runs by key and from command search (K5);
/// - the phone row's More button is graded (K6);
/// - an icon-bar button is shown, greyed out or left out by its action's
///   grade, and a key refuses what the grade refuses (K7).
library;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tom_core_storage/settings.dart';
import 'package:tom_forge_kit/tom_forge_kit.dart';
import 'package:tom_forge_shared_ui/tom_forge_shared_ui.dart';
import 'package:tom_kdbx_store/tom_kdbx_store.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';
import 'package:tom_webwork_ui/tom_webwork_ui.dart';

const r0 = '14b00000-0000-4000-9000-0000000000a0';
const r1 = '14b00000-0000-4000-9000-0000000000a1';
const r2 = '14b00000-0000-4000-9000-0000000000a2';
const locA = 'mem:/w/a/handbook.webwork';

WebworkDocument handbook() => WebworkDocument.of(
  rootId: r0,
  sections: [
    WebworkSection(
      id: r0,
      headline: 'Handbook',
      type: WebworkBodyKind.container,
      children: const [
        WebworkChild(ref: WebworkRef(sectionId: r1)),
        WebworkChild(ref: WebworkRef(sectionId: r2)),
      ],
    ),
    WebworkSection(id: r1, headline: 'Intro', type: WebworkBodyKind.richtext),
    WebworkSection(id: r2, headline: 'Vault', type: WebworkBodyKind.password),
  ],
);

WebworkAppState newApp() {
  final keys = WebworkKeyController(
    provider: TomKdbxKeyProvider(),
    store: TomInMemoryKeyStore(),
  );
  final app = WebworkAppState(
    workspace: WebworkWorkspaceController(),
    lifecycle: WebworkLifecycleController(keys: keys, backends: const []),
    keys: keys,
  );
  addTearDown(app.dispose);
  return app;
}

Finder button(String id) => find.byKey(ValueKey('forge.actionBar.$id'));

Future<WebworkAppState> pumpShell(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1600, 1000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final app = newApp();
  await tester.pumpWidget(
    MaterialApp(
      home: WebworkAppScope(
        state: app,
        child: const Scaffold(body: SafeArea(child: WebworkShell())),
      ),
    ),
  );
  app.workspace.openDocument(
    WebworkOpenDocument(locator: locA, document: handbook()),
  );
  app.tabs.openSection(locator: locA, sectionId: r1);
  await tester.pumpAndSettle();
  return app;
}

bool enabled(WidgetTester tester, String id) =>
    tester
        .widget<InkWell>(
          find.descendant(of: button(id), matching: find.byType(InkWell)),
        )
        .onTap !=
    null;

String tooltip(WidgetTester tester, String id) => tester
    .widget<Tooltip>(
      find.descendant(of: button(id), matching: find.byType(Tooltip)),
    )
    .message!;

void main() {
  tearDown(TomAuthorization.reset);

  test('K1: every table entry the standalone shell offers is a kit action, '
      'titled under tom_webwork_ui\'s scope', () {
    final app = newApp();
    final registry = app.kitApi.actionRegistry;
    final ids = [
      for (final action in webworkActions) action.id,
      for (final action in webworkHostActions)
        if (action.hosts.contains(WebworkActionHost.standalone)) action.id,
      for (final format in webworkFormattingActions) format.id,
      for (final frame in webworkFrameActions(app)) frame.id,
      WebworkKitActionIds.syncNow,
      WebworkKitActionIds.showFormatting,
      'forge.edit.undo',
      'forge.edit.redo',
    ];
    for (final id in ids) {
      final action = registry.getAction(id);
      expect(action, isNotNull, reason: id);
      expect(
        action!.label,
        isNot(startsWith('actions.')),
        reason: '$id is worded',
      );
    }
    expect(
      registry.getAction('webwork.extract')!.authPath,
      'actions.extractAction',
    );
    // The frame's keys are the kit's.
    expect(
      app.kitApi.shortcuts.getBinding('webwork.toggleLeftPanel')?.key,
      const ForgeShortcutKey(
        key: LogicalKeyboardKey.keyB,
        primaryModifier: true,
        alt: true,
      ),
    );
    expect(app.kitApi.shortcuts.getBinding('webwork.save'), isNotNull);
    expect(app.kitApi.shortcuts.getBinding('webwork.commandSearch'), isNotNull);
  });

  test('K2: the icon bar is the table\'s groups in D4 §2.4\'s order', () {
    final app = newApp();
    app.workspace.openDocument(
      WebworkOpenDocument(locator: locA, document: handbook()),
    );
    final groups = webworkIconBarGroups(app);
    expect(
      [for (final g in groups) g.id.split('.').last],
      [
        'file',
        'edit',
        'output',
        'formatting',
        'structure',
        'perType',
        'sync',
        'view',
      ],
    );
    List<String> idsOf(String group) => [
      for (final item in groups.firstWhere((g) => g.id.endsWith(group)).items)
        item.id,
    ];
    expect(idsOf('file'), [
      'webwork.newDocument',
      'webwork.openDocument',
      'webwork.save',
      'webwork.saveAs',
      'webwork.saveAll',
    ]);
    expect(idsOf('edit'), ['forge.edit.undo', 'forge.edit.redo']);
    expect(idsOf('structure'), [
      for (final a in webworkActionsIn(WebworkActionGroup.structure)) a.id,
    ]);
    expect(idsOf('formatting'), [
      for (final f in webworkFormattingActions) f.id,
    ]);
    // Group 6 is empty without a calendar or a task list; sync now only
    // while something syncs.
    expect(idsOf('perType'), isEmpty);
    expect(idsOf('sync'), isEmpty);
    expect(idsOf('view'), ['webwork.splitRight', 'webwork.toggleSource']);

    final compact = webworkIconBarGroups(app, compact: true);
    expect(
      [for (final g in compact) ...g.items.map((i) => i.id)],
      [
        'webwork.newDocument',
        'webwork.openDocument',
        'webwork.save',
        'forge.edit.undo',
        'forge.edit.redo',
        WebworkKitActionIds.showFormatting,
      ],
    );
  });

  testWidgets('K3: a structure command that does not apply is disabled with '
      'its reason; the source toggle is pressed while the source shows and '
      'disabled with its reason on a password section', (tester) async {
    final app = await pumpShell(tester);
    expect(find.byType(ForgeActionBar), findsOneWidget);
    expect(enabled(tester, 'webwork.inline'), isFalse);
    final reason = webworkActions
        .firstWhere((a) => a.id == 'webwork.inline')
        .unavailable(app, WebworkActionFocus.of(app));
    expect(reason, isNotNull);
    expect(tooltip(tester, 'webwork.inline'), startsWith(reason!));

    Color? fill() =>
        (tester
                    .widget<DecoratedBox>(
                      find.descendant(
                        of: button('webwork.toggleSource'),
                        matching: find.byType(DecoratedBox),
                      ),
                    )
                    .decoration
                as BoxDecoration)
            .color;
    expect(fill(), isNull);
    await tester.tap(button('webwork.toggleSource'));
    await tester.pumpAndSettle();
    expect(app.tabs.activeTab!.viewMode, WebworkViewMode.split);
    expect(fill(), isNotNull, reason: 'drawn pressed');
    await tester.tap(button('webwork.toggleSource'));
    await tester.pumpAndSettle();
    expect(app.tabs.activeTab!.viewMode, WebworkViewMode.rendered);

    app.tabs.openSection(locator: locA, sectionId: r2);
    await tester.pumpAndSettle();
    expect(enabled(tester, 'webwork.toggleSource'), isFalse);
    expect(
      tooltip(tester, 'webwork.toggleSource'),
      startsWith('A password section has no source view'),
    );
  });

  testWidgets('K4: undo and redo are the kit\'s standard actions, routed to '
      'the active tab\'s history by the button and by key', (tester) async {
    final app = await pumpShell(tester);
    expect(enabled(tester, 'forge.edit.undo'), isFalse);
    app.workspace.documentAt(locA)!.updateHeadline(r1, 'Welcome');
    await tester.pumpAndSettle();
    expect(enabled(tester, 'forge.edit.undo'), isTrue);

    await tester.tap(button('forge.edit.undo'));
    await tester.pumpAndSettle();
    expect(app.workspace.documentAt(locA)!.sections[r1]!.headline, 'Intro');
    expect(enabled(tester, 'forge.edit.redo'), isTrue);

    final redo = app.kitApi.shortcuts.getBinding('forge.edit.redo')!.key;
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    if (redo.shift) await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyEvent(redo.key);
    if (redo.shift) await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    expect(app.workspace.documentAt(locA)!.sections[r1]!.headline, 'Welcome');
  });

  testWidgets('K5: every frame action runs by key and from command search', (
    tester,
  ) async {
    final app = await pumpShell(tester);
    final layout = app.areaLayout;
    expect(layout.isLeftShown, isTrue);
    // Ctrl+Alt+B: the platform's primary is Ctrl in a test.
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyB);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    expect(layout.isLeftShown, isFalse, reason: 'toggled by its key');

    // Command search, by its key, lists every frame action.
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyP);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('webwork-command-search')), findsOneWidget);
    // The list is filtered as the user types: each frame action is found
    // by its title.
    final field = find.descendant(
      of: find.byKey(const Key('webwork-command-search')),
      matching: find.byType(TextField),
    );
    for (final frame in webworkFrameActions(app)) {
      if (frame.id == 'webwork.commandSearch') continue;
      await tester.enterText(field, frame.label());
      await tester.pump();
      expect(
        find.byKey(forgeCommandListEntryKey(frame.id)),
        findsOneWidget,
        reason: frame.id,
      );
    }
    await tester.enterText(
      field,
      webworkFrameActions(app)
          .firstWhere((f) => f.id == 'webwork.toggleLeftPanel')
          .label(),
    );
    await tester.pump();
    await tester.tap(
      find.byKey(forgeCommandListEntryKey('webwork.toggleLeftPanel')),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('webwork-command-search')), findsNothing);
    expect(layout.isLeftShown, isTrue, reason: 'run from command search');
  });

  testWidgets('K6: the phone row\'s More button is graded', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final app = newApp();
    app.workspace.openDocument(
      WebworkOpenDocument(locator: locA, document: handbook()),
    );
    Widget host() => MaterialApp(
      home: WebworkAppScope(
        state: app,
        child: const Scaffold(body: WebworkPhoneActionRow()),
      ),
    );
    await tester.pumpWidget(host());
    expect(find.byKey(const Key('webwork-action-overflow')), findsOneWidget);

    TomAuthorization.adapter = GradesAuthorizationAdapter({
      'tom_webwork_ui.icons.moreIconButton': TomAuthState.none,
    });
    await tester.pumpWidget(host());
    await tester.pump();
    expect(find.byKey(const Key('webwork-action-overflow')), findsNothing);
  });

  testWidgets('K7: an icon-bar button follows its action\'s grade, and its '
      'key refuses what the grade refuses', (tester) async {
    await withAuthGrades(
      {
        'tom_webwork_ui.actions.printAction': TomAuthState.none,
        'tom_webwork_ui.actions.splitRightAction': TomAuthState.disabled,
      },
      () async {
        final app = await pumpShell(tester);
        expect(button('webwork.print'), findsNothing);
        expect(button('webwork.copyFormatted'), findsOneWidget);
        expect(button('webwork.splitRight'), findsOneWidget);
        expect(enabled(tester, 'webwork.splitRight'), isFalse);
        expect(app.kitApi.executeAction('webwork.splitRight'), isFalse);
        expect(app.kitApi.executeAction('webwork.toggleSource'), isTrue);
      },
    );
  });
}
