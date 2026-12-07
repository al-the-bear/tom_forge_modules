// The umbrella's assembled resource files are current (the workspace
// guideline i18n.md section 8): `buildkit :tom-resources --check` assembles
// the texts and the authorization file of what the umbrella composes from
// the mounts in buildkit.yaml afresh, runs the resource check, and fails
// when a committed file under assets/resources/ differs.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('RA-1: the assembled texts and authorization file are current', () {
    final ProcessResult result;
    try {
      result = Process.runSync('buildkit', [':tom-resources', '--check']);
    } on ProcessException {
      markTestSkipped('buildkit is not on the PATH');
      return;
    }
    expect(
      result.exitCode,
      0,
      reason:
          'buildkit :tom-resources --check\n${result.stdout}\n'
          '${result.stderr}',
    );
  });
}
