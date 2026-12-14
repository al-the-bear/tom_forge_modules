// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart'
    show SpecQuery, SpecQueryEngine;
import 'package:tom_spec_engine/scripting.dart' show DocSearchPage, DocTools;

import '../document/spec_document_controller.dart';
import '../specs_document_editor_trail.dart';
import 'engine_spec_controller.dart';

/// Search in the document being edited through `tom_spec_engine`
/// (`llm_and_d4rt_tools.md` §6): a query over values, headlines, kinds,
/// classes, section ids, paths and the value state, answered page by page
/// from a cursor — the same engine a script's `search` facade and an
/// agent's `doc_search` tool use, so all three find the same.
class SpecDocumentSearch {
  /// Search in [controller]'s document.
  SpecDocumentSearch(this.controller);

  /// The document's controller.
  final SpecDocumentController controller;

  DocTools? _tools;

  /// The engine's document tools over [controller], built once its model is
  /// loaded; kept, so open cursors survive from page to page.
  Future<DocTools> tools() async {
    await controller.ensureLoaded();
    return _tools ??= DocTools(
      engine: SpecQueryEngine(
        model: controller.model,
        document: controller.document,
      ),
      controller: EngineSpecController(controller),
    );
  }

  /// The first page of the matches of [query].
  Future<DocSearchPage> search(SpecQuery query, {int? pageSize}) async {
    final page = (await tools()).search(query, pageSize: pageSize);
    specsDocumentEditorTrail(
      'search: ${page.matches.length + page.remaining} match(es)',
    );
    return page;
  }

  /// The next page of the open cursor [cursorId].
  Future<DocSearchPage> next(String cursorId, {int? pageSize}) async =>
      (await tools()).iterate(cursorId, pageSize: pageSize);
}
