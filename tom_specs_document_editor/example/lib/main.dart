// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart'
    show TomScope, TomTextResourceProvider;
import 'package:tom_specs_document_editor/tom_specs_document_editor.dart';

/// The TomSpecs document editor on its own, no Forge shell: the root
/// navigator beside the document pane over an empty document of the bundled
/// spec model, in authoring and review. Runs on desktop, web, iOS and
/// Android.
Future<void> main(List<String> args) async {
  WidgetsFlutterBinding.ensureInitialized();
  kSpecsDocumentEditorDebug = args.contains('--trail=specs');
  await installExampleTexts();
  runApp(const SpecsDocumentEditorExample());
}

/// Installs the texts `buildkit :tom-resources` assembled for the example
/// (the document editor's and the MD Browser component's, which the reading
/// view shows).
Future<void> installExampleTexts() async {
  final json = await rootBundle.loadString(
    'assets/resources/tom_specs_document_editor_example_en.json',
  );
  TomTextResourceProvider.setAppResourceProvider(
    TomTextResourceProvider.from(jsonDecode(json) as Map<String, dynamic>),
  );
}

/// The example app.
class SpecsDocumentEditorExample extends StatefulWidget {
  /// The app, over [controller] when given (tests), else over a new document
  /// of the bundled model.
  const SpecsDocumentEditorExample({super.key, this.controller});

  /// The document's controller, or null for a new one.
  final SpecDocumentController? controller;

  @override
  State<SpecsDocumentEditorExample> createState() =>
      _SpecsDocumentEditorExampleState();
}

class _SpecsDocumentEditorExampleState
    extends State<SpecsDocumentEditorExample> {
  late final SpecDocumentController _controller =
      widget.controller ??
      // In the scope the example mounts the editor's texts under.
      TomScope.withScope(
        'tom_specs_document_editor',
        () => SpecDocumentController(
          modelFuture: loadSpecModelFromAsset(),
          review: ReviewStore.inDocument(),
        ),
      );

  /// Authoring and review over the document, reviewing as `reviewer`.
  late final SpecEditorSession _session = SpecEditorSession(
    controller: _controller,
    author: 'reviewer',
    readingMemory: SpecReadingOptionsMap(),
  );

  @override
  void dispose() {
    _session.dispose();
    if (widget.controller == null) _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'TomSpecs document editor',
    home: LayoutBuilder(
      builder: (context, size) {
        final wide = size.maxWidth >= 900;
        final navigator = RootNavigatorList(controller: _controller);
        final pane = SpecDocumentPane(
          controller: _controller,
          session: _session,
        );
        return Scaffold(
          appBar: AppBar(
            title: const Text('TomSpecs document editor'),
            actions: [
              ListenableBuilder(
                listenable: _controller,
                builder: (context, _) => Row(
                  children: [
                    IconButton(
                      key: const ValueKey('example-undo'),
                      tooltip: 'Undo',
                      icon: const Icon(Icons.undo),
                      onPressed: _controller.canUndo ? _controller.undo : null,
                    ),
                    IconButton(
                      key: const ValueKey('example-redo'),
                      tooltip: 'Redo',
                      icon: const Icon(Icons.redo),
                      onPressed: _controller.canRedo ? _controller.redo : null,
                    ),
                  ],
                ),
              ),
            ],
          ),
          drawer: wide ? null : Drawer(child: navigator),
          body: wide
              ? Row(
                  children: [
                    SizedBox(width: 280, child: navigator),
                    const VerticalDivider(width: 1),
                    Expanded(child: pane),
                  ],
                )
              : pane,
        );
      },
    ),
  );
}
