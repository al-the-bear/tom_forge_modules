// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

/// Every edit the MD Browser makes, as the VS Code extension's MD Browser
/// page makes it: the page's own text functions for answers, proposed
/// answers and comment blocks ([md_review_text.dart]), and the TomSpecs
/// runtime for inline marks, deciding on the block's text as the extension's
/// host does (`src/services/review-marks.ts`). Each is one guarded line edit
/// written through the controller's store.
library;

import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart';

import '../md_browser_controller.dart';
import '../md_browser_trail.dart';
import '../model/md_browser_document.dart';
import '../model/md_browser_target.dart';
import 'md_inline_comments.dart';
import 'md_release_writing.dart';
import 'md_review_text.dart';
import 'md_tracked_text.dart';

/// What deciding one inline mark does.
enum MdMarkAction {
  /// Take a change; remove a highlight or comment, its text staying.
  accept,

  /// Undo a change.
  reject,

  /// Take a comment (or a highlight's comment) out, its text staying.
  remove,
}

/// Why an edit was not made.
enum MdEditProblem {
  /// The browser has no store, or shows no file.
  notEditable,

  /// The document is read-only: nothing is typed into it.
  readOnly,

  /// The item is not in the document (any more).
  notFound,

  /// Nothing would change (the same text, no change marks).
  unchanged,

  /// The runtime refused it (its reason in [MdEditOutcome.detail]).
  refusedByRuntime,

  /// A release change mark: it records what a release changed and is never
  /// decided here.
  releaseChange,

  /// The store refused it: the file changed since it was shown (it is shown
  /// again as it is now).
  fileChanged,

  /// An inline comment refused: [MdEditOutcome.detail] is the
  /// [MdInlineRefusal]'s name.
  passageRefused,

  /// In a release in work: the edit changes the text and adds or removes a
  /// comment or question block at once; they are written one after the
  /// other ([MdEditOutcome.detail] the reason).
  mixedEdit,
}

/// What an edit did.
class MdEditOutcome {
  const MdEditOutcome._(this.problem, this.detail);

  /// The edit was written.
  static const written = MdEditOutcome._(null, null);

  /// The edit was not made, for [problem].
  const MdEditOutcome.notMade(MdEditProblem this.problem, [this.detail]);

  /// Why it was not made, or null when written.
  final MdEditProblem? problem;

  /// The runtime's or the store's words, or null.
  final String? detail;

  /// Whether it was written.
  bool get ok => problem == null;

  @override
  String toString() => ok ? 'written' : 'not made: ${problem!.name}';
}

/// The edits of the MD Browser on its controller.
extension MdBrowserEditing on MdBrowserController {
  List<String> get _lines => document.lines;

  /// Writes [edit] through the store. In a release in work ([release]) a
  /// text edit is first written as release change marks
  /// ([mdReleaseLineEdit], the host's `edit` path); [decided] is a mark
  /// decision the release path has decided already.
  Future<MdEditOutcome> _write(
    MdLineEdit? edit, {
    bool typed = false,
    bool decided = false,
  }) async {
    if (!canEdit) return const MdEditOutcome.notMade(MdEditProblem.notEditable);
    if (typed && readOnly) {
      return const MdEditOutcome.notMade(MdEditProblem.readOnly);
    }
    if (edit == null) {
      return const MdEditOutcome.notMade(MdEditProblem.unchanged);
    }
    if (release != null && !decided) {
      // Decided on the question block the edited lines fall in, not on the
      // posted lines alone: an answer posts only its own lines (mdbrelanswer1).
      final marked = mdReleaseLineEdit(_lines, edit, _releaseWriterFor);
      if (marked.text == null) return _releaseRefused(marked);
      edit = MdLineEdit(
        startLine: edit.startLine,
        endLine: edit.endLine,
        expected: edit.expected,
        replacement: marked.text!,
      );
    }
    final result = await applyEdit(edit);
    return result.ok
        ? MdEditOutcome.written
        : MdEditOutcome.notMade(MdEditProblem.fileChanged, result.detail);
  }

  /// The release's writer for a scratch document, its marks at the time now.
  SpecChangeWriter _releaseWriterFor(SpecDocument document) =>
      release!.writer(document, at: clock(), fallbackAuthor: author);

  static MdEditOutcome _releaseRefused(MdReleaseResult r) {
    mdBrowserTrail('release write refused: ${r.refusal!.name}');
    return switch (r.refusal!) {
      MdReleaseRefusal.mixedEdit => MdEditOutcome.notMade(
        MdEditProblem.mixedEdit,
        r.detail,
      ),
      MdReleaseRefusal.notFound => const MdEditOutcome.notMade(
        MdEditProblem.notFound,
      ),
      MdReleaseRefusal.releaseChange => const MdEditOutcome.notMade(
        MdEditProblem.releaseChange,
      ),
      MdReleaseRefusal.refused => MdEditOutcome.notMade(
        MdEditProblem.refusedByRuntime,
        r.detail,
      ),
    };
  }

  /// The block (start line, end line exclusive) holding [line], or null.
  (int, int)? _blockOf(int line) {
    final b = document.blockAt(line);
    if (b < 0) return null;
    final block = document.blocks[b];
    return (block.startLine, block.endLine + 1);
  }

  // -------------------------------------------------------------------------
  // Answers and proposed answers.
  // -------------------------------------------------------------------------

  /// The team answer's marker of the question whose header is on
  /// [questionLine]: its line and the column after it.
  ({int line, int column})? answerMarkerOf(int questionLine) {
    final block = _blockOf(questionLine);
    if (block == null) return null;
    for (final m in mdbAnswerMarkers(text)) {
      if (m.line >= questionLine && m.line < block.$2) return m;
    }
    return null;
  }

  /// The answer written for the question on [questionLine] ('' when open),
  /// as its answer field shows it.
  String answerOf(int questionLine) {
    final m = answerMarkerOf(questionLine);
    return m == null ? '' : mdbAnswerAt(_lines, m.line, m.column).text;
  }

  /// Writes [answer] as the answer of the question [question] (its target),
  /// recording the change time: what Save of the page's answer field does.
  /// The same answer again changes nothing.
  Future<MdEditOutcome> answer(MdBrowserTarget question, String answer) {
    final m = answerMarkerOf(question.line);
    if (m == null) {
      return Future.value(const MdEditOutcome.notMade(MdEditProblem.notFound));
    }
    final current = mdbAnswerAt(_lines, m.line, m.column);
    if (answer.trim() == current.text.trim()) {
      return Future.value(const MdEditOutcome.notMade(MdEditProblem.unchanged));
    }
    return _write(_answerEdit(m, current.endLine, answer), typed: true);
  }

  /// Answers the question [question] with its option [letter]: what a click
  /// on an option of the page's option list does.
  Future<MdEditOutcome> pickOption(MdBrowserTarget question, String letter) {
    final m = answerMarkerOf(question.line);
    if (m == null) {
      return Future.value(const MdEditOutcome.notMade(MdEditProblem.notFound));
    }
    final current = mdbAnswerAt(_lines, m.line, m.column);
    return _write(
      _answerEdit(m, current.endLine, mdbOptionAnswer(letter)),
      typed: true,
    );
  }

  MdLineEdit _answerEdit(({int line, int column}) m, int end, String value) =>
      MdLineEdit(
        startLine: m.line,
        endLine: end,
        expected: _lines.sublist(m.line, end).join('\n'),
        replacement: mdbWriteAnswer(_lines, m.line, m.column, value, clock()),
      );

  /// The line of the proposed answer of the question on [questionLine], or
  /// null when it has none.
  int? proposalLineOf(int questionLine) {
    final block = _blockOf(questionLine);
    if (block == null) return null;
    for (var i = questionLine; i < block.$2; i++) {
      if (mdbProposedAnswer.hasMatch(_lines[i])) return i;
    }
    return null;
  }

  /// The proposed answer of the question on [questionLine], or null.
  String? proposalOf(int questionLine) {
    final line = proposalLineOf(questionLine);
    return line == null ? null : mdbProposedAnswerAt(_lines, line)?.text;
  }

  /// Settles the proposed answer of [question]: [accept] writes it (or
  /// [edited], the proposal as the user changed it) into the answer, with the
  /// change time; otherwise it is discarded. The proposal goes either way.
  Future<MdEditOutcome> settleProposal(
    MdBrowserTarget question, {
    required bool accept,
    String? edited,
  }) {
    final line = proposalLineOf(question.line);
    if (line == null) {
      return Future.value(const MdEditOutcome.notMade(MdEditProblem.notFound));
    }
    if (edited != null && edited.trim().isEmpty) {
      return Future.value(const MdEditOutcome.notMade(MdEditProblem.unchanged));
    }
    return _write(
      mdbProposalEdit(
        _lines,
        line,
        accept,
        text: edited,
        at: accept ? clock() : null,
      ),
      typed: true,
    );
  }

  // -------------------------------------------------------------------------
  // Comment paragraphs.
  // -------------------------------------------------------------------------

  /// The next comment's id.
  String nextCommentId() => mdbNextCommentId(text, nextCommentNumber);

  /// What the editor of a new comment starts with: the arrow, the next id
  /// and the author, as in the page.
  String commentHead() =>
      '⬆️ **${nextCommentId()}** '
      '${author != null && author!.isNotEmpty ? '($author): ' : ''}';

  /// Adds a comment paragraph after the block holding [line]; [value] is the
  /// editor's text (starting with [commentHead]). Nothing but the head adds
  /// nothing.
  Future<MdEditOutcome> addComment(int line, String value) {
    final block = _blockOf(line);
    if (block == null) {
      return Future.value(const MdEditOutcome.notMade(MdEditProblem.notFound));
    }
    final written = mdbWriteComment(value, nextCommentId(), author, clock());
    if (written.isEmpty) {
      return Future.value(const MdEditOutcome.notMade(MdEditProblem.unchanged));
    }
    final (start, end) = block;
    final source = _lines.sublist(start, end).join('\n');
    // A blank line before the comment, and one after it when the next block
    // starts right away — else that block would continue the quote.
    final next = end < _lines.length ? _lines[end] : null;
    final after = next != null && next.trim().isNotEmpty ? '\n' : '';
    return _write(
      MdLineEdit(
        startLine: start,
        endLine: end,
        expected: source,
        replacement: '$source\n\n$written$after',
      ),
      typed: true,
    );
  }

  /// The text the editor of the comment [comment] (its target) opens with:
  /// its lines without the `> `.
  String? commentText(MdBrowserTarget comment) =>
      mdbCommentAt(_lines, comment.line)?.text;

  /// Writes [value] (the editor's text) as the comment [comment]; an empty
  /// comment removes it.
  Future<MdEditOutcome> editComment(MdBrowserTarget comment, String value) {
    final c = mdbCommentAt(_lines, comment.line);
    if (c == null) {
      return Future.value(const MdEditOutcome.notMade(MdEditProblem.notFound));
    }
    if (value == c.text) {
      return Future.value(const MdEditOutcome.notMade(MdEditProblem.unchanged));
    }
    final written = mdbWriteComment(value, nextCommentId(), author, clock());
    if (written.isEmpty) return removeComment(comment);
    return _write(
      MdLineEdit(
        startLine: c.startLine,
        endLine: c.endLine,
        expected: _lines.sublist(c.startLine, c.endLine).join('\n'),
        replacement: written,
      ),
      typed: true,
    );
  }

  /// Removes the comment [comment] with the blank line around it.
  Future<MdEditOutcome> removeComment(MdBrowserTarget comment) {
    final lines = _lines;
    final c = mdbCommentAt(lines, comment.line);
    if (c == null) {
      return Future.value(const MdEditOutcome.notMade(MdEditProblem.notFound));
    }
    final start = c.startLine > 0 && lines[c.startLine - 1].trim().isEmpty
        ? c.startLine - 1
        : c.startLine;
    final end = c.endLine < lines.length && lines[c.endLine].trim().isEmpty
        ? c.endLine + 1
        : c.endLine;
    return _write(
      MdLineEdit(
        startLine: start,
        endLine: end,
        expected: lines.sublist(start, end).join('\n'),
        replacement: '',
      ),
      typed: true,
    );
  }

  // -------------------------------------------------------------------------
  // Inline marks, through the runtime.
  // -------------------------------------------------------------------------

  /// The runtime's entry of the mark [mark], and its block's lines and the
  /// entry's occurrence among the block's marks of the same markup.
  ({SpecMarkEntry entry, int start, int end, int occurrence})? _markAt(
    MdBrowserTarget mark,
  ) {
    final targets = MdBrowserTarget.forAnnotations(
      document.annotations,
    ).where((t) => t.kind == MdBrowserItemKind.mark).toList();
    final k = targets.indexOf(mark);
    if (k < 0) return null;
    final entries = _notes(text).listMarks();
    if (k >= entries.length) return null;
    final entry = entries[k];
    final block = _blockOf(mark.line);
    if (block == null) return null;
    var occurrence = 0;
    for (var i = 0; i < k; i++) {
      if (entries[i].markup == entry.markup && targets[i].line >= block.$1) {
        occurrence++;
      }
    }
    return (
      entry: entry,
      start: block.$1,
      end: block.$2,
      occurrence: occurrence,
    );
  }

  static SpecReviewAnnotations _notes(
    String value, [
    String Function()? clock,
  ]) => SpecReviewAnnotations(
    SpecDocument()..setContent(kMdBrowserValuePath, value),
    clock: clock,
  );

  /// Decides the mark [mark]: accepted, rejected or (a comment) removed, by
  /// the runtime on its block's text.
  ///
  /// In a release in work ([release]) an accepted change proposal becomes a
  /// release change mark naming the release's change items
  /// ([mdDecideMarkInRelease], the host's `decideMarkInRelease`).
  Future<MdEditOutcome> decideMark(MdBrowserTarget mark, MdMarkAction action) {
    if (release != null) {
      return _decideMarkInRelease(mark, accept: action != MdMarkAction.reject);
    }
    return _onMark(mark, (notes, id) {
      notes.decideMarks({
        id: action == MdMarkAction.reject
            ? SpecMarkDecision.reject
            : SpecMarkDecision.accept,
      }, revision: notes.revision());
    });
  }

  Future<MdEditOutcome> _decideMarkInRelease(
    MdBrowserTarget mark, {
    required bool accept,
  }) async {
    if (!canEdit) return const MdEditOutcome.notMade(MdEditProblem.notEditable);
    final at = _markAt(mark);
    if (at == null) return const MdEditOutcome.notMade(MdEditProblem.notFound);
    if (at.entry.releaseChange) {
      return const MdEditOutcome.notMade(MdEditProblem.releaseChange);
    }
    final block = _lines.sublist(at.start, at.end).join('\n');
    final MdReleaseResult decided;
    try {
      decided = mdDecideMarkInRelease(
        block,
        markup: at.entry.markup,
        occurrence: at.occurrence,
        accept: accept,
        writerFor: _releaseWriterFor,
        plain: (text) {
          final notes = _notes(text, clock);
          final same = notes
              .listMarks()
              .where((m) => m.markup == at.entry.markup)
              .toList();
          notes.decideMarks({
            same[at.occurrence].id: accept
                ? SpecMarkDecision.accept
                : SpecMarkDecision.reject,
          }, revision: notes.revision());
          return notes.doc.content(kMdBrowserValuePath) ?? '';
        },
      );
    } on SpecReviewAnnotationError catch (e) {
      mdBrowserTrail('mark refused by the runtime: ${e.message}');
      return MdEditOutcome.notMade(MdEditProblem.refusedByRuntime, e.message);
    }
    if (decided.text == null) return _releaseRefused(decided);
    return _write(
      MdLineEdit(
        startLine: at.start,
        endLine: at.end,
        expected: block,
        replacement: decided.text!,
      ),
      decided: true,
    );
  }

  /// Writes [comment] as the change comment of the change mark [mark]
  /// (quoting the change, SOM §11.9.3).
  Future<MdEditOutcome> commentOnMark(MdBrowserTarget mark, String comment) =>
      _onMark(
        mark,
        (notes, id) =>
            notes.commentChange(id, comment.trim(), revision: notes.revision()),
        typed: true,
      );

  /// Replaces the comment of the mark [mark] (a comment mark, a change
  /// comment, a commented highlight) with [comment].
  Future<MdEditOutcome> editMarkComment(MdBrowserTarget mark, String comment) =>
      _onMark(
        mark,
        (notes, id) => notes.editMarkComment(
          id,
          comment.trim(),
          revision: notes.revision(),
        ),
        typed: true,
      );

  Future<MdEditOutcome> _onMark(
    MdBrowserTarget mark,
    void Function(SpecReviewAnnotations notes, String id) change, {
    bool typed = false,
  }) async {
    if (!canEdit) return const MdEditOutcome.notMade(MdEditProblem.notEditable);
    if (typed && readOnly) {
      return const MdEditOutcome.notMade(MdEditProblem.readOnly);
    }
    final at = _markAt(mark);
    if (at == null) return const MdEditOutcome.notMade(MdEditProblem.notFound);
    if (at.entry.releaseChange) {
      return const MdEditOutcome.notMade(MdEditProblem.releaseChange);
    }
    final block = _lines.sublist(at.start, at.end).join('\n');
    final notes = _notes(block, clock);
    final same = notes
        .listMarks()
        .where((m) => m.markup == at.entry.markup)
        .toList();
    if (at.occurrence >= same.length) {
      return const MdEditOutcome.notMade(MdEditProblem.notFound);
    }
    try {
      change(notes, same[at.occurrence].id);
    } on SpecReviewAnnotationError catch (e) {
      mdBrowserTrail('mark refused by the runtime: ${e.message}');
      return MdEditOutcome.notMade(MdEditProblem.refusedByRuntime, e.message);
    }
    // The host writes a mark's decision or comment as the runtime does,
    // without its edit path ([decided]).
    return _write(
      MdLineEdit(
        startLine: at.start,
        endLine: at.end,
        expected: block,
        replacement: notes.doc.content(kMdBrowserValuePath) ?? '',
      ),
      decided: true,
    );
  }

  /// Accepts or rejects every change mark of the document ([author]: only
  /// the changes that member made); highlights, comments and release change
  /// marks stay.
  Future<MdEditOutcome> decideAllChanges({
    required bool accept,
    String? author,
  }) async {
    if (!canEdit) return const MdEditOutcome.notMade(MdEditProblem.notEditable);
    final value = text;
    ({String text, int decided}) plain() {
      final notes = _notes(value, clock);
      final ids = [
        for (final m in notes.listMarks())
          if (_isReviewChange(m) &&
              (author == null || m.authors.contains(author)))
            m.id,
      ];
      if (ids.isEmpty) return (text: value, decided: 0);
      notes.decideMarks({
        for (final id in ids)
          id: accept ? SpecMarkDecision.accept : SpecMarkDecision.reject,
      }, revision: notes.revision());
      return (
        text: notes.doc.content(kMdBrowserValuePath) ?? '',
        decided: ids.length,
      );
    }

    final ({String text, int decided}) result;
    try {
      // In a release in work accepting writes each proposal as a release
      // change mark (the host's `decideChangesInRelease`).
      result = release == null
          ? plain()
          : mdDecideChangesInRelease(
              value,
              accept: accept,
              writerFor: _releaseWriterFor,
              plainReject: plain,
              author: author,
            );
    } on Object catch (e) {
      mdBrowserTrail('decide all refused: $e');
      return MdEditOutcome.notMade(MdEditProblem.refusedByRuntime, '$e');
    }
    if (result.decided == 0) {
      return const MdEditOutcome.notMade(MdEditProblem.unchanged);
    }
    return _write(
      MdLineEdit(
        startLine: 0,
        endLine: _lines.length,
        expected: value,
        replacement: result.text,
      ),
      decided: true,
    );
  }

  static bool _isReviewChange(SpecMarkEntry m) =>
      !m.releaseChange &&
      (m.markKind == SpecMarkKind.insertion ||
          m.markKind == SpecMarkKind.deletion ||
          m.markKind == SpecMarkKind.substitution);

  // -------------------------------------------------------------------------
  // Inline comments (md_inline_comments.dart), each read back through the
  // runtime before it is written.
  // -------------------------------------------------------------------------

  /// The inline comments of block [block] (its index), in order.
  List<MdInlineThread> inlineThreadsOf(int block) =>
      document.blocks[block].kind == MdBlockKind.markdown
      ? mdInlineThreads(document.blocks[block].text)
      : const [];

  /// The block and thread the inline comment [thread] (its first mark's
  /// target) is.
  (int, MdInlineThread)? _threadAt(MdBrowserTarget thread) {
    final b = document.blockAt(thread.line);
    if (b < 0) return null;
    final k = document.blocks[b].marks.indexOf(thread);
    for (final t in inlineThreadsOf(b)) {
      if (t.markIndex == k) return (b, t);
    }
    return null;
  }

  /// The target of the inline comment [t] of block [block].
  MdBrowserTarget? threadTarget(int block, MdInlineThread t) {
    final marks = document.blocks[block].marks;
    return t.markIndex < marks.length ? marks[t.markIndex] : null;
  }

  static MdEditOutcome _refused(MdInlineRefusal r) =>
      MdEditOutcome.notMade(MdEditProblem.passageRefused, r.name);

  /// Writes block [b]'s text as [next] when the runtime reads [check] in it.
  Future<MdEditOutcome> _writeBlock(
    int b,
    String next,
    bool Function(List<SpecMarkEntry> before, List<SpecMarkEntry> after) check,
  ) {
    final block = document.blocks[b];
    final before = _notes(block.text).listMarks();
    final after = _notes(next).listMarks();
    if (!check(before, after)) {
      // The runtime does not read the new mark: it is in code.
      return Future.value(_refused(MdInlineRefusal.inCode));
    }
    return _write(
      MdLineEdit(
        startLine: block.startLine,
        endLine: block.endLine + 1,
        expected: block.text,
        replacement: next,
      ),
      typed: true,
    );
  }

  /// Comments on the passage [selected] (the text selected in the rendered
  /// block holding [line]) with [comment], signed with [author] and the time:
  /// `{== passage ==}{>> comment <<}{@author time}`. Refused in code, across
  /// a blank line or another mark, or when the passage is not found once in
  /// the block's text ([occurrence] of [renderedCount] when the rendered
  /// block holds it more than once).
  Future<MdEditOutcome> addInlineComment(
    int line,
    String selected,
    String comment, {
    int occurrence = 0,
    int renderedCount = 1,
  }) async {
    if (!canEdit) return const MdEditOutcome.notMade(MdEditProblem.notEditable);
    if (readOnly) return const MdEditOutcome.notMade(MdEditProblem.readOnly);
    final b = document.blockAt(line);
    if (b < 0) return const MdEditOutcome.notMade(MdEditProblem.notFound);
    final block = document.blocks[b];
    if (block.kind != MdBlockKind.markdown) {
      return _refused(MdInlineRefusal.inCode);
    }
    if (selected.trim().isEmpty) {
      return _refused(MdInlineRefusal.emptySelection);
    }
    final at = mdLocateSelection(
      block.text,
      selected,
      occurrence: occurrence,
      renderedCount: renderedCount,
    );
    if (at == null) return _refused(MdInlineRefusal.notFound);
    final written = mdCommentPassage(
      block.text,
      at.start,
      at.end,
      comment,
      mdInlineToken(author, clock()),
    );
    if (written.text == null) return _refused(written.refusal!);
    final note = comment.trim();
    return _writeBlock(
      b,
      written.text!,
      (before, after) =>
          after.length == before.length + 1 &&
          after.any(
            (m) => m.markKind == SpecMarkKind.highlight && m.comment == note,
          ),
    );
  }

  /// Answers the inline comment [thread] with [reply], signed with [author]
  /// and the time: a comment mark right after the thread.
  Future<MdEditOutcome> answerInlineComment(
    MdBrowserTarget thread,
    String reply,
  ) async {
    if (!canEdit) return const MdEditOutcome.notMade(MdEditProblem.notEditable);
    if (readOnly) return const MdEditOutcome.notMade(MdEditProblem.readOnly);
    final at = _threadAt(thread);
    if (at == null) return const MdEditOutcome.notMade(MdEditProblem.notFound);
    final text = reply.trim();
    if (text.isEmpty) return _refused(MdInlineRefusal.emptyComment);
    if (mdbMarkDelimiter.hasMatch(text)) {
      return _refused(MdInlineRefusal.delimiter);
    }
    if (RegExp(r'\n[ \t]*\n').hasMatch(text)) {
      return _refused(MdInlineRefusal.blankLine);
    }
    final (b, t) = at;
    final next = mdAnswerThread(
      document.blocks[b].text,
      t,
      text,
      mdInlineToken(author, clock()),
    );
    return _writeBlock(
      b,
      next,
      (before, after) =>
          after.length == before.length + 1 &&
          after.any(
            (m) => m.markKind == SpecMarkKind.comment && m.comment == text,
          ),
    );
  }

  /// Resolves the inline comment [thread]: the highlight goes, the comment
  /// stays quoting its passage with `| resolved`, its answers after it.
  Future<MdEditOutcome> resolveInlineComment(MdBrowserTarget thread) =>
      _changeThread(thread, resolve: true);

  /// Opens the resolved inline comment [thread] again: its passage
  /// highlighted, the comment on it.
  Future<MdEditOutcome> reopenInlineComment(MdBrowserTarget thread) =>
      _changeThread(thread, resolve: false);

  Future<MdEditOutcome> _changeThread(
    MdBrowserTarget thread, {
    required bool resolve,
  }) async {
    if (!canEdit) return const MdEditOutcome.notMade(MdEditProblem.notEditable);
    final at = _threadAt(thread);
    if (at == null) return const MdEditOutcome.notMade(MdEditProblem.notFound);
    final (b, t) = at;
    if (t.resolved == resolve) {
      return const MdEditOutcome.notMade(MdEditProblem.unchanged);
    }
    final text = document.blocks[b].text;
    final next = resolve ? mdResolveThread(text, t) : mdReopenThread(text, t);
    return _writeBlock(
      b,
      next,
      (before, after) =>
          after.length == before.length &&
          after.any(
            (m) => resolve
                ? m.markKind == SpecMarkKind.comment &&
                      mdResolvedQuote.hasMatch(m.comment ?? '')
                : m.markKind == SpecMarkKind.highlight &&
                      m.comment == t.comment,
          ),
    );
  }

  /// Removes the inline comment [thread] with its answers, its passage
  /// staying: the runtime takes its marks out.
  Future<MdEditOutcome> removeInlineComment(MdBrowserTarget thread) async {
    if (!canEdit) return const MdEditOutcome.notMade(MdEditProblem.notEditable);
    final at = _threadAt(thread);
    if (at == null) return const MdEditOutcome.notMade(MdEditProblem.notFound);
    final (b, t) = at;
    final block = document.blocks[b];
    final notes = _notes(block.text, clock);
    final marks = notes.listMarks();
    notes.decideMarks({
      for (var k = t.markIndex; k <= t.markIndex + t.replies.length; k++)
        marks[k].id: SpecMarkDecision.accept,
    }, revision: notes.revision());
    return _write(
      MdLineEdit(
        startLine: block.startLine,
        endLine: block.endLine + 1,
        expected: block.text,
        replacement: notes.doc.content(kMdBrowserValuePath) ?? '',
      ),
    );
  }

  /// The change marks a decide-all takes ([author]: only that member's).
  int changeCount({String? author}) => [
    for (final m in _notes(text).listMarks())
      if (_isReviewChange(m) && (author == null || m.authors.contains(author)))
        m,
  ].length;

  /// The members who made change marks the document still holds, in order.
  List<String> changeAuthors() => {
    for (final m in _notes(text).listMarks())
      if (_isReviewChange(m)) ...m.authors,
  }.toList();

  // -------------------------------------------------------------------------
  // Edit mode: a block edited in place, its changes tracked or made.
  // -------------------------------------------------------------------------

  /// Whether block [b] is edited in place in edit mode: text and display
  /// math; questions, comments and conflicts have their own editors.
  bool blockEditable(int b) {
    if (!canEdit || readOnly || b < 0 || b >= document.blocks.length) {
      return false;
    }
    final kind = document.blocks[b].kind;
    return kind == MdBlockKind.markdown || kind == MdBlockKind.math;
  }

  /// Block [b]'s text to be edited with track changes, the typed changes
  /// attributed to [author].
  MdTrackedText trackedBlock(int b) =>
      MdTrackedText.parse(document.blocks[b].text, author: author);

  /// Writes block [b] as [value] (track changes off): the change is made.
  /// [source] is the block's text the editor opened with.
  Future<MdEditOutcome> editBlock(int b, String source, String value) =>
      _write(_blockEdit(b, source, value), typed: true);

  /// Writes block [b] with the changes typed in [edited] (track changes on):
  /// each marked against the text before it by the runtime and signed with
  /// [author] and the time. [source] is the block's text the editor opened
  /// with.
  Future<MdEditOutcome> editBlockTracked(
    int b,
    String source,
    MdTrackedText edited,
  ) {
    final value = edited.marked(mdInlineToken(author, clock()));
    mdBrowserTrail('tracked edit of block $b');
    return _write(_blockEdit(b, source, value), typed: true);
  }

  MdLineEdit? _blockEdit(int b, String source, String value) {
    if (b < 0 || b >= document.blocks.length || value == source) return null;
    final block = document.blocks[b];
    return MdLineEdit(
      startLine: block.startLine,
      endLine: block.endLine + 1,
      expected: source,
      replacement: value,
    );
  }
}
