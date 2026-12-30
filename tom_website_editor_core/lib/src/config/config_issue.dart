// Section references: tom_website_editor_specification.md

import '../core_text.dart';

/// Severity of a configuration issue surfaced by the validator.
enum ConfigSeverity {
  /// A violation that makes the configuration invalid (blocks the registry).
  error,

  /// A non-fatal concern (e.g. a likely-unintended value).
  warning,
}

/// A single problem found while validating a `tom.website-editor.yaml`
/// document, carrying the location and the [text] the user is shown.
///
/// [path] is a dotted/bracketed location into the document
/// (e.g. `websites[0].paths.websiteRoot`) so the config editor (§6) can place
/// the diagnostic inline.
class ConfigIssue {
  const ConfigIssue({
    required this.path,
    required this.text,
    this.severity = ConfigSeverity.error,
  });

  /// The issue reported when a configuration source at [path] cannot be read
  /// at all; [error] is what the reader answered (a runtime text).
  factory ConfigIssue.unreadable(String path, Object error) => ConfigIssue(
        path: path,
        text: WebsiteCoreText(
          'config.unreadableMessage.text',
          params: {'error': '$error'},
        ),
      );

  /// Document location, e.g. `websites[0].commands`.
  final String path;

  /// What the user is shown: a text of this package's resource file, which
  /// the editor resolves.
  final WebsiteCoreText text;

  /// How serious the issue is.
  final ConfigSeverity severity;

  @override
  String toString() => '[${severity.name}] $path: $text';
}
