// UI authorization of the kit's actions (the workspace guideline
// ui_authorization.md, Forge's page beside it): an action's grade read
// under its module's scope, what the models list, what executeAction
// refuses, and the rebuild on TomAuthorization.refresh().
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_file_system/tom_file_system.dart';
import 'package:tom_forge_core/tom_forge_core.dart'
    show ForgeContextMenuContribution, ForgeContextTarget;
import 'package:tom_forge_kit/tom_forge_kit.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

class _NoHost implements ForgeEditorHost {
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

/// A module with the actions save, delete, export and a plain one.
class _Module extends ForgeKitModule {
  _Module(this.runs);

  final List<String> runs;

  ForgeAction _action(String name, {ForgeMenuLocation? menu}) => ForgeAction(
    id: 'm.$name',
    title: ForgeText.id('actions.${name}Action.label'),
    menu: menu ?? ForgeMenuLocation.file,
    showInContextMenu: true,
    execute: (_) async {
      runs.add('m.$name');
      return null;
    },
    isEnabled: () => true,
    isVisible: () => true,
  );

  @override
  String get displayName => 'Graded';
  @override
  void activate(ForgeKitApi api) {}
  @override
  void deactivate() {}
  @override
  List<ForgeEditor> get editors => const [];
  @override
  List<ForgeView> get views => const [];
  @override
  List<ForgeAction> get actions => [
    _action('save'),
    _action('delete'),
    _action('export'),
    _action('print'),
    ForgeAction(
      id: 'm.plain',
      label: 'Plain',
      menu: ForgeMenuLocation.file,
      execute: (_) async {
        runs.add('m.plain');
        return null;
      },
      isEnabled: () => true,
      isVisible: () => true,
    ),
  ];
  @override
  List<ForgeShortcutBinding> get shortcuts => const [];
  @override
  List<ForgeContextMenuContribution> get contextMenus => const [
    ForgeContextMenuContribution(targetKind: 'file', actionId: 'm.save'),
    ForgeContextMenuContribution(targetKind: 'file', actionId: 'm.delete'),
    ForgeContextMenuContribution(targetKind: 'file', actionId: 'm.export'),
  ];
}

/// The grades of the tests: delete hidden, export disabled, print
/// read-only, everything else full.
const _grades = {
  'files.actions.deleteAction': TomAuthState.none,
  'files.actions.exportAction': TomAuthState.disabled,
  'files.actions.printAction': TomAuthState.read,
};

void main() {
  late DefaultKitApi api;
  late List<String> runs;
  late _Module module;

  setUp(() {
    runs = [];
    api = DefaultKitApi(
      editorHost: _NoHost(),
      fileSystem: TomMemoryFileSystem(),
      stateStore: ForgeMemoryStateStore(),
    );
    // The application mounts the module's package under `files`.
    module = runInScopePath('files', () => _Module(runs));
    for (final action in forgeModuleActions(module)) {
      api.actionRegistry.registerAction(action);
    }
    api.modules.register(module);
  });
  tearDown(() {
    kForgeActionAuthDebug = false;
    forgeActionAuthTrailSink = (line) => debugPrint(line);
    forgeNotPermittedTooltipText = null;
    clearTexts();
  });

  ForgeAction action(String name) => api.actionRegistry.getAction('m.$name')!;

  group('ForgeTextScope.auth', () {
    test('asks Tom Core for the id under the scope', () {
      final files = runInScopePath('files', () => ForgeTextScope());
      withAuthGrades(_grades, () {
        expect(files.auth('actions.deleteAction'), TomAuthState.none);
        expect(files.auth('actions.saveAction'), TomAuthState.full);
        expect(
          ForgeTextScope.root.auth('files.actions.exportAction'),
          TomAuthState.disabled,
        );
        expect(
          ForgeTextScope.root.auth('actions.deleteAction'),
          TomAuthState.full,
          reason: 'another scope, another path',
        );
      });
    });

    testWidgets('ForgeTextScopeWidget.of(context).auth reads the scope above', (
      tester,
    ) async {
      final files = runInScopePath('files', () => ForgeTextScope());
      late TomAuthState seen;
      await withAuthGrades(_grades, () async {
        await tester.pumpWidget(
          ForgeTextScopeWidget(
            textScope: files,
            child: Builder(
              builder: (context) {
                seen = ForgeTextScopeWidget.of(context)
                    .auth('actions.printAction');
                return const SizedBox();
              },
            ),
          ),
        );
      });
      expect(seen, TomAuthState.read);
    });
  });

  group('forgeActionAuth', () {
    test('reads the title\'s element under the module\'s scope', () {
      withAuthGrades(_grades, () {
        expect(forgeActionAuth(action('save')), TomAuthState.full);
        expect(forgeActionAuth(action('delete')), TomAuthState.none);
        expect(forgeActionAuth(action('export')), TomAuthState.disabled);
        expect(forgeActionAuth(action('print')), TomAuthState.read);
      });
    });

    test('an action without a path is full whatever the policy', () {
      withAuthGrades(const {'*': TomAuthState.none}, () {
        expect(action('plain').authPath, isNull);
        expect(forgeActionAuth(action('plain')), TomAuthState.full);
        expect(forgeActionAuth(action('save')), TomAuthState.none);
      });
    });

    test('an authId is graded under the module\'s scope too', () {
      final bound = ForgeAction(
        id: 'x',
        label: 'X',
        authId: 'actions.deleteAction',
        execute: (_) async => null,
        isEnabled: () => true,
        isVisible: () => true,
      ).withTextResolver(module.textScope);
      withAuthGrades(_grades, () {
        expect(forgeActionAuth(bound), TomAuthState.none);
      });
    });

    test('a library\'s title is graded at the root, under the library\'s '
        'name, whatever scope the action is bound to', () {
      final bound = ForgeAction(
        id: 'y',
        title: const ForgeText.library('files', 'actions.exportAction.label'),
        execute: (_) async => null,
        isEnabled: () => true,
        isVisible: () => true,
      ).withTextResolver(module.textScope);
      withAuthGrades(_grades, () {
        expect(bound.authPath, 'files.actions.exportAction');
        expect(forgeActionAuth(bound), TomAuthState.disabled);
      });
    });

    test('listed and permitted follow the grade', () {
      withAuthGrades(_grades, () {
        expect(forgeActionListed(action('delete')), isFalse);
        expect(forgeActionListed(action('export')), isTrue);
        expect(forgeActionPermitted(action('export')), isFalse);
        expect(forgeActionPermitted(action('print')), isFalse);
        expect(forgeActionPermitted(action('save')), isTrue);
      });
    });
  });

  group('the models', () {
    test('ForgeActionState carries the grade: none is not visible, disabled '
        'and read are visible, not enabled and not permitted', () {
      withAuthGrades(_grades, () {
        final save = ForgeActionState.of(api, 'm.save')!;
        expect(
          (save.visible, save.enabled, save.notPermitted),
          (true, true, false),
        );
        final delete = ForgeActionState.of(api, 'm.delete')!;
        expect(
          (delete.visible, delete.enabled, delete.notPermitted),
          (false, false, false),
        );
        for (final name in ['export', 'print']) {
          final state = ForgeActionState.of(api, 'm.$name')!;
          expect(
            (state.visible, state.enabled, state.notPermitted),
            (true, false, true),
            reason: name,
          );
        }
        expect(
          ForgeActionState.of(api, 'm.export')!.auth,
          TomAuthState.disabled,
        );
      });
    });

    test('the menu and the command list leave out none and keep the rest', () {
      withAuthGrades(_grades, () {
        final menu = ForgeMenuModel.of(api, ForgeMenuLocation.file);
        expect(
          [
            for (final entry in menu.entries)
              if (entry is ForgeMenuActionEntry) entry.action.id,
          ],
          ['m.save', 'm.export', 'm.print', 'm.plain'],
        );
        final commands = ForgeCommandListModel.of(api).commands;
        expect(commands.map((c) => c.id), isNot(contains('m.delete')));
        expect(
          commands.firstWhere((c) => c.id == 'm.export').notPermitted,
          isTrue,
        );
      });
    });

    test('the action bar leaves out none', () {
      withAuthGrades(_grades, () {
        const model = ForgeActionBarModel(
          sections: [
            ForgeActionBarSection(
              id: 'file',
              actionIds: ['m.save', 'm.delete', 'm.export'],
            ),
          ],
        );
        expect(model.resolve(api).single.$2.map((s) => s.id), [
          'm.save',
          'm.export',
        ]);
      });
    });

    test('a context menu lists a not-permitted action disabled, with the '
        'not-permitted tooltip as its reason, and leaves out none', () {
      forgeNotPermittedTooltipText = () => 'Not permitted';
      withAuthGrades(_grades, () {
        final entries = api.contextMenus.entriesFor(
          const ForgeContextTarget(kind: 'file'),
        );
        expect(entries.map((e) => e.id), ['m.save', 'm.export']);
        expect(entries.first.enabled, isTrue);
        expect(entries.last.enabled, isFalse);
        expect(entries.last.unavailableReason, 'Not permitted');
        expect(api.getContextActionsFor('any').map((a) => a.id), ['m.save']);
      });
    });

    test('the not-permitted tooltip is read under the root scope unless a '
        'host words it', () {
      installTexts({
        'actions': {
          'notPermittedTooltip': {'tooltip': 'No, sorry'},
        },
      });
      expect(forgeNotPermittedTooltip(), 'No, sorry');
      clearTexts();
      expect(forgeNotPermittedTooltip(), forgeNotPermittedTooltipId);
      forgeNotPermittedTooltipText = () => 'Shell wording';
      expect(forgeNotPermittedTooltip(), 'Shell wording');
    });
  });

  group('dispatch', () {
    test('executeAction runs a full action and refuses none, disabled and '
        'read, writing the refusal to the trail and nothing to the user', () {
      final trail = <String>[];
      kForgeActionAuthDebug = true;
      forgeActionAuthTrailSink = trail.add;
      withAuthGrades(_grades, () {
        expect(api.executeAction('m.save'), isTrue);
        expect(api.executeAction('m.delete'), isFalse);
        expect(api.executeAction('m.export'), isFalse);
        expect(api.executeAction('m.print'), isFalse);
        expect(api.executeAction('m.plain'), isTrue);
        expect(api.isActionEnabled('m.save'), isTrue);
        expect(api.isActionEnabled('m.export'), isFalse);
      });
      expect(runs, ['m.save', 'm.plain']);
      expect(trail, [
        '[FA] refused m.delete at executeAction: actions.deleteAction is none',
        '[FA] refused m.export at executeAction: actions.exportAction is '
            'disabled',
        '[FA] refused m.print at executeAction: actions.printAction is read',
      ]);
    });

    test('the trail is silent unless switched on', () {
      final trail = <String>[];
      forgeActionAuthTrailSink = trail.add;
      withAuthGrades(_grades, () {
        expect(api.executeAction('m.delete'), isFalse);
      });
      expect(trail, isEmpty);
    });

    test('a context menu entry and a header action refuse when they run', () {
      // Listed while permitted, run after the grade changed: a stale menu.
      final entry = api.contextMenus
          .entriesFor(const ForgeContextTarget(kind: 'file'))
          .firstWhere((e) => e.id == 'm.export');
      withAuthGrades(_grades, () {
        entry.run();
        forgeRunHeaderAction(action('print'));
        forgeRunHeaderAction(action('save'));
      });
      expect(runs, ['m.save']);
    });
  });

  testWidgets('grades are read during build: TomAuthorization.refresh() '
      'rebuilds a ForgeAuthorizationBuilder', (tester) async {
    var grades = <String, TomAuthState>{};
    final before = TomAuthorization.adapter;
    TomAuthorization.adapter = _MapAdapter(() => grades);
    addTearDown(() => TomAuthorization.adapter = before);
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: ForgeAuthorizationBuilder(
          builder: (_) => Text(forgeActionAuth(action('save')).name),
        ),
      ),
    );
    expect(find.text('full'), findsOneWidget);

    grades = {'files.actions.saveAction': TomAuthState.read};
    await tester.pump();
    expect(find.text('full'), findsOneWidget, reason: 'nothing announced');
    TomAuthorization.refresh();
    await tester.pump();
    expect(find.text('read'), findsOneWidget);
  });
}

class _MapAdapter extends GradesAuthorizationAdapter {
  _MapAdapter(this._read) : super(const {});

  final Map<String, TomAuthState> Function() _read;

  @override
  TomAuthState resolveAuth(String resourceKeyPath) =>
      _read()[resourceKeyPath] ?? TomAuthState.full;
}
