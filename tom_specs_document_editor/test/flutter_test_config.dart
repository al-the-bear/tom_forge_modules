// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

/// The MD Browser component's texts, under the scope the reading view
/// constructs it in (`tom_md_browser_editor`), as a host mounts them.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  final texts = PackageTexts.load(
    'tom_md_browser_editor',
    packageRoot: '../tom_md_browser_editor',
  );
  setUp(texts.install);
  tearDown(clearTexts);
  await testMain();
}
