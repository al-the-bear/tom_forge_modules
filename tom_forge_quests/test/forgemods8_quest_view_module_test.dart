/// The quest view module (forgemods8): it contributes the quest view of
/// `tom_forge_quest_view` with its placement hint, constructs it in that
/// package's scope beside its own, and finds the quest under the workspace.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:tom_file_system/tom_file_system.dart';
import 'package:tom_forge_kit/tom_forge_kit.dart';
import 'package:tom_forge_quests/tom_forge_quests.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

const _ws = '/w';

/// A kit state that knows the workspace folder.
class _State extends DefaultKitState implements ForgeWorkspaceRoot {
  @override
  String get workspaceRootPath => _ws;
}

/// An editor host that is no layout.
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

void main() {
  test('FMODS8-M1: the module contributes the view with its placement, '
      'constructed in tom_forge_quest_view\'s scope beside its own', () {
    final api = DefaultKitApi(
      editorHost: _Host(),
      fileSystem: TomMemoryFileSystem(
        seed: const {'$_ws/_ai/quests/demo/overview.demo.md': '# Demo\n'},
      ),
      state: _State(),
    );
    final module = runInScopePath(
      'tom_forge_quests',
      () => ForgeQuestViewModule(quest: 'demo', pollInterval: Duration.zero),
    );
    api.registerModule(module);

    final contributed = forgeContributedViews(api.modules).single;
    expect(contributed.hint, same(forgeQuestViewPlacement));
    expect(contributed.hint!.role, ForgeViewRole.messages);
    final view =
        forgeContributedViewById(api.modules, forgeQuestViewId)!
            as ForgeQuestView;
    expect(view, same(module.view));
    // The quest folder is a host path (`\w\_ai\quests\demo` on Windows).
    expect(view.quest, p.normalize(p.join(_ws, '_ai', 'quests', 'demo')));
    expect(view.textScope.path, forgeQuestViewScope);
    expect(module.textScope.path, 'tom_forge_quests');
    // The view's own text is read in its package's scope, the module's in
    // this package's.
    expect(view.title.value, 'Quest: demo');
    expect(module.displayName, 'Quest view');
  });

  test('FMODS8-M2: mounted under a parent scope, the view goes beside the '
      'module, under the same parent', () {
    final api = DefaultKitApi(
      editorHost: _Host(),
      fileSystem: TomMemoryFileSystem(),
      state: _State(),
    );
    final module = runInScopePath(
      'workbench.tom_forge_quests',
      () => ForgeQuestViewModule(questFolder: '/q/demo'),
    );
    api.registerModule(module);
    expect(module.view!.textScope.path, 'workbench.$forgeQuestViewScope');
  });
}
