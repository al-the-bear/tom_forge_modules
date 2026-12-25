// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

import 'package:material_ui/material_ui.dart';

import '../editing/md_inline_comments.dart';
import '../model/md_browser_syntaxes.dart' show mdIsAgentAuthor;
import 'md_block_renderer.dart';

/// An inline comment in the margin, as office applications show one: its
/// number (the badge in the text), the passage, the comment with its
/// author and time, the answers, and — when the browser can change the
/// document — Answer, Resolve (or Reopen) and Remove.
class MdInlineCommentCard extends StatelessWidget {
  /// The card of [thread], number [number] of block [block].
  const MdInlineCommentCard({
    super.key,
    required this.thread,
    required this.number,
    required this.block,
    required this.ctx,
  });

  /// The comment.
  final MdInlineThread thread;

  /// Its number in the block.
  final int number;

  /// The block's index.
  final int block;

  /// What rendering needs (texts, team, colours, actions).
  final MdRenderContext ctx;

  Widget _who(BuildContext context, List<String> authors, String? time) {
    final theme = Theme.of(context);
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 4,
      children: [
        for (final a in authors.where((a) => !mdIsAgentAuthor(a)))
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 5),
            decoration: BoxDecoration(
              border: Border.all(color: ctx.style.memberColor(a, ctx.team)),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              ctx.memberName(a),
              style: theme.textTheme.labelSmall?.copyWith(
                color: ctx.style.memberColor(a, ctx.team),
              ),
            ),
          ),
        if (time != null) Text(time, style: theme.textTheme.labelSmall),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final texts = ctx.texts;
    final actions = ctx.actions;
    final t = thread;
    final body = theme.textTheme.bodySmall!;
    return Opacity(
      opacity: t.resolved ? 0.6 : 1,
      child: Container(
        key: ValueKey('md-inline-card-$number'),
        margin: const EdgeInsets.only(bottom: 6),
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: theme.colorScheme.surfaceContainerLow,
          border: Border(
            left: BorderSide(
              color: t.resolved ? theme.disabledColor : ctx.style.comment,
              width: 3,
            ),
          ),
          borderRadius: BorderRadius.circular(4),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Text(
                  '$number',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: ctx.style.comment,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(child: _who(context, t.authors, t.changedAt)),
                if (t.resolved)
                  Text(
                    texts.text('inline.resolvedText.label'),
                    key: const ValueKey('md-inline-resolved'),
                    style: theme.textTheme.labelSmall,
                  ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Text(
                '“${t.passage}”',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: body.copyWith(fontStyle: FontStyle.italic),
              ),
            ),
            Text(t.comment, style: body),
            for (final r in t.replies)
              Padding(
                padding: const EdgeInsets.only(top: 6, left: 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _who(context, r.authors, r.changedAt),
                    Text(r.comment, style: body),
                  ],
                ),
              ),
            if (actions != null)
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  actions.iconButton(
                    'inline.answerIconButton',
                    texts.text('inline.answerIconButton.tooltip'),
                    Icons.reply,
                    () => actions.onThread(block, t, 'answer'),
                    typed: true,
                  ),
                  if (t.resolved)
                    actions.iconButton(
                      'inline.reopenIconButton',
                      texts.text('inline.reopenIconButton.tooltip'),
                      Icons.undo,
                      () => actions.onThread(block, t, 'reopen'),
                    )
                  else
                    actions.iconButton(
                      'inline.resolveIconButton',
                      texts.text('inline.resolveIconButton.tooltip'),
                      Icons.check,
                      () => actions.onThread(block, t, 'resolve'),
                    ),
                  actions.iconButton(
                    'inline.removeIconButton',
                    texts.text('inline.removeIconButton.tooltip'),
                    Icons.delete_outline,
                    () => actions.onThread(block, t, 'remove'),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}
