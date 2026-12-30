// Section references: tom_website_editor_specification.md

/// A reference to a text of this package's resource file
/// (`lib/resources/tom_website_editor_core_en.json`): an [id] relative to the
/// package and the [params] its `${name}` placeholders are filled with.
///
/// The core is pure Dart and resolves no text (the workspace guideline
/// `i18n.md` § 5): a message that reaches the user — a validation issue, a
/// failed placeholder — carries one of these, and the editor that shows it
/// resolves it under the scope it mounts this package at.
class WebsiteCoreText {
  /// The text [id] (the element's path with its key, e.g.
  /// `config.unknownKeyMessage.text`) with its [params].
  const WebsiteCoreText(this.id, {this.params = const {}});

  /// The id relative to the package, with its key.
  final String id;

  /// The values of the text's `${name}` placeholders, by name.
  final Map<String, Object?> params;

  @override
  bool operator ==(Object other) =>
      other is WebsiteCoreText &&
      other.id == id &&
      _sameParams(other.params, params);

  @override
  int get hashCode => Object.hash(
        id,
        Object.hashAllUnordered(
          params.entries.map((e) => Object.hash(e.key, e.value)),
        ),
      );

  /// The id and its parameters, for logs and test failures (never shown to
  /// the user).
  @override
  String toString() => params.isEmpty ? id : '$id $params';

  static bool _sameParams(Map<String, Object?> a, Map<String, Object?> b) =>
      a.length == b.length &&
      a.entries.every((e) => b.containsKey(e.key) && b[e.key] == e.value);
}
