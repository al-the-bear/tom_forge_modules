// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../editing/md_browser_editing.dart';
import '../md_browser_controller.dart';

/// Back, forward, edit mode, track changes, accept and reject all, and live
/// mode of a [MdBrowserController] as icon buttons,
/// for a host that has no bar of its own to put them in.
class MdBrowserToolbar extends StatefulWidget {
  /// The buttons of [controller].
  const MdBrowserToolbar({super.key, required this.controller});

  /// The browser.
  final MdBrowserController controller;

  @override
  State<MdBrowserToolbar> createState() => _MdBrowserToolbarState();
}

class _MdBrowserToolbarState extends State<MdBrowserToolbar> {
  Widget _button(
    String id,
    String tooltip,
    IconData icon,
    VoidCallback? onPressed, {
    bool selected = false,
  }) {
    final grade = widget.controller.texts.auth(id);
    if (!grade.isVisible) return const SizedBox.shrink();
    return IconButton(
      key: ValueKey('md-browser-$id'),
      tooltip: tooltip,
      isSelected: selected,
      onPressed: grade.isInteractive ? onPressed : null,
      icon: Icon(icon),
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.controller,
    builder: (context, _) {
      final c = widget.controller;
      final texts = c.texts;
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _button(
            'navigation.backIconButton',
            texts.text('navigation.backIconButton.tooltip'),
            Icons.arrow_back,
            c.canGoBack ? () => unawaited(c.back()) : null,
          ),
          _button(
            'navigation.forwardIconButton',
            texts.text('navigation.forwardIconButton.tooltip'),
            Icons.arrow_forward,
            c.canGoForward ? () => unawaited(c.forward()) : null,
          ),
          if (c.canEdit && !c.readOnly) ...[
            _button(
              'editing.editModeIconButton',
              texts.text('editing.editModeIconButton.tooltip'),
              Icons.edit_note,
              () => c.editMode = !c.editMode,
              selected: c.editMode,
            ),
            _button(
              'editing.trackChangesIconButton',
              texts.text('editing.trackChangesIconButton.tooltip'),
              Icons.track_changes,
              () => c.tracking = !c.tracking,
              selected: c.tracking,
            ),
          ],
          if (c.canEdit && c.changeCount() > 0) ...[
            _button(
              'review.acceptAllIconButton',
              texts.text('review.acceptAllIconButton.tooltip'),
              Icons.done_all,
              () => unawaited(c.decideAllChanges(accept: true)),
            ),
            _button(
              'review.rejectAllIconButton',
              texts.text('review.rejectAllIconButton.tooltip'),
              Icons.remove_done,
              () => unawaited(c.decideAllChanges(accept: false)),
            ),
          ],
          _button(
            'navigation.followIconButton',
            texts.text('navigation.followIconButton.tooltip'),
            Icons.vertical_align_bottom,
            () => c.liveMode = !c.liveMode,
            selected: c.liveMode,
          ),
        ],
      );
    },
  );
}
