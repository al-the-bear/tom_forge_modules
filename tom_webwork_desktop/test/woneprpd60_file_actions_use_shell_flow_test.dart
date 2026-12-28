/// WONEPRPD60 — the native roots' file actions open and create documents
/// through the shell.
///
/// The shell's flow is what reports a refusal. Actions that call the
/// lifecycle themselves open documents just as well and report nothing when
/// they cannot, so the difference shows only on the day a backend refuses.
/// The source is read.
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final source = File('lib/src/file_actions.dart').readAsStringSync();

  test(
    'WONEPRPD60-R1: open and create go through the shell\'s flows [0930]',
    () {
      expect(source, contains('runWebworkOpen('));
      expect(source, contains('runWebworkCreate('));
    },
  );

  test('WONEPRPD60-R2: nothing here opens or creates through the lifecycle '
      'directly, or catches a storage failure for itself [0930]', () {
    expect(source, isNot(contains(RegExp(r'lifecycle\s*\.\s*open\('))));
    expect(source, isNot(contains(RegExp(r'lifecycle\s*\.\s*create\('))));
    expect(source, isNot(contains('on TomStorageException')));
  });
}
