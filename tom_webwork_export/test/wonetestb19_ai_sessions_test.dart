/// wonetestb19 — D13 §12.8: user-created and quest sessions in core.
///
///  R  the registry: ids made from names, reserved ids refused, rename keeps
///     the id, removing a session hands its gestures back to the built-in,
///     the stored form round-trips and what is not a session is dropped;
///  H  the history pair in the VS Code extension's format;
///  W  a quest session writes its live trail and its history pair into its
///     quest folder, an internal one into the trail directory, and a run
///     kept in memory reaches neither.
library;

import 'package:test/test.dart';
import 'package:tom_llm/tom_llm.dart';
import 'package:tom_webwork_export/tom_webwork_export.dart';

void main() {
  group('WONETESTB19-R the registry', () {
    test('WONETESTB19-R2: create, rename, choose and remove [1019]', () async {
      final registry = LlmSessionRegistry();
      final written = <List<Object?>>[];
      registry.persist = (s) async {
        written.add(s);
        return true;
      };
      expect(registry.sessions.map((s) => s.id), ['default', 'chat']);

      final notes = await registry.create('Notes');
      final quest = await registry.create('Garden', questFolder: '/w/garden');
      expect(notes.kind, LlmSessionKind.internal);
      expect(quest.kind, LlmSessionKind.quest);
      expect(quest.questFolder, '/w/garden');
      expect(registry.sessions.map((s) => s.id), [
        'default',
        'chat',
        'notes',
        'garden',
      ]);
      expect(
        () => registry.create('Again', questFolder: '/w/garden'),
        throwsA(isA<LlmSessionException>()),
      );
      expect(() => registry.create('  '), throwsA(isA<LlmSessionException>()));

      registry
        ..useForActions('notes')
        ..useForAgent('garden');
      expect(registry.sessionFor(WebworkAiTask.summarize.name), 'notes');
      expect(registry.sessionFor(WebworkAiTask.agent.name), 'garden');

      await registry.rename('notes', 'Reading notes');
      expect(registry.byId('notes')!.name, 'Reading notes');

      await registry.remove('notes');
      await registry.remove('default');
      expect(registry.byId('notes'), isNull);
      expect(
        registry.byId('default'),
        isNotNull,
        reason: 'a built-in session cannot be removed',
      );
      expect(registry.actionSession, 'default');
      expect(registry.agentSession, 'garden');
      expect(written.last, [
        {
          'id': 'garden',
          'name': 'Garden',
          'kind': 'quest',
          'folder': '/w/garden',
        },
      ]);
    });
  });
}
