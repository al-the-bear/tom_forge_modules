
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_core_agentic/tom_core_agentic.dart';
import 'package:tom_file_system/tom_file_system.dart';
import 'package:tom_forge_agentic/tom_forge_agentic.dart';
import 'package:tom_forge_kit/tom_forge_kit.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

/// A [BridgeConnectionService] that returns a fixed `port → workspace` table
/// without opening sockets. The default table mirrors the spec's test
/// assumption: a single live server on 19900.
BridgeConnectionService _fakeService({
  Map<int, String> table = const {19900: 'tom_agent_container'},
}) {
  return BridgeConnectionService(
    scanner: ({required host, required minPort, required maxPort}) async =>
        table,
  );
}

/// An in-memory-ish store backed by a temp file, so persistence is exercised
/// without touching the developer's real sidecar.
/// A BridgeChoiceStore over a fresh in-memory workspace.
BridgeChoiceStore _tempStore() =>
    BridgeChoiceStore.resolveDefault(TomMemoryFileSystem());

/// The scope an application mounts the package under.
const _scope = 'tom_forge_agentic';

/// The module as an application makes it: in the package's scope.
AgentChatModule _module() => runInScopePath(
  _scope,
  () => AgentChatModule(
    fileSystem: TomMemoryFileSystem(),
    controller: AgentConnectionController(
      service: _fakeService(),
      store: _tempStore(),
    ),
  ),
);

void main() {
  group('AgentChatModule', () {
    test('exposes a chat view over its connection controller', () {
      final module = _module();

      expect(module.chatView, isNotNull);
      expect(module.views, contains(module.chatView));
      expect(module.displayName, 'Agent Chat');
    });

    test('exposes the queue (Col 2) and trail (Col 3) editors (§5, OE-9)', () {
      final module = _module();

      // The queue and trail are middle-panel editors, not stacked inside the
      // bottom chat view — they render their respective controllers.
      expect(module.queueEditor, isA<PromptQueueEditor>());
      expect(module.trailEditor, isA<PromptTrailEditor>());
      expect(module.queueEditor.controller, same(module.queueController));
      expect(module.trailEditor.controller, same(module.trailController));
      // Both are advertised as the module's editors so the shell can host them.
      expect(
        module.editors,
        containsAll(<ForgeEditor>[module.queueEditor, module.trailEditor]),
      );
    });
  });

  group('texts and grades', () {
    test('the view and the editors are named in the package\'s words', () {
      final module = _module();
      expect(module.chatView.title.value, 'Chat');
      expect(module.queueEditor.title.value, 'Prompt Queue');
      expect(module.trailEditor.title.value, 'Prompt Trail');
    });

    testWidgets('none hides the chat view, disabled shows an editor '
        'inactive, read shows an editor without input', (tester) async {
      await withAuthGrades(
        const {
          '$_scope.views.chatView': TomAuthState.none,
          '$_scope.editors.promptQueueEditor': TomAuthState.disabled,
          '$_scope.editors.promptTrailEditor': TomAuthState.read,
        },
        () async {
          final module = _module();
          Future<void> pump(Widget Function(BuildContext) build) =>
              tester.pumpWidget(
                MaterialApp(
                  home: Scaffold(body: Builder(builder: build)),
                ),
              );

          await pump((c) => forgeViewBody(c, module.chatView));
          expect(find.byType(SizedBox), findsWidgets);
          expect(find.byType(SingleChildScrollView), findsNothing);

          await pump(module.queueEditor.buildMain);
          expect(find.text(forgeNotPermittedTooltip()), findsOneWidget);
          expect(find.byType(PromptQueueView), findsNothing);

          await pump(module.trailEditor.buildMain);
          expect(find.byType(PromptTrailView), findsOneWidget);
          expect(
            tester
                .widget<IgnorePointer>(
                  find
                      .ancestor(
                        of: find.byType(PromptTrailView),
                        matching: find.byType(IgnorePointer),
                      )
                      .first,
                )
                .ignoring,
            isTrue,
          );
        },
      );
    });
  });
}
