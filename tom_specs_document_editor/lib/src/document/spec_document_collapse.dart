// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

import '../specs_document_editor_trail.dart';
import 'spec_document_controller.dart';

/// Collapsing in the document editor (`tom_specs_editor_specification.md`
/// §23.4, DE7): per section, per level (*collapse to level n*: every section
/// deeper than n shows its headline only) and the whole document. The state
/// is UI state, kept in the review store with the document's other review
/// and UI state (Q10) and restored on open; it never changes the document.
extension SpecDocumentCollapsing on SpecDocumentController {
  /// A section's level: the root is level 0, its sections level 1, …
  static int levelOf(String path) => path.split('/').length - 1;

  /// The root's collapse level, or null when every level shows.
  int? collapseLevelOf(String rootSeg) =>
      review.entryFor(rootSeg)?.collapseLevel;

  /// Whether the section at [path] shows its headline only: as the user set
  /// it, else as the root's level says.
  bool isCollapsed(String path) {
    final own = review.entryFor(path)?.collapsed;
    if (own != null) return own;
    final level = collapseLevelOf(path.split('/').first);
    return level != null && levelOf(path) > level;
  }

  /// Collapses ([collapsed]) or opens the section at [path] (its chevron).
  void setCollapsed(String path, bool collapsed) {
    specsDocumentEditorTrail('${collapsed ? 'collapse' : 'expand'} $path');
    review.update(path, (e) => e.collapsed = collapsed);
  }

  /// Every section of the root [rootSeg] deeper than [level] collapsed; null
  /// shows every level. The sections' own settings go.
  void collapseToLevel(String rootSeg, int? level) {
    specsDocumentEditorTrail('collapse $rootSeg to level ${level ?? 'all'}');
    for (final key in review.entries.keys.toList()) {
      if ((key == rootSeg || key.startsWith('$rootSeg/')) &&
          review.entryFor(key)?.collapsed != null) {
        review.update(key, (e) => e.collapsed = null);
      }
    }
    review.update(rootSeg, (e) => e.collapseLevel = level);
  }

  /// Every section of [rootSeg] shows its headline only.
  void collapseAll(String rootSeg) => collapseToLevel(rootSeg, 0);

  /// Every section of [rootSeg] open.
  void expandAll(String rootSeg) => collapseToLevel(rootSeg, null);

  /// Opens every collapsed section on the way to [path] (a reveal).
  void expandTo(String path) {
    final segs = path.split('/');
    for (var n = 2; n <= segs.length; n++) {
      final at = segs.take(n).join('/');
      if (isCollapsed(at)) setCollapsed(at, false);
    }
  }

  /// How many child sections of [path] hold a value: what a collapsed
  /// section hides.
  int filledChildren(String path) {
    var n = 0;
    for (final (child, _) in childSections(path)) {
      if (hasValuesUnder(child)) n++;
    }
    return n;
  }
}
