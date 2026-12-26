import 'dart:ui' show Size;

import 'package:flutter/foundation.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';

import 'workspace_layout.dart';
import '../content/section_editor_hosting.dart';

export 'workspace_layout.dart';

/// Per-tab view mode (spec_app_shell §1.3).
///
/// [split] is the desktop/tablet side-by-side form — the source editor beside
/// the rendered body. The phone has no room for two editors, so there a split
/// tab is shown rendered and the toggle offers [rendered] and [source] only
/// ([webworkEffectiveViewMode]).
enum WebworkViewMode {
  rendered,
  source,
  split;

  /// The status-line and toggle label.
  String get label => switch (this) {
    WebworkViewMode.rendered => 'rendered',
    WebworkViewMode.source => 'source',
    WebworkViewMode.split => 'side by side',
  };

  /// Whether the canonical source editor is on screen in this mode.
  bool get showsSource => this != WebworkViewMode.rendered;
}

/// The view mode [tab] is actually drawn in, for a section of [type] in
/// [layout] (§1.3).
///
/// Two rules override the tab's own choice. **A password section has no
/// source view** — its secrets live in native KDBX fields and are never text —
/// so it is always [WebworkViewMode.rendered], whatever the tab holds. **The
/// phone has no split**, so a split tab shows rendered there; the mode is kept
/// on the tab, so widening the window back past 600 lp restores the split.
WebworkViewMode webworkEffectiveViewMode(
  WebworkViewMode mode,
  WebworkBodyKind type,
  WebworkLayoutMode layout,
) {
  if (type == WebworkBodyKind.password) return WebworkViewMode.rendered;
  if (layout == WebworkLayoutMode.phone && mode == WebworkViewMode.split) {
    return WebworkViewMode.rendered;
  }
  return mode;
}

/// Layout mode, selected by the shortest window side (spec_app_shell §1.1).
enum WebworkLayoutMode { desktop, phone }

/// The 600-lp breakpoint between the two layout modes (§1.1).
const double kWebworkPhoneBreakpoint = 600;

/// The layout mode for a window of [size] (§1.1).
WebworkLayoutMode webworkLayoutModeFor(Size size) =>
    size.shortestSide < kWebworkPhoneBreakpoint
    ? WebworkLayoutMode.phone
    : WebworkLayoutMode.desktop;

/// What a pane's tab row holds: one of the four D4 §2.2 tab kinds (D36 §5.4).
///
/// Sealed, so every place that draws or persists a tab says what it does for
/// each kind. A **section** tab ([WebworkTab]) views a section of an open
/// document — the document root included, which is its root section; a
/// [WebworkFileTab] views a plain file in a Workspace root; a [WebworkViewTab]
/// is a view a registered host draws over a folder, the D36 §11 quest view
/// first. Every tab carries its own view mode.
sealed class WebworkPaneTab {
  WebworkViewMode viewMode;

  /// How far the tab's body is scrolled, in logical pixels (D4 §4.3: where
  /// the user left it). A position, never content.
  double scroll = 0;

  /// The block the selection was last in (D2 §4.1 block id), or null. A
  /// position, never content; a body without blocks never sets it.
  String? selection;

  WebworkPaneTab({this.viewMode = WebworkViewMode.rendered});
}

/// A plain file in a D36 Workspace root, open in a pane.
///
/// Identified by the root's path and the file's path relative to it — the
/// root because a file is shown "in" the root it was opened from, which is
/// what restores it (D36 §5.4).
class WebworkFileTab extends WebworkPaneTab {
  /// The root's absolute path.
  final String root;

  /// The file's path relative to [root], with `/` separators.
  final String path;

  WebworkFileTab({required this.root, required this.path, super.viewMode});

  /// The file's own name — the tab's title (D36 §5.4).
  String get name => path.split('/').last;

  /// Whether [other] names the same file.
  bool sameFile(WebworkFileTab other) =>
      other.root == root && other.path == path;
}

/// A view a registered host draws over a folder of a Workspace root — the
/// D36 §11 quest view — keyed by the view's id.
class WebworkViewTab extends WebworkPaneTab {
  /// The registered view's id (`WebworkPaneViewRegistry`).
  final String viewId;

  /// The root's absolute path.
  final String root;

  /// The folder's path relative to [root].
  final String path;

  WebworkViewTab({
    required this.viewId,
    required this.root,
    required this.path,
  });

  bool sameView(WebworkViewTab other) =>
      other.viewId == viewId && other.root == root && other.path == path;
}

/// The Settings page (D4 §5, W15) — the D3 §1.1 settings laid out as a page
/// in the editing area rather than squeezed into the side panel. One per
/// window: opening it again reveals the one already open.
class WebworkSettingsTab extends WebworkPaneTab {
  WebworkSettingsTab();
}

/// An open section tab: a section of an open document, with its own view
/// mode. The same section MAY be open in two panes — each is a distinct tab
/// instance (identity by reference) that views the one shared model (§2.2).
class WebworkTab extends WebworkPaneTab {
  /// The document this tab views.
  ///
  /// It changes in exactly one case, D4 §4.4's Save as, where the open
  /// document moves to a new locator and keeps its model, its history and its
  /// tabs ([WebworkWorkspaceController.relocateDocument], [relocateTo]) — so
  /// the tab is the same tab, with the same identity and view mode, and not a
  /// new one that looks like it.
  String get documentLocator => _documentLocator;
  String _documentLocator;

  /// Follows the document to [locator] after Save as moved it there; called
  /// by the tabs, which see the move.
  void relocateTo(String locator) => _documentLocator = locator;

  final String sectionId;

  /// The section this tab views, as a frame and its host name it.
  WebworkSectionTarget get target =>
      WebworkSectionTarget(_documentLocator, sectionId);

  WebworkTab({
    required this._documentLocator,
    required this.sectionId,
    super.viewMode,
  });
}

/// The open documents of the shell (spec_app_shell §2): their handles, the
/// dirty view over their own flags, and the phone overlay cluster's place.
/// The tabs that show them are kit editors in the area layout's Documents
/// panes (`WebworkTabs`).
///
/// Deliberately UI-framework-light: it extends [ChangeNotifier] but holds no
/// widgets, so it is unit-testable without a widget tree.
class WebworkWorkspaceController extends ChangeNotifier {
  /// Open documents by locator, as **handles** rather than bare models.
  ///
  /// The handle is what carries the container revision the next save compares
  /// against; its `document` is the one model for that container while it is
  /// open — a merge after a lost race edits it in place (D2 §7).
  final Map<String, WebworkOpenDocument> _documents = {};

  /// The documents opened to be shown, oldest first, until the tabs take
  /// them ([takeRevealRequests]).
  final List<String> _revealRequests = [];

  WebworkOverlayCorner _overlayCorner = WebworkOverlayCorner.bottomRight;
  WebworkOverlayArrangement _overlayArrangement =
      WebworkOverlayArrangement.column;

  /// The open handles by locator.
  Map<String, WebworkOpenDocument> get openDocuments =>
      Map.unmodifiable(_documents);

  /// The open document models by locator — what navigation, search and the
  /// content views read.
  Map<String, WebworkDocument> get documents => {
    for (final e in _documents.entries) e.key: e.value.document,
  };

  /// The open documents as a **resolver**, for anything that follows a
  /// cross-document `$ref`.
  ///
  /// Live rather than a snapshot: [documents] builds a fresh map on every read,
  /// which is fine for a one-off but wrong in a render path called per frame,
  /// and wrong again for a resolver held across an `await` while another
  /// document opens.
  WebworkDocumentResolver get resolver => _OpenDocumentResolver(_documents);

  /// The corner the phone overlay cluster sits in, a device setting (§3.2).
  /// Lower right until somebody drags it.
  WebworkOverlayCorner get overlayCorner => _overlayCorner;

  void setOverlayCorner(WebworkOverlayCorner corner) {
    if (corner == _overlayCorner) return;
    _overlayCorner = corner;
    notifyListeners();
  }

  /// Whether the phone overlay cluster is a column or a row, a device setting
  /// (§3.2). A column until somebody holds it.
  WebworkOverlayArrangement get overlayArrangement => _overlayArrangement;

  void setOverlayArrangement(WebworkOverlayArrangement arrangement) {
    if (arrangement == _overlayArrangement) return;
    _overlayArrangement = arrangement;
    notifyListeners();
  }

  /// The locator [document] is open under, or null when it is not open here.
  ///
  /// By identity rather than by equality: two documents may legitimately hold
  /// the same sections — a merge view's base pane is exactly that — and the
  /// question here is *which open handle this is*, not which one it resembles.
  String? locatorOf(WebworkDocument document) {
    for (final entry in _documents.entries) {
      if (identical(entry.value.document, document)) return entry.key;
    }
    return null;
  }

  /// Whether [locator]'s document has unsaved work.
  ///
  /// A **projection of the document's own flag**, never a set the shell keeps:
  /// a stored set would be a second change-propagation channel, which D2 §8.2
  /// says does not exist. The document sets its own flag on every §2.3
  /// mutation and the stores clear it on save.
  bool isDirty(String locator) => _documents[locator]?.document.dirty ?? false;

  Set<String> get dirtyDocuments => {
    for (final entry in _documents.entries)
      if (entry.value.document.dirty) entry.key,
  };

  bool get hasDirtyDocuments =>
      _documents.values.any((open) => open.document.dirty);

  /// The document a tab views, or `null` if it was closed.
  WebworkDocument? documentFor(WebworkTab tab) =>
      _documents[tab.documentLocator]?.document;

  /// The save handle for [locator], or `null` if it is not open.
  WebworkOpenDocument? handleFor(String locator) => _documents[locator];

  /// The section a tab views, or `null` if it no longer resolves.
  WebworkSection? sectionFor(WebworkTab tab) =>
      documentFor(tab)?.sections[tab.sectionId];

  /// The open document at [locator], or `null`.
  WebworkDocument? documentAt(String locator) => _documents[locator]?.document;

  /// The section [target] names, or `null` if it no longer resolves.
  WebworkSection? sectionAt(WebworkSectionTarget target) =>
      documentAt(target.documentLocator)?.sections[target.sectionId];

  // --- Documents -----------------------------------------------------------

  /// Registers [open] and, with [reveal], asks for its root section to be
  /// shown as a tab ([takeRevealRequests]). Re-opening an already-open
  /// locator replaces the handle.
  void openDocument(WebworkOpenDocument open, {bool reveal = true}) {
    _documents[open.locator] = open;
    if (reveal) _revealRequests.add(open.locator);
    notifyListeners();
  }

  /// The documents opened since the last call that asked to be shown, oldest
  /// first: the tabs take them when the workspace notifies.
  List<String> takeRevealRequests() {
    if (_revealRequests.isEmpty) return const [];
    final taken = List.of(_revealRequests);
    _revealRequests.clear();
    return taken;
  }

  /// Moves the open document at [from] to [to]'s locator — D4 §4.4's Save as,
  /// whose converted copy "becomes the open document".
  ///
  /// [to] carries the **same model** as the handle it replaces (asserted), so
  /// nothing about what the user sees changes but the name: the tabs follow
  /// the model to [to] (`WebworkTabs`), and the Explorer keeps the document
  /// where it was in the list. Nothing happens when [from] is not open.
  void relocateDocument(String from, WebworkOpenDocument to) {
    final previous = _documents[from];
    if (previous == null) return;
    assert(
      identical(previous.document, to.document),
      'a relocation keeps the model; a new model is an openDocument',
    );
    final entries = _documents.entries.toList();
    _documents.clear();
    for (final entry in entries) {
      if (entry.key == from) {
        _documents[to.locator] = to;
      } else if (entry.key != to.locator) {
        _documents[entry.key] = entry.value;
      }
    }
    notifyListeners();
  }

  /// Closes a document: drops the model; its tabs go with it (`WebworkTabs`).
  void closeDocument(String locator) {
    // No dirty bookkeeping: a closed document is not in [_documents], so the
    // projection stops reporting it by virtue of the close itself.
    _documents.remove(locator);
    _revealRequests.remove(locator);
    notifyListeners();
  }

  /// Reports that [locator]'s document was written, so the derived dirty view
  /// repaints.
  ///
  /// **Not a state change** — the store cleared `WebworkDocument.dirty` inside
  /// the save, and [isDirty] reads that. What this supplies is the one thing
  /// the flag's clearing does not: a notification. "Was persisted" is not a
  /// change to the document, so §8.2 has nothing to say about it and there is
  /// exactly one place — the save flow — that knows.
  void documentSaved(String locator) {
    if (_documents.containsKey(locator)) notifyListeners();
  }
}

/// The live view behind [WebworkWorkspaceController.resolver]: reads the
/// controller's own handle map, so a document opened after the resolver was
/// handed out resolves through it.
class _OpenDocumentResolver implements WebworkDocumentResolver {
  final Map<String, WebworkOpenDocument> _documents;

  const _OpenDocumentResolver(this._documents);

  @override
  WebworkDocument? documentAt(String locator) => _documents[locator]?.document;

  @override
  String? locatorOf(WebworkDocument document) {
    for (final entry in _documents.entries) {
      if (identical(entry.value.document, document)) return entry.key;
    }
    return null;
  }
}
