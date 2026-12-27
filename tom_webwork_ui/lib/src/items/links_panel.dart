/// The Links tab (D4 §2.1): in the left panel of every area that shows
/// items, where the selected item appears — its lists, journals, mindmaps,
/// boards, calendar days and documents — its dependencies and `blocked_by`,
/// and the contacts it names. Each entry opens the item in the current
/// area's middle panel, whose tab then carries the button that moves it to
/// its own area (D4 §2.2); **All fields** opens the generic item view and
/// **Show in its area** the area it is at home in. "Show in mindmap" comes
/// with the mindmap (08_woneb4).
library;

import 'package:material_ui/material_ui.dart';
import 'package:tom_forge_kit/tom_forge_kit.dart' show ForgeTextScope;
import 'package:tom_forge_shared_ui/tom_forge_shared_ui.dart' show ForgeGraded;

import 'package:tom_webwork_core/tom_webwork_core.dart';

import '../areas/contacts/contacts_area.dart' show webworkShowContact;
import '../contacts/contacts_state.dart' show webworkResolveContact;
import '../content/attachment.dart' show webworkUiScope;
import '../shell/app_state.dart';
import '../shell/status_line.dart' show webworkDocumentDisplayName;
import 'item_places.dart';
import 'item_views.dart';

/// The item the Links tab is about: the light item selected in the active
/// section's tab, else that section; null with no section tab active.
WebworkItemRef? webworkSelectedItem(WebworkAppState app) {
  final tab = app.tabs.activeTab;
  if (tab == null) return null;
  final document = app.workspace.documents[tab.documentLocator];
  if (document == null) return null;
  final selection = app.blockSelection;
  if (selection != null &&
      selection.documentLocator == tab.documentLocator &&
      selection.sectionId == tab.sectionId &&
      selection.blockId != tab.sectionId &&
      document.item(selection.blockId) != null) {
    return WebworkItemRef(
      locator: tab.documentLocator,
      itemId: selection.blockId,
    );
  }
  final selected = tab.selection;
  if (selected != null &&
      selected != tab.sectionId &&
      document.item(selected) != null &&
      document.holderOf(selected)?.id == tab.sectionId) {
    return WebworkItemRef(locator: tab.documentLocator, itemId: selected);
  }
  if (document.item(tab.sectionId) == null) return null;
  return WebworkItemRef(locator: tab.documentLocator, itemId: tab.sectionId);
}

/// The Links tab's body over the session's selected item.
class WebworkLinksPanel extends StatelessWidget {
  const WebworkLinksPanel({super.key, required this.app});

  final WebworkAppState app;

  static const emptyKey = ValueKey('links-empty');

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([app, app.tabs, app.workspace]),
    builder: (context, _) {
      final textScope = ForgeTextScope(webworkUiScope());
      final ref = webworkSelectedItem(app);
      final document = ref == null
          ? null
          : app.workspace.documents[ref.locator];
      final item = ref == null ? null : document?.item(ref.itemId);
      if (ref == null || item == null) {
        return Center(
          key: emptyKey,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Text(
              textScope.text('items.links.emptyText.label'),
              textAlign: TextAlign.center,
            ),
          ),
        );
      }
      final places = webworkItemPlaces(app.workspace.documents, ref);
      final theme = Theme.of(context);
      return ListView(
        key: const ValueKey('links-panel'),
        padding: const EdgeInsets.symmetric(vertical: 8),
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Text(
              item.headline.isEmpty ? ref.itemId : item.headline,
              key: const ValueKey('links-heading'),
              style: theme.textTheme.titleSmall,
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Wrap(
              children: [
                _AllFields(app: app, ref: ref),
                _ShowInArea(app: app, ref: ref),
              ],
            ),
          ),
          for (final kind in WebworkItemPlaceKind.values)
            if (places.where((p) => p.kind == kind).toList() case final group
                when group.isNotEmpty) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 12, 12, 2),
                child: Text(
                  _kindTitle(textScope, kind),
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
              for (final place in group)
                _PlaceTile(app: app, ref: ref, place: place),
            ],
        ],
      );
    },
  );

  static String _kindTitle(
    ForgeTextScope textScope,
    WebworkItemPlaceKind k,
  ) => switch (k) {
    WebworkItemPlaceKind.home => textScope.text('items.links.homeText.label'),
    WebworkItemPlaceKind.list => textScope.text('items.links.listsText.label'),
    WebworkItemPlaceKind.journal => textScope.text(
      'items.links.journalsText.label',
    ),
    WebworkItemPlaceKind.mindmap => textScope.text(
      'items.links.mindmapsText.label',
    ),
    WebworkItemPlaceKind.board => textScope.text(
      'items.links.boardsText.label',
    ),
    WebworkItemPlaceKind.calendarDay => textScope.text(
      'items.links.calendarDaysText.label',
    ),
    WebworkItemPlaceKind.document => textScope.text(
      'items.links.documentsText.label',
    ),
    WebworkItemPlaceKind.dependency => textScope.text(
      'items.links.dependenciesText.label',
    ),
    WebworkItemPlaceKind.blocker => textScope.text(
      'items.links.blockedByText.label',
    ),
    WebworkItemPlaceKind.contact => textScope.text(
      'items.links.contactsText.label',
    ),
  };
}

class _PlaceTile extends StatelessWidget {
  const _PlaceTile({required this.app, required this.ref, required this.place});

  final WebworkAppState app;
  final WebworkItemRef ref;
  final WebworkItemPlace place;

  @override
  Widget build(BuildContext context) {
    final textScope = ForgeTextScope(webworkUiScope());
    final target = place.target;
    final where = place.where;
    if (place.kind == WebworkItemPlaceKind.contact && where != null) {
      // D41 §5: a contact opens in the Contacts area; one that does not
      // resolve shows the stored name or address, marked as not resolved.
      final found = webworkResolveContact(app, where, itemLocator: ref.locator);
      return ListTile(
        key: ValueKey('links-place-${place.kind.name}-${place.label}'),
        dense: true,
        title: Text(found?.contact.displayName ?? place.label),
        subtitle: found == null
            ? Text(textScope.text('items.links.unresolvedContactText.label'))
            : null,
        onTap: found == null
            ? null
            : () => webworkShowContact(app, where, itemLocator: ref.locator),
      );
    }
    final subtitle = place.missing
        ? textScope.text('items.links.missingText.label')
        : where == null
        ? null
        : webworkDocumentDisplayName(where);
    return ListTile(
      key: ValueKey('links-place-${place.kind.name}-${place.label}'),
      dense: true,
      title: Text(place.label),
      subtitle: subtitle == null ? null : Text(subtitle),
      enabled: target != null,
      onTap: target == null
          ? null
          : () => webworkOpenInCurrentArea(app, target),
      trailing: target == null ? null : _PlaceMenu(app: app, target: target),
    );
  }
}

enum _PlaceAction { allFields, showInArea }

class _PlaceMenu extends StatelessWidget {
  const _PlaceMenu({required this.app, required this.target});

  final WebworkAppState app;
  final WebworkItemRef target;

  @override
  Widget build(BuildContext context) {
    final textScope = ForgeTextScope(webworkUiScope());
    final allFields = textScope.auth('items.allFieldsButton');
    final showInArea = textScope.auth('items.showInAreaButton');
    return PopupMenuButton<_PlaceAction>(
      key: ValueKey('links-menu-$target'),
      icon: const Icon(Icons.more_vert, size: 18),
      onSelected: (action) => switch (action) {
        _PlaceAction.allFields => webworkShowAllFields(context, app, target),
        _PlaceAction.showInArea => webworkShowInItsArea(app, target),
      },
      itemBuilder: (_) => [
        if (allFields.isVisible)
          PopupMenuItem(
            value: _PlaceAction.allFields,
            enabled: allFields.isInteractive,
            child: Text(textScope.text('items.allFieldsButton.label')),
          ),
        if (showInArea.isVisible)
          PopupMenuItem(
            value: _PlaceAction.showInArea,
            enabled: showInArea.isInteractive,
            child: Text(textScope.text('items.showInAreaButton.label')),
          ),
      ],
    );
  }
}

class _AllFields extends StatelessWidget {
  const _AllFields({required this.app, required this.ref});

  final WebworkAppState app;
  final WebworkItemRef ref;

  @override
  Widget build(BuildContext context) {
    final textScope = ForgeTextScope(webworkUiScope());
    final grade = textScope.auth('items.allFieldsButton');
    return ForgeGraded(
      grade: grade,
      child: TextButton.icon(
        key: const ValueKey('links-all-fields'),
        icon: const Icon(Icons.list_alt, size: 18),
        label: Text(textScope.text('items.allFieldsButton.label')),
        onPressed: grade.isInteractive
            ? () => webworkShowAllFields(context, app, ref)
            : null,
      ),
    );
  }
}

class _ShowInArea extends StatelessWidget {
  const _ShowInArea({required this.app, required this.ref});

  final WebworkAppState app;
  final WebworkItemRef ref;

  @override
  Widget build(BuildContext context) {
    final textScope = ForgeTextScope(webworkUiScope());
    final grade = textScope.auth('items.showInAreaButton');
    final home = app.itemViews.homeAreaOf(ref);
    // Already in the area it is at home in: nothing to move to.
    if (home == null || home == app.areaLayout.activeArea.id) {
      return const SizedBox.shrink();
    }
    return ForgeGraded(
      grade: grade,
      child: TextButton.icon(
        key: const ValueKey('links-show-in-area'),
        icon: const Icon(Icons.open_in_new, size: 18),
        label: Text(textScope.text('items.showInAreaButton.label')),
        onPressed: grade.isInteractive
            ? () => webworkShowInItsArea(app, ref)
            : null,
      ),
    );
  }
}
