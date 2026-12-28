// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

/// Does the document editor compile for the web? Only a real build decides
/// (`tom_dart_editor`'s web_build_test.dart says why a grep for `dart:io` does
/// not): the example app — the root navigator and the document pane over the
/// bundled model, code fields and rich Markdown included — is built with
/// dart2js by the shared probe, with the live layout render in it: the app
/// imports tom_d4rt_flutter unconditionally, so every Flutter bridge is
/// compiled for the web. That takes about ten minutes, hence 30 (as the d4rt
/// twins' own web build test allows), `--no-wasm-dry-run` (no second
/// compile) and `--no-tree-shake-icons` (the bridges build `IconData` at run
/// time, as the package README says an embedding app's release build does).
/// `TOM_SKIP_WEB_BUILD=1` skips it in a tight inner loop.
@Timeout(Duration(minutes: 30))
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:tom_web_build_probe/tom_web_build_probe.dart';

void main() {
  registerWebBuildTest(
    id: 'WONEB6-specs_document_editor',
    appDirectory: 'example',
    because:
        'Webwork hosts this editor in the browser '
        '(tom_specs_editor_specification.md §4.5, DE1).',
    buildArguments: const ['--no-tree-shake-icons', '--no-wasm-dry-run'],
    timeout: const Duration(minutes: 30),
  );
}
