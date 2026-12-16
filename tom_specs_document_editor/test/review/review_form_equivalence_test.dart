// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

/// A review round in the editor on a `*.tomspecs.yaml` document leaves the
/// same document as the same round on its rendition
/// (`tom_specs_editor_specification.md` §23, DE3): the SOM conformance cases
/// of tom_specs `04b_woneb3` (`review_form_cases.json`, copied with the demo
/// model into test/fixtures/conformance/ from tom_som_conformance/corpus)
/// are run twice here —
///
/// - **YAML:** through the editor's review API, [SpecDocumentReview], on the
///   document read from the YAML form;
/// - **reading view:** through [SpecReadingController], the user's way: the
///   answer typed into the question's field, the comment added after the
///   paragraph, the mark decided from its menu, the tracked edit typed in
///   edit mode — in the MD Browser component over the rendition, written
///   back through the runtime;
///
/// and each leaves exactly the YAML the corpus records (which the runtime
/// proved equal to the same round on the Markdown rendition). The team round
/// merges copies reviewed both ways with the runtime's `mergeReviews`.
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tom_md_browser_editor/tom_md_browser_editor.dart';
import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart';
import 'package:tom_specs_document_editor/tom_specs_document_editor.dart';
import '../support/texts_support.dart';

const _dir = 'test/fixtures/conformance';
const _corpus = '../../ai_build/tom_som_conformance/corpus';
const _now = '2026-11-07T14:05+01:00';

final _model = SpecModel.fromJson(
  jsonDecode(File('$_dir/model.meta.json').readAsStringSync())
      as Map<String, dynamic>,
);
final _tree = buildSomMetaTree(_model);

List<Map<String, dynamic>> _cases() =>
    ((jsonDecode(File('$_dir/review_form_cases.json').readAsStringSync())
                as Map<String, dynamic>)['cases']
            as List)
        .cast<Map<String, dynamic>>();

String _yamlOf(SpecDocument d) =>
    SpecDocumentYaml.encode(document: d, tree: _tree, modelVersion: '1.0');

/// A controller over the case's state, read from its YAML form.
Future<SpecDocumentController> _controller(Map<String, dynamic> state) async {
  final doc = SpecDocument()
    ..loadJson(jsonDecode(jsonEncode(state)) as Map<String, dynamic>);
  final c = SpecDocumentController(
    texts: specDocumentTestTexts(),
    modelFuture: Future.value(_model),
    review: ReviewStore.inDocument(),
  );
  await c.loadDocSpecsText(_yamlOf(doc));
  return c;
}

/// The case's ops through the editor's review API (the YAML route).
void _applyYaml(SpecDocumentController c, List ops) {
  for (final op in ops.cast<Map<String, dynamic>>()) {
    final review = SpecDocumentReview(
      c,
      author: op['author'] as String?,
      clock: () => _now,
    );
    switch (op['op']) {
      case 'setAnswer':
        review.setAnswer(op['id'] as String, op['answer'] as String);
      case 'insertComment':
        review.insertComment(
          path: op['path'] as String,
          field: op['field'] as String?,
          afterParagraph: op['afterParagraph'] as int,
          text: op['text'] as String,
          author: op['author'] as String?,
        );
      case 'applyMark':
        review.applyMark(
          path: op['path'] as String,
          field: op['field'] as String?,
          index: op['index'] as int,
          accept: op['accept'] as bool,
        );
      case 'setMarked':
        review.setMarked(
          path: op['path'] as String,
          field: op['field'] as String?,
          text: op['text'] as String,
        );
      case 'setContent':
        c.setContent(op['path'] as String, op['text'] as String);
      case 'setFormField':
        c.setFormField(
          op['path'] as String,
          op['field'] as String,
          op['text'] as String,
        );
      case 'counts':
        review.counts();
      case 'list':
        review.list();
      case 'listMarks':
        review.listMarks(path: op['path'] as String?);
      default:
        fail('unknown op ${op['op']}');
    }
  }
}

/// The section of the rendition a path's value stands in: its heading line
/// and the line of the next heading.
(int, int) _section(SpecReadingController r, String path) {
  final start = r.headingLineOf(path)!;
  final lines = r.shownText.split('\n');
  var end = start + 1;
  while (end < lines.length && !lines[end].startsWith('#')) {
    end++;
  }
  return (start, end);
}

/// The case's ops in the reading view, as a user does them (the rendition
/// route).
Future<void> _applyReading(SpecDocumentController c, List ops) async {
  for (final op in ops.cast<Map<String, dynamic>>()) {
    final r = SpecReadingController(
      controller: c,
      author: op['author'] as String?,
      clock: () => _now,
    );
    final b = r.browser;
    switch (op['op']) {
      case 'setAnswer':
        final q = b.document.annotations.firstWhere(
          (a) =>
              a.kind == SpecReviewAnnotationKind.question && a.id == op['id'],
        );
        final out = await b.answer(
          MdBrowserTarget(MdBrowserItemKind.question, q.line),
          op['answer'] as String,
        );
        expect(out.ok, isTrue, reason: '$op: $out');
      case 'insertComment':
        final (start, end) = _section(r, op['path'] as String);
        // The paragraph's block: the n-th text block of the section.
        final blocks = [
          for (final blk in b.document.blocks)
            if (blk.startLine > start &&
                blk.startLine < end &&
                blk.kind == MdBlockKind.markdown)
              blk,
        ];
        final block = blocks[op['afterParagraph'] as int];
        final out = await b.addComment(
          block.startLine,
          b.commentHead() + (op['text'] as String),
        );
        expect(out.ok, isTrue, reason: '$op: $out');
      case 'applyMark':
        final (start, end) = _section(r, op['path'] as String);
        final field = op['field'] as String?;
        final marks = [
          for (final t in MdBrowserTarget.forAnnotations(
            b.document.annotations,
          ))
            if (t.kind == MdBrowserItemKind.mark &&
                t.line > start &&
                t.line < end &&
                (field == null ||
                    b.document.lines[t.line].toLowerCase().contains(
                      '| ${field.toLowerCase()} |',
                    )))
              t,
        ];
        final out = await b.decideMark(
          marks[op['index'] as int],
          op['accept'] == true ? MdMarkAction.accept : MdMarkAction.reject,
        );
        expect(out.ok, isTrue, reason: '$op: $out');
      case 'setMarked':
        // Typed in edit mode with track changes on: the old text removed,
        // the new one typed after it.
        final (start, end) = _section(r, op['path'] as String);
        final field = op['field'] as String?;
        final i = b.document.blocks.indexWhere(
          (blk) =>
              blk.startLine > start &&
              blk.startLine < end &&
              blk.kind == MdBlockKind.markdown &&
              !blk.text.startsWith('<!--') &&
              (field == null ||
                  blk.text.toLowerCase().contains(
                    '| ${field.toLowerCase()} |',
                  )),
        );
        final block = b.document.blocks[i];
        final tracked = b.trackedBlock(i);
        final old = field == null
            ? c.document.content(op['path'] as String)!
            : c.document.formField(op['path'] as String, field)!;
        final at = tracked.display.indexOf(old);
        tracked.replace(at, at + old.length, op['text'] as String);
        final out = await b.editBlockTracked(i, block.text, tracked);
        expect(out.ok, isTrue, reason: '$op: $out');
      case 'setContent':
        c.setContent(op['path'] as String, op['text'] as String);
      case 'setFormField':
        c.setFormField(
          op['path'] as String,
          op['field'] as String,
          op['text'] as String,
        );
      case 'counts' || 'list' || 'listMarks':
        break;
      default:
        fail('unknown op ${op['op']}');
    }
    r.dispose();
  }
}

void main() {
  test('RFE-0: the fixtures are the conformance corpus\'s', () {
    for (final name in ['model.meta.json', 'review_form_cases.json']) {
      final corpus = File('$_corpus/$name');
      if (!corpus.existsSync()) {
        markTestSkipped('$_corpus is not in this checkout');
        return;
      }
      expect(
        File('$_dir/$name').readAsStringSync(),
        corpus.readAsStringSync(),
        reason: '$name: copy it again from the corpus',
      );
    }
  });

  final cases = _cases();
  for (final c in cases.where((c) => c['copies'] == null)) {
    final want = (c['expect'] as Map<String, dynamic>)['yaml'] as String;

    test('RFE-Y: ${c['name']} — through the review API', () async {
      final ctl = await _controller(c['state'] as Map<String, dynamic>);
      addTearDown(ctl.dispose);
      _applyYaml(ctl, c['ops'] as List);
      expect(_yamlOf(ctl.document), want);
    });

    test('RFE-R: ${c['name']} — in the reading view', () async {
      final ctl = await _controller(c['state'] as Map<String, dynamic>);
      addTearDown(ctl.dispose);
      await _applyReading(ctl, c['ops'] as List);
      expect(_yamlOf(ctl.document), want);
    });
  }

  for (final c in cases.where((c) => c['copies'] != null)) {
    final want = (c['expect'] as Map<String, dynamic>)['yaml'] as String;
    for (final (route, apply)
        in <(String, Future<void> Function(SpecDocumentController, List))>[
          ('the review API', (ctl, ops) async => _applyYaml(ctl, ops)),
          ('the reading view', _applyReading),
        ]) {
      test(
        'RFE-T: ${c['name']} — the copies reviewed through $route',
        () async {
          final state = c['state'] as Map<String, dynamic>;
          final base = await _controller(state);
          addTearDown(base.dispose);
          final reviewed = <SpecReviewedCopy<SpecDocument>>[];
          for (final x in (c['copies'] as List).cast<Map<String, dynamic>>()) {
            final copy = await _controller(state);
            addTearDown(copy.dispose);
            await apply(copy, x['ops'] as List);
            reviewed.add(
              SpecReviewedCopy(
                memberId: x['memberId'] as String,
                displayName: x['displayName'] as String,
                role: x['role'] as String,
                // A returned copy arrives as a file of its own.
                document: SpecDocumentYaml.decode(
                  _yamlOf(copy.document),
                  _tree,
                ).document,
              ),
            );
          }
          final merged = mergeReviews(
            base.document,
            reviewed,
            SpecReviewMergeOptions(
              team: [
                for (final t
                    in (c['team'] as List).cast<Map<String, dynamic>>())
                  SpecReviewMember.fromJson(t),
              ],
              date: '2026-11-07',
              author: 'alice',
              model: _model,
            ),
          ).merged;
          expect(_yamlOf(merged), want);
        },
      );
    }
  }
}
