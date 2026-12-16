// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

import 'package:flutter/foundation.dart';
import 'package:tom_md_browser_editor/tom_md_browser_editor.dart'
    show MdSearchHighlight;

/// The search hit shown (`tom_specs_editor_specification.md` §23.4): the
/// section it is in and the text it matched, which the tree's fields and the
/// reading view highlight.
@immutable
class SpecSearchHit {
  /// The hit at [path] matching [terms].
  const SpecSearchHit(this.path, this.terms);

  /// The path of the section or value the search matched.
  final String path;

  /// The text it matched, and whether case counts.
  final MdSearchHighlight terms;

  /// Whether the value at [valuePath] (a field of the tree) is the hit's: the
  /// same path, or one above or below it.
  bool covers(String valuePath) =>
      valuePath == path ||
      path.startsWith('$valuePath/') ||
      valuePath.startsWith('$path/');

  @override
  bool operator ==(Object other) =>
      other is SpecSearchHit && other.path == path && other.terms == terms;

  @override
  int get hashCode => Object.hash(path, terms);
}
