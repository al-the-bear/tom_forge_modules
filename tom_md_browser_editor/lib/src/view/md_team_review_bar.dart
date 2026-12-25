// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../editing/md_browser_editing.dart';
import '../editing/md_team_review.dart';
import '../md_browser_controller.dart';
import '../model/md_review_round.dart';
import 'md_browser_style.dart';

/// The consolidation of a merged team round (SOM §11.9.8) above a
/// [MdBrowserController]'s view, for a host to place where it likes: the
/// round's state and merge report (when [MdBrowserController.loadReviewRound]
/// found one), the legend of the members — each chip in the member's
/// colour, a tap showing only that member's marks, comments and answers,
/// Accept and Reject of all of a member's changes —, the counter of what is
/// left to decide and Next unresolved. Shown while the document names
/// members or holds conflicts.
class MdTeamReviewBar extends StatelessWidget {
  /// The bar of [controller].
  const MdTeamReviewBar({super.key, required this.controller});

  /// The browser.
  final MdBrowserController controller;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controller,
    builder: (context, _) {
      final c = controller;
      final left = c.unresolved();
      final members = c.namedMembers();
      if (members.isEmpty && left.conflicts == 0) {
        return const SizedBox.shrink();
      }
      final texts = c.texts;
      final theme = Theme.of(context);
      final style = MdBrowserStyle.of(theme.colorScheme);
      final small = theme.textTheme.bodySmall;
      final round = c.reviewRound;
      return Padding(
        key: const ValueKey('md-team-review-bar'),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (round != null) ..._round(round, left, small),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (_visible('team.everyoneButton'))
                  ChoiceChip(
                    key: const ValueKey('md-team-everyone'),
                    label: Text(texts.text('team.everyoneButton.label')),
                    selected: c.teamFilter == null,
                    onSelected: _interactive('team.everyoneButton')
                        ? (_) => c.teamFilter = null
                        : null,
                  ),
                for (final id in members) ..._member(id, style, small),
                const SizedBox(width: 8),
                Tooltip(
                  message: texts.text(
                    'team.unresolvedText.tooltip',
                    params: {
                      'conflicts': '${left.conflicts}',
                      'questions': '${left.questions}',
                      'changes': '${left.changes}',
                    },
                  ),
                  child: Text(
                    texts.text(
                      'team.unresolvedText.label',
                      params: {
                        'conflicts': '${left.conflicts}',
                        'questions': '${left.questions}',
                        'changes': '${left.changes}',
                      },
                    ),
                    key: const ValueKey('md-team-unresolved'),
                    style: small?.copyWith(
                      color: left.total == 0 ? style.answered : style.open,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                if (_visible('team.nextUnresolvedIconButton'))
                  IconButton(
                    key: const ValueKey('md-team-next-unresolved'),
                    tooltip: texts.text(
                      'team.nextUnresolvedIconButton.tooltip',
                    ),
                    icon: const Icon(Icons.skip_next),
                    onPressed:
                        left.total == 0 ||
                            !_interactive('team.nextUnresolvedIconButton')
                        ? null
                        : () {
                            final next = c.nextUnresolved(c.revealed.value);
                            if (next != null) unawaited(c.reveal(next));
                          },
                  ),
              ],
            ),
          ],
        ),
      );
    },
  );

  bool _visible(String id) => controller.texts.auth(id).isVisible;

  bool _interactive(String id) => controller.texts.auth(id).isInteractive;

  /// The round's state and its merge report.
  List<Widget> _round(MdReviewRound round, MdUnresolved left, TextStyle? s) {
    final texts = controller.texts;
    final report = round.report;
    final members = round.team.members.length;
    final state = switch (round.state(openConflicts: left.conflicts)) {
      MdRoundState.sent => texts.text('team.sentStateText.label'),
      MdRoundState.consolidating => texts.text(
        'team.consolidatingStateText.label',
      ),
      MdRoundState.consolidated => texts.text(
        'team.consolidatedStateText.label',
      ),
    };
    final params = {
      'round': '${round.round ?? ''}',
      'returned': '${round.returned.length}',
      'members': '$members',
      'state': state,
    };
    return [
      Text(
        round.round == null
            ? texts.text(
                'team.earlierRoundText.label',
                params: {
                  'returned': params['returned']!,
                  'members': params['members']!,
                  'state': state,
                },
              )
            : texts.text(
                'team.roundText.label',
                params: {
                  'round': params['round']!,
                  'returned': params['returned']!,
                  'members': params['members']!,
                  'state': state,
                },
              ),
        key: const ValueKey('md-team-round'),
        style: s?.copyWith(fontWeight: FontWeight.w600),
      ),
      if (report != null)
        Text(
          texts.text(
            'team.reportText.label',
            params: {
              'conflicts': '${report.conflicts.length}',
              'votes': '${report.votes}',
              'unanimous': '${report.unanimous}',
              'answers': '${report.answers}',
              'comments': '${report.comments}',
              'additions': '${report.additions}',
              'guestQuestions': '${report.guestQuestions}',
            },
          ),
          key: const ValueKey('md-team-report'),
          style: s,
        ),
    ];
  }

  /// A member's entry of the legend: the chip (a tap shows only theirs),
  /// then Accept and Reject of all their changes when they made any.
  List<Widget> _member(String id, MdBrowserStyle style, TextStyle? s) {
    final c = controller;
    final texts = c.texts;
    final member = c.team?.member(id);
    final name = member == null
        ? id
        : member.guest
        ? texts.text(
            'review.guestText.label',
            params: {'name': member.displayName},
          )
        : member.displayName;
    final color = style.memberColor(id, c.team);
    final count = c.changeCount(author: id);
    final who = member?.displayName ?? id;
    return [
      if (_visible('team.memberButton'))
        Tooltip(
          message: [
            texts.text('team.memberButton.tooltip', params: {'name': who}),
            ?member?.role,
          ].join(' — '),
          child: ChoiceChip(
            key: ValueKey('md-team-member-$id'),
            selected: c.teamFilter == id,
            side: BorderSide(color: color),
            label: Text(
              texts.text('team.memberButton.label', params: {'name': name}),
              style: s?.copyWith(color: color),
            ),
            onSelected: _interactive('team.memberButton')
                ? (on) => c.teamFilter = on ? id : null
                : null,
          ),
        ),
      if (count > 0 && c.canEdit) ...[
        if (_visible('team.acceptAuthorIconButton'))
          IconButton(
            key: ValueKey('md-team-accept-$id'),
            visualDensity: VisualDensity.compact,
            iconSize: 18,
            tooltip: texts.text(
              'team.acceptAuthorIconButton.tooltip',
              params: {'name': who, 'count': '$count'},
            ),
            icon: const Icon(Icons.done_all),
            onPressed: _interactive('team.acceptAuthorIconButton')
                ? () => unawaited(c.decideAllChanges(accept: true, author: id))
                : null,
          ),
        if (_visible('team.rejectAuthorIconButton'))
          IconButton(
            key: ValueKey('md-team-reject-$id'),
            visualDensity: VisualDensity.compact,
            iconSize: 18,
            tooltip: texts.text(
              'team.rejectAuthorIconButton.tooltip',
              params: {'name': who, 'count': '$count'},
            ),
            icon: const Icon(Icons.remove_done),
            onPressed: _interactive('team.rejectAuthorIconButton')
                ? () => unawaited(c.decideAllChanges(accept: false, author: id))
                : null,
          ),
      ],
    ];
  }
}
