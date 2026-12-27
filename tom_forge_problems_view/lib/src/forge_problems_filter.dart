import 'package:flutter/foundation.dart';
import 'package:tom_forge_core/tom_forge_core.dart'
    show ForgeDiagnostic, ForgeSeverity;

/// Which severities the Problems view shows.
enum ForgeProblemsSeverity {
  /// Every finding.
  all,

  /// Errors only.
  errors,

  /// Errors and warnings.
  warnings,

  /// Information only.
  infos;

  /// Whether [severity] is shown in this mode.
  bool shows(ForgeSeverity severity) => switch (this) {
    all => true,
    errors => severity == ForgeSeverity.error,
    warnings =>
      severity == ForgeSeverity.error || severity == ForgeSeverity.warning,
    infos => severity == ForgeSeverity.info,
  };
}

/// What the Problems view shows: the severity mode, the sources it hides and
/// the text search. Immutable; the view changes it through a
/// `ValueNotifier<ForgeProblemsFilter>` a caller may hold
/// (`ForgeProblemsView.filter`), so an application keeps one filter per
/// place it shows the view in (Webwork keeps one per area).
@immutable
class ForgeProblemsFilter {
  const ForgeProblemsFilter({
    this.severity = ForgeProblemsSeverity.all,
    this.hiddenSources = const {},
    this.query = '',
    this.regex = false,
    this.wholeWord = false,
    this.caseSensitive = false,
  });

  /// The severities shown.
  final ForgeProblemsSeverity severity;

  /// The sources (`ForgeDiagnostic.source`) whose findings are hidden.
  final Set<String> hiddenSources;

  /// The text the message or the group's name must match; empty: any.
  final String query;

  /// Whether [query] is a regular expression.
  final bool regex;

  /// Whether [query] matches whole words only.
  final bool wholeWord;

  /// Whether [query] matches case-sensitively.
  final bool caseSensitive;

  ForgeProblemsFilter copyWith({
    ForgeProblemsSeverity? severity,
    Set<String>? hiddenSources,
    String? query,
    bool? regex,
    bool? wholeWord,
    bool? caseSensitive,
  }) => ForgeProblemsFilter(
    severity: severity ?? this.severity,
    hiddenSources: hiddenSources ?? this.hiddenSources,
    query: query ?? this.query,
    regex: regex ?? this.regex,
    wholeWord: wholeWord ?? this.wholeWord,
    caseSensitive: caseSensitive ?? this.caseSensitive,
  );

  /// The filter with [source] hidden, or shown again when it was hidden.
  ForgeProblemsFilter toggleSource(String source) => copyWith(
    hiddenSources: hiddenSources.contains(source)
        ? ({...hiddenSources}..remove(source))
        : {...hiddenSources, source},
  );

  /// The search as a pattern; null when there is none or it does not
  /// compile (an unfinished regular expression filters nothing).
  RegExp? get pattern {
    if (query.isEmpty) return null;
    try {
      if (regex) return RegExp(query, caseSensitive: caseSensitive);
      var escaped = RegExp.escape(query);
      if (wholeWord) escaped = '\\b$escaped\\b';
      return RegExp(escaped, caseSensitive: caseSensitive);
    } on FormatException {
      return null;
    }
  }

  /// Whether [diagnostic], in the group named [groupName], passes the
  /// severity, source and text filters.
  bool shows(ForgeDiagnostic diagnostic, {required String groupName}) {
    if (!severity.shows(diagnostic.severity)) return false;
    if (hiddenSources.contains(diagnostic.source)) return false;
    final pattern = this.pattern;
    if (pattern == null) return true;
    return pattern.hasMatch(diagnostic.message) || pattern.hasMatch(groupName);
  }

  @override
  bool operator ==(Object other) =>
      other is ForgeProblemsFilter &&
      other.severity == severity &&
      setEquals(other.hiddenSources, hiddenSources) &&
      other.query == query &&
      other.regex == regex &&
      other.wholeWord == wholeWord &&
      other.caseSensitive == caseSensitive;

  @override
  int get hashCode => Object.hash(
    severity,
    Object.hashAllUnordered(hiddenSources),
    query,
    regex,
    wholeWord,
    caseSensitive,
  );
}
