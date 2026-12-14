// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

/// The consolidation of a merged team round (SOM §11.9.8): its conflicts
/// decided, its team answers written (prefilled with the option most
/// members chose, or kept open with a summary of their positions), what is
/// left to decide counted and visited one by one. Every edit is the one the
/// VS Code extension's MD Browser page makes (md_team_review_text.dart) and
/// is checked by reading the result back through `tom_som_dart_runtime`
/// before it is written.
library;

import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart';

import '../md_browser_controller.dart';
import '../md_browser_trail.dart';
import '../model/md_browser_document.dart';
import '../model/md_browser_syntaxes.dart' show mdIsAgentAuthor;
import '../model/md_browser_target.dart';
import 'md_browser_editing.dart';
import 'md_review_text.dart';
import 'md_team_review_text.dart';

/// What is left to decide in a merged round.
class MdUnresolved {
  /// The counts.
  const MdUnresolved(this.conflicts, this.questions, this.changes);

  /// Conflicts without a decision (or decided `open:`).
  final int conflicts;

  /// Questions without a team answer.
  final int questions;

  /// Change marks not yet accepted or rejected.
  final int changes;

  /// Everything left.
  int get total => conflicts + questions + changes;
}

/// The consolidation of a merged team round on the controller.
extension MdTeamReview on MdBrowserController {
  // -------------------------------------------------------------------------
  // Conflicts.
  // -------------------------------------------------------------------------

  /// The conflict block [conflict] (its target), read from its lines, or
  /// null when it is not there.
  MdConflict? conflictAt(MdBrowserTarget conflict) =>
      mdbConflictAt(document.lines, conflict.line);

  /// Decides [conflict] with [choice] as the page does: an alternative, the
  /// base or a rewritten text replaces the paragraph before the block and
  /// the block goes; `open:` (and a structural conflict's choice) is written
  /// on the block's decision line. The runtime must read the result as
  /// decided — the conflict gone, or holding that decision — or nothing is
  /// written.
  Future<MdEditOutcome> decideConflict(
    MdBrowserTarget conflict,
    MdConflictChoice choice,
  ) async {
    if (!canEdit) return const MdEditOutcome.notMade(MdEditProblem.notEditable);
    final typed = choice.letter == null;
    if (typed && readOnly) {
      return const MdEditOutcome.notMade(MdEditProblem.readOnly);
    }
    final c = conflictAt(conflict);
    final edit = c == null ? null : mdbConflictEdit(document.lines, c, choice);
    if (c == null || edit == null) {
      return const MdEditOutcome.notMade(MdEditProblem.notFound);
    }
    final next = applyMdLineEdit(text, edit.edit);
    if (next.text == null) {
      return const MdEditOutcome.notMade(MdEditProblem.fileChanged);
    }
    if (!_readsDecided(next.text!, c.id, edit.decisionOnly)) {
      mdBrowserTrail('conflict ${c.id}: the runtime does not read it decided');
      return MdEditOutcome.notMade(MdEditProblem.notFound, c.id);
    }
    mdBrowserTrail('conflict ${c.id} decided');
    final result = await applyEdit(edit.edit);
    return result.ok
        ? MdEditOutcome.written
        : MdEditOutcome.notMade(MdEditProblem.fileChanged, result.detail);
  }

  /// Whether the runtime reads conflict [id] in [text] as decided: gone
  /// (applied), or — [decisionOnly] — holding a decision.
  static bool _readsDecided(String text, String id, bool decisionOnly) {
    final conflicts = SpecReviewAnnotations(
      SpecDocument()..setContent(kMdBrowserValuePath, text),
    ).list().where((a) => a.kind == SpecReviewAnnotationKind.conflict);
    final it = conflicts.where((a) => a.id == id).firstOrNull;
    return decisionOnly
        ? it != null && it.answer.trim().isNotEmpty
        : it == null;
  }

  /// What Keep open… starts from for [conflict]: its `open:` decision, else
  /// every alternative's members (by name), letter and text.
  String conflictOpenSummary(MdBrowserTarget conflict) {
    final c = conflictAt(conflict);
    if (c == null) return 'open: ';
    if (RegExp(r'^open:', caseSensitive: false).hasMatch(c.decision)) {
      return c.decision;
    }
    return 'open: ${[for (final a in c.alternatives) '${a.members.map(_name).join(', ')} (${a.letter}) '
          '${a.text.replaceAll(RegExp(r'\s*\n\s*'), ' ')}'].join('; ')}';
  }

  String _name(String id) => team?.member(id)?.displayName ?? id;

  // -------------------------------------------------------------------------
  // Team answers.
  // -------------------------------------------------------------------------

  /// The members' individual answers of the question on [questionLine].
  List<MdIndividualAnswer> individualAnswersOf(int questionLine) {
    final m = answerMarkerOf(questionLine);
    return m == null ? const [] : mdbIndividualAnswers(document.lines, m.line);
  }

  /// What the team answer's editor of the question on [questionLine] opens
  /// with: the answer written; else the option most members chose; else
  /// the recommended option; else nothing.
  String teamAnswerInitial(int questionLine, {String? recommended}) {
    final current = answerOf(questionLine);
    if (current.isNotEmpty) return current;
    final most = mdbMostChosen(individualAnswersOf(questionLine));
    if (most.isNotEmpty) return mdbOptionAnswer(most);
    return recommended == null ? '' : mdbOptionAnswer(recommended);
  }

  /// What Keep open… of the question on [questionLine] starts from: its
  /// `open:` answer, else the members' positions by name.
  String questionOpenSummary(int questionLine) {
    final current = answerOf(questionLine);
    if (RegExp(r'^open:', caseSensitive: false).hasMatch(current)) {
      return current;
    }
    return mdbOpenSummary(individualAnswersOf(questionLine), {
      for (final m in team?.members ?? const []) m.id: m.displayName,
    });
  }

  /// Answers [question] `open:` [value] (`open: ` put first when missing):
  /// handed back undecided with the members' positions.
  Future<MdEditOutcome> keepQuestionOpen(
    MdBrowserTarget question,
    String value,
  ) {
    var text = value.trim();
    if (!RegExp(r'^open:', caseSensitive: false).hasMatch(text)) {
      text = 'open: $text';
    }
    return answer(question, text);
  }

  // -------------------------------------------------------------------------
  // What is left.
  // -------------------------------------------------------------------------

  /// The members the document names: the team's, then the authors, voters
  /// and answering members of its marks, answers and conflicts.
  List<String> namedMembers() {
    final ids = <String>[];
    void note(String id) {
      if (id.isNotEmpty && !mdIsAgentAuthor(id) && !ids.contains(id)) {
        ids.add(id);
      }
    }

    for (final m in team?.members ?? const []) {
      note(m.id);
    }
    for (final a in document.annotations) {
      a.authors.forEach(note);
      for (final v in a.votes) {
        note(v.member);
      }
      for (final x in a.answers) {
        x.members.forEach(note);
      }
      for (final x in a.alternatives) {
        x.members.forEach(note);
      }
      if (a.kind == SpecReviewAnnotationKind.comment && a.author != null) {
        note(a.author!);
      }
    }
    return ids;
  }

  /// The targets left to decide, in document order: conflicts without a
  /// decision, questions without a team answer, change marks.
  List<MdBrowserTarget> unresolvedTargets() {
    final targets = MdBrowserTarget.forAnnotations(document.annotations);
    final out = <MdBrowserTarget>[];
    for (var k = 0; k < targets.length; k++) {
      final a = document.annotations[k];
      final left = switch (a.kind) {
        SpecReviewAnnotationKind.conflict =>
          conflictAt(targets[k])?.unresolved ?? false,
        SpecReviewAnnotationKind.question => answerOf(a.line).isEmpty,
        SpecReviewAnnotationKind.mark =>
          !a.releaseChange &&
              (a.markKind == SpecMarkKind.insertion ||
                  a.markKind == SpecMarkKind.deletion ||
                  a.markKind == SpecMarkKind.substitution),
        SpecReviewAnnotationKind.comment => false,
      };
      if (left) out.add(targets[k]);
    }
    return out;
  }

  /// What is left to decide.
  MdUnresolved unresolved() {
    var conflicts = 0, questions = 0, changes = 0;
    for (final t in unresolvedTargets()) {
      switch (t.kind) {
        case MdBrowserItemKind.conflict:
          conflicts++;
        case MdBrowserItemKind.question:
          questions++;
        default:
          changes++;
      }
    }
    return MdUnresolved(conflicts, questions, changes);
  }

  /// The unresolved target after [after] (the first one when [after] is
  /// null or the last), skipping marks of members other than the
  /// [teamFilter]'s; null when nothing is left.
  MdBrowserTarget? nextUnresolved(MdBrowserTarget? after) {
    final filter = teamFilter;
    final all = [
      for (final t in unresolvedTargets())
        if (filter == null || _concerns(t, filter)) t,
    ];
    if (all.isEmpty) return null;
    if (after == null) return all.first;
    for (final t in all) {
      if (t.line > after.line ||
          t.line == after.line && t.index > after.index) {
        return t;
      }
    }
    return all.first;
  }

  /// Whether [t] is [member]'s: a mark of theirs, an alternative or answer
  /// of theirs; conflicts and questions without members count for all.
  bool _concerns(MdBrowserTarget t, String member) {
    final k = MdBrowserTarget.forAnnotations(document.annotations).indexOf(t);
    if (k < 0) return false;
    final a = document.annotations[k];
    final members = [
      ...a.authors,
      for (final x in a.answers) ...x.members,
      for (final x in a.alternatives) ...x.members,
    ];
    return members.isEmpty || members.contains(member);
  }
}
