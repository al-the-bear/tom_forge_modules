// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart'
    show SpecDocument;
import 'package:yaml/yaml.dart';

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

  /// The team of a review's `review.yaml` (webwork D39 §11.2: the set's
  /// members, each `id`, `name`, ...) or of an earlier round folder's
  /// `round.yaml` (`team`, then `guests`, each `memberId`, `displayName`,
  /// `role`), in their order, guests marked. Throws a [FormatException] when
  /// the text names no members.
  factory MdBrowserReviewTeam.fromReview(String yamlText) {
    final raw = loadYaml(yamlText);
    final team = raw is YamlMap ? raw['members'] ?? raw['team'] : null;
    if (team is! YamlList) {
      throw const FormatException('review.yaml: no members');
    }
    MdBrowserMember member(Object? m, {bool guest = false}) {
      final map = m as YamlMap;
      final id = '${map['id'] ?? map['memberId']}';
      final name = map['name'] ?? map['displayName'];
      return MdBrowserMember(
        id,
        displayName: name == null ? id : '$name',
        role: map['role'] == null ? null : '${map['role']}',
        guest: guest || map['guest'] == true,
      );
    }

    final guests = (raw as YamlMap)['guests'];
    return MdBrowserReviewTeam([
      for (final m in team) member(m),
      if (guests is YamlList)
        for (final g in guests) member(g, guest: true),
    ]);
  }

  /// The review team a SOM document names under its root [rootId]
  /// (`<root>/reviewTeam`, SOM §11.9.8): each member's id, display name
  /// (the id when none) and role (`reviewer` when none).
  factory MdBrowserReviewTeam.fromDocument(SpecDocument doc, String rootId) {
    List<String> items;
    try {
      items = doc.listItems('$rootId/reviewTeam/$_memberList');
    } on Object {
      return const MdBrowserReviewTeam([]);
    }
    return MdBrowserReviewTeam([
      for (final item in items)
        if ((doc.formField('$item/content', 'memberId') ?? '')
            .trim()
            .isNotEmpty)
          MdBrowserMember(
            doc.formField('$item/content', 'memberId')!.trim(),
            displayName: _orNull(doc.formField('$item/content', 'displayName')),
            role: _orNull(doc.formField('$item/content', 'role')) ?? 'reviewer',
            guest: RegExp(
              r'^(true|yes)$',
              caseSensitive: false,
            ).hasMatch((doc.formField('$item/content', 'guest') ?? '').trim()),
          ),
    ]);
  }

  static const _memberList = 'RVMEM-MEMB-LST';

  static String? _orNull(String? s) =>
      s == null || s.trim().isEmpty ? null : s.trim();

  /// The files a document of a review names its team in, nearest first:
  /// the `review.yaml` of the review it is in (a document under a round's
  /// `outbound/base/`, `returned/` or `consolidated/` folder of the reviews
  /// folder, webwork D39 §11.2), then the `round.yaml` of an earlier round
  /// folder (its own folder, the folder above: `merged/`). The host reads
  /// the first that exists ([MdBrowserReviewTeam.fromReview]).
  static List<String> teamFiles(String documentPath, {p.Context? path}) {
    final ctx = path ?? p.posix;
    final dir = ctx.dirname(documentPath);
    final out = <String>[];
    for (var d = dir; ctx.dirname(d) != d; d = ctx.dirname(d)) {
      if (RegExp(r'^round-\d+$').hasMatch(ctx.basename(d))) {
        out.add(ctx.join(ctx.dirname(d), 'review.yaml'));
        break;
      }
    }
    return [
      ...out,
      ctx.join(dir, 'round.yaml'),
      ctx.join(ctx.dirname(dir), 'round.yaml'),
    ];
  }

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
      searchHitBackground: const Color(0xFFFFEB3B)
          .withValues(alpha: dark ? 0.45 : 0.6),
      comment: scheme.tertiary,
      flash: scheme.primary.withValues(alpha: 0.35),
      open: const Color(0xFFFF9800),
      answered: dark ? const Color(0xFF81C784) : const Color(0xFF388E3C),
      codeBackground: scheme.surfaceContainerHighest,
      quote: scheme.outlineVariant,
      link: scheme.primary,
      memberColors: const [
        // The MD Browser page's member colours (teamReview.js).
        Color(0xFF3B82F6),
        Color(0xFFE8590C),
        Color(0xFF2F9E44),
        Color(0xFFAE3EC9),
        Color(0xFFE03131),
        Color(0xFF1098AD),
        Color(0xFFF08C00),
        Color(0xFF5C7CFA),
        Color(0xFFC2255C),
        Color(0xFF66A80F),
      ],
    );
  }

  const MdBrowserStyle._({
    required this.insertion,
    required this.insertionBackground,
    required this.deletion,
    required this.deletionBackground,
    required this.highlightBackground,
    required this.searchHitBackground,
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

  /// Behind the text a search hit matched.
  final Color searchHitBackground;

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
        : id.codeUnits.fold<int>(0, (h, c) => (h * 31 + c) % 1000);
    return memberColors[index % memberColors.length];
  }
}
