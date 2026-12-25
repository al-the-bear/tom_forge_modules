/// What the explorer keeps through the kit's state store: the registered
/// roots, the root shown and each root's filter choice; and the filter
/// rules as text, one per line, for the rules dialog.
library;

import 'package:flutter/foundation.dart' show immutable;
import 'package:tom_file_session/tom_file_session.dart';

/// The prefix of the explorer's state-store keys unless the host names
/// another (`ForgeFileExplorerView.stateKey`).
const String forgeExplorerDefaultStateKey = 'forge.view.explorer';

/// A folder the explorer can show: the host's root, or one the user
/// registered (D36 §2.1).
class ForgeExplorerRoot {
  /// The name the root switcher lists it by.
  final String name;

  /// The folder.
  final Uri uri;

  const ForgeExplorerRoot({required this.name, required this.uri});

  /// The root of [uri], named by its folder's base name.
  factory ForgeExplorerRoot.of(Uri uri) {
    final segments = uri.pathSegments.where((s) => s.isNotEmpty);
    return ForgeExplorerRoot(
      name: segments.isEmpty ? '/' : segments.last,
      uri: uri,
    );
  }

  Map<String, Object?> encode() => {'name': name, 'uri': uri.toString()};

  static ForgeExplorerRoot? decode(Object? value) {
    if (value is! Map) return null;
    final name = value['name'];
    final uri = Uri.tryParse('${value['uri']}');
    if (name is! String || name.isEmpty || uri == null) return null;
    return ForgeExplorerRoot(name: name, uri: uri);
  }
}

/// One root's filter choice: the preset chosen and, when the rules were
/// edited after choosing it, the edited rules (D36 §4.5).
class ForgeExplorerFilterChoice {
  /// The preset's id ([ForgeFilterPreset.id]), or null for rules that came
  /// from no preset.
  final String? preset;

  /// The edited rules, or null: the preset's own.
  final ForgeFilter? rules;

  const ForgeExplorerFilterChoice({this.preset, this.rules});

  Map<String, Object?> encode() => {
    if (preset != null) 'preset': preset,
    if (rules != null) 'rules': rules!.encode(),
  };

  static ForgeExplorerFilterChoice? decode(Object? value) {
    if (value is! Map) return null;
    final preset = value['preset'];
    final rules = value['rules'];
    return ForgeExplorerFilterChoice(
      // A choice stored before the built-ins had ids names one by its English
      // name; it still selects that preset.
      preset: preset is String ? ForgeBuiltInPresets.presetIdOf(preset) : null,
      rules: rules is List ? ForgeFilter.decode(rules) : null,
    );
  }
}

/// [filter] as text, one rule per line in the form
/// [ForgeFilterRule.describe] writes it.
String forgeExplorerRulesText(ForgeFilter filter) =>
    filter.rules.map((r) => r.describe()).join('\n');

/// What is wrong with a line of the rules text: the explorer words it in
/// its own texts (the rules dialog).
enum ForgeExplorerRuleProblemKind {
  /// The line has no `:` ([ForgeExplorerRuleProblem.detail]: the line).
  missingColon,

  /// `include:` or `exclude:` without a glob.
  missingGlob,

  /// `include extensions:` or `exclude extensions:` without an extension.
  missingExtension,

  /// A switch that says neither `show` nor `hide`.
  switchValue,

  /// A rule name the explorer does not know ([ForgeExplorerRuleProblem.detail]:
  /// the name).
  unknownRule,
}

/// A line of the rules text that cannot be read: its number (from 1), what
/// is wrong with it and the text the problem names ([detail], empty when it
/// names none).
@immutable
class ForgeExplorerRuleProblem {
  const ForgeExplorerRuleProblem(this.line, this.kind, [this.detail = '']);

  final int line;
  final ForgeExplorerRuleProblemKind kind;
  final String detail;

  @override
  bool operator ==(Object other) =>
      other is ForgeExplorerRuleProblem &&
      other.line == line &&
      other.kind == kind &&
      other.detail == detail;

  @override
  int get hashCode => Object.hash(line, kind, detail);

  @override
  String toString() => 'line $line: ${kind.name} $detail';
}

/// The rules of [text], one per line (blank lines and lines starting with
/// `#` skipped), or the problems, each naming its line.
///
/// A line is `include: <glob>`, `exclude: <glob>`,
/// `include extensions: md, yaml`, `exclude extensions: ...`, or one of the
/// switches `hidden: show|hide`, `gitignored: show|hide`,
/// `todo siblings: show|hide` — and the same in the words
/// [ForgeFilterRule.describe] uses (`hidden entries: hide`, ...).
({ForgeFilter? filter, List<ForgeExplorerRuleProblem> problems})
forgeExplorerParseRules(String text) {
  final rules = <ForgeFilterRule>[];
  final problems = <ForgeExplorerRuleProblem>[];
  final lines = text.split('\n');
  for (var i = 0; i < lines.length; i++) {
    final line = lines[i].trim();
    if (line.isEmpty || line.startsWith('#')) continue;
    final colon = line.indexOf(':');
    if (colon == -1) {
      problems.add(
        ForgeExplorerRuleProblem(
          i + 1,
          ForgeExplorerRuleProblemKind.missingColon,
          line,
        ),
      );
      continue;
    }
    final head = line.substring(0, colon).trim().toLowerCase();
    final value = line.substring(colon + 1).trim();
    bool? switchValue() => switch (value.toLowerCase()) {
      'show' => true,
      'hide' => false,
      _ => null,
    };
    List<String> list() => [
      for (final e in value.split(RegExp(r'[,\s]+')))
        if (e.isNotEmpty) e,
    ];
    ForgeFilterRule? rule;
    ForgeExplorerRuleProblemKind? problem;
    var detail = '';
    switch (head) {
      case 'include' || 'exclude':
        if (value.isEmpty) {
          problem = ForgeExplorerRuleProblemKind.missingGlob;
        } else {
          rule = ForgeGlobRule(value, include: head == 'include');
        }
      case 'include extensions' || 'exclude extensions':
        if (list().isEmpty) {
          problem = ForgeExplorerRuleProblemKind.missingExtension;
        } else {
          rule = ForgeExtensionRule(
            list(),
            include: head == 'include extensions',
          );
        }
      case 'hidden' || 'hidden entries':
        final show = switchValue();
        if (show != null) rule = ForgeHiddenRule(show: show);
      case 'gitignored' || 'gitignored entries':
        final show = switchValue();
        if (show != null) rule = ForgeGitignoredRule(show: show);
      case 'todo siblings' ||
          'todosiblings' ||
          'archived and deleted todo files':
        final show = switchValue();
        if (show != null) rule = ForgeTodoSiblingsRule(show: show);
      default:
        problem = ForgeExplorerRuleProblemKind.unknownRule;
        detail = head;
    }
    if (rule != null) {
      rules.add(rule);
    } else {
      problems.add(
        ForgeExplorerRuleProblem(
          i + 1,
          problem ?? ForgeExplorerRuleProblemKind.switchValue,
          detail,
        ),
      );
    }
  }
  return (
    filter: problems.isEmpty ? ForgeFilter(rules) : null,
    problems: problems,
  );
}
