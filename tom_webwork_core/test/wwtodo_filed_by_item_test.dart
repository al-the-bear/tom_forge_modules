/// webwork wwtodo_alph — a todo the Tom AI extension filed from a queue item
/// carries `filed_by.item`; tom_todo_model 7.2.0 refused the key
/// (`Unknown todo filed_by field: "item"`), and every Webwork package now
/// resolves a model that reads it (7.4.0 and up).
library;

import 'package:test/test.dart';
import 'package:tom_todo_model/tom_todo_model.dart';

const _file = '''
todos:
  - id: wwtodo1_alph-filed-from-a-queue-item
    title: Filed from a queue item
    status: not-started
    filed_by:
      quest: webwork
      run: default
      session: default
      item: q-1734340000000-abc
      at: 2026-12-16T07:21+01:00
''';

void main() {
  test('WWTODO-1: a todo file whose filed_by names the queue item reads, '
      'and writes the item back unchanged', () {
    final file = TomTodoFile.parse(_file);
    final item = file.entries.single.item!;
    expect(item.workflow?.filedBy?.item, 'q-1734340000000-abc');
    expect((item.toMap()['filed_by']! as Map)['item'], 'q-1734340000000-abc');
  });
}
