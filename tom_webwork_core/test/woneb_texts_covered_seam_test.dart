/// 05d_woneb1 — TEXTS-COVERED: every Webwork package proves its texts and
/// declarations with the two coverage tests, or is listed with the todo that
/// writes them; the list only shrinks.
library;

import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';
import 'package:tom_test_support/roots.dart';

import '../tool/package_seams.dart';

void main() {
  late Directory scratch;
  var counter = 0;

  setUp(() {
    scratch = Directory(
      p.join(tomWorkspaceZtmp().path, 'woneb_texts_covered_${counter++}'),
    )..createSync(recursive: true);
  });
  tearDown(() => scratch.deleteSync(recursive: true));

  void package(String name, {bool tests = false}) {
    File(p.join(scratch.path, name, 'pubspec.yaml'))
      ..createSync(recursive: true)
      ..writeAsStringSync('name: $name\n');
    if (!tests) return;
    for (final test in textsCoverageTests) {
      File(p.join(scratch.path, name, test))
        ..createSync(recursive: true)
        ..writeAsStringSync('void main() {}\n');
    }
  }

  List<String> about(String name) => [
    for (final v in auditTextsCovered(scratch.path))
      if (v.message.contains(name)) v.message,
  ];

  test('WTEXTSCOV-1: a package with both tests passes', () {
    package('tom_webwork_newer', tests: true);
    expect(about('tom_webwork_newer'), isEmpty);
  });

  test('WTEXTSCOV-2: a package without them, and not listed, is reported', () {
    package('tom_webwork_newer');
    expect(
      about('tom_webwork_newer').single,
      contains('no test/i18n_coverage'),
    );
  });

  test('WTEXTSCOV-3: a listed package without them passes; listed with them '
      'it is reported, so the entry goes', () {
    package('tom_webwork_core');
    expect(about('tom_webwork_core'), isEmpty);
    package('tom_webwork_core', tests: true);
    expect(about('tom_webwork_core').single, contains('remove the entry'));
  });

  test('WTEXTSCOV-4: the tooling needs none, and an empty tree proves '
      'nothing', () {
    expect(
      auditTextsCovered(scratch.path).map((v) => v.message),
      contains(contains('proved nothing')),
    );
    package(testkitPackage);
    package('tom_webwork_build');
    expect(about(testkitPackage), isEmpty);
    expect(about('tom_webwork_build'), isEmpty);
  });

  test('WTEXTSCOV-5: the real tree holds', () {
    final root = Directory(p.join(tomFindRepositoryRoot().path));
    expect([for (final v in auditTextsCovered(root.path)) v.message], isEmpty);
  });
}
