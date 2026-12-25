// Quick open on a bare kit: a DefaultKitApi with no shell, the overlay
// contributed by its module, listing the kit's actions (also a module's not
// yet in the action registry) and finding a workspace file it opens through
// ForgeKitApi.openFile.

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_file_system/tom_file_system.dart';
import 'package:tom_forge_kit/tom_forge_kit.dart';
import 'package:tom_forge_quick_open/tom_forge_quick_open.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

/// An editor host that is no layout: it records what it is asked to open.
class _Host implements ForgeEditorHost {
  final opened = <Uri>[];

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
  Future<ForgeEditor?> openEditorFor(Uri uri, {Object? placement}) async {
    opened.add(uri);
    return null;
  }
}

/// A module with one action of its own, never put into the action registry.
class _ActionModule extends ForgeKitModule {
  _ActionModule(this.action);

  final ForgeAction action;

  @override
  String get displayName => 'Actions';

  @override
  void activate(ForgeKitApi api) {}

  @override
  void deactivate() {}

  @override
  List<ForgeEditor> get editors => const [];

  @override
  List<ForgeView> get views => const [];

  @override
  List<ForgeAction> get actions => [action];

  @override
  List<ForgeShortcutBinding> get shortcuts => const [];
}

ForgeAction _action(String id, String label, List<String> ran) => ForgeAction(
  id: id,
  label: label,
  execute: (_) async {
    ran.add(id);
    return null;
  },
  isEnabled: () => true,
  isVisible: () => true,
);

/// Hosts the search field the way an application does and shows the
/// contributed quick open below it.
class _Overlay extends StatefulWidget {
  const _Overlay({
    required this.api,
    required this.mode,
    this.chordCompletions = const [],
  });

  final ForgeKitApi api;
  final ForgeQuickOpenMode mode;
  final List<ForgeShortcutBinding> chordCompletions;

  @override
  State<_Overlay> createState() => _OverlayState();
}

class _OverlayState extends State<_Overlay> {
  final controller = TextEditingController();
  final focusNode = FocusNode();
  bool open = true;

  @override
  void dispose() {
    controller.dispose();
    focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final builder = forgeQuickOpenBuilderFor(
      forgeKitModulesOf(widget.api)!,
      widget.mode,
    );
    return Column(
      children: [
        TextField(controller: controller, focusNode: focusNode),
        if (open && builder != null)
          SizedBox(
            width: 400,
            height: 500,
            child: builder(
              null,
              ForgeQuickOpenRequest(
                api: widget.api,
                mode: widget.mode,
                chordCompletions: widget.chordCompletions,
                onDismiss: () => setState(() => open = false),
                searchController: controller,
                searchFocusNode: focusNode,
              ),
            ),
          ),
      ],
    );
  }
}

Future<void> _show(WidgetTester tester, Widget child) async {
  await tester.pumpWidget(MaterialApp(home: Scaffold(body: child)));
  await tester.pumpAndSettle();
}

/// The package's name: the scope its tests construct the module in.
const _package = 'tom_forge_quick_open';

/// The module, constructed in the package's scope.
ForgeQuickOpenModule _module() =>
    runInScopePath(_package, forgeQuickOpenModule);

void main() {
  late _Host host;
  late DefaultKitApi api;

  setUp(() {
    host = _Host();
    api = DefaultKitApi(
      editorHost: host,
      fileSystem: TomMemoryFileSystem(
        seed: {'/lib/alpha_widget.dart': 'void main() {}\n', '/README.md': '#'},
      ),
    );
  });

  tearDown(() => api.dispose());

  test('the module contributes quick open for every mode', () {
    for (final mode in ForgeQuickOpenMode.values) {
      expect(forgeQuickOpenBuilderFor(api.modules, mode), isNull);
    }
    api.registerModule(_module());
    for (final mode in ForgeQuickOpenMode.values) {
      expect(forgeQuickOpenBuilderFor(api.modules, mode), isNotNull);
    }
    expect(forgeKitModulesOf(api), same(api.modules));
  });

  testWidgets('lists the actions, a module\'s too, and runs the one picked', (
    tester,
  ) async {
    final ran = <String>[];
    api.actionRegistry.registerAction(
      _action('test.registered', 'Registered Thing', ran),
    );
    api
      ..registerModule(_module())
      ..registerModule(
        _ActionModule(_action('test.module', 'Module Thing', ran)),
      );

    await _show(tester, _Overlay(api: api, mode: ForgeQuickOpenMode.actions));
    expect(find.byType(ForgeQuickOpen), findsOneWidget);
    expect(find.text('Registered Thing'), findsOneWidget);
    expect(find.text('Module Thing'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'Module');
    // The search waits for the typing to pause.
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pumpAndSettle();
    expect(find.text('Registered Thing'), findsNothing);

    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.byType(ForgeQuickOpen), findsNothing);
    expect(ran, ['test.module']);
  });

  testWidgets('finds a workspace file and opens it through the kit', (
    tester,
  ) async {
    api.registerModule(_module());
    await _show(tester, _Overlay(api: api, mode: ForgeQuickOpenMode.all));

    await tester.enterText(find.byType(TextField), 'alpha');
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pumpAndSettle();
    expect(find.text('alpha_widget.dart'), findsOneWidget);
    expect(find.text('README.md'), findsNothing);

    await tester.tap(find.text('alpha_widget.dart'));
    await tester.pumpAndSettle();
    expect(find.byType(ForgeQuickOpen), findsNothing);
    expect(host.opened, [Uri.file('/lib/alpha_widget.dart')]);
  });

  group('UI authorization', () {
    ForgeAction graded(String name, List<String> ran) => ForgeAction(
      id: 'test.$name',
      label: 'Do $name',
      authId: 'actions.${name}Action',
      execute: (_) async {
        ran.add(name);
        return null;
      },
      isEnabled: () => true,
      isVisible: () => true,
    );
    const grades = {
      'actions.deleteAction': TomAuthState.none,
      'actions.exportAction': TomAuthState.disabled,
      'actions.printAction': TomAuthState.read,
    };

    setUp(() => forgeNotPermittedTooltipText = () => 'Not permitted');
    tearDown(() => forgeNotPermittedTooltipText = null);

    String tooltipOf(WidgetTester tester, String id) => tester
        .widget<Tooltip>(
          find
              .ancestor(
                of: find.byKey(ValueKey('forge.quickOpen.$id')),
                matching: find.byType(Tooltip),
              )
              .first,
        )
        .message!;

    testWidgets('the command mode leaves out none, greys disabled and read '
        'under the tooltip, and runs full', (tester) async {
      final ran = <String>[];
      for (final name in ['save', 'delete', 'export', 'print']) {
        api.actionRegistry.registerAction(graded(name, ran));
      }
      api.registerModule(_module());
      await withAuthGrades(grades, () async {
        await _show(
          tester,
          _Overlay(api: api, mode: ForgeQuickOpenMode.actions),
        );
        expect(find.text('Do save'), findsOneWidget);
        expect(find.text('Do delete'), findsNothing);
        for (final id in ['test.export', 'test.print']) {
          expect(
            tester
                .widget<InkWell>(find.byKey(ValueKey('forge.quickOpen.$id')))
                .onTap,
            isNull,
            reason: id,
          );
          expect(tooltipOf(tester, id), 'Not permitted', reason: id);
        }
        await tester.tap(find.text('Do export'), warnIfMissed: false);
        await tester.pumpAndSettle();
        expect(find.byType(ForgeQuickOpen), findsOneWidget);
        await tester.tap(find.text('Do save'));
        await tester.pumpAndSettle();
      });
      expect(ran, ['save']);
    });

    testWidgets('a shortcut hint (a chord completion) follows its action: '
        'not listed for none, greyed out for disabled', (tester) async {
      final ran = <String>[];
      ForgeShortcutBinding chord(String name, LogicalKeyboardKey second) {
        final action = graded(name, ran);
        api.actionRegistry.registerAction(action);
        const first = ForgeShortcutKey(
          key: LogicalKeyboardKey.keyK,
          primaryModifier: true,
        );
        return ForgeShortcutBinding(
          action: action,
          key: first,
          chord: ForgeChordKey(
            firstKey: first,
            secondKey: ForgeShortcutKey(key: second),
          ),
        );
      }

      api.registerModule(_module());
      final completions = [
        chord('save', LogicalKeyboardKey.keyS),
        chord('delete', LogicalKeyboardKey.keyD),
        chord('export', LogicalKeyboardKey.keyE),
      ];
      await withAuthGrades(grades, () async {
        await _show(
          tester,
          _Overlay(
            api: api,
            mode: ForgeQuickOpenMode.chord,
            chordCompletions: completions,
          ),
        );
        expect(find.text('Do save'), findsOneWidget);
        expect(find.text('Do delete'), findsNothing);
        expect(tooltipOf(tester, 'test.export'), 'Not permitted');
        expect(
          tester
              .widget<InkWell>(
                find.byKey(const ValueKey('forge.quickOpen.test.export')),
              )
              .onTap,
          isNull,
        );
      });
      expect(ran, isEmpty);
    });
  });

  testWidgets('mounted by a host under a nested scope: its texts there', (
    tester,
  ) async {
    installTexts(PackageTexts.load(_package).mountedAt('workbench.qo'));
    final module = runInScopePath('workbench.qo', forgeQuickOpenModule);
    api.registerModule(module);
    expect(module.displayName, 'Quick Open');
    await _show(tester, _Overlay(api: api, mode: ForgeQuickOpenMode.all));
    await tester.enterText(find.byType(TextField), 'zzz-nothing-here');
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pumpAndSettle();
    expect(
      find.text('No matching editors, files, actions, or settings'),
      findsOneWidget,
    );
  });

  testWidgets('the option toggles graded under its scope: match case none, '
      'whole word disabled, regex read', (tester) async {
    api.registerModule(_module());
    forgeNotPermittedTooltipText = () => 'Not permitted';
    addTearDown(() => forgeNotPermittedTooltipText = null);
    await withAuthGrades(
      const {
        '$_package.options.matchCaseIconButton': TomAuthState.none,
        '$_package.options.matchWordIconButton': TomAuthState.disabled,
        '$_package.options.useRegexIconButton': TomAuthState.read,
      },
      () async {
        await _show(tester, _Overlay(api: api, mode: ForgeQuickOpenMode.all));
        expect(find.text('Aa'), findsNothing);
        expect(find.text('ab'), findsOneWidget);
        expect(find.text('.*'), findsOneWidget);
        expect(find.byTooltip('Not permitted'), findsNWidgets(2));
      },
    );
  });
}
