// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

/// The TomSpecs document editor (`tom_specs_editor_specification.md` §4.5):
/// the model-driven editor of a `*.tomspecs.yaml` document — the
/// document controller with its undo stack and change log, the compact tree
/// and its field editors, the root navigator, the YAML codec, the Markdown
/// import and export, and search through `tom_spec_engine_scripting` — free
/// of Forge's panel shell, so `tom_specs_editor` and Webwork host the same
/// editor on desktop, web, iOS and Android.
library;

// What a search is asked with and answers (SpecDocumentSearch).
export 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart' show SpecQuery;
export 'package:tom_spec_engine_scripting/tom_spec_engine_scripting.dart'
    show DocSearchMatch, DocSearchPage;

export 'src/document/docspecs_file.dart';
export 'src/document/markdown_document.dart';
export 'src/document/markdown_io_dialog.dart';
export 'src/document/root_navigator.dart';
export 'src/document/spec_change_log.dart';
export 'src/document/spec_document.dart';
export 'src/document/spec_document_controller.dart';
export 'src/document/spec_document_tree.dart';
export 'src/document/spec_diagnostics.dart';
export 'src/document/spec_layout_preview.dart';
export 'src/document/spec_markdown.dart';
export 'src/document/spec_notation_view.dart';
export 'src/document/spec_search_hit.dart';
export 'src/engine/engine_spec_controller.dart';
export 'src/engine/spec_document_search.dart';
export 'src/review/spec_document_review.dart';
export 'src/document/spec_document_collapse.dart';
export 'src/review/spec_editor_session.dart';
export 'src/review/spec_markdown_window.dart';
export 'src/review/spec_reading.dart';
export 'src/review/spec_reading_view.dart';
export 'src/review/spec_review_items.dart';
export 'src/review/spec_search_bar.dart';
export 'src/structure/review_controls.dart';
export 'src/structure/review_store.dart';
export 'src/structure/spec_model.dart';
export 'src/structure/spec_model_asset.dart';
export 'src/specs_document_editor_texts.dart';
export 'src/specs_document_editor_trail.dart';
