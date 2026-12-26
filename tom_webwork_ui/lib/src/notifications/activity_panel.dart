/// The right panel's Activity tab (D4 §2.10): a harmonium of Annotations and
/// Notifications — global like the panel, its sections pinned open together
/// or one at a time, kept by the area layout. A wave-1b1 build has no
/// Messages section and no AI tiles.
library;

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tom_area_layout/tom_area_layout.dart';
import 'package:tom_forge_kit/tom_forge_kit.dart';

import '../collaboration/section_annotation_panel.dart';
import '../content/attachment.dart' show webworkUiScope;
import '../shell/app_state.dart';
import 'notifications_panel.dart';

/// The Activity tab's id in the right panel.
const webworkActivityTabId = 'activity';

/// Its sections' ids in the harmonium.
abstract final class WebworkActivitySections {
  static const annotations = 'annotations';
  static const notifications = 'notifications';
}

/// The Activity tab's title.
String webworkActivityTitle() {
  final textScope = ForgeTextScope(webworkUiScope());
  return textScope.text('rightPanel.activityTab.text');
}

/// The harmonium's key in the area layout: a right-panel tab of sections.
final webworkActivityHarmonium = TomAreaTab.sections(
  id: webworkActivityTabId,
  title: webworkActivityTitle,
  icon: Icons.notifications_outlined,
  sections: const [],
);

/// The right panel's tabs of [app]: Activity, its badge the unread count —
/// unless its grade leaves it out.
List<ForgeRightPanelTab> webworkRightTabs(WebworkAppState app) {
  final textScope = ForgeTextScope(webworkUiScope());
  if (!textScope.auth('rightPanel.activityTab').isVisible) return const [];
  return [
    ForgeRightPanelTab(
      id: webworkActivityTabId,
      title: webworkActivityTitle(),
      icon: Icons.notifications_outlined,
      view: WebworkActivityView(),
      badge: app.unreadNotifications,
    ),
  ];
}

/// The Activity tab's view: the harmonium.
class WebworkActivityView extends ForgeView {
  @override
  late final ValueListenable<String> title = ValueNotifier(
    webworkActivityTitle(),
  );

  @override
  ValueListenable<String?> get titleExtension => ValueNotifier(null);

  @override
  IconData get icon => Icons.notifications_outlined;

  @override
  ForgeComponentSizeHints get sizeHints => const ForgeComponentSizeHints();

  @override
  Widget buildMain(BuildContext context) => const WebworkActivityHarmonium();

  @override
  Widget buildCopy(BuildContext context) => const WebworkActivityHarmonium();
}

/// Annotations and Notifications as a harmonium whose layout — open,
/// pinned, shares — the area layout keeps for the right panel.
class WebworkActivityHarmonium extends StatelessWidget {
  const WebworkActivityHarmonium({super.key});

  @override
  Widget build(BuildContext context) {
    final app = WebworkAppState.of(context);
    final layout = app.areaLayout;
    final textScope = ForgeTextScope(webworkUiScope());
    if (!textScope.auth('rightPanel').isVisible) return const SizedBox.shrink();
    return ListenableBuilder(
      listenable: layout,
      builder: (context, _) => Semantics(
        label: textScope.text('rightPanel.title'),
        container: true,
        child: TomHarmonium(
          sections: [
            if (textScope.auth('rightPanel.annotationsPanel').isVisible)
              TomHarmoniumSection(
                id: WebworkActivitySections.annotations,
                title: () =>
                    textScope.text('rightPanel.annotationsPanel.title'),
                icon: Icons.forum_outlined,
                builder: (_) => const WebworkActivityAnnotations(),
              ),
            if (textScope.auth('rightPanel.notificationsPanel').isVisible)
              TomHarmoniumSection(
                id: WebworkActivitySections.notifications,
                title: () =>
                    textScope.text('rightPanel.notificationsPanel.title'),
                icon: Icons.notifications_outlined,
                builder: (_) => const WebworkNotificationsPanel(),
              ),
          ],
          layout: layout.harmonium(
            TomAreaPanel.right,
            webworkActivityHarmonium,
          ),
          onChanged: (next) => layout.setHarmonium(
            TomAreaPanel.right,
            webworkActivityHarmonium,
            next,
          ),
        ),
      ),
    );
  }
}

/// The Annotations section: the D11 §8.1 panel on the active section of the
/// area on show, or what would appear there when there is none.
class WebworkActivityAnnotations extends StatelessWidget {
  const WebworkActivityAnnotations({super.key});

  /// The empty state's key.
  static const emptyKey = Key('webwork-activity-annotations-empty');

  @override
  Widget build(BuildContext context) {
    final app = WebworkAppState.of(context);
    return ListenableBuilder(
      listenable: Listenable.merge([app.tabs, app.areaLayout]),
      builder: (context, _) {
        final target = app.activeSectionTarget;
        if (target == null) {
          final textScope = ForgeTextScope(webworkUiScope());
          return Center(
            key: emptyKey,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                textScope.text('rightPanel.annotationsEmptyText.label'),
                textAlign: TextAlign.center,
              ),
            ),
          );
        }
        return WebworkSectionAnnotationPanel(
          documentLocator: target.documentLocator,
          sectionId: target.sectionId,
        );
      },
    );
  }
}
