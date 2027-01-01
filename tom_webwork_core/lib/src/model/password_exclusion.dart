/// Seam **S9**: the one question "is this section's content withheld?".
///
/// A password section's content is in no projection. Every place that
/// produces content from a section — the YAML fragment, the serialize walk,
/// the search text, the AI context, the script snapshot, the agent tools —
/// asks here and nowhere else, so that the boundary has one name a reader can
/// search for and one place it can be changed.
///
/// What a user interface *offers* for a password section — its icon, its view
/// mode, the menus it leaves out — is a different question and is not asked
/// here.
library;

import 'document.dart';
import 'section.dart';
import 'user_message.dart';

/// Whether [section]'s content is withheld from every projection.
bool webworkWithholdsPasswordContent(WebworkSection section) =>
    webworkTypeWithholdsContent(section.type);

/// [webworkWithholdsPasswordContent] for a type with no section in hand.
bool webworkTypeWithholdsContent(WebworkBodyKind type) =>
    type == WebworkBodyKind.password;

/// Removes every password section from [document] and every internal child
/// slot naming one — D1 §9.3 steps 1 and 2 applied to the open model, once a
/// plaintext container that could not hold them has been written.
///
/// Through the D2 §2.3 API rather than by construction (the strip a serializer
/// runs, `webworkStripPasswordSections`, builds a copy): this is the document
/// the user goes on editing, so its removal is an undoable edit. The root is
/// never removed. Answers the ids removed, in document order.
List<String> webworkDropPasswordSections(
  WebworkDocument document, {
  ForgeText label = const WebworkCoreText('undo.saveAsText.label'),
}) {
  final removed = [
    for (final section in document.sections.values)
      if (section.id != document.rootId &&
          webworkWithholdsPasswordContent(section))
        section.id,
  ];
  if (removed.isEmpty) return const [];
  document.runGroup(label, () {
    for (final id in removed) {
      document.deleteSection(id, label: label);
    }
  });
  return removed;
}
