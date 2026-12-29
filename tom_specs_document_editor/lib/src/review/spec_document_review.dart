// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

import 'package:tom_md_browser_editor/tom_md_browser_editor.dart'
    show MdConflictChoice, applyMdLineEdit, mdbConflictAt, mdbDecisionLineEdit;
import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart';

import '../document/spec_document_controller.dart';
import '../specs_document_editor_trail.dart';

/// The review of a document on its YAML form (`tom_specs_editor_specification.md`
/// §23.2): every review element read and written through the runtime's
/// `SpecReviewAnnotations` on the controller's document — questions and their
/// answers, comments, inline marks and their decisions, tracked changes,
/// conflict decisions and the end of a round. Each write is one undoable
/// review step of the controller ([SpecDocumentController.reviewEdit]), so a
/// host's quick actions and the editor's own controls land alike.
class SpecDocumentReview {
  /// The review of [controller]'s document, written as [author] (a review
  /// member id; null writes no attribution) at [clock]'s time.
  SpecDocumentReview(this.controller, {this.author, String Function()? clock})
    : clock = clock ?? systemReviewTime;

  /// The document's controller.
  final SpecDocumentController controller;

  /// The member id tracked changes and decisions are attributed to.
  final String? author;

  /// The change time written with every write.
  final String Function() clock;

  SpecReviewAnnotations _notes([SpecDocument? document]) =>
      SpecReviewAnnotations(document ?? controller.document, clock: clock);

  /// Every question, comment, mark and conflict, in document order.
  List<SpecReviewAnnotation> list() => _notes().list();

  /// How many of each there are, open and answered.
  SpecReviewAnnotationCounts counts() => _notes().counts();

  /// The inline marks (under [path]), with their `M-<n>` ids.
  List<SpecMarkEntry> listMarks({String? path}) =>
      _notes().listMarks(path: path);

  /// The revision the mark ids of [listMarks] are valid for.
  String marksRevision() => _notes().revision();

  SpecReviewAnnotation _annotation(SpecReviewAnnotationKind kind, String id) {
    for (final a in list()) {
      if (a.kind == kind && a.id == id) return a;
    }
    throw SpecReviewAnnotationError('the document has no ${kind.name} $id');
  }

  /// Writes [op] as one review step. A [typed] write (an answer, a comment,
  /// a tracked change, a rewritten decision) is refused while the document
  /// is read-only; mark and conflict decisions stay possible (`tom_specs_editor_specification.md` §23.2).
  T _write<T>(
    String path,
    String what,
    T Function(SpecReviewAnnotations notes) op, {
    bool typed = false,
  }) {
    if (typed && controller.isReadOnly) throw SpecDocumentReadOnlyError(what);
    specsDocumentEditorTrail('review: $what at $path');
    return controller.reviewEdit(path, (doc) => op(_notes(doc)));
  }

  /// Writes [answer] as the team answer of question [questionId] (an option
  /// letter first when it picks one: `(b) because …`); "" reopens it.
  /// [member] writes that member's individual answer instead.
  void setAnswer(String questionId, String answer, {String? member}) => _write(
    _annotation(SpecReviewAnnotationKind.question, questionId).path,
    'answer $questionId',
    (n) => n.setAnswer(questionId, answer, author: member),
    typed: true,
  );

  /// Adds the comment [text] by [author] (default the review's) after
  /// paragraph [afterParagraph] (-1: before the first) of the value at [path]
  /// / [field]; answers its id, the next free `C-<n>`.
  String insertComment({
    required String path,
    String? field,
    required int afterParagraph,
    required String text,
    String? author,
  }) => _write(
    path,
    'comment',
    (n) => n.insertComment(
      path: path,
      field: field,
      afterParagraph: afterParagraph,
      text: text,
      author: author ?? this.author,
    ),
    typed: true,
  );

  /// Replaces the text of comment [commentId].
  void editComment(String commentId, String text) => _write(
    _annotation(SpecReviewAnnotationKind.comment, commentId).path,
    'edit comment $commentId',
    (n) => n.editComment(commentId, text),
    typed: true,
  );

  /// Removes comment or question [id], once applied.
  void resolve(String id) {
    final a = list().where((a) => a.id == id).firstOrNull;
    if (a == null) {
      throw SpecReviewAnnotationError(
        'the document has no comment or '
        'question $id',
      );
    }
    _write(a.path, 'resolve $id', (n) => n.resolve(id));
  }

  /// Accepts ([accept]) or rejects mark [index] of the value at [path] /
  /// [field].
  void applyMark({
    required String path,
    String? field,
    required int index,
    required bool accept,
  }) => _write(
    path,
    '${accept ? 'accept' : 'reject'} mark $index',
    (n) => n.applyMark(path: path, field: field, index: index, accept: accept),
  );

  /// Decides the marks [decisions] names by id (from [listMarks]).
  SpecMarkReport decideMarks(Map<String, SpecMarkDecision> decisions) {
    final revision = marksRevision();
    final first = listMarks().where((m) => decisions.containsKey(m.id));
    return _write(
      first.isEmpty ? '' : first.first.path,
      'decide ${decisions.length} mark(s)',
      (n) => n.decideMarks(decisions, revision: revision),
    );
  }

  /// Accepts every change mark (under [path]).
  SpecMarkReport acceptAll({String? path}) =>
      _write(path ?? '', 'accept all', (n) => n.acceptAllMarks(path: path));

  /// Rejects every change mark (under [path]).
  SpecMarkReport rejectAll({String? path}) =>
      _write(path ?? '', 'reject all', (n) => n.rejectAllMarks(path: path));

  /// Accepts ([accept]) or rejects every change of [member].
  SpecMarkReport decideByAuthor(String member, {required bool accept}) =>
      decideMarks({
        for (final m in listMarks())
          if (!m.releaseChange &&
              m.authors.contains(member) &&
              (m.markKind == SpecMarkKind.insertion ||
                  m.markKind == SpecMarkKind.deletion ||
                  m.markKind == SpecMarkKind.substitution))
            m.id: accept ? SpecMarkDecision.accept : SpecMarkDecision.reject,
      });

  /// Comments change mark [markId] (quoting the change); answers the
  /// comment's id.
  String commentChange(String markId, String text) => _write(
    _markPath(markId),
    'comment change $markId',
    (n) => n.commentChange(markId, text, author: author),
    typed: true,
  );

  /// Replaces the comment of mark [markId].
  void editMarkComment(String markId, String text) => _write(
    _markPath(markId),
    'edit mark comment $markId',
    (n) => n.editMarkComment(markId, text),
    typed: true,
  );

  String _markPath(String markId) =>
      listMarks().where((m) => m.id == markId).firstOrNull?.path ?? '';

  /// Writes [text] at [path] / [field] as a tracked change against the value
  /// there now, attributed to the review's [author].
  SpecMarkedChange setMarked({
    required String path,
    String? field,
    required String text,
  }) => _write(
    path,
    'tracked change',
    (n) => n.setMarked(path: path, field: field, text: text, author: author),
    typed: true,
  );

  /// Writes [text] — a value whose tracked changes the editor marked itself
  /// (`MdTrackedText.marked`, signed with the [author]'s token) — at [path] /
  /// [field] as it is: the way a tracked edit is written where the value
  /// holds another author's mark or a mark that is no change, which
  /// [setMarked] would re-attribute (an edit inside another author's mark is
  /// a mark of its own beside it).
  void writeTracked({
    required String path,
    String? field,
    required String text,
  }) {
    if (controller.isReadOnly) throw SpecDocumentReadOnlyError('tracked edit');
    specsDocumentEditorTrail('review: tracked edit at $path');
    controller.reviewEdit(
      path,
      (doc) => field == null
          ? doc.setContent(path, text)
          : doc.setFormField(path, field, text),
    );
  }

  /// Writes the decision of conflict [conflictId] on its `**Decision:**`
  /// line (SOM §11.9.8): an alternative `(a)`, the base `(base)`, a
  /// rewritten text, or `open: …` handed back. The runtime applies it when
  /// the round ends ([applyRound]).
  void decideConflict(String conflictId, MdConflictChoice choice) {
    final a = _annotation(SpecReviewAnnotationKind.conflict, conflictId);
    final decision =
        choice.open ??
        choice.text ??
        (choice.letter == null ? null : '(${choice.letter})');
    if (decision == null || decision.trim().isEmpty) {
      throw SpecReviewAnnotationError('no decision for $conflictId');
    }
    _write(
      a.path,
      'decide conflict $conflictId',
      typed: choice.letter == null,
      (n) {
        final doc = controller.document;
        final value =
            (a.field == null
                ? doc.content(a.path)
                : doc.formField(a.path, a.field!)) ??
            '';
        final lines = value.split('\n');
        final conflict = mdbConflictAt(lines, a.line);
        if (conflict == null) {
          throw SpecReviewAnnotationError(
            'conflict $conflictId is not where '
            'it was listed',
          );
        }
        final edit = mdbDecisionLineEdit(lines, conflict, decision.trim()).edit;
        final next = applyMdLineEdit(value, edit).text;
        if (next == null) {
          throw SpecReviewAnnotationError('conflict $conflictId changed');
        }
        if (a.field == null) {
          doc.setContent(a.path, next);
        } else {
          doc.setFormField(a.path, a.field!, next);
        }
      },
    );
  }

  /// Ends the round: every mark accepted, every conflict's decision applied,
  /// every comment, question and conflict block removed (the runtime's
  /// `removeAllAnnotations`). Refused while a conflict is undecided.
  SpecMarkReport applyRound() =>
      _write('', 'apply the round', (n) => n.removeAllAnnotations());
}
