/// What Webwork keeps of its layout beside the area layout's own state: the
/// phone overlay cluster's corner and arrangement (D4 §3.2), and the reading
/// of the editing area's entries a device stored before the tabs moved into
/// the area layout ([webworkMigrateEditingArea]).
///
/// Plain data, no widgets. Where it is written is the composition root's
/// decision (S26): the root maps [WebworkWorkspaceLayout.overlayCorner] and
/// [WebworkWorkspaceLayout.overlayArrangement] to the device file's
/// `overlayClusterCorner` and `overlayClusterArrangement` keys (by enum
/// name); the open documents and the tabs are kept by the area layout in the
/// device's `workspaceLayout` mapping (D4 §2.7).
library;

import 'workspace_controller.dart';
import '../tabs/tab_editor.dart' show webworkTabUri;

/// The four corners the phone overlay cluster snaps to (D4 §3.2). The names
/// are the values of the device file's `overlayClusterCorner` key.
enum WebworkOverlayCorner {
  topLeft,
  topRight,
  bottomLeft,
  bottomRight;

  /// The corner named [name], or null for anything else.
  static WebworkOverlayCorner? named(String? name) =>
      values.where((c) => c.name == name).firstOrNull;
}

/// The phone overlay cluster's two arrangements (D4 §3.2). The names are the
/// values of the device file's `overlayClusterArrangement` key.
enum WebworkOverlayArrangement {
  column,
  row;

  /// The arrangement named [name], or null for anything else.
  static WebworkOverlayArrangement? named(String? name) =>
      values.where((a) => a.name == name).firstOrNull;
}

/// The phone overlay cluster's place (D4 §3.2).
class WebworkWorkspaceLayout {
  /// The phone overlay cluster's corner, or null for the default.
  final WebworkOverlayCorner? overlayCorner;

  /// The phone overlay cluster's arrangement, or null for the default.
  final WebworkOverlayArrangement? overlayArrangement;

  const WebworkWorkspaceLayout({this.overlayCorner, this.overlayArrangement});

  /// Whether [other] would be written as the same settings.
  bool sameAs(WebworkWorkspaceLayout other) =>
      overlayCorner == other.overlayCorner &&
      overlayArrangement == other.overlayArrangement;
}

/// The entries of a `workspaceLayout` mapping a device stored before the
/// tabs moved into the area layout: the open documents and the panes.
const webworkEditingAreaEntries = {'documents', 'panes', 'activePane'};

/// Reads the editing area's entries [stored] holds (`documents`, `panes`,
/// `activePane`, written before the tabs were kit editors) into the area
/// layout's form: the open documents as the Documents area's state, each
/// remembered tab as its editor's URI with its view mode, under
/// `areas.<area>`; the old entries are dropped, everything else is kept. A
/// mapping without them is answered as it is. Read once: the layout writes
/// the new form from then on.
Map<String, Object?> webworkMigrateEditingArea(
  Map<String, Object?> stored, {
  String area = 'documents',
}) {
  if (!stored.keys.any(webworkEditingAreaEntries.contains)) return stored;
  final areas = <String, Object?>{
    ...?(stored['areas'] as Map?)?.cast<String, Object?>(),
  };
  final documents = <String>[
    for (final locator in _list(stored['documents']))
      if (locator is String && locator.isNotEmpty) locator,
  ];
  final panes = <Map<String, Object?>>[];
  for (final pane in _list(stored['panes'])) {
    if (pane is! Map) continue;
    final editors = <Object?>[];
    for (final tab in _list(pane['tabs'])) {
      if (tab is! Map) continue;
      final entry = _tabOf(tab);
      if (entry == null) continue;
      final view = WebworkViewMode.values
          .where((m) => m.name == tab['view'])
          .firstOrNull;
      final uri = webworkTabUri(entry).toString();
      editors.add(
        view == null || view == WebworkViewMode.rendered
            ? uri
            : {
                'uri': uri,
                'state': {'view': view.name},
              },
      );
    }
    final weight = pane['weight'];
    final active = pane['active'];
    panes.add({
      'weight': weight is num && weight > 0 ? weight : 1,
      'active': active is int && active >= 0 ? active : 0,
      'editors': editors,
    });
  }
  final active = stored['activePane'];
  areas[area] = {
    ...?(areas[area] as Map?)?.cast<String, Object?>(),
    'state': {'documents': documents},
    if (panes.isNotEmpty) 'panes': panes,
    if (panes.isNotEmpty) 'activePane': active is int ? active : 0,
  };
  return {
    for (final entry in stored.entries)
      if (!webworkEditingAreaEntries.contains(entry.key))
        entry.key: entry.value,
    'area': stored['area'] ?? area,
    'areas': areas,
  };
}

/// The tab an old pane entry names, or null for a malformed one.
WebworkPaneTab? _tabOf(Map tab) {
  // The settings page of an earlier build is the Configuration area now
  // (D4 §5): its tab is not brought back.
  if (tab['settings'] == true) return null;
  final root = tab['root'];
  return switch ((
    tab['document'],
    tab['section'],
    tab['file'],
    tab['viewId'],
    tab['folder'],
  )) {
    (final String document, final String section, _, _, _) => WebworkTab(
      documentLocator: document,
      sectionId: section,
    ),
    (_, _, final String file, _, _) when root is String => WebworkFileTab(
      root: root,
      path: file,
    ),
    (_, _, _, final String viewId, final String folder) when root is String =>
      WebworkViewTab(viewId: viewId, root: root, path: folder),
    _ => null,
  };
}

List<Object?> _list(Object? value) =>
    value is List ? value.cast<Object?>() : const [];
