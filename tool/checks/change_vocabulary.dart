// Section references: D2

// The D4rt rule `webwork.change-vocabulary` (declared in the agent
// container's buildkit_master.yaml, scope tom_ai/modules_forge, the repository;
// kept beside the repository's packages as tom_core keeps its rule scripts):
// the core model specification's change-kind table (D2 §8.2) states the
// vocabulary as the code does, and no document that states it counts it.
//
// Why: §8.2 enumerates the kinds of change a document emits, and seam S4 is
// the contract later specifications build their indexes against. Prose drifted
// once exactly as an enumeration in prose does (§8.2 listed six kinds, S4 said
// four, the code had seven). The code's side is the README's change-kind
// table (between `<!-- change-kinds -->` markers), which this package's tests
// hold to the events the mutation API emits (WONEPRPC92-2, -3); this rule
// holds the specification to that table, so the chain is events → README →
// specification. The kind names on both sides are `docs.api-names`
// vocabularies against `WebworkChangeKind`; this rule holds what they do not:
//
// - `scope`: §8.2 and the README give each kind the same scope (section or
//   document);
// - `section-id`: §8.2 and the README agree on whether a kind's `sectionId`
//   is null;
// - `bare-count`: no line about S4, §8.2, `WebworkChangeKind` or the change
//   stream in the documents that state the vocabulary gives a number of kinds
//   (a count is the one formulation a new kind falsifies; the specification
//   states a partition instead);
// - `not-measured`: a table or a document is not there to be read.
//
// The specification and the documents stating the vocabulary lie outside this
// repository (the parameters `spec` and `stating`, paths from the scope; the
// repository names no such folder itself, seam AI-STATE), so the rule is
// declared `deterministic: false`. It replaces a workspace script that held
// the same three checks.
import 'package:tom_aibuild_base/scripting.dart';

const code = 'webwork.change-vocabulary';

/// Where §8.2's table starts and ends in the specification, a DocSpecs
/// heading's section id removed.
const specOpen = '### 8.2 Change notification';
const specClose = '### 8.3';

/// Where the README's table starts and ends.
const readmeOpen = '<!-- change-kinds -->';
const readmeClose = '<!-- /change-kinds -->';

/// A DocSpecs heading carries its section id before its text
/// (`### <!--[8-2-change-notification]--> 8.2 …`); the landmarks are its text.
final headingId = RegExp(r'^(#{1,6} )<!--\[[^\]]*\]-->\s*', multiLine: true);

/// A table row: the kind in a code span, its scope, its `sectionId` cell.
final row = RegExp(r'^\|\s*`(\w+)`\s*\|\s*([^|]+?)\s*\|\s*([^|]+?)\s*\|');

/// A number of kinds, in words or digits.
final counted = RegExp(
  r'\b(one|two|three|four|five|six|seven|eight|nine|ten|\d+)\s+'
  r'((event|change)\s+)?kinds\b',
  caseSensitive: false,
);

/// A line about this vocabulary.
final about = RegExp(r'S4|§8\.2|WebworkChangeKind|change stream');

/// A kind's row: its scope, and whether its `sectionId` names a section.
typedef KindRow = ({String scope, bool namesSection});

void check(CheckContext c) {
  final spec = c.parameters['spec'];
  final readme = c.parameters['readme'] ?? 'README.md';
  final stating = statingDocuments(c.parameters['stating']);
  if (spec is! String || spec.isEmpty || readme is! String) {
    c.finding(
      '$code.not-measured',
      'no `spec` parameter names the core model specification: nothing '
          'measured',
    );
    return;
  }
  compareTables(c, spec, readme);
  for (final document in stating) {
    bareCounts(c, document);
  }
}

/// The `stating` parameter as paths: a list, or one comma-separated text.
List<String> statingDocuments(Object? value) => switch (value) {
  final List<Object?> list => [for (final item in list) '$item'],
  final String text when text.trim().isNotEmpty => [
    for (final part in text.split(',')) part.trim(),
  ],
  _ => const [],
};

void compareTables(CheckContext c, String spec, String readme) {
  final specText = c.text(spec);
  final readmeText = c.text(readme);
  if (specText == null) {
    c.finding('$code.not-measured', '$spec is not there to be read');
  }
  if (readmeText == null) {
    c.finding('$code.not-measured', '$readme is not there to be read');
  }
  if (specText == null || readmeText == null) return;
  final specRows = tableOf(
    specText.replaceAllMapped(headingId, (m) => m[1]!),
    specOpen,
    specClose,
  );
  final readmeRows = tableOf(readmeText, readmeOpen, readmeClose);
  if (specRows == null || specRows.isEmpty) {
    c.finding(
      '$code.not-measured',
      'no rows were read from §8.2 of $spec',
      file: spec,
    );
  }
  if (readmeRows == null || readmeRows.isEmpty) {
    c.finding(
      '$code.not-measured',
      'no rows were read from the change-kind table of $readme',
      file: readme,
    );
  }
  if (specRows == null ||
      readmeRows == null ||
      specRows.isEmpty ||
      readmeRows.isEmpty) {
    return;
  }
  final shared = specRows.keys.toSet().intersection(readmeRows.keys.toSet());
  for (final kind in shared.toList()..sort()) {
    final stated = specRows[kind]!;
    final coded = readmeRows[kind]!;
    if (stated.scope != coded.scope) {
      c.finding(
        '$code.scope',
        '`$kind`: §8.2 says ${stated.scope}-scoped, the code says '
            '${coded.scope}-scoped',
        file: spec,
        line: c.lineOf(spec, '`$kind`'),
        evidence: kind,
      );
    }
    if (stated.namesSection != coded.namesSection) {
      String said(bool names) => names ? 'a section' : 'no section';
      c.finding(
        '$code.section-id',
        '`$kind`: §8.2 says it names ${said(stated.namesSection)}, the code '
            'says ${said(coded.namesSection)}',
        file: spec,
        line: c.lineOf(spec, '`$kind`'),
        evidence: kind,
      );
    }
  }
}

/// The rows between [opening] and [closing], or null when the landmarks are
/// not both there.
Map<String, KindRow>? tableOf(String text, String opening, String closing) {
  final start = text.indexOf(opening);
  if (start < 0) return null;
  final end = text.indexOf(closing, start + 1);
  if (end < 0) return null;
  final rows = <String, KindRow>{};
  for (final line in text.substring(start, end).split('\n')) {
    final match = row.firstMatch(line);
    if (match == null) continue;
    rows[match[1]!] = (
      scope: match[2]!.trim(),
      namesSection: !match[3]!.contains('null'),
    );
  }
  return rows;
}

void bareCounts(CheckContext c, String document) {
  final text = c.text(document);
  if (text == null) {
    c.finding('$code.not-measured', '$document is not there to be read');
    return;
  }
  final lines = text.split('\n');
  for (var index = 0; index < lines.length; index++) {
    final line = lines[index];
    if (!counted.hasMatch(line) || !about.hasMatch(line)) continue;
    c.finding(
      '$code.bare-count',
      'states a count of kinds — ${line.trim()}',
      file: document,
      line: index + 1,
      evidence: line.trim(),
    );
  }
}
