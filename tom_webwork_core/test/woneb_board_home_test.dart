/// The BOARD-HOME seam: the board lives in `tom_board`, its widget in
/// `tom_board_ui`, and no Webwork library declares them again (webwork
/// 04e_woneb2).
///
/// Exercised against the real tree, where it holds, and against synthetic
/// trees built to cross it, including the anti-vacuity branch.
library;

import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';
import 'package:tom_build_base/seams.dart';

import '../tool/package_seams.dart';

void main() {
  final webworkRoot = resolveWebworkRoot(Directory.current.path);
  final workspaceRoot = resolveWorkspaceRoot(webworkRoot);
  final scratch = Directory(p.join(workspaceRoot, 'ztmp', 'board_home'));
  var counter = 0;

  String fixture(Map<String, String> files) {
    final root = p.join(scratch.path, 'seam${counter++}');
    final dir = Directory(root);
    if (dir.existsSync()) dir.deleteSync(recursive: true);
    for (final entry in files.entries) {
      final file = File(p.join(root, entry.key));
      file.parent.createSync(recursive: true);
      file.writeAsStringSync(entry.value);
    }
    addTearDown(() {
      if (dir.existsSync()) dir.deleteSync(recursive: true);
    });
    return root;
  }

  const model = 'tom_ai/modules/tom_board/lib/src/board.dart';
  const widget = 'tom_ai/modules/tom_board_ui/lib/src/board_view.dart';
  const modelSource =
      'class Board {}\n'
      'class BoardProjection {}\n'
      'abstract final class BoardDrop {}\n'
      'Object? boardSortValue(Object card, Object key) => null;\n';
  const widgetSource =
      'class TomBoardView {}\n'
      'Future<void> showTomBoardConditionEditor(Object context) async {}\n';

  group('BOARD-HOME', () {
    test('BOARDHOME-1: the real tree holds, and the names are read from both '
        'homes', () {
      expect(auditBoardHome(webworkRoot, workspaceRoot), isEmpty);
      final names = boardNames(workspaceRoot);
      expect(
        names.types,
        containsAll([
          'Board',
          'BoardAnchor',
          'BoardProjection',
          'TomBoardView',
        ]),
      );
      expect(names.functions, contains('showTomBoardConditionEditor'));
    });

    test('BOARDHOME-2: a copy — bare, Webwork in front, Webwork in place of '
        'Tom, a retired name — and a function copy are reported', () {
      final root = fixture({
        model: modelSource,
        widget: widgetSource,
        'app_webwork/tom_webwork_core/pubspec.yaml': 'name: tom_webwork_core\n',
        'app_webwork/tom_webwork_core/lib/src/a.dart':
            'class WebworkBoardProjection {}\n'
            'class WebworkCardAnchor {}\n'
            'Object? webworkTodoProperty(Object t, String k) => null;\n',
        'app_webwork/tom_webwork_todos/pubspec.yaml':
            'name: tom_webwork_todos\n',
        'app_webwork/tom_webwork_todos/lib/b.dart':
            'class WebworkBoardView {}\n'
            'Future<void> showWebworkBoardConditionEditor(Object c) async {}\n',
        'app_webwork/tom_webwork_ui/pubspec.yaml': 'name: tom_webwork_ui\n',
        'app_webwork/tom_webwork_ui/lib/c.dart': 'class BoardDrop {}\n',
      });
      final found = auditBoardHome(p.join(root, 'app_webwork'), root);
      expect(found.map((v) => v.seam).toSet(), {'BOARD-HOME'});
      final text = found.map((v) => v.message).join('\n');
      for (final name in [
        'WebworkBoardProjection',
        'WebworkCardAnchor',
        'webworkTodoProperty',
        'WebworkBoardView',
        'showWebworkBoardConditionEditor',
        'BoardDrop',
      ]) {
        expect(text, contains('declares $name;'));
      }
      expect(found, hasLength(6));
    });

    test('BOARDHOME-3: naming the board, and a host built on the shared one, '
        'are the design', () {
      final root = fixture({
        model: modelSource,
        widget: widgetSource,
        'app_webwork/tom_webwork_core/pubspec.yaml': 'name: tom_webwork_core\n',
        'app_webwork/tom_webwork_core/lib/src/a.dart':
            'class WebworkBoardCodec { Board read() => Board(); }\n'
            'Object? webworkBoardSortValue(Object c, Object k) {\n'
            '  return boardSortValue(c, k);\n'
            '}\n',
        'app_webwork/tom_webwork_todos/pubspec.yaml':
            'name: tom_webwork_todos\n',
        'app_webwork/tom_webwork_todos/lib/b.dart':
            'class WebworkBoardView {\n'
            '  Object build() => TomBoardView();\n'
            '}\n',
      });
      expect(auditBoardHome(p.join(root, 'app_webwork'), root), isEmpty);
    });

    test('BOARDHOME-4: a tree whose homes declare no board fails rather than '
        'passing empty', () {
      final root = fixture({
        'tom_ai/modules/tom_board/lib/src/x.dart': 'class Unrelated {}\n',
        'app_webwork/tom_webwork_core/pubspec.yaml': 'name: tom_webwork_core\n',
        'app_webwork/tom_webwork_core/lib/a.dart': 'class A {}\n',
      });
      expect(
        auditBoardHome(p.join(root, 'app_webwork'), root).single.message,
        contains('prove nothing'),
      );
    });
  });
}
