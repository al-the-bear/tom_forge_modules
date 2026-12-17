// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

/// Edits in a release in work (release_cycles 05a_rcy3b), as the VS Code
/// extension's MD Browser host writes them (`src/services/review-marks.ts`,
/// `src/tools/spec-release-marks.ts`): an accepted change proposal becomes a
/// release change mark naming the release's active change items; a text edit
/// is written as release change marks against the round original, refused
/// when it also adds or removes a comment or question block; every write of
/// the release goes through the runtime's [SpecChangeWriter].
library;

import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart';

import 'md_review_text.dart' show MdLineEdit;

/// The release a document being edited belongs to, while it is in work: the
/// host supplies it on the controller (`MdBrowserController.release`) for a
/// document of `releases/<version>/documents/` whose release marks its
/// writes. Without it every edit is written plainly.
class MdBrowserRelease {
  /// The release in work whose writes serve [changeItems]
  /// (`CHI-ITEM-<n>`), attributed to [author] (default: the controller's).
  /// [writerFor] replaces the default writer, the runtime's
  /// [SpecChangeWriter] over the change items, the author and the change
  /// time.
  const MdBrowserRelease({
    required this.changeItems,
    this.author,
    this.writerFor,
  });

  /// The change items the writes serve, in order.
  final List<String> changeItems;

  /// The review member the release change marks are attributed to, or null
  /// for the controller's author.
  final String? author;

  /// The host's own write path for a document at a change time, or null.
  final SpecChangeWriter Function(SpecDocument document, String at)? writerFor;

  /// The release's writer for [document], its marks attributed to [author]
  /// (this release's, else [fallbackAuthor]) at the change time [at].
  /// Refused ([SpecChangeRefusal]) when no change item is named.
  SpecChangeWriter writer(
    SpecDocument document, {
    required String at,
    String? fallbackAuthor,
  }) =>
      writerFor?.call(document, at) ??
      SpecChangeWriter(
        document,
        SpecChangeContext(
          changeItems,
          author: author ?? fallbackAuthor,
          at: at,
        ),
      );
}

/// Makes the release's write path for a scratch document.
typedef MdReleaseWriterFor = SpecChangeWriter Function(SpecDocument document);

/// Why a release write is refused.
enum MdReleaseRefusal {
  /// The edit changes the text and adds or removes a comment or question
  /// block at once: in a release in work they are written one after the
  /// other.
  mixedEdit,

  /// The release's writer or the runtime refused it (its words in the
  /// result's `detail`).
  refused,

  /// The mark is not in the text (any more).
  notFound,

  /// A release change mark: it records what the release changed and is
  /// never decided.
  releaseChange,
}

/// What a release write answers: the text, or why it was refused.
typedef MdReleaseResult = ({
  String? text,
  MdReleaseRefusal? refusal,
  String? detail,
});

const _scratch = 'text';

const _changeKinds = {
  SpecMarkKind.insertion,
  SpecMarkKind.deletion,
  SpecMarkKind.substitution,
};

SpecDocument _scratchOf(String text) =>
    SpecDocument()..setContent(_scratch, text);

String _valueOf(SpecDocument doc, String path, String? field) {
  if (field == null) return doc.content(path) ?? '';
  if (field == kSpecHeadlineField) return doc.headline(path) ?? '';
  return doc.formField(path, field) ?? '';
}

void _setValueOf(SpecDocument doc, String path, String? field, String text) {
  if (field == null) {
    doc.setContent(path, text);
  } else if (field == kSpecHeadlineField) {
    doc.setHeadline(path, text);
  } else {
    doc.setFormField(path, field, text);
  }
}

/// Decides inline marks of [doc] in a release in work
/// (`decideMarksInRelease`): an accepted change proposal becomes a release
/// change mark through [writer] — the proposal rejected, then the value as it
/// reads with it accepted (the release's own marks accepted, every other
/// proposal rejected) written through the writer, which keeps the other
/// proposals and marks it against the round original. Every other decision
/// is written as the runtime writes it. A release change mark is refused
/// (`StateError`). Answers the marks decided.
int mdDecideMarksInRelease(
  SpecDocument doc,
  SpecChangeWriter? Function() writer,
  Map<String, bool> accepts,
) {
  final notes = SpecReviewAnnotations(doc);
  final marks = notes.listMarks();
  final byId = {for (final m in marks) m.id: m};
  final plain = <String, SpecMarkDecision>{};
  final accepted = <String, ({String path, String? field, Set<String> ids})>{};
  for (final MapEntry(key: id, value: accept) in accepts.entries) {
    final m = byId[id];
    if (m == null) throw StateError('no inline mark $id in the document');
    if (m.releaseChange) throw StateError('release change mark');
    if (accept && _changeKinds.contains(m.markKind)) {
      final key = '${m.path}\u0000${m.field ?? ''}';
      final at = accepted.putIfAbsent(
        key,
        () => (path: m.path, field: m.field, ids: <String>{}),
      );
      at.ids.add(id);
      plain[id] = SpecMarkDecision.reject;
    } else {
      plain[id] = accept ? SpecMarkDecision.accept : SpecMarkDecision.reject;
    }
  }
  // What each value reads with its accepted proposals taken: on a scratch
  // copy of the value, before anything changes.
  final targets = <({String path, String? field, String text})>[];
  for (final v in accepted.values) {
    final scratch = SpecDocument();
    _setValueOf(scratch, v.path, v.field, _valueOf(doc, v.path, v.field));
    final own = [
      for (final m in marks)
        if (m.path == v.path && m.field == v.field) m,
    ];
    final local = SpecReviewAnnotations(scratch);
    final localMarks = local.listMarks();
    local.decideMarks({
      for (var k = 0; k < own.length; k++)
        localMarks[k].id: v.ids.contains(own[k].id)
            ? SpecMarkDecision.accept
            : SpecMarkDecision.leave,
    }, revision: local.revision());
    targets.add((
      path: v.path,
      field: v.field,
      text: releaseCleanText(_valueOf(scratch, v.path, v.field)),
    ));
  }
  final w = targets.isEmpty ? null : writer();
  if (targets.isNotEmpty && w == null) {
    throw StateError(
      "An accepted proposal is a change of the release: it needs the "
      "release's change items.",
    );
  }
  if (plain.isNotEmpty) notes.decideMarks(plain, revision: notes.revision());
  for (final t in targets) {
    w!.setValue(t.path, t.field, t.text);
  }
  return accepts.length;
}

/// [text] with the [occurrence]-th mark whose markup is [markup] decided in
/// a release in work (`decideMarkInRelease`): an accepted change proposal
/// becomes a release change mark through the writer [writerFor] makes (asked
/// for only then); a rejection, or a mark that is no change, is decided as
/// [plain] decides it.
MdReleaseResult mdDecideMarkInRelease(
  String text, {
  required String markup,
  required int occurrence,
  required bool accept,
  required MdReleaseWriterFor writerFor,
  required String Function(String text) plain,
}) {
  final doc = _scratchOf(text);
  final named = [
    for (final m in SpecReviewAnnotations(doc).listMarks())
      if (m.markup == markup) m,
  ];
  if (occurrence >= named.length) {
    return (text: null, refusal: MdReleaseRefusal.notFound, detail: null);
  }
  final entry = named[occurrence];
  if (entry.releaseChange) {
    return (text: null, refusal: MdReleaseRefusal.releaseChange, detail: null);
  }
  if (!accept || !_changeKinds.contains(entry.markKind)) {
    return (text: plain(text), refusal: null, detail: null);
  }
  try {
    mdDecideMarksInRelease(doc, () => writerFor(doc), {entry.id: true});
  } on Object catch (e) {
    return (text: null, refusal: MdReleaseRefusal.refused, detail: '$e');
  }
  return (text: doc.content(_scratch) ?? '', refusal: null, detail: null);
}

/// Every change proposal of [text] (of [author], when given) decided in a
/// release in work (`decideChangesInRelease`): accepting writes each as a
/// release change mark; rejecting is plain ([plainReject]). Release change
/// marks stay. Answers the text and the proposals decided.
({String text, int decided}) mdDecideChangesInRelease(
  String text, {
  required bool accept,
  required MdReleaseWriterFor writerFor,
  required ({String text, int decided}) Function() plainReject,
  String? author,
}) {
  if (!accept) return plainReject();
  final doc = _scratchOf(text);
  final ids = [
    for (final m in SpecReviewAnnotations(doc).listMarks())
      if (!m.releaseChange &&
          _changeKinds.contains(m.markKind) &&
          (author == null || m.authors.contains(author)))
        m.id,
  ];
  if (ids.isEmpty) return (text: text, decided: 0);
  mdDecideMarksInRelease(doc, () => writerFor(doc), {
    for (final id in ids) id: true,
  });
  return (text: doc.content(_scratch) ?? '', decided: ids.length);
}

/// Whether [before] → [after] changes specification text: not only blocks
/// (an answer, a comment) or proposals (`editsSpecificationText`).
bool mdEditsSpecificationText(String before, String after) {
  String clean(String t) =>
      releaseCleanText(removeAnnotationBlocksText(t.replaceAll('\r\n', '\n')));
  return clean(before) != clean(after);
}

/// A block edit [before] → [after] in a release in work (`releaseTextEdit`):
/// an edit of annotations only (an answer, a comment, a proposal) is written
/// as it is; an edit of the text is written as release change marks through
/// the writer — the block's annotations as [after] has them, its text marked
/// against the round original, the proposals it does not touch kept. A text
/// edit that also adds or removes a comment or question block is refused
/// ([MdReleaseRefusal.mixedEdit]).
MdReleaseResult mdReleaseTextEdit(
  String before,
  String after,
  MdReleaseWriterFor writerFor,
) {
  if (!mdEditsSpecificationText(before, after)) {
    return (text: after, refusal: null, detail: null);
  }
  final base = replaceAnnotationBlocksText(
    before.replaceAll('\r\n', '\n'),
    after.replaceAll('\r\n', '\n'),
  );
  if (base == null) {
    return (
      text: null,
      refusal: MdReleaseRefusal.mixedEdit,
      detail: 'mixedEdit',
    );
  }
  final doc = _scratchOf(base);
  try {
    writerFor(doc).setValue(
      _scratch,
      null,
      releaseCleanText(after.replaceAll('\r\n', '\n')),
    );
  } on Object catch (e) {
    return (text: null, refusal: MdReleaseRefusal.refused, detail: '$e');
  }
  return (text: doc.content(_scratch) ?? '', refusal: null, detail: null);
}

/// A line of a quote block (a comment or question block, or a quote of the
/// text): it starts with `>`.
final RegExp _quoteLine = RegExp(r'^[ \t]*>');

/// [mdReleaseTextEdit] for a line [edit] of a document whose lines are
/// [lines] (`releaseLineEdit`, mdbrelanswer1). An answer, an option pick or a
/// proposed answer is posted as the answer's lines only, not its question
/// block, and on that fragment no question block is found, so the answer
/// would be marked. When the first edited line is a quote line, the edit is
/// decided on the whole quote block around the edited lines (the document's
/// lines before and after): an edit of annotations only there is written as
/// it is. Otherwise, and for a text edit, as [mdReleaseTextEdit] decides on
/// the posted lines.
MdReleaseResult mdReleaseLineEdit(
  List<String> lines,
  MdLineEdit edit,
  MdReleaseWriterFor writerFor,
) {
  final startLine = edit.startLine;
  final endLine = edit.endLine;
  if (startLine >= 0 &&
      startLine < lines.length &&
      endLine >= startLine &&
      endLine <= lines.length &&
      _quoteLine.hasMatch(lines[startLine])) {
    var start = startLine;
    while (start > 0 && _quoteLine.hasMatch(lines[start - 1])) {
      start--;
    }
    var end = endLine;
    while (end < lines.length && _quoteLine.hasMatch(lines[end])) {
      end++;
    }
    if (start < startLine || end > endLine) {
      final before = lines.sublist(start, end).join('\n');
      final after = [
        ...lines.sublist(start, startLine),
        ...edit.replacement.split(RegExp(r'\r\n|\r|\n')),
        ...lines.sublist(endLine, end),
      ].join('\n');
      if (!mdEditsSpecificationText(before, after)) {
        return (text: edit.replacement, refusal: null, detail: null);
      }
    }
  }
  return mdReleaseTextEdit(edit.expected, edit.replacement, writerFor);
}
