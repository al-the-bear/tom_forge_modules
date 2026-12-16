// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

/// Debug mode (`debug_mode.md`): off by default and silent; switched on, an
/// edit, an undo and a root switch reach the trail with the `[SD` prefix.
library;

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_specs_document_editor/tom_specs_document_editor.dart';
import 'support/texts_support.dart';

Map<String, dynamic> _model() => {
  'version': 1,
  'roots': [
    {'sectionId': 'D00', 'type': 'D00', 'title': 'Root'},
  ],
  'classes': <String, dynamic>{},
};

void main() {
  test('TRL-1: the trail is off by default and silent; on, it records edits, '
      'undo and root switches', () async {
    expect(kSpecsDocumentEditorDebug, isFalse);
    final printed = <String>[];
    final previous = debugPrint;
    debugPrint = (String? m, {int? wrapWidth}) => printed.add(m ?? '');
    addTearDown(() {
      debugPrint = previous;
      kSpecsDocumentEditorDebug = false;
    });
    final c = SpecDocumentController(
      texts: specDocumentTestTexts(),
      modelFuture: Future.value(SpecModel.fromJson(_model())),
      review: ReviewStore.inDocument(),
    );
    addTearDown(c.dispose);
    c.setContent('D00-OVR', 'quiet');
    expect(printed, isEmpty);

    kSpecsDocumentEditorDebug = true;
    c.setContent('D00-OVR', 'loud');
    await c.undo();
    c.setActiveRoot('D00');
    expect(printed, everyElement(startsWith('[SD ')));
    expect(printed.join('\n'), contains('content D00-OVR'));
    expect(printed.join('\n'), contains('undo'));
    expect(printed.join('\n'), contains('root D00'));
  });
}
