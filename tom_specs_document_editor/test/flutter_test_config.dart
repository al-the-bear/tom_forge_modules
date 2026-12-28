// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

/// The editor's texts under the package's name (the scope the tests construct
/// the document controller in, `specDocumentTestTexts`) and the MD Browser
/// component's under the scope the reading view constructs it in
/// (`tom_md_browser_editor`), and the Dart editor's under the scope a code
/// field constructs it in (`tom_dart_editor`), as a host mounts them.
///
/// In a browser (`flutter test --platform chrome`) nothing is read from disk,
/// so an empty text set is installed (a text reads as its id): only the tests
/// that check no text run there (`layout_render_any_platform_test.dart`).
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  if (kIsWeb) {
    setUp(() => installTexts(const {}));
    tearDown(clearTexts);
    return testMain();
  }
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
