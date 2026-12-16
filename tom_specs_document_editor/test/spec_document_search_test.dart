// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

/// Search in the document through tom_spec_engine_scripting (SpecDocumentSearch): the
/// engine's query over the bundled model's document, page by page.
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart'
    show SpecNodeKind, SpecStateFilter;
import 'package:tom_specs_document_editor/tom_specs_document_editor.dart';
import 'support/texts_support.dart';

void main() {
  test('SRCH-1: a value written into the document is found by its text; '
      'pages follow from the cursor', () async {
    final model = SpecModel.fromJson(
      json.decode(File('assets/spec_model.json').readAsStringSync())
          as Map<String, dynamic>,
    );
    final controller = SpecDocumentController(
      texts: specDocumentTestTexts(),
      modelFuture: Future.value(model),
      review: ReviewStore.inDocument(),
    );
    addTearDown(controller.dispose);
    final search = SpecDocumentSearch(controller);
    // Empty content leaves, found through the engine itself.
    final empty = await search.search(
      const SpecQuery(
        kinds: {SpecNodeKind.content},
        state: SpecStateFilter.empty,
      ),
      pageSize: 2,
    );
    expect(empty.matches, hasLength(2));
    expect(empty.remaining, greaterThan(0));
    final more = await search.next(empty.cursorId, pageSize: 2);
    expect(more.matches.first.path, isNot(empty.matches.first.path));

    final path = empty.matches.first.path;
    controller.setContent(path, 'The order limit applies per customer.');
    final found = await search.search(const SpecQuery(text: 'order limit'));
    expect([for (final m in found.matches) m.path], [path]);
    expect(found.done, isTrue);
  });
}
