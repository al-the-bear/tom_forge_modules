/// The D3 §1.2 `areaDocuments` settings group (D4 §2.1): which document each
/// shortcut area keeps its items in — the personal journal, the contacts
/// document and the idea inbox, one per user.
///
/// Roaming, so a second device finds the documents through the synced
/// settings. A **consumer** of `TomKdbxSettingsStore`, not an extension of
/// it (seam S23) — plain Dart with no KDBX import, bound in
/// `settings_groups.dart` like every other group; written only where it
/// differs from the defaults (no document chosen).
library;

import 'package:meta/meta.dart';
import 'package:tom_basics/utilities.dart';
import 'package:yaml/yaml.dart' as yaml;

import '../model/section.dart' show WebworkBodyKind;
import '../model/errors.dart';

/// A predefined document of a shortcut area.
enum WebworkAreaDocumentKind {
  /// The personal journal: a journal section.
  personalJournal('personal-journal', WebworkBodyKind.journal),

  /// The contacts document: a contacts section.
  contacts('contacts', WebworkBodyKind.contacts),

  /// The idea inbox: a mindmap section.
  ideas('ideas', WebworkBodyKind.mindmap);

  const WebworkAreaDocumentKind(this.id, this.section);

  /// The key in the settings group and the document's well-known name:
  /// `<id>.webwork/`, `<id>.webwork.zip`, `<id>.webwork.kdbx`.
  final String id;

  /// The type of the one section a new such document holds.
  final WebworkBodyKind section;

  /// The kind [id] names, or null.
  static WebworkAreaDocumentKind? parse(String id) {
    for (final kind in values) {
      if (kind.id == id) return kind;
    }
    return null;
  }

  /// Whether a container entry called [name] carries this kind's
  /// well-known name, in any container form.
  bool isWellKnownName(String name) {
    final bare = name.endsWith('/') ? name.substring(0, name.length - 1) : name;
    return bare == '$id.webwork' ||
        bare == '$id.webwork.zip' ||
        bare == '$id.webwork.kdbx';
  }
}

/// Each area's document, by locator; an area without one is absent.
@immutable
class WebworkAreaDocuments {
  static const groupName = 'areaDocuments';

  const WebworkAreaDocuments([this.locators = const {}]);

  static const defaults = WebworkAreaDocuments();

  /// The chosen documents.
  final Map<WebworkAreaDocumentKind, String> locators;

  /// [kind]'s document, or null when none is chosen.
  String? locatorOf(WebworkAreaDocumentKind kind) => locators[kind];

  /// This value with [kind]'s document [locator]; null clears it.
  WebworkAreaDocuments withLocator(
    WebworkAreaDocumentKind kind,
    String? locator,
  ) => WebworkAreaDocuments(
    Map.unmodifiable({
      for (final MapEntry(:key, :value) in locators.entries)
        if (key != kind) key: value,
      if (locator != null && locator.isNotEmpty) kind: locator,
    }),
  );

  /// Parses a `webwork.content` fragment. A null or blank fragment is
  /// [defaults].
  factory WebworkAreaDocuments.decode(String? fragment, {String? location}) {
    if (fragment == null || fragment.trim().isEmpty) return defaults;
    final decoded = tomYamlToPlain(yaml.loadYaml(fragment));
    if (decoded == null) return defaults;
    if (decoded is! Map) {
      throw WebworkFormatException(
        'the area documents fragment must be a mapping, found '
        '${decoded.runtimeType}',
        location: location,
      );
    }
    return WebworkAreaDocuments.fromMap(
      decoded.cast<String, Object?>(),
      location: location,
    );
  }

  /// Refuses an unknown area and a locator that is no text.
  factory WebworkAreaDocuments.fromMap(
    Map<String, Object?> raw, {
    String? location,
  }) {
    final out = <WebworkAreaDocumentKind, String>{};
    for (final MapEntry(:key, :value) in raw.entries) {
      final kind = WebworkAreaDocumentKind.parse(key);
      if (kind == null) {
        throw WebworkFormatException(
          'unknown area document "$key"',
          location: location,
        );
      }
      if (value == null) continue;
      if (value is! String) {
        throw WebworkFormatException(
          'areaDocuments.$key must be a locator, found ${value.runtimeType}',
          location: location,
        );
      }
      if (value.trim().isNotEmpty) out[kind] = value.trim();
    }
    return WebworkAreaDocuments(Map.unmodifiable(out));
  }

  bool get isDefault => locators.isEmpty;

  /// The chosen documents, in the kinds' order; the defaults are the empty
  /// map.
  Map<String, Object?> toMap() => {
    for (final kind in WebworkAreaDocumentKind.values) kind.id: ?locators[kind],
  };

  /// The fragment; an all-defaults value is the empty string, which the store
  /// keeps as *no entry*.
  String encode() {
    final map = toMap();
    return map.isEmpty ? '' : tomEmitCanonicalFragment(map);
  }

  @override
  bool operator ==(Object other) =>
      other is WebworkAreaDocuments &&
      other.locators.length == locators.length &&
      locators.entries.every((e) => other.locators[e.key] == e.value);

  @override
  int get hashCode => Object.hashAllUnordered(
    locators.entries.map((e) => Object.hash(e.key, e.value)),
  );

  @override
  String toString() => 'WebworkAreaDocuments($locators)';
}
