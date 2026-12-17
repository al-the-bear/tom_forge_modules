import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart';

/// One finding shown on a section's diagnostics badge in strict mode
/// (`tom_specs_editor_specification.md` §13): a document validator finding
/// or a finding of the reading notation in a value.
class SpecDiagnostic {
  /// A finding [code] with [message] at [path].
  const SpecDiagnostic({
    required this.path,
    required this.code,
    required this.message,
  });

  /// A document validator finding.
  SpecDiagnostic.validation(SpecValidationError error)
    : path = error.path,
      code = error.code.name,
      message = error.message;

  /// The document path the badge shows it on.
  final String path;

  /// The rule's stable name (`requiredMissing`, `unclosedDiv`, ...).
  final String code;

  /// A human-readable explanation; display text only.
  final String message;
}

/// The reading notation's findings in [value], shown at [path]: an unclosed
/// fence, a stray closing fence, an unclosed span, a crossing mark, ... (the
/// runtime's [scanNotation], as for a TomSpecs rendition). A form field's
/// findings name the [field].
List<SpecDiagnostic> notationDiagnostics(
  String path,
  String? value, {
  String? field,
}) {
  if (value == null || value.isEmpty) return const [];
  return [
    for (final finding in scanNotation(value, tomSpecs: true).findings)
      SpecDiagnostic(
        path: path,
        code: finding.code.name,
        message: [?field, 'line ${finding.line}', finding.message].join(': '),
      ),
  ];
}
