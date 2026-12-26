/// wonecmpc30 — D37 §2: the Webwork full-screen application.
///
/// The module adds a static Forge application, `webwork`, with a
/// `FullScreenLayout` whose view is Webwork's own shell over the module's
/// session state. Hosted in a real `ForgeShellScaffold` with a panel
/// application beside it, the cases check that the shell is what fills the
/// content area, that every document of the session has exactly one Forge
/// tab however it arrived — opened in the shell, moved by a Save as, closed
/// in the shell — that the hosted New / Open / Save as are the shell's own
/// flows, and that the shell draws in Webwork's theme. Its goldens are in
/// `goldens/wonecmpc30_webwork_application_goldens_test.dart`.
@Timeout(Duration(minutes: 5))
library;

import 'dart:ui' show AppExitResponse;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_core_agentic/agent_sdk.dart';
import 'package:tom_forge_ui/tom_forge_ui.dart';
import 'package:tom_llm/tom_llm.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';
import 'package:tom_webwork_forge/tom_webwork_forge.dart';
import 'package:tom_webwork_ui/tom_webwork_ui.dart';

import 'support/wonecmpc30_hosting.dart';

void main() {
  testWidgets(
    'WONECMPC30-1: the module adds the full-screen Webwork application, and '
    'activated it fills the content area with Webwork\'s own shell [1104]',
    (tester) async {
      final hosted = Wonecmpc30Hosted.create(tester);
      final application = hosted.module.webworkApplication!;
      expect(application.id, webworkApplicationId);
      expect(application.title, 'Webwork');
      expect(application.isFullScreen, isTrue);
      expect(
        hosted.shell.applications.byId(webworkApplicationId),
        same(application),
      );

      await tester.pumpWidget(hosted.widget());
      hosted.shell.applications.activate(webworkApplicationId);
      await tester.pumpAndSettle();
      expect(wonecmpc30Application, findsOneWidget);
      expect(
        find.descendant(
          of: wonecmpc30Application,
          matching: find.byType(WebworkShell),
        ),
        findsOneWidget,
      );
      // The shell's own icon bar; its status line is Forge's one status bar
      // (06_woneb11, D-D37-3).
      expect(
        find.descendant(
          of: wonecmpc30Application,
          matching: find.byType(ForgeActionBar),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: wonecmpc30Application,
          matching: find.byType(ForgeStatusBar),
        ),
        findsNothing,
      );

      await hosted.close(tester);
    },
  );

  testWidgets(
    'WONECMPC30-2: a document opened in the shell has one Forge tab, the '
    'shell keeps its place across a switch, and closing it in the shell '
    'closes the tab [1104]',
    (tester) async {
      final hosted = Wonecmpc30Hosted.create(tester);
      await tester.pumpWidget(hosted.widget());
      hosted.shell.applications.activate(webworkApplicationId);
      await tester.pumpAndSettle();

      hosted.open();
      hosted.app.tabs.openSection(
        locator: wonecmpc30Locator,
        sectionId: wonecmpc30Text,
      );
      await tester.pumpAndSettle();
      // Shown in the shell; its Forge tab is made when a panel application
      // is shown, since Forge keeps open editors per application.
      expect(hosted.module.openEditors, isEmpty);
      expect(
        find.descendant(
          of: wonecmpc30Application,
          matching: find.text('Roses by the south wall.', findRichText: true),
        ),
        findsWidgets,
      );

      // To the panel application and back: the document's Forge tab is
      // there, and the shell is where it was.
      hosted.shell.applications.activate('panels');
      await tester.pumpAndSettle();
      expect(hosted.module.openEditors.keys, [wonecmpc30Locator]);
      expect(
        hosted.shell.systemState.openEditors,
        contains(hosted.module.openEditors[wonecmpc30Locator]),
      );
      hosted.shell.applications.activate(webworkApplicationId);
      await tester.pumpAndSettle();
      expect(hosted.app.tabs.activeTab?.sectionId, wonecmpc30Text);

      // Closed in the shell, so its tab goes — once a panel application is
      // shown again.
      hosted.app.workspace.closeDocument(wonecmpc30Locator);
      hosted.shell.applications.activate('panels');
      await tester.pumpAndSettle();
      expect(hosted.module.openEditors, isEmpty);
      expect(
        hosted.shell.systemState.openEditors.whereType<ForgeWebworkEditor>(),
        isEmpty,
      );

      await hosted.close(tester);
    },
  );

  testWidgets(
    'WONECMPC30-3: a Save as moves the document\'s Forge tab to the copy, '
    'with its tabs and its history [1104]',
    (tester) async {
      final hosted = Wonecmpc30Hosted.create(tester);
      await tester.pumpWidget(hosted.widget());
      hosted.shell.applications.activate('panels');
      await tester.pumpAndSettle();
      hosted.open();
      await tester.pumpAndSettle();
      final before = hosted.module.openEditors[wonecmpc30Locator]!;
      final document = hosted.app.workspace.documentAt(wonecmpc30Locator)!;
      document.updateHeadline(wonecmpc30Text, 'Planting plan, revised');
      final history = hosted.app.undoFor(wonecmpc30Locator);
      expect(history?.undoCount, 1);

      // The end of `runWebworkSaveAs`: the open document moves.
      hosted.app.relocateDocument(
        wonecmpc30Locator,
        WebworkOpenDocument(locator: wonecmpc30Moved, document: document),
      );
      await tester.pumpAndSettle();

      expect(hosted.module.openEditors.keys, [wonecmpc30Moved]);
      final after = hosted.module.openEditors[wonecmpc30Moved]!;
      expect(identical(after, before), isFalse);
      expect(hosted.shell.systemState.openEditors, isNot(contains(before)));
      expect(hosted.shell.systemState.openEditors, contains(after));
      expect(
        hosted.app.tabs.latestTabFor(wonecmpc30Moved)?.documentLocator,
        wonecmpc30Moved,
      );
      expect(
        identical(after.undoStack, history),
        isTrue,
        reason: 'the history moves with the document',
      );

      await hosted.close(tester);
    },
  );

  testWidgets(
    'WONECMPC30-4: the hosted New, Open and Save as are the shell\'s flows, '
    'not notices that send the user elsewhere [1104]',
    (tester) async {
      final hosted = Wonecmpc30Hosted.create(tester);
      final actions = hosted.app.actions;
      expect(actions, isA<WebworkForgeShellActions>());
      final forge = actions! as WebworkForgeShellActions;
      expect(forge.newDocumentCommand, isNotNull);
      expect(forge.openDocumentCommand, isNotNull);
      expect(forge.saveAsCommand, isNotNull);

      // Each hosted action runs the command it is given, with its context
      // and locator.
      final calls = <String>[];
      final probe = WebworkForgeShellActions(
        dialogs: hosted.shell.dialogs,
        files: hosted.shell.fileSystem,
        newDocumentCommand: (_) async => calls.add('new'),
        openDocumentCommand: (_) async => calls.add('open'),
        saveAsCommand: (_, {locator}) async => calls.add('save-as $locator'),
      );
      await tester.pumpWidget(const MaterialApp(home: SizedBox()));
      final context = tester.element(find.byType(SizedBox));
      await probe.newDocument(context);
      await probe.openDocument(context);
      await probe.saveDocumentAs(context, locator: wonecmpc30Locator);
      expect(calls, ['new', 'open', 'save-as $wonecmpc30Locator']);

      await hosted.close(tester);
    },
  );

  testWidgets(
    'WONECMPC30-5: the shell draws in Webwork\'s theme, following the roaming '
    'preference [1104]',
    (tester) async {
      final hosted = Wonecmpc30Hosted.create(tester);
      await tester.pumpWidget(hosted.widget());
      hosted.shell.applications.activate(webworkApplicationId);
      await tester.pumpAndSettle();
      Brightness drawn() =>
          Theme.of(tester.element(find.byType(WebworkShell))).brightness;

      hosted.app.preferences.adopt(
        hosted.app.preferences.preferences.copyWith(
          themeMode: WebworkThemeMode.dark,
        ),
      );
      await tester.pumpAndSettle();
      expect(drawn(), Brightness.dark);

      hosted.app.preferences.adopt(
        hosted.app.preferences.preferences.copyWith(
          themeMode: WebworkThemeMode.light,
        ),
      );
      await tester.pumpAndSettle();
      expect(drawn(), Brightness.light);

      await hosted.close(tester);
    },
  );

  testWidgets(
    'WONECMPC30-6: the hosted state carries what the standalone root wires — '
    'AI with its trail, the script host, the Workspace browser, this '
    'device\'s settings file and the host\'s formula backend [1104]',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final navigatorKey = GlobalKey<NavigatorState>();
      final shell = DefaultShellApi.withDefaults(
        fileSystemSeed: const {},
        appName: 'wonecmpc30-parity',
        navigatorKey: navigatorKey,
      );
      final choice = _Choice();
      final module = WebworkForgeModule(
        navigatorKey: navigatorKey,
        settingsLocation: '/settings',
        aiTransports: (_) =>
            (_) => [_Transport()],
        formulaBackend: choice,
      );
      module.activate(shell);
      final app = module.app!;
      expect(
        app.ai.isAvailable,
        isFalse,
        reason: 'probed after the first frame, like the standalone root',
      );
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 100));
      expect(app.ai.isAvailable, isTrue, reason: 'the transport answered');
      expect(
        app.aiTrail.isAvailable,
        isTrue,
        reason: 'a configured transport gives the trail panel',
      );
      expect(
        app.scripts.isAvailable,
        isTrue,
        reason: 'the D32 host is linked, so Run is offered',
      );
      expect(
        app.workspaceHost,
        isNotNull,
        reason: 'the D36 Workspace area is registered',
      );
      expect(app.device.location, '/settings/${WebworkDeviceKeys.fileName}');
      expect(app.formulaBackend, same(choice));

      module.deactivate();
      await tester.pump(const Duration(seconds: 1));
    },
  );

  testWidgets(
    'WONECMPC30-Q: quitting Forge asks once — the Webwork application objects '
    'through its lifecycle with an unsaved document, and the shell inside '
    'Forge raises no exit prompt of its own (qim_none-2) [1106]',
    (tester) async {
      final hosted = Wonecmpc30Hosted.create(tester);
      await tester.pumpWidget(hosted.widget());
      hosted.shell.applications.activate(webworkApplicationId);
      await tester.pumpAndSettle();
      final application = hosted.module.webworkApplication!;
      expect(await application.lifecycle.closing(application), isNull);

      hosted.open();
      hosted.app.workspace.documents[wonecmpc30Locator]!.updateHeadline(
        wonecmpc30Text,
        'Beds',
      );
      await tester.pumpAndSettle();

      final response = tester.binding.handleRequestAppExit();
      await tester.pumpAndSettle();
      final dialog = find.byKey(const Key('forge-quit-dialog'));
      expect(dialog, findsOneWidget);
      expect(
        find.descendant(of: dialog, matching: find.text('Webwork')),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: dialog,
          matching: find.text('One document has unsaved changes.'),
        ),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const Key('forge-quit-cancel')));
      await tester.pumpAndSettle();
      // The exit request asks every listener in turn: Webwork's own exit
      // prompts — the unsaved-document question and the not-yet-sent
      // warning — would follow Forge's here, and are not raised.
      for (final key in [
        'webwork-dirty-plain',
        'webwork-dirty-with-resolution',
        'webwork-pending-on-exit',
      ]) {
        expect(find.byKey(Key(key)), findsNothing, reason: key);
      }
      expect(await response, AppExitResponse.cancel);
      expect(dialog, findsNothing);
      await hosted.close(tester);
    },
  );
}

/// A transport that answers, without a process or a port.
class _Transport implements AgentSdkServerTransport {
  bool _connected = false;

  @override
  AgentSdkServerTransport Function()? get sessionCopy => null;

  @override
  String get id => 'wonecmpc30-fake';

  @override
  LlmCapabilities get capabilities => const LlmCapabilities(
    canComplete: true,
    canEmbed: false,
    maxContextTokens: 100000,
  );

  @override
  bool get isConnected => _connected;

  @override
  String? get unavailableReason => null;

  @override
  String? get selectionNotice => null;

  @override
  Future<bool> probe() async => true;

  @override
  Future<void> connect() async => _connected = true;

  @override
  Stream<AgentSdkCompletionEvent> complete(AgentSdkCompletionRequest request) =>
      Stream.value(const AgentSdkTrailed(LlmTextDelta('An answer.')));

  @override
  Future<void> close() async => _connected = false;
}

/// The host's formula-backend choice, as far as the state can see it.
class _Choice implements WebworkFormulaBackendChoice {
  @override
  String get active => 'native';
  @override
  String get selected => 'native';
  @override
  Future<bool> select(String id) async => true;
}
