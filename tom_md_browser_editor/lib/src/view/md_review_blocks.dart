// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

import 'package:flutter/material.dart';
import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart';

import '../model/md_browser_document.dart';
import 'md_block_renderer.dart';
import 'md_review_actions.dart';

/// The lines of a quote block with one level of `>` removed.
List<String> _unquote(String text) => [
  for (final l in text.split('\n')) l.replaceFirst(RegExp(r'^ {0,3}> ?'), ''),
];

final _option = RegExp(r'^\s*[-*]\s+(\*\*)?\(([a-z])\)(\*\*)?\s*(.*)$');
final _answer = RegExp(r'^\*\*Answer(?: \(([^)]*)\))?:\*\*\s*(.*)$');
final _proposal = RegExp(
  r'^\*\*Proposed answer\*\*\s*\(([^,()]*),\s*([^()]*)\):\s*(.*)$',
);
final _header = RegExp(
  r'^\*\*(?:❓\s*)?(?:★\s*)?[A-Z][A-Z0-9]*-\d+[^*]*:\*\*\s*(.*)$',
);

/// The card every review block is drawn in: a coloured bar on the left.
Widget _card(
  BuildContext context,
  Color accent,
  Key key,
  List<Widget> children,
) {
  final theme = Theme.of(context);
  return Container(
    key: key,
    margin: const EdgeInsets.symmetric(vertical: 6),
    padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
    decoration: BoxDecoration(
      color: theme.colorScheme.surfaceContainerLow,
      border: Border(left: BorderSide(color: accent, width: 4)),
      borderRadius: BorderRadius.circular(4),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    ),
  );
}

Widget _badge(BuildContext context, String text, Color color) => Container(
  margin: const EdgeInsets.only(right: 8),
  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
  decoration: BoxDecoration(
    color: color.withValues(alpha: 0.15),
    borderRadius: BorderRadius.circular(4),
  ),
  child: Text(
    text,
    style: Theme.of(context).textTheme.labelMedium?.copyWith(
      color: color,
      fontWeight: FontWeight.w600,
    ),
  ),
);

/// A question block: each question with its options (the recommended one
/// starred, the chosen one checked), the members' answers with their chips,
/// the team answer, and a proposed answer.
Widget mdQuestionBlock(MdBlockRenderer r, MdBrowserBlock block) {
  final context = r.context;
  final lines = _unquote(block.text);
  final questions = block.annotations
      .where((a) => a.kind == SpecReviewAnnotationKind.question)
      .toList();
  final children = <Widget>[];
  final firstLine = questions.first.line - block.startLine;
  if (firstLine > 0) {
    children.add(r.column(r.parse(lines.sublist(0, firstLine))));
  }
  for (var q = 0; q < questions.length; q++) {
    final a = questions[q];
    final from = a.line - block.startLine;
    final to = q + 1 < questions.length
        ? questions[q + 1].line - block.startLine
        : lines.length;
    children.add(_question(r, a, lines.sublist(from, to)));
  }
  final open = questions.any((a) => a.open);
  return _card(
    context,
    open ? r.ctx.style.open : r.ctx.style.answered,
    ValueKey('md-question-${questions.first.id ?? block.startLine}'),
    children,
  );
}

Widget _question(
  MdBlockRenderer r,
  SpecReviewAnnotation a,
  List<String> lines,
) {
  final context = r.context;
  final style = r.ctx.style;
  final theme = Theme.of(context);
  final chosen = RegExp(r'^\(?([a-z])\)').firstMatch(a.answer.trim())?.group(1);
  final text = <String>[];
  final extras = <String>[];
  final options = <(String, bool, String)>[];
  final individual = <(List<String>, String)>[];
  String? team;
  (String, String, String)? proposal;
  var inAnswer = false;
  for (var i = 0; i < lines.length; i++) {
    final l = lines[i];
    if (i == 0) {
      final h = _header.firstMatch(l.trim());
      text.add(h?.group(1) ?? l);
      continue;
    }
    final o = _option.firstMatch(l);
    final ans = _answer.firstMatch(l.trim());
    final prop = _proposal.firstMatch(l.trim());
    if (prop != null) {
      proposal = (prop.group(1)!.trim(), prop.group(2)!.trim(), prop.group(3)!);
      inAnswer = false;
    } else if (ans != null) {
      final who = ans.group(1);
      final members = who == null || RegExp(r'^\d{4}-').hasMatch(who)
          ? null
          : who.split(',').map((m) => m.trim()).toList();
      if (members == null) {
        team = ans.group(2);
      } else {
        individual.add((members, ans.group(2)!));
      }
      inAnswer = true;
    } else if (o != null) {
      options.add((o.group(2)!, o.group(1) != null, o.group(4)!));
      inAnswer = false;
    } else if (l.trim().isEmpty) {
      inAnswer = false;
    } else if (inAnswer) {
      if (individual.isNotEmpty && team == null) {
        final last = individual.removeLast();
        individual.add((last.$1, '${last.$2}\n$l'));
      } else {
        team = '${team ?? ''}\n$l';
      }
    } else if (options.isEmpty) {
      text.add(l);
    } else {
      extras.add(l);
    }
  }
  r.ctx.log?.add([
    'question',
    a.id,
    options.map((o) => o.$1).join(),
    a.recommended,
    a.open ? null : a.answer.trim(),
    proposal == null ? null : 'proposed',
  ]);
  final body = r.body;
  final actions = r.ctx.actions;
  final answerLabel = r.ctx.texts.text('review.answerText.label');
  final proposalLabel = proposal == null
      ? null
      : r.ctx.texts.text(
          'review.proposedAnswerText.label',
          params: {'source': proposal.$1, 'date': proposal.$2},
        );
  return Padding(
    key: ValueKey('md-question-item-${a.id}'),
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _badge(
              context,
              '❓ ${a.id ?? ''}',
              a.open ? style.open : style.answered,
            ),
            if (a.topic != null)
              Flexible(
                child: Text(
                  a.topic!,
                  style: body.copyWith(fontWeight: FontWeight.w600),
                ),
              ),
          ],
        ),
        if (text.join().trim().isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: r.paragraphOf(r.parseInline(text.join('\n').trim()), body),
          ),
        for (final (letter, bold, optionText) in options)
          _tappable(
            'review.answerIconButton',
            actions,
            actions?.texts.text('review.optionTooltip.tooltip'),
            () => actions!.onOption(a.line, letter),
            Padding(
              key: ValueKey('md-option-${a.id}-$letter'),
              padding: const EdgeInsets.only(top: 3, left: 4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    letter == chosen
                        ? Icons.check_circle
                        : (bold || a.recommended == letter)
                        ? Icons.star
                        : Icons.radio_button_unchecked,
                    size: 16,
                    color: letter == chosen
                        ? style.answered
                        : (bold || a.recommended == letter)
                        ? style.open
                        : theme.colorScheme.outline,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: r.paragraphOf(
                      [
                        ...r.parseInline('($letter) '),
                        ...r.parseInline(optionText),
                      ],
                      bold || a.recommended == letter
                          ? body.copyWith(fontWeight: FontWeight.w600)
                          : body,
                    ),
                  ),
                ],
              ),
            ),
          ),
        if (extras.isNotEmpty) r.column(r.parse(extras)),
        for (final (members, answer) in individual)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                for (final m in members) r.chip(m),
                r.paragraphOf(r.parseInline(answer), body),
              ],
            ),
          ),
        _tappable(
          'review.answerIconButton',
          actions,
          actions?.texts.text('review.answerIconButton.tooltip'),
          () => actions!.onAnswer(r.blockIndex, a.line),
          Container(
            key: ValueKey('md-answer-${a.id}'),
            margin: const EdgeInsets.only(top: 6),
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              border: Border.all(
                color: a.open ? style.open : style.answered,
                width: 1,
              ),
              borderRadius: BorderRadius.circular(4),
            ),
            child: (team ?? '').trim().isEmpty
                ? Text(
                    r.ctx.texts.text('review.openQuestionText.label'),
                    style: body.copyWith(
                      fontStyle: FontStyle.italic,
                      color: theme.colorScheme.outline,
                    ),
                  )
                : r.paragraphOf([
                    ...r.parseInline('**$answerLabel:** '),
                    ...r.parseInline(team!.trim()),
                  ], body),
          ),
        ),
        if (proposal != null)
          Container(
            key: ValueKey('md-proposal-${a.id}'),
            margin: const EdgeInsets.only(top: 6),
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: style.comment.withValues(alpha: 0.08),
              border: Border.all(color: style.comment),
              borderRadius: BorderRadius.circular(4),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: r.paragraphOf([
                    ...r.parseInline('**$proposalLabel** '),
                    ...r.parseInline(proposal.$3),
                  ], body),
                ),
                if (actions != null) ...[
                  actions.iconButton(
                    'review.acceptProposalIconButton',
                    actions.texts.text(
                      'review.acceptProposalIconButton.tooltip',
                    ),
                    Icons.check,
                    () => actions.onProposal(r.blockIndex, a.line, 'accept'),
                    typed: true,
                  ),
                  actions.iconButton(
                    'review.editProposalIconButton',
                    actions.texts.text('review.editProposalIconButton.tooltip'),
                    Icons.edit_outlined,
                    () => actions.onProposal(r.blockIndex, a.line, 'edit'),
                    typed: true,
                  ),
                  actions.iconButton(
                    'review.discardProposalIconButton',
                    actions.texts.text(
                      'review.discardProposalIconButton.tooltip',
                    ),
                    Icons.delete_outline,
                    () => actions.onProposal(r.blockIndex, a.line, 'discard'),
                    typed: true,
                  ),
                ],
              ],
            ),
          ),
      ],
    ),
  );
}

/// [child], answering a tap with [onTap] when [actions] are given and the
/// element [id] may be used ([tooltip] says what a tap does).
Widget _tappable(
  String id,
  MdReviewActions? actions,
  String? tooltip,
  VoidCallback onTap,
  Widget child,
) {
  if (actions == null) return child;
  final grade = actions.grade(id, typed: true);
  if (!grade.isInteractive) return child;
  return Tooltip(
    message: tooltip ?? '',
    waitDuration: const Duration(milliseconds: 600),
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(4),
      child: child,
    ),
  );
}

/// A comment paragraph: its id, author chip and time, and its text.
Widget mdCommentBlock(MdBlockRenderer r, MdBrowserBlock block) {
  final a = block.annotations.firstWhere(
    (a) => a.kind == SpecReviewAnnotationKind.comment,
  );
  r.ctx.log?.add(['comment', a.id, a.author]);
  final context = r.context;
  final style = r.ctx.style;
  return _card(
    context,
    style.comment,
    ValueKey('md-comment-${a.id ?? block.startLine}'),
    [
      Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          _badge(context, '⬆️ ${a.id ?? ''}', style.comment),
          if (a.author != null && !mdIsAgentAuthor(a.author!))
            r.chip(a.author!),
          if (a.changedAt != null)
            Text(a.changedAt!, style: Theme.of(context).textTheme.labelSmall),
          if (r.ctx.actions case final actions?) ...[
            actions.iconButton(
              'review.editCommentIconButton',
              actions.texts.text('review.editCommentIconButton.tooltip'),
              Icons.edit_outlined,
              () => actions.onEditComment(r.blockIndex, a.line),
              typed: true,
            ),
            actions.iconButton(
              'review.removeCommentIconButton',
              actions.texts.text('review.removeCommentIconButton.tooltip'),
              Icons.delete_outline,
              () => actions.onRemoveComment(a.line),
              typed: true,
            ),
          ],
        ],
      ),
      Padding(
        padding: const EdgeInsets.only(top: 4),
        child: r.column(r.parse(a.text.split('\n'))),
      ),
    ],
  );
}

/// A conflict block of a merged round: the base, each alternative with its
/// members, and the decision.
Widget mdConflictBlock(MdBlockRenderer r, MdBrowserBlock block) {
  final a = block.annotations.firstWhere(
    (a) => a.kind == SpecReviewAnnotationKind.conflict,
  );
  r.ctx.log?.add([
    'conflict',
    a.id,
    a.alternatives.map((x) => x.letter).join(),
    a.open ? null : a.answer.trim(),
  ]);
  final context = r.context;
  final style = r.ctx.style;
  final body = r.body;
  Widget row(String label, List<String> members, String text) => Padding(
    padding: const EdgeInsets.only(top: 4),
    child: Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text('$label ', style: body.copyWith(fontWeight: FontWeight.w600)),
        for (final m in members) r.chip(m),
        r.paragraphOf(r.parseInline(text), body),
      ],
    ),
  );
  return _card(
    context,
    a.open ? style.open : style.answered,
    ValueKey('md-conflict-${a.id ?? block.startLine}'),
    [
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _badge(
            context,
            '⚖️ ${a.id ?? ''}',
            a.open ? style.open : style.answered,
          ),
          if (a.topic != null)
            Flexible(
              child: Text(
                a.topic!,
                style: body.copyWith(fontWeight: FontWeight.w600),
              ),
            ),
        ],
      ),
      if (a.text.trim().isNotEmpty)
        r.paragraphOf(r.parseInline(a.text.trim()), body),
      row('(base)', const [], a.base),
      for (final alt in a.alternatives)
        row('(${alt.letter})', alt.members, alt.text),
      Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Text(
          a.open
              ? r.ctx.texts.text('review.undecidedText.label')
              : r.ctx.texts.text(
                  'review.decisionText.label',
                  params: {'decision': a.answer.trim()},
                ),
          style: body.copyWith(fontStyle: FontStyle.italic),
        ),
      ),
    ],
  );
}

/// The block widget of [block] in [r].
Widget mdReviewOrMarkdown(MdBlockRenderer r, MdBrowserBlock block) =>
    switch (block.kind) {
      MdBlockKind.question => mdQuestionBlock(r, block),
      MdBlockKind.comment => mdCommentBlock(r, block),
      MdBlockKind.conflict => mdConflictBlock(r, block),
      MdBlockKind.math => r.displayMath(
        block.text.trim().replaceAll(RegExp(r'^\$\$|\$\$$'), ''),
      ),
      MdBlockKind.markdown =>
        (r
              ..heading = block.heading
              ..blockLines = block.markdown.split('\n')
              ..blockStart = block.startLine)
            .column(r.parse(block.markdown.split('\n'))),
    };
