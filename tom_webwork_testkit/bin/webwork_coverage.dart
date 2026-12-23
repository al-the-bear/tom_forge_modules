/// The shared text or authorization coverage of one package, run as a
/// process from this package's folder:
/// `dart run bin/webwork_coverage.dart texts|auth PACKAGE PACKAGE_ROOT`.
///
/// For a package whose test graph cannot take this package as a dev
/// dependency (`tom_webwork_core`: its `tom_build_kit` takes
/// `tom_core_kernel` from pub.dev, `tom_resource_testing` takes it by path).
/// Its coverage tests spawn this and fail on the findings it prints, with the
/// same carriers every other package's tests hand in. Exit 0 when clean, 1
/// with one finding per line, 64 on a usage error.
///
/// The package's allowed literals arrive on stdin as JSON, a list of
/// `{file, text, reason}` (an empty stdin: none), so they are stated in the
/// package's own test with their reasons, as every other package states them.
library;

import 'dart:convert';
import 'dart:io';

import 'package:tom_webwork_testkit/text_coverage.dart';

void main(List<String> arguments) {
  if (arguments.length != 3 ||
      !const {'texts', 'auth'}.contains(arguments[0])) {
    stderr.writeln(
      'usage: dart run bin/webwork_coverage.dart texts|auth '
      '<package> <packageRoot>',
    );
    exit(64);
  }
  final [check, package, root] = arguments;
  final input = stdin.hasTerminal ? '' : stdin.readLineSync() ?? '';
  final allowed = [
    if (input.trim().isNotEmpty)
      for (final entry in jsonDecode(input) as List<Object?>)
        AllowedLiteral(
          file: (entry as Map<String, Object?>)['file'] as String,
          text: entry['text'] as String,
          reason: entry['reason'] as String,
        ),
  ];
  final findings = check == 'texts'
      ? checkWebworkTextCoverage(
          package,
          packageRoot: root,
          allowedLiterals: allowed,
        ).findings
      : checkWebworkAuthCoverage(package, packageRoot: root).findings;
  for (final finding in findings) {
    stdout.writeln(finding);
  }
  exit(findings.isEmpty ? 0 : 1);
}
