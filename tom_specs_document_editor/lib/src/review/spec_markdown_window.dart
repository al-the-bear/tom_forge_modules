// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart' show TomScope;
import 'package:tom_md_browser_editor/tom_md_browser_editor.dart';

import '../specs_document_editor_trail.dart';

/// Opens the Markdown document at [path] (at [anchor]) in the MD Browser
/// component in a window of its own — a page over the host's app with its
/// title, back and forward (`tom_specs_editor_specification.md` §23.6):
/// where a link from a specification to an external Markdown document goes
/// when the host has no window of its own for it. [loader] reads the
/// document and the documents it links to.
Future<void> showSpecMarkdownWindow(
  BuildContext context, {
  required String path,
  String? anchor,
  required MdBrowserLoader loader,
}) async {
  specsDocumentEditorTrail('markdown window $path');
  final controller = TomScope.withScope(
    'tom_md_browser_editor',
    () => MdBrowserController(loader: loader),
  );
  try {
    await controller.open(path, anchor: anchor);
  } on Object catch (e, s) {
    specsDocumentEditorReport(e, s, 'opening $path');
    controller.dispose();
    return;
  }
  if (!context.mounted) {
    controller.dispose();
    return;
  }
  await Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (context) => Scaffold(
        key: const ValueKey('spec-markdown-window'),
        appBar: AppBar(
          title: ListenableBuilder(
            listenable: controller,
            builder: (context, _) =>
                Text(p.posix.basename(controller.path ?? path)),
          ),
          actions: [MdBrowserToolbar(controller: controller)],
        ),
        body: MdBrowserView(controller: controller),
      ),
    ),
  );
  controller.dispose();
}
