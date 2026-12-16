// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

/// Does the MD Browser component compile for the web? Only a real build
/// decides (`tom_dart_editor`'s web_build_test.dart says why a grep for
/// `dart:io` does not): the example app — the document with its outline and
/// review-item list, mermaid diagrams and math included — is built with
/// dart2js by the shared probe. `TOM_SKIP_WEB_BUILD=1` skips it in a tight
/// inner loop.
@Timeout(Duration(minutes: 10))
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:tom_web_build_probe/tom_web_build_probe.dart';

void main() {
  registerWebBuildTest(
    id: 'MDBEC4-md_browser_editor',
    appDirectory: 'example',
    because:
        'Webwork shows Markdown documents with this component in the '
        'browser, and the component claims the web target (no webview).',
  );
}
