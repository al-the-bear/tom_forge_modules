/// 06_woneb7: a todo file's findings reach the Problems list (D4 §2.11) —
/// the validator reports each with the id and title of the todo it is about.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:tom_file_editors/tom_file_editors.dart' show TomSchemaCache;
import 'package:tom_todo_model/tom_todo_model.dart';
import 'package:tom_todo_ui/tom_todo_ui.dart';
import 'package:tom_webwork_ui/tom_webwork_ui.dart' show WebworkTodoFileProblem;
import 'package:tom_webwork_workspace/tom_webwork_workspace.dart';

const _file = '''
todos:
  - id: t1
    title: Water the roses
    status: not-started
  - id: t1
    title: Plant the beds
    status: not-started
''';

void main() {
  test('TP1: each finding with its todo, reported under the file', () async {
    final reported = <(String, List<WebworkTodoFileProblem>)>[];
    final validator = WebworkReportingTodoFileValidator(
      base: TomTodoFileValidator(
        schemas: TomSchemaCache(read: (_) async => null),
      ),
      report: (path, findings) => reported.add((path, findings)),
    );
    final validation = await validator.validate(
      TomTodoFile.parse(_file),
      '/work/todos.todo.yaml',
    );
    expect(validation.issues, isNotEmpty);
    final (path, findings) = reported.single;
    expect(path, '/work/todos.todo.yaml');
    expect(findings, hasLength(validation.issues.length));
    final duplicate = findings.firstWhere((f) => f.todoId == 't1');
    expect(duplicate.title, 'Plant the beds');
  });
}
