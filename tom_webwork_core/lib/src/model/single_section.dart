import 'document.dart';
import 'section.dart';

/// The section of a **single-section document** (the file of a content
/// editor's kind: a quick-start document, D4 §2.1; webwork 07_woneb12): the
/// root is a container holding exactly one child, a section of this
/// document (no reference to another one) that is not a container itself.
/// Null for every other document. The section's body type names the kind.
WebworkSection? webworkSingleSectionOf(WebworkDocument document) {
  final root = document.sections[document.rootId];
  if (root == null || root.type != WebworkBodyKind.container) return null;
  if (root.children.length != 1) return null;
  final ref = root.children.single.ref;
  if (ref.documentLocator != null) return null;
  final section = document.sections[ref.sectionId];
  if (section == null || section.type == WebworkBodyKind.container) {
    return null;
  }
  return section;
}
