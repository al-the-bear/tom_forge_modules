import 'package:material_ui/material_ui.dart';
import 'package:tom_forge_kit/tom_forge_kit.dart';
import 'package:tom_website_editor_core/tom_website_editor_core.dart';

/// The active-website picker of a view's toolbar: one entry per registered
/// website (their labels are runtime texts), graded as the element [authId]
/// (a `Select`) under [textScope].
///
/// Not built for a user who may not see it; shown without letting him choose
/// for one who may only read it or whom it is disabled for. The element's
/// label stands in the picker while no website is active.
class WebsiteSelectDropdown extends StatelessWidget {
  const WebsiteSelectDropdown({
    super.key,
    required this.textScope,
    required this.authId,
    required this.label,
    required this.websites,
    required this.activeWebsiteId,
    required this.onSelected,
  });

  /// The scope the element is read and graded under (the module's).
  final ForgeTextScope textScope;

  /// The element, e.g. `control.websiteSelect`.
  final String authId;

  /// The element's label, read by the caller under [textScope].
  final String label;

  /// The registered websites.
  final List<WebsiteEntry> websites;

  /// The active website, or null.
  final String? activeWebsiteId;

  /// Makes a website the active one.
  final void Function(String id) onSelected;

  @override
  Widget build(BuildContext context) {
    final grade = ForgeAuthGrade.narrow(context, textScope.auth(authId));
    if (!grade.isVisible) return const SizedBox.shrink();
    final picker = DropdownButton<String>(
      value: grade.showsContent ? activeWebsiteId : null,
      isDense: true,
      underline: const SizedBox.shrink(),
      hint: Text(label),
      items: [
        for (final website in websites)
          DropdownMenuItem(
            value: website.id,
            child: Text(website.label ?? website.id),
          ),
      ],
      onChanged: grade.isInteractive
          ? (id) {
              if (id != null) onSelected(id);
            }
          : null,
    );
    return grade.isInteractive
        ? picker
        : Tooltip(message: forgeNotPermittedTooltip(), child: picker);
  }
}
