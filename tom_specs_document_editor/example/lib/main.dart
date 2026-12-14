// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

import 'package:flutter/material.dart';
import 'package:tom_specs_document_editor/tom_specs_document_editor.dart';

/// The TomSpecs document editor on its own, no Forge shell: the root
/// navigator beside the document pane over an empty document of the bundled
/// spec model. Runs on desktop, web, iOS and Android.
void main(List<String> args) {
  kSpecsDocumentEditorDebug = args.contains('--trail=specs');
  runApp(const SpecsDocumentEditorExample());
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
      SpecDocumentController(
        modelFuture: loadSpecModelFromAsset(),
        review: ReviewStore.inDocument(),
      );

  @override
  void dispose() {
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
        final pane = SpecDocumentPane(controller: _controller);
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
