/// The two views of an item in Webwork (D2 §2.6, D4 §2.1): an area's own
/// view, which each area registers here, and the generic item view of
/// `tom_todo_ui`, opened as **All fields** over Webwork's stores.
///
/// An area that shows items registers a [WebworkAreaItemView]: the row it
/// draws for an item, the editor it opens it in, and which items are at home
/// in it. **Show in its area** opens an item in the area it is at home in;
/// the layout's move-to-area tab button asks the same registry
/// ([WebworkAreaItemViews.homeAreaOf]). The registry belongs to the session
/// (`WebworkAppState.itemViews`), so the desktop, the browser and the phone
/// roots share it.
library;

import 'package:material_ui/material_ui.dart';
import 'package:tom_forge_kit/tom_forge_kit.dart' show ForgeTextScope;
import 'package:tom_todo_model/tom_todo_model.dart';
import 'package:tom_todo_ui/tom_todo_ui.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';

import '../contacts/contacts_state.dart' show webworkContactOffers;
import '../content/attachment.dart' show webworkUiScope;
import '../shell/app_state.dart';

/// One item of an open document: its locator and its id — a section's, or a
/// light item's inside one.
@immutable
class WebworkItemRef {
  const WebworkItemRef({required this.locator, required this.itemId});

  final String locator;
  final String itemId;

  @override
  bool operator ==(Object other) =>
      other is WebworkItemRef &&
      other.locator == locator &&
      other.itemId == itemId;

  @override
  int get hashCode => Object.hash(locator, itemId);

  @override
  String toString() => '$locator#$itemId';
}

/// What an area shows of an item and how it opens it (D4 §2.1's area
/// views).
class WebworkAreaItemView {
  const WebworkAreaItemView({
    required this.areaId,
    required this.isHome,
    required this.row,
    required this.open,
  });

  /// The area, as the layout knows it.
  final String areaId;

  /// Whether [ref] is at home in this area (where **Show in its area**
  /// takes it).
  final bool Function(WebworkItemRef ref) isHome;

  /// The row the area draws for [ref] in its lists.
  final Widget Function(BuildContext context, WebworkItemRef ref) row;

  /// Opens [ref] in the area's own editor, in its middle panel.
  final void Function(WebworkItemRef ref) open;
}

/// The areas' item views, by area: the area view contract.
class WebworkAreaItemViews extends ChangeNotifier {
  final Map<String, WebworkAreaItemView> _views = {};

  /// Registers [view], replacing the one its area had.
  void register(WebworkAreaItemView view) {
    _views[view.areaId] = view;
    notifyListeners();
  }

  /// Removes [areaId]'s view.
  void unregister(String areaId) {
    if (_views.remove(areaId) != null) notifyListeners();
  }

  /// The areas that registered a view, in registration order.
  Iterable<String> get areas => _views.keys;

  /// [areaId]'s view, or null.
  WebworkAreaItemView? viewOf(String areaId) => _views[areaId];

  /// The view of the area [ref] is at home in: the first registered that
  /// claims it; null when none does.
  WebworkAreaItemView? homeOf(WebworkItemRef ref) {
    for (final view in _views.values) {
      if (view.isHome(ref)) return view;
    }
    return null;
  }

  /// The area [ref] is at home in, or null.
  String? homeAreaOf(WebworkItemRef ref) => homeOf(ref)?.areaId;
}

/// What the generic view of an item is given: the item, its home store's
/// capabilities, its types' context and whether its values are hidden.
class WebworkItemForView {
  const WebworkItemForView({
    required this.item,
    required this.home,
    required this.typeContext,
    required this.concealValues,
  });

  final TomItem item;
  final TomItemHomeCapabilities home;
  final TomItemTypeContext typeContext;
  final bool concealValues;
}

/// The kind of container a section's body makes it (what the computed item
/// types are read from), or null for a section that is no container of
/// items.
TomContainerKind? webworkContainerKindOf(WebworkSection section) =>
    switch (section.type) {
      WebworkBodyKind.list => TomContainerKind.list,
      WebworkBodyKind.journal => TomContainerKind.journal,
      WebworkBodyKind.mindmap => TomContainerKind.mindmap,
      WebworkBodyKind.smartlist => TomContainerKind.smartlist,
      WebworkBodyKind.container ||
      WebworkBodyKind.richtext ||
      WebworkBodyKind.md => TomContainerKind.document,
      WebworkBodyKind.spreadsheet ||
      WebworkBodyKind.kanban ||
      WebworkBodyKind.calendar ||
      WebworkBodyKind.password ||
      WebworkBodyKind.dataset ||
      WebworkBodyKind.script ||
      WebworkBodyKind.contacts ||
      WebworkBodyKind.foreign => null,
    };

/// The section [membershipRef] (`#<id>` or `<locator>#<id>`) names among
/// [documents], [home] first; null when it names none that is open.
WebworkSection? webworkResolveSectionRef(
  Map<String, WebworkDocument> documents,
  String home,
  String membershipRef,
) {
  final WebworkRef ref;
  try {
    ref = WebworkRef.parse(membershipRef);
  } on FormatException {
    return null;
  }
  final inHome = documents[home]?.sections[ref.sectionId];
  if (inHome != null) return inHome;
  if (ref.isInternal) return null;
  for (final document in documents.values) {
    final section = document.sections[ref.sectionId];
    if (section != null) return section;
  }
  return null;
}

/// [ref]'s item as the generic view takes it, or null when its document is
/// not open or holds no such item. Its home is the document: every field
/// held, read-only while the document is; an item of a password section
/// shows no values (S9).
WebworkItemForView? webworkItemForView(
  WebworkAppState app,
  WebworkItemRef ref,
) {
  final documents = app.workspace.documents;
  final document = documents[ref.locator];
  final item = document?.item(ref.itemId);
  if (document == null || item == null) return null;
  final holder = document.holderOf(ref.itemId);
  return WebworkItemForView(
    item: item,
    home: TomItemHomeCapabilities(
      heldFields: TomFieldSet.all,
      kind: TomItemHomeKind.document,
      readOnly: app.isReadOnly(ref.locator),
    ),
    typeContext: TomItemTypeContext(
      home: holder == null || holder.id == ref.itemId
          ? null
          : webworkContainerKindOf(holder),
      kindOf: (membership) {
        final section = webworkResolveSectionRef(
          documents,
          ref.locator,
          membership,
        );
        return section == null ? null : webworkContainerKindOf(section);
      },
    ),
    concealValues: holder?.type == WebworkBodyKind.password,
  );
}

/// Opens **All fields** — the generic item view — over [ref], and writes
/// what it answers into the item's document as one undoable step (D2 §2.3
/// `writeItem`). Checked again here, as every action is when it runs:
/// graded none, nothing opens. Answers whether the item changed.
Future<bool> webworkShowAllFields(
  BuildContext context,
  WebworkAppState app,
  WebworkItemRef ref,
) async {
  final textScope = ForgeTextScope(webworkUiScope());
  if (!textScope.auth('items.allFieldsButton').isInteractive) return false;
  final view = webworkItemForView(app, ref);
  if (view == null) return false;
  final edited = await showTomGenericItemView(
    context,
    item: view.item,
    home: view.home,
    typeContext: view.typeContext,
    concealValues: view.concealValues,
    // D41 §5: the contacts the item's people fields are offered.
    peopleOffers: webworkContactOffers(app, itemLocator: ref.locator),
  );
  if (edited == null) return false;
  final document = app.workspace.documents[ref.locator];
  if (document == null || app.isReadOnly(ref.locator)) return false;
  document.writeItem(edited);
  return true;
}

/// **Show in its area**: opens [ref] in the area it is at home in, that
/// area brought forward. Answers false when no area claims it.
bool webworkShowInItsArea(WebworkAppState app, WebworkItemRef ref) {
  final textScope = ForgeTextScope(webworkUiScope());
  if (!textScope.auth('items.showInAreaButton').isInteractive) return false;
  final home = app.itemViews.homeOf(ref);
  if (home == null) return false;
  final layout = app.areaLayout;
  if (layout.activeArea.id != home.areaId || layout.pinnedShown != null) {
    layout.selectArea(home.areaId);
  }
  home.open(ref);
  return true;
}

/// Opens [ref] in the **current** area's view (the Links tab's entries),
/// else in the area it is at home in.
void webworkOpenInCurrentArea(WebworkAppState app, WebworkItemRef ref) {
  final current = app.itemViews.viewOf(app.areaLayout.activeArea.id);
  if (current != null) {
    current.open(ref);
  } else {
    app.itemViews.homeOf(ref)?.open(ref);
  }
}

/// Documents' view of an item: a row naming the item and its section, and
/// the section's tab as its editor — a light item opens its holder's tab
/// with the item selected. Every item of an open document is at home here
/// until the item areas claim theirs.
WebworkAreaItemView webworkDocumentsItemView(
  WebworkAppState app, {
  required String areaId,
}) => WebworkAreaItemView(
  areaId: areaId,
  isHome: (ref) =>
      app.workspace.documents[ref.locator]?.item(ref.itemId) != null,
  row: (context, ref) {
    final document = app.workspace.documents[ref.locator];
    final item = document?.item(ref.itemId);
    final holder = document?.holderOf(ref.itemId);
    return ListTile(
      key: ValueKey('documents-item-row-$ref'),
      dense: true,
      title: Text(item?.headline ?? ref.itemId),
      subtitle: holder == null || holder.id == ref.itemId
          ? null
          : Text(holder.headline),
    );
  },
  open: (ref) => webworkOpenInDocuments(app, ref),
);

/// Opens [ref] in Documents: its section's tab, a light item selected in
/// its holder's.
void webworkOpenInDocuments(WebworkAppState app, WebworkItemRef ref) {
  final document = app.workspace.documents[ref.locator];
  final holder = document?.holderOf(ref.itemId);
  if (holder == null) return;
  final tab = app.tabs.openSection(locator: ref.locator, sectionId: holder.id);
  if (holder.id != ref.itemId) {
    app.tabs.setPlace(tab, selection: ref.itemId);
  }
}
