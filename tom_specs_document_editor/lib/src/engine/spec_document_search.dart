// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart'
    show SpecQuery, SpecQueryEngine;
import 'package:tom_spec_engine_scripting/tom_spec_engine_scripting.dart'
    show DocSearchMatch, DocSearchPage, DocTools;

import '../document/spec_document_controller.dart';
import '../specs_document_editor_trail.dart';
import 'engine_spec_controller.dart';

/// Search in the document being edited through `tom_spec_engine_scripting`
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

  /// Every match of [query], page by page, up to [max]: each stored section
  /// once (`tom_specs_editor_specification.md` §23.4, §14). A section a
  /// projection root shares with the Solution Blueprint is stored once but
  /// reached through every root that projects it, and the engine reports it
  /// for each route; the hit kept is the one under [preferRoot] (the root
  /// the editor shows), else the Solution Blueprint's, else the first.
  /// Answers the matches and whether [max] cut the list.
  Future<({List<DocSearchMatch> matches, bool more})> searchAll(
    SpecQuery query, {
    int max = 500,
    String? preferRoot,
  }) async {
    final found = <DocSearchMatch>[];
    var page = await search(query, pageSize: 100);
    found.addAll(page.matches);
    while (!page.done && found.length < max * 4) {
      page = await next(page.cursorId, pageSize: 100);
      found.addAll(page.matches);
    }
    final distinct = distinctSections(found, preferRoot: preferRoot);
    final more = !page.done || distinct.length > max;
    return (
      matches: distinct.length > max ? distinct.sublist(0, max) : distinct,
      more: more,
    );
  }

  /// [matches] with each stored section once, in the order of its first
  /// route: the route under [preferRoot], else the Solution Blueprint's,
  /// else the first ([searchAll]).
  List<DocSearchMatch> distinctSections(
    List<DocSearchMatch> matches, {
    String? preferRoot,
  }) {
    int rank(DocSearchMatch m) {
      final root = m.path.split('/').first;
      if (root == preferRoot) return 0;
      if (!controller.isProjectionRoot(root)) return 1;
      return 2;
    }

    final order = <String>[];
    final kept = <String, DocSearchMatch>{};
    for (final m in matches) {
      final key = controller.storagePathFor(m.path);
      final held = kept[key];
      if (held == null) {
        order.add(key);
        kept[key] = m;
      } else if (rank(m) < rank(held)) {
        kept[key] = m;
      }
    }
    if (order.length < matches.length) {
      specsDocumentEditorTrail(
        'search: ${matches.length - order.length} shared route(s) folded',
      );
    }
    return [for (final key in order) kept[key]!];
  }
}
