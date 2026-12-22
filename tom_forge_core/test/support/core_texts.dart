/// This package's texts as a lookup for [ForgeText.resolve]: the entries of
/// `lib/resources/tom_forge_core_en.json` by their full path
/// (`tom_forge_core.configuration.validation.requiredMessage.text`), as an
/// application that mounts the package at the root reads them.
library;

import 'dart:convert';
import 'dart:io';

final Map<String, String> _texts = () {
  final out = <String, String>{};
  void walk(String prefix, Object? node) {
    if (node is Map) {
      node.forEach((k, v) => walk(prefix.isEmpty ? '$k' : '$prefix.$k', v));
    } else if (node is String) {
      out[prefix] = node;
    }
  }

  walk(
    '',
    jsonDecode(File('lib/resources/tom_forge_core_en.json').readAsStringSync()),
  );
  return out;
}();

/// The text at [key], or null.
String? coreLookup(String key) => _texts[key];
