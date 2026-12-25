// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

import 'package:material_ui/material_ui.dart';

import '../editing/md_tracked_text.dart';

/// The text of a block edited with track changes on: what the user types
/// goes through [MdTrackedText], and the field shows the changes as typed —
/// added text underlined, removed text struck through, each in its author's
/// review colour ([colorOf]).
class MdTrackedTextController extends TextEditingController {
  /// The field over [tracked], its colours from [colorOf].
  MdTrackedTextController(this.tracked, {required this.colorOf})
    : super(text: tracked.display);

  /// The text being edited.
  final MdTrackedText tracked;

  /// The review colour of a member (null: no member).
  final Color Function(String? author) colorOf;

  @override
  set value(TextEditingValue next) {
    final old = super.value;
    if (next.text == old.text) {
      super.value = next;
      return;
    }
    final (start, end, typed) = _change(old.text, next);
    final caret = tracked.replace(start, end, typed);
    if (caret == null) {
      // A comment or highlight is not edited here: the text stays.
      super.value = old;
      return;
    }
    final shown = tracked.display;
    super.value = shown == next.text
        ? next
        : TextEditingValue(
            text: shown,
            selection: TextSelection.collapsed(offset: caret),
          );
  }

  /// The change from [before] to [next]: the replaced range of [before] and
  /// the text typed in its place, placed at the caret where the texts allow
  /// several readings (a letter typed beside the same letter).
  static (int, int, String) _change(String before, TextEditingValue next) {
    final after = next.text;
    final caret = next.selection.isCollapsed ? next.selection.baseOffset : -1;
    var suffix = 0;
    if (caret >= 0 &&
        caret <= after.length &&
        before.length >= after.length - caret &&
        before.endsWith(after.substring(caret))) {
      suffix = after.length - caret;
    } else {
      while (suffix < before.length &&
          suffix < after.length &&
          before[before.length - 1 - suffix] ==
              after[after.length - 1 - suffix]) {
        suffix++;
      }
    }
    var prefix = 0;
    final most = (before.length - suffix) < (after.length - suffix)
        ? before.length - suffix
        : after.length - suffix;
    while (prefix < most && before[prefix] == after[prefix]) {
      prefix++;
    }
    return (
      prefix,
      before.length - suffix,
      after.substring(prefix, after.length - suffix),
    );
  }

  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    TextStyle? style,
    required bool withComposing,
  }) {
    final text = this.text;
    if (text != tracked.display) {
      return super.buildTextSpan(
        context: context,
        style: style,
        withComposing: withComposing,
      );
    }
    final theme = Theme.of(context);
    return TextSpan(
      style: style,
      children: [
        for (final r in tracked.runs)
          TextSpan(
            text: text.substring(r.start, r.end),
            style: switch (r.kind) {
              MdTrackKind.plain => null,
              MdTrackKind.inserted => TextStyle(
                color: colorOf(r.author),
                decoration: TextDecoration.underline,
                decorationColor: colorOf(r.author),
              ),
              MdTrackKind.deleted => TextStyle(
                color: colorOf(r.author),
                decoration: TextDecoration.lineThrough,
                decorationColor: colorOf(r.author),
              ),
              MdTrackKind.opaque => TextStyle(color: theme.disabledColor),
            },
          ),
      ],
    );
  }
}
