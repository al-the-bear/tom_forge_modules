// The example's two paths of the resource guidelines (buildkit.yaml):
// the same package under two scopes, one of them nested (SW-S1), and an
// authorization policy restricting a viewer (SW-P1); SW-G1 grades the
// example's own element one by one (the workspace guideline
// ui_authorization.md section 8).
import 'dart:io';

import 'package:material_ui/material_ui.dart' show Tooltip, ValueKey;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_file_system/tom_file_system.dart';
import 'package:tom_forge_kit/tom_forge_kit.dart';
import 'package:tom_forge_single_window_example/main.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart'
    show withAuthGrades;

import 'support/kit_steps.dart';

/// The example's assets read from the package folder, as the app's bundle
/// would answer them.
class _PackageAssets extends CachingAssetBundle {
  @override
  Future<ByteData> load(String key) async =>
      ByteData.sublistView(Uint8List.fromList(File(key).readAsBytesSync()));
}

const _savePath = 'tom_forge_single_window_example.actions.saveAction';

void main() {
  tearDown(TomAuthorization.reset);

  final sample = Uri.file('/work/$sampleFileName');
  final other = Uri.file('/work/other.yaml');

  KitYamlTool compose({Uri? sampleUri}) => KitYamlTool.compose(
    fileSystem: TomMemoryFileSystem(
      seed: {sample.path: sampleFileContent, other.path: 'a: 1\n'},
    ),
    stateStore: ForgeMemoryStateStore(),
    sampleUri: sampleUri,
  );

  testWidgets('SW-S1: the YAML editor under its package\'s name and again '
      'under a nested scope reads its texts in each', (tester) async {
    await prepareSurface(tester);
    final tool = compose(sampleUri: sample);
    addTearDown(tool.dispose);
    expect(tool.yamlType.textScope.path, kitYamlEditorScope);
    expect(tool.sampleType.textScope.path, 'sample.tom_forge_yaml_editor');
    // The package's own title, and the override the example lays over the
    // nested copy.
    expect(tool.yamlType.labelText, 'YAML Editor');
    expect(tool.sampleType.labelText, 'Sample YAML Editor');

    await tester.pumpWidget(KitYamlApp(tool: tool));
    await openInWindow(tester, tool, sample);
    expect(
      find.text('Sample YAML Editor \u2014 ${sample.toFilePath()}'),
      findsOneWidget,
    );
    await openInWindow(tester, tool, other);
    expect(
      find.text('YAML Editor \u2014 ${other.toFilePath()}'),
      findsOneWidget,
    );
  });

  group('SW-P1: the example\'s policy', () {
    Future<KitYamlTool> start(WidgetTester tester, List<String> args) async {
      await prepareSurface(tester);
      await tester.runAsync(
        () => forgeInstallAuthorization(
          kitExampleAuthorization,
          bundle: _PackageAssets(),
          principal: KitLaunch.parse(args).principal,
        ),
      );
      final tool = compose();
      addTearDown(tool.dispose);
      await tester.pumpWidget(KitYamlApp(tool: tool));
      await openInWindow(tester, tool, other);
      return tool;
    }

    Tooltip saveTooltip(WidgetTester tester) => tester.widget<Tooltip>(
      find.descendant(
        of: find.byKey(const ValueKey('forge.actionBar.$kitSaveActionId')),
        matching: find.byType(Tooltip),
      ),
    );

    testWidgets('a viewer sees Save greyed out with the not-permitted '
        'tooltip and cannot run it', (tester) async {
      final tool = await start(tester, ['--role=viewer']);
      final state = ForgeActionState.of(tool.api, kitSaveActionId)!;
      expect(state.auth, TomAuthState.read);
      expect(state.visible, isTrue);
      expect(state.enabled, isFalse);
      expect(saveTooltip(tester).message, 'You are not permitted to do this.');
      // Undo is tagged nothing the policy names: the package default.
      expect(
        ForgeActionState.of(tool.api, kitHistoryActionIds.first)!.auth,
        TomAuthState.full,
      );
    });

    testWidgets('without a role Save has its package default', (tester) async {
      final tool = await start(tester, const []);
      final state = ForgeActionState.of(tool.api, kitSaveActionId)!;
      expect(state.auth, TomAuthState.full);
      expect(saveTooltip(tester).message, isNot(contains('not permitted')));
    });
  });

  group('SW-G1: the Save action graded', () {
    Future<ForgeActionState> stateUnder(
      WidgetTester tester,
      TomAuthState grade,
    ) async {
      await prepareSurface(tester);
      final tool = compose();
      addTearDown(tool.dispose);
      return withAuthGrades({_savePath: grade}, () async {
        await tester.pumpWidget(KitYamlApp(tool: tool));
        await tester.pump();
        return ForgeActionState.of(tool.api, kitSaveActionId)!;
      });
    }

    final toolbarSave = find.byKey(
      const ValueKey('forge.actionBar.$kitSaveActionId'),
    );

    testWidgets('none: Save is not shown', (tester) async {
      final state = await stateUnder(tester, TomAuthState.none);
      expect(state.visible, isFalse);
      expect(toolbarSave, findsNothing);
    });

    testWidgets('disabled: Save is shown and cannot run', (tester) async {
      final state = await stateUnder(tester, TomAuthState.disabled);
      expect(state.visible, isTrue);
      expect(state.notPermitted, isTrue);
      expect(toolbarSave, findsOneWidget);
    });

    testWidgets('read: Save is shown and cannot run', (tester) async {
      final state = await stateUnder(tester, TomAuthState.read);
      expect(state.notPermitted, isTrue);
      expect(toolbarSave, findsOneWidget);
    });
  });
}
