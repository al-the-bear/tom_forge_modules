// UI authorization of the elements the kit enforces centrally (the
// workspace guideline ui_authorization.md, Forge's page beside it): views,
// editors and notification actions, each with a none, a disabled and a read
// case, and the ids their grades are asked for.
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_editors_shared/text_types.dart' show StandardEditingActions;
import 'package:tom_file_system/tom_file_system.dart';
import 'package:tom_forge_core/tom_forge_core.dart';
import 'package:tom_forge_kit/tom_forge_kit.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

class _View extends ForgeView {
  _View(this.name);

  final String name;

  @override
  ValueListenable<String> get title => ValueNotifier(name);
  @override
  ValueListenable<String?> get titleExtension => ValueNotifier(null);
  @override
  IconData get icon => const IconData(0xe000);
  @override
  ForgeComponentSizeHints get sizeHints => const ForgeComponentSizeHints();
  @override
  Widget buildMain(BuildContext context) =>
      Text('$name:${ForgeAuthGrade.of(context).name}');
  @override
  Widget buildCopy(BuildContext context) => Text(name);
}

class _Editor extends ForgeEditor implements ForgeEditorOfType {
  _Editor(this.uri, this.editorTypeId);

  @override
  final Uri uri;
  @override
  final String editorTypeId;

  final List<String> ran = [];

  @override
  Set<String> ownEditingActionIds = const {};

  @override
  bool executeAction(String actionId) {
    ran.add(actionId);
    return true;
  }

  @override
  bool isActionEnabled(String actionId) => true;

  @override
  ValueListenable<bool> get isDirty => ValueNotifier(false);
  @override
  void markClean() {}
  @override
  ValueListenable<String> get title => ValueNotifier('e');
  @override
  ValueListenable<String?> get titleExtension => ValueNotifier(null);
  @override
  IconData get icon => const IconData(0xe000);
  @override
  ForgeComponentSizeHints get sizeHints => const ForgeComponentSizeHints();
  @override
  Widget buildMain(BuildContext context) => const SizedBox();
  @override
  Widget buildCopy(BuildContext context) => const SizedBox();
  @override
  FileHandlingResult canHandle(Uri uri) => FileHandlingResult.accept;
}

class _Host implements ForgeEditorHost {
  @override
  Future<void> showEditor(
    ForgeEditor editor, {
    bool focus = true,
    Object? placement,
  }) async {}
  @override
  Future<bool> closeEditor(ForgeEditor editor) async => true;
  @override
  void bringToFront(ForgeEditor editor) {}
  @override
  Future<ForgeEditor?> openEditorFor(Uri uri, {Object? placement}) async =>
      null;
}

/// A module with four views and four editors for `.doc` files.
class _Module extends ForgeKitModule implements ForgeModuleExtrasProvider {
  final opened = <(String, Uri)>[];

  @override
  final List<ForgeView> views = [
    _View('outline'),
    _View('secrets'),
    _View('history'),
    _View('log'),
  ];

  @override
  List<ForgeModuleExtra> get ownExtras => [
    ForgeViewContributionsExtra([
      for (final view in views)
        ForgeViewContribution(
          view: view,
          hint: ForgeViewPlacementHint(
            id: 'docs.view.${(view as _View).name}',
            role: ForgeViewRole.details,
            // The log is graded by an id of its own.
            authId: view.name == 'log' ? 'views.auditLogView' : null,
          ),
        ),
    ]),
  ];

  @override
  List<ForgeKitEditorChoice> editorChoicesFor(Uri uri) => [
    if (uri.path.endsWith('.doc'))
      for (final id in const ['rich', 'raw', 'hex', 'preview'])
        ForgeKitEditorChoice(
          id: id,
          label: id,
          icon: const IconData(0xe001),
          open: (uri) => opened.add((id, uri)),
        ),
  ];

  @override
  String get displayName => 'Docs';
  @override
  void activate(ForgeKitApi api) {}
  @override
  void deactivate() {}
  @override
  List<ForgeEditor> get editors => const [];
  @override
  List<ForgeAction> get actions => const [];
  @override
  List<ForgeShortcutBinding> get shortcuts => const [];
}

class _Notifications implements ForgeNotificationManager {
  List<String> offered = const [];
  String? shown;

  Future<String?> _show(String message, List<String> actions) async {
    shown = message;
    offered = actions;
    return null;
  }

  @override
  Future<String?> showInformation(
    String message, {
    List<String> actions = const [],
  }) => _show(message, actions);
  @override
  Future<String?> showWarning(
    String message, {
    List<String> actions = const [],
  }) => _show(message, actions);
  @override
  Future<String?> showError(
    String message, {
    List<String> actions = const [],
  }) => _show(message, actions);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// The module's package is mounted under `docs`: secrets hidden, history
/// disabled, the log read-only; the hex editor hidden, the raw one
/// disabled, the preview read-only.
const _grades = {
  'docs.views.secretsView': TomAuthState.none,
  'docs.views.historyView': TomAuthState.disabled,
  'docs.views.auditLogView': TomAuthState.read,
  'docs.editors.hexEditor': TomAuthState.none,
  'docs.editors.rawEditor': TomAuthState.disabled,
  'docs.editors.previewEditor': TomAuthState.read,
  'docs.save.discardAction': TomAuthState.none,
  'docs.save.forceAction': TomAuthState.disabled,
  'docs.save.inspectAction': TomAuthState.read,
};

void main() {
  late DefaultKitApi api;
  late _Module module;

  setUp(() {
    api = DefaultKitApi(
      editorHost: _Host(),
      fileSystem: TomMemoryFileSystem(),
      stateStore: ForgeMemoryStateStore(),
    );
    module = runInScopePath('docs', () => _Module());
    api.registerModule(module);
    installTexts({
      'actions': {
        'notPermittedTooltip': {'tooltip': 'Not permitted'},
      },
      'editors': {
        'notPermittedMessage': {'text': 'You may not open \${name}.'},
      },
      'docs': {
        'save': {
          'failedMessage': {'text': 'Saving failed'},
          'retryAction': {'label': 'Retry'},
          'discardAction': {'label': 'Discard'},
          'forceAction': {'label': 'Force'},
          'inspectAction': {'label': 'Inspect'},
        },
      },
    });
  });
  tearDown(() {
    api.dispose();
    clearTexts();
  });

  group('element ids', () {
    test('a view, an editor, a tile and a setting are named by their ids', () {
      expect(forgeViewAuthId('forge.view.outline'), 'views.outlineView');
      expect(forgeViewAuthId('quest-todos'), 'views.questTodosView');
      expect(forgeEditorAuthId('yaml'), 'editors.yamlEditor');
      expect(forgeEditorAuthId('md.preview'), 'editors.mdPreviewEditor');
      expect(forgeEditorAuthId('yamlEditor'), 'editors.yamlEditor');
      expect(
        forgeConfigurationAuthId('forge.shell'),
        'configuration.forgeShellPanel',
      );
      expect(
        forgeSettingAuthId('forge.shell', 'themeMode', 'Select'),
        'configuration.forgeShellPanel.themeModeSelect',
      );
    });
  });

  group('views', () {
    ForgeView view(String name) =>
        forgeContributedViewById(api.modules, 'docs.view.$name')!;

    test('a contributed view is graded under its module\'s scope', () {
      withAuthGrades(_grades, () {
        expect(forgeViewAuth(view('outline')), TomAuthState.full);
        expect(forgeViewAuth(view('secrets')), TomAuthState.none);
        expect(forgeViewAuth(view('history')), TomAuthState.disabled);
        expect(forgeViewAuth(view('log')), TomAuthState.read);
      });
      expect(forgeViewAuth(_View('unbound')), TomAuthState.full);
    });

    testWidgets('none draws nothing, disabled the not-permitted text, read '
        'hands the grade to the body', (tester) async {
      Future<void> pump(String name) => tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: Builder(
            builder: (context) => forgeViewBody(context, view(name)),
          ),
        ),
      );
      await withAuthGrades(_grades, () async {
        await pump('outline');
        expect(find.text('outline:full'), findsOneWidget);

        await pump('secrets');
        expect(find.byType(Text), findsNothing);

        await pump('history');
        expect(find.text('Not permitted'), findsOneWidget);
        expect(find.textContaining('history:'), findsNothing);

        await pump('log');
        expect(find.text('log:read'), findsOneWidget);
      });
    });

    testWidgets('a view is never wider than its owner', (tester) async {
      await withAuthGrades(_grades, () async {
        await tester.pumpWidget(
          Directionality(
            textDirection: TextDirection.ltr,
            child: ForgeAuthGrade(
              grade: TomAuthState.read,
              child: Builder(
                builder: (context) => forgeViewBody(context, view('outline')),
              ),
            ),
          ),
        );
      });
      expect(find.text('outline:read'), findsOneWidget);
    });

    testWidgets('a tom_flutter_ui component narrows its own grade by the '
        'owner\'s (ForgeAuthGrade.authorizer)', (tester) async {
      final seen = <String, TomAuthState>{};
      Widget probe(String name, TomAuthState resource) => Builder(
        builder: (context) {
          final authorizer = ForgeAuthGrade.authorizer(context);
          seen[name] = authorizer.effectiveAuth(resource);
          return const SizedBox.shrink();
        },
      );
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: Column(
            children: [
              probe('no owner', TomAuthState.full),
              ForgeAuthGrade(
                grade: TomAuthState.read,
                child: Column(
                  children: [
                    probe('full under read', TomAuthState.full),
                    probe('disabled under read', TomAuthState.disabled),
                    probe('none under read', TomAuthState.none),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
      expect(seen, {
        'no owner': TomAuthState.full,
        'full under read': TomAuthState.read,
        'disabled under read': TomAuthState.disabled,
        'none under read': TomAuthState.none,
      });
    });
  });

  group('editors', () {
    final report = ForgeContentItem(Uri.file('/a/report.doc'));

    test('none is not offered, disabled is listed inactive, read can be '
        'opened', () async {
      await withAuthGrades(_grades, () async {
        final choices = await api.editorPicker.choicesFor(report);
        expect(
          [for (final c in choices.choices) c.id],
          ['rich', 'raw', 'preview'],
        );
        expect(choices.withheld, 1);
        ForgeKitEditorChoice choice(String id) =>
            choices.choices.firstWhere((c) => c.id == id);
        expect(choices.gradeOf(choice('rich')), TomAuthState.full);
        expect(choices.canOpen(choice('raw')), isFalse);
        expect(choices.gradeOf(choice('preview')), TomAuthState.read);
        expect(choices.canOpen(choice('preview')), isTrue);
        expect([for (final c in choices.openable) c.id], ['rich', 'preview']);
        expect(choices.isRefused, isFalse);
      });
    });

    test(
      'a disabled editor is not opened; a read one opens read-only',
      () async {
        await withAuthGrades(_grades, () async {
          final picker = api.editorPicker;
          final choices = await picker.choicesFor(report);
          ForgeKitEditorChoice choice(String id) =>
              choices.choices.firstWhere((c) => c.id == id);

          picker.openOnce(report, choice('raw'));
          expect(module.opened, isEmpty);

          picker.openOnce(report, choice('preview'));
          expect(module.opened.single.$1, 'preview');
          expect(picker.opensReadOnly(report.uri), isTrue);
          final editor = _Editor(report.uri, 'preview');
          picker.applyAuthorization(editor);
          expect(editor.authorizationReadOnly.value, isTrue);
          expect(editor.capabilities.isReadOnly, isTrue);
          expect(forgeEditorReadOnly(editor), isTrue);

          picker.openOnce(report, choice('rich'));
          expect(picker.opensReadOnly(report.uri), isFalse);
        });
      },
    );

    test('a document only hidden or disabled editors take is refused with a '
        'message', () async {
      await withAuthGrades(
        const {
          'docs.editors.richEditor': TomAuthState.none,
          'docs.editors.hexEditor': TomAuthState.none,
          'docs.editors.rawEditor': TomAuthState.disabled,
          'docs.editors.previewEditor': TomAuthState.none,
        },
        () async {
          final choices = await api.editorPicker.choicesFor(report);
          expect(choices.isRefused, isTrue);
          expect(choices.preferred, isNull);
          expect(await api.editorPicker.open(report), isNull);
          expect(module.opened, isEmpty);
        },
      );
      expect(
        forgeEditorNotPermittedMessage(forgeContentItemName(report.uri)),
        'You may not open report.doc.',
      );
    });

    test('a read-only editor refuses the standard actions that change it', () {
      final editor = _Editor(report.uri, 'preview');
      api.state
        ..addOpenEditor(editor)
        ..setActiveEditor(editor);
      editor.authorizationReadOnly.value = true;

      expect(
        forgeEditorRefuses(editor, StandardEditingActions.pasteActionId),
        isTrue,
      );
      expect(
        forgeEditorRefuses(editor, StandardEditingActions.copyActionId),
        isFalse,
      );
      expect(api.executeAction(StandardEditingActions.pasteActionId), isFalse);
      expect(api.executeAction(StandardEditingActions.saveActionId), isFalse);
      expect(api.isActionEnabled(StandardEditingActions.cutActionId), isFalse);
      expect(api.executeAction(StandardEditingActions.copyActionId), isTrue);
      expect(editor.ran, [StandardEditingActions.copyActionId]);

      editor.authorizationReadOnly.value = false;
      expect(api.executeAction(StandardEditingActions.pasteActionId), isTrue);
    });

    test('a changing action of a read-only editor is shown not permitted; '
        'a reading one, and either once the grade is lifted, as before', () {
      ForgeAction action(String id) => ForgeAction(
        id: id,
        label: id,
        execute: (_) async => null,
        isEnabled: () => true,
        isVisible: () => true,
      );
      api.actionRegistry
        ..registerAction(action(StandardEditingActions.undoActionId))
        ..registerAction(action(StandardEditingActions.copyActionId));
      final editor = _Editor(report.uri, 'preview');
      api.state
        ..addOpenEditor(editor)
        ..setActiveEditor(editor);
      ForgeActionState state(String id) => ForgeActionState.of(api, id)!;

      editor.authorizationReadOnly.value = true;
      final undo = state(StandardEditingActions.undoActionId);
      expect(undo.auth, TomAuthState.read);
      expect(undo.notPermitted, isTrue);
      expect(undo.enabled, isFalse);
      expect(undo.visible, isTrue);
      expect(state(StandardEditingActions.copyActionId).notPermitted, isFalse);

      editor.authorizationReadOnly.value = false;
      expect(state(StandardEditingActions.undoActionId).notPermitted, isFalse);
      expect(
        state(StandardEditingActions.undoActionId).auth,
        TomAuthState.full,
      );
    });

    test('an editing action of the editor\'s own is refused and shown not '
        'permitted while the editor is read-only; its other actions run', () {
      final ran = <String>[];
      ForgeAction action(String id) => ForgeAction(
        id: id,
        label: id,
        execute: (_) async => ran.add(id),
        isEnabled: () => true,
        isVisible: () => true,
      );
      api.actionRegistry
        ..registerAction(action('preview.insert'))
        ..registerAction(action('preview.show'));
      final editor = _Editor(report.uri, 'preview')
        ..ownEditingActionIds = const {'preview.insert'};
      api.state
        ..addOpenEditor(editor)
        ..setActiveEditor(editor);

      editor.authorizationReadOnly.value = true;
      expect(forgeEditorRefuses(editor, 'preview.insert'), isTrue);
      expect(forgeEditorRefuses(editor, 'preview.show'), isFalse);
      expect(api.isActionEnabled('preview.insert'), isFalse);
      expect(api.executeAction('preview.insert'), isFalse);
      expect(ForgeActionState.of(api, 'preview.insert')!.notPermitted, isTrue);
      expect(api.executeAction('preview.show'), isTrue);
      expect(ForgeActionState.of(api, 'preview.show')!.notPermitted, isFalse);

      editor.authorizationReadOnly.value = false;
      expect(ForgeActionState.of(api, 'preview.insert')!.notPermitted, isFalse);
      expect(api.executeAction('preview.insert'), isTrue);
      expect(ran, ['preview.show', 'preview.insert']);
    });
  });

  group('notification actions', () {
    test('only an action the user may run is offered', () async {
      final notifications = _Notifications();
      await withAuthGrades(_grades, () async {
        await notifications.showErrorText(
          module.textScope,
          const ForgeText.id('save.failedMessage.text'),
          actions: const [
            ForgeText.id('save.retryAction.label'),
            ForgeText.id('save.discardAction.label'),
            ForgeText.id('save.forceAction.label'),
            ForgeText.id('save.inspectAction.label'),
            ForgeText.literal('Close'),
          ],
        );
      });
      expect(notifications.shown, 'Saving failed');
      expect(notifications.offered, ['Retry', 'Close']);
    });
  });
}
