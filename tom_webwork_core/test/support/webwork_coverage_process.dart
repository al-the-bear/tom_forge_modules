/// Runs `tom_webwork_testkit`'s shared coverage check on this package as a
/// process (its `bin/webwork_coverage.dart`).
///
/// This package's test graph cannot take the testkit as a dev dependency:
/// `tom_build_kit` (the unreferenced-export audit) takes `tom_core_kernel`
/// from pub.dev, the testkit's `tom_resource_testing` takes it by path. The
/// process runs the same check with the same carriers every other Webwork
/// package's tests hand in.
library;

import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';
import 'package:tom_test_support/dart_cli.dart';
import 'package:tom_test_support/roots.dart';

/// A literal the check leaves alone, with why it is not translated.
typedef WebworkAllowedLiteral = ({String file, String text, String reason});

/// Fails naming every finding of the `texts` or `auth` check of
/// `tom_webwork_core`.
Future<void> expectCoreCoverage(
  String check, {
  List<WebworkAllowedLiteral> allowed = const [],
}) async {
  final dart = requireTomDartCli('the shared coverage check');
  final testkit = p.join(tomFindRepositoryRoot().path, 'tom_webwork_testkit');
  final process = await Process.start(dart, [
    'run',
    'bin/webwork_coverage.dart',
    check,
    'tom_webwork_core',
    Directory.current.path,
  ], workingDirectory: testkit);
  process.stdin.writeln(
    jsonEncode([
      for (final a in allowed)
        {'file': a.file, 'text': a.text, 'reason': a.reason},
    ]),
  );
  await process.stdin.close();
  final out = process.stdout.transform(utf8.decoder).join();
  final err = process.stderr.transform(utf8.decoder).join();
  final code = await process.exitCode.timeout(
    const Duration(minutes: 3),
    onTimeout: () {
      process.kill();
      return -1;
    },
  );
  expect(code, 0, reason: '${await out}\n${await err}');
}
