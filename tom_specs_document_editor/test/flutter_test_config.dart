// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

/// The editor's texts under the package's name (the scope the tests construct
/// the document controller in, `specDocumentTestTexts`) and the MD Browser
/// component's under the scope the reading view constructs it in
/// (`tom_md_browser_editor`), and the Dart editor's under the scope a code
/// field constructs it in (`tom_dart_editor`), as a host mounts them.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  final own = PackageTexts.load('tom_specs_document_editor');
  final browser = PackageTexts.load(
    'tom_md_browser_editor',
    packageRoot: '../tom_md_browser_editor',
  );
  final dart = PackageTexts.load(
    'tom_dart_editor',
    packageRoot: '../tom_dart_editor',
  );
  final texts = mergeTexts([
    own.mountedAt(),
    browser.mountedAt(),
    dart.mountedAt(),
  ]);
  setUp(() => installTexts(texts));
  tearDown(clearTexts);
  await testMain();
}
