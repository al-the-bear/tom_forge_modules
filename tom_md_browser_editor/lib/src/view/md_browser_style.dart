// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

import 'package:flutter/material.dart';

/// A member of a review team (SOM §11.9.8): the id the notation names, the
/// name and role shown, whether a guest.
@immutable
class MdBrowserMember {
  /// The member [id] shown as [displayName].
  const MdBrowserMember(
    this.id, {
    String? displayName,
    this.role,
    this.guest = false,
  }) : displayName = displayName ?? id;

  /// The id the notation names (`alice`).
  final String id;

  /// The name shown on its chips.
  final String displayName;

  /// Its role, or null.
  final String? role;

  /// Whether a guest of the round.
  final bool guest;
}

/// The review team a document's chips are coloured and named by.
@immutable
class MdBrowserReviewTeam {
  /// The team of [members], in order (the order gives the colours).
  const MdBrowserReviewTeam(this.members);

  /// The members.
  final List<MdBrowserMember> members;

  /// The member with [id], or null.
  MdBrowserMember? member(String id) {
    for (final m in members) {
      if (m.id == id) return m;
    }
    return null;
  }
}

/// The colours the review notation is drawn in.
@immutable
class MdBrowserStyle {
  /// A style from [scheme].
  factory MdBrowserStyle.of(ColorScheme scheme) {
    final dark = scheme.brightness == Brightness.dark;
    Color tint(Color c) => c.withValues(alpha: dark ? 0.28 : 0.18);
    return MdBrowserStyle._(
      insertion: dark ? const Color(0xFF81C784) : const Color(0xFF2E7D32),
      insertionBackground: tint(const Color(0xFF4CAF50)),
      deletion: dark ? const Color(0xFFE57373) : const Color(0xFFC62828),
      deletionBackground: tint(const Color(0xFFF44336)),
      highlightBackground: tint(const Color(0xFFFFC107)),
      comment: scheme.tertiary,
      flash: scheme.primary.withValues(alpha: 0.35),
      open: const Color(0xFFFF9800),
      answered: dark ? const Color(0xFF81C784) : const Color(0xFF388E3C),
      codeBackground: scheme.surfaceContainerHighest,
      quote: scheme.outlineVariant,
      link: scheme.primary,
      memberColors: const [
        Color(0xFF1E88E5),
        Color(0xFF8E24AA),
        Color(0xFF00897B),
        Color(0xFFF4511E),
        Color(0xFF6D4C41),
        Color(0xFF3949AB),
        Color(0xFFC0CA33),
        Color(0xFFD81B60),
      ],
    );
  }

  const MdBrowserStyle._({
    required this.insertion,
    required this.insertionBackground,
    required this.deletion,
    required this.deletionBackground,
    required this.highlightBackground,
    required this.comment,
    required this.flash,
    required this.open,
    required this.answered,
    required this.codeBackground,
    required this.quote,
    required this.link,
    required this.memberColors,
  });

  /// Inserted text.
  final Color insertion;

  /// Behind inserted text.
  final Color insertionBackground;

  /// Deleted text.
  final Color deletion;

  /// Behind deleted text.
  final Color deletionBackground;

  /// Behind highlighted text.
  final Color highlightBackground;

  /// Comments.
  final Color comment;

  /// Behind an item just revealed.
  final Color flash;

  /// An open question or conflict.
  final Color open;

  /// An answered question, a decided conflict.
  final Color answered;

  /// Behind code.
  final Color codeBackground;

  /// A quote's bar.
  final Color quote;

  /// Links.
  final Color link;

  /// The members' colours, in team order.
  final List<Color> memberColors;

  /// The colour of member [id] in [team] (by its place there; a member the
  /// team does not name gets a colour from its id).
  Color memberColor(String id, MdBrowserReviewTeam? team) {
    final at = team?.members.indexWhere((m) => m.id == id) ?? -1;
    final index = at >= 0
        ? at
        : id.codeUnits.fold<int>(0, (h, c) => (h * 31 + c) & 0x7fffffff);
    return memberColors[index % memberColors.length];
  }
}
