// UI authorization of the elements the panel shell enforces centrally (the
// workspace guideline ui_authorization.md, Forge's page beside it): a
// module's views in the panels, the editor types the shell opens files
// with, Open With, and the shell's own optional parts — each with a none, a
// disabled and a read case. (Configuration tiles and settings:
// tom_configuration_ui's auth_tiles_test.)
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tom_editors_shared/text_types.dart' show StandardEditingActions;
import 'package:tom_forge_core/tom_forge_core.dart'
    show FileHandlingResult, ForgePanelLocation;
import 'package:tom_forge_shell/tom_forge_shell.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

/// A view showing its name and the grade handed to it.
class _View extends ForgeView {
  _View(this.name);

  final String name;

  @override
  ValueListenable<String> get title => ValueNotifier(name);
  @override
  ValueListenable<String?> get titleExtension => ValueNotifier(null);
  @override
  IconData get icon => Icons.list;
  @override
  ForgeComponentSizeHints get sizeHints => const ForgeComponentSizeHints();
  @override
  Widget buildMain(BuildContext context) =>
      Text('$name body: ${ForgeAuthGrade.of(context).name}');
  @override
  Widget buildCopy(BuildContext context) => buildMain(context);
}

class _ViewsModule extends ForgeKitModule implements ForgeModuleExtrasProvider {
  @override
  final List<ForgeView> views = [
    for (final name in const ['Files', 'Secrets', 'History', 'Audit'])
      _View(name),
  ];

  @override
  List<ForgeModuleExtra> get ownExtras => [
    ForgeViewContributionsExtra([
      for (final view in views)
        ForgeViewContribution(
          view: view,
          hint: ForgeViewPlacementHint(
            id: 'docs.view.${(view as _View).name.toLowerCase()}',
            role: ForgeViewRole.navigation,
          ),
        ),
    ]),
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

class _TypeEditor extends ForgeEditor implements ForgeEditorOfType {
  _TypeEditor(this.uri, this.editorTypeId);

  @override
  final Uri uri;
  @override
  final String editorTypeId;

  final List<String> ran = [];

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
  String? getContent() => '';
  @override
  ValueListenable<String> get title => ValueNotifier(uri.pathSegments.last);
  @override
  ValueListenable<String?> get titleExtension => ValueNotifier(null);
  @override
  IconData get icon => Icons.note;
  @override
  ForgeComponentSizeHints get sizeHints => const ForgeComponentSizeHints();
  @override
  Widget buildMain(BuildContext context) => const SizedBox();
  @override
  Widget buildCopy(BuildContext context) => const SizedBox();
  @override
  FileHandlingResult canHandle(Uri uri) => FileHandlingResult.reject;
}

ForgeEditorType _type(String id) => ForgeEditorType(
  id: id,
  label: ForgeText.literal('$id editor'),
  description: ForgeText.literal('Edit as $id'),
  extensions: const ['doc'],
  create: (request) => _TypeEditor(request.uri, id),
);

/// The shell's module is constructed under its package's name, the views'
/// module under `docs`, and the editor types under `docEditors` (each type
/// is graded where it was constructed).
const _grades = {
  'docs.views.secretsView': TomAuthState.none,
  'docs.views.historyView': TomAuthState.disabled,
  'docs.views.auditView': TomAuthState.read,
  'docEditors.editors.hexEditor': TomAuthState.none,
  'docEditors.editors.rawEditor': TomAuthState.disabled,
  'docEditors.editors.previewEditor': TomAuthState.read,
  // Plain text takes every text file; out of the way here.
  'tom_forge_shell.editors.plaintextEditor': TomAuthState.none,
};

const _refused = 'You are not permitted to open "report.doc".';

void main() {
  late DefaultShellApi shell;

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    installTexts(PackageTexts.load('tom_forge_shell').mountedAt());
    shell = DefaultShellApi.withDefaults(
      fileSystemSeed: const {'/report.doc': 'text'},
      appName: 'Graded elements',
      navigatorKey: GlobalKey<NavigatorState>(),
      stateStore: ForgeMemoryStateStore(),
      components: ForgeShellComponents(
        editorTypes: [
          for (final id in const ['rich', 'hex', 'raw', 'preview'])
            runInScopePath('docEditors', () => _type(id)),
        ],
      ),
    );
    shell.registerModule(
      runInScopePath('tom_forge_shell', TomForgeShellModule.new),
    );
    shell.registerModule(runInScopePath('docs', _ViewsModule.new));
  });
  tearDown(() {
    clearTexts();
    TomAuthorization.reset();
  });

  Widget scaffold() => MaterialApp(
    home: ForgeShellScaffold(
      shell: shell,
      layoutController: shell.layout as DefaultLayoutController,
      systemState: shell.systemState as DefaultSystemState,
      statusBarController: shell.statusBar,
      notificationManager: shell.notifications as DefaultNotificationManager,
    ),
  );

  List<String> warnings() => [
    for (final item
        in (shell.notifications as DefaultNotificationManager).history.value)
      item.message,
  ];

  group('views', () {
    testWidgets('none has no tab, disabled has an inactive one, read hands '
        'the grade to the view', (tester) async {
      await tester.binding.setSurfaceSize(const Size(1600, 1400));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await withAuthGrades(_grades, () async {
        final tabs = forgeContributedPanelTabs(
          shell.modules,
          ForgePanelLocation.left,
        );
        expect(
          [for (final tab in tabs) tab.title],
          ['Files', 'History', 'Audit'],
        );

        shell.applications.add(
          ForgeApplication(
            id: 'graded',
            title: 'Graded',
            layout: forgeContributedPanelLayout(shell.modules),
          ),
        );
        await tester.pumpWidget(scaffold());
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        expect(find.text('Files body: full'), findsOneWidget);
        expect(find.textContaining('Secrets'), findsNothing);

        // A disabled view's entry is shown inactive: under the tooltip,
        // and it cannot be selected.
        expect(find.byTooltip('History'), findsNothing);
        final inactive = find.byTooltip('You are not permitted to do this.');
        expect(inactive, findsOneWidget);
        await tester.tap(inactive, warnIfMissed: false);
        await tester.pumpAndSettle();
        expect(find.textContaining('History body'), findsNothing);
        expect(find.text('Files body: full'), findsOneWidget);

        await tester.tap(find.byTooltip('Audit').first);
        await tester.pumpAndSettle();
        expect(find.text('Audit body: read'), findsOneWidget);
      });
    });
  });

  group('editors', () {
    late Uri report;
    setUp(() => report = shell.fileSystem.uriOf('/report.doc'));

    test('Open With: none is not offered, disabled is inactive, read can be '
        'opened', () async {
      await withAuthGrades(_grades, () async {
        final choices = await shell.editorPicker.choicesFor(
          ForgeContentItem(report),
        );
        expect(
          [for (final c in choices.choices) c.id],
          ['rich', 'raw', 'preview'],
        );
        expect(choices.withheld, 2);
        expect([for (final c in choices.openable) c.id], ['rich', 'preview']);
      });
    });

    testWidgets('the Open With dialog shows a disabled editor inactive', (
      tester,
    ) async {
      final picked = <String>[];
      ForgeEditorChoice choice(String id, TomAuthState grade) {
        final choice = ForgeEditorChoice(
          id: id,
          label: '$id editor',
          icon: Icons.note,
          open: (uri, {middlePanelIndex}) {},
        );
        forgeBindChoiceAuth(choice, grade);
        return choice;
      }

      await tester.pumpWidget(
        MaterialApp(
          // Below the shell's scope, as the scaffold shows it.
          home: ForgeShellScope(
            textScope: runInScopePath('tom_forge_shell', ForgeTextScope.new),
            child: ForgeOpenWithDialog(
              uri: Uri.file('/report.doc'),
              choices: [
                choice('rich', TomAuthState.full),
                choice('raw', TomAuthState.disabled),
                choice('preview', TomAuthState.read),
              ],
              onChoiceSelected: (choice) => picked.add(choice.id),
              onCancel: () {},
            ),
          ),
        ),
      );
      await tester.tap(find.text('raw editor'), warnIfMissed: false);
      await tester.tap(find.text('preview editor'));
      await tester.tap(find.text('rich editor'));
      expect(picked, ['preview', 'rich']);
      expect(
        tester
            .widget<Tooltip>(
              find
                  .ancestor(
                    of: find.text('raw editor'),
                    matching: find.byType(Tooltip),
                  )
                  .first,
            )
            .message,
        'You are not permitted to do this.',
      );
    });

    test('a hidden and a disabled editor type refuse the document with the '
        'shell\'s message', () async {
      final layout = shell.layout as DefaultLayoutController;
      await withAuthGrades(_grades, () async {
        expect(await layout.openFileInEditorType(report, 'hex'), isNull);
        expect(await layout.openFileInEditorType(report, 'raw'), isNull);
        expect(shell.systemState.openEditors, isEmpty);
        expect(warnings(), [_refused, _refused]);
      });
    });

    test(
      'a document only hidden editors take is refused with the message',
      () async {
        await withAuthGrades(
          const {
            'tom_forge_shell.editors.*': TomAuthState.none,
            'docEditors.editors.*': TomAuthState.none,
          },
          () async {
            final item = ForgeContentItem(report);
            final choices = await shell.editorPicker.choicesFor(item);
            expect(choices.choices, isEmpty);
            expect(choices.isRefused, isTrue);
            expect(await shell.editorPicker.open(item), isNull);
            expect(shell.systemState.openEditors, isEmpty);
            expect(warnings(), [_refused]);
          },
        );
      },
    );

    test('a read editor type opens read-only and refuses changes', () async {
      final layout = shell.layout as DefaultLayoutController;
      await withAuthGrades(_grades, () async {
        final editor =
            await layout.openFileInEditorType(report, 'preview') as _TypeEditor;
        expect(editor.authorizationReadOnly.value, isTrue);
        expect(editor.capabilities.isReadOnly, isTrue);
        (shell.systemState as DefaultSystemState).setActiveEditor(editor);

        expect(
          shell.executeAction(StandardEditingActions.pasteActionId),
          isFalse,
        );
        expect(
          shell.isActionEnabled(StandardEditingActions.saveActionId),
          isFalse,
        );
        expect(
          shell.executeAction(StandardEditingActions.copyActionId),
          isTrue,
        );
        expect(editor.ran, [StandardEditingActions.copyActionId]);
        expect(warnings(), isEmpty);
      });
    });

    test('a full editor type opens as it is', () async {
      final layout = shell.layout as DefaultLayoutController;
      await withAuthGrades(_grades, () async {
        final editor = await layout.openFileInEditorType(report, 'rich');
        expect(editor!.authorizationReadOnly.value, isFalse);
        expect(editor.capabilities.isReadOnly, isFalse);
      });
    });
  });

  group('the shell\'s own parts', () {
    Future<void> pump(WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(1600, 1400));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(scaffold());
      await tester.pumpAndSettle();
    }

    testWidgets('the menu bar and the status bar are there by default', (
      tester,
    ) async {
      await pump(tester);
      expect(find.byType(ForgeMenuBar), findsOneWidget);
      expect(find.byType(ForgeStatusBarWidget), findsOneWidget);
    });

    testWidgets('none removes a part, disabled leaves it inert', (
      tester,
    ) async {
      await withAuthGrades(
        const {
          'tom_forge_shell.chrome.menuBarPanel': TomAuthState.none,
          'tom_forge_shell.chrome.statusBarPanel': TomAuthState.disabled,
        },
        () async {
          await pump(tester);
          expect(find.byType(ForgeMenuBar), findsNothing);
          expect(
            find.ancestor(
              of: find.byType(ForgeStatusBarWidget),
              matching: find.byType(IgnorePointer),
            ),
            findsWidgets,
          );
        },
      );
    });

    testWidgets('a side panel of grade read narrows its views', (tester) async {
      await withAuthGrades(
        const {'tom_forge_shell.chrome.leftPanel': TomAuthState.read},
        () async {
          shell.applications.add(
            ForgeApplication(
              id: 'graded',
              title: 'Graded',
              layout: forgeContributedPanelLayout(shell.modules),
            ),
          );
          await pump(tester);
          expect(tester.takeException(), isNull);
          expect(find.text('Files body: read'), findsOneWidget);
        },
      );
    });

    testWidgets('a side panel of grade none is not shown', (tester) async {
      await withAuthGrades(
        const {'tom_forge_shell.chrome.leftPanel': TomAuthState.none},
        () async {
          shell.applications.add(
            ForgeApplication(
              id: 'graded',
              title: 'Graded',
              layout: forgeContributedPanelLayout(shell.modules),
            ),
          );
          await pump(tester);
          expect(tester.takeException(), isNull);
          expect(find.textContaining('Files body').hitTestable(), findsNothing);
        },
      );
    });

    testWidgets('the tool bar is there by default', (tester) async {
      await pump(tester);
      expect(find.byType(ForgeKitActionBar), findsOneWidget);
    });

    testWidgets('the tool bar of grade none is not built', (tester) async {
      await withAuthGrades(
        const {'tom_forge_shell.chrome.actionBarPanel': TomAuthState.none},
        () async {
          await pump(tester);
          expect(find.byType(ForgeKitActionBar), findsNothing);
        },
      );
    });

    testWidgets('read leaves the menu bar shown and inert', (tester) async {
      await withAuthGrades(
        const {'tom_forge_shell.chrome.menuBarPanel': TomAuthState.read},
        () async {
          await pump(tester);
          final bar = find.byType(ForgeMenuBar);
          expect(bar, findsOneWidget);
          await tester.tap(find.text('File').first, warnIfMissed: false);
          await tester.pumpAndSettle();
          expect(find.text('Save'), findsNothing);
        },
      );
    });
  });
}
