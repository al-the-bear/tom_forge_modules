/// D4 §2.7: the open documents and their tabs "restore on start", through
/// the area layout — the Documents area's own state reopens the documents,
/// its panes reopen the tabs ([webworkTabEditorFor]).
library;

import 'package:tom_basics/diagnostics.dart';
import 'package:tom_core_storage/tom_core_storage.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart'
    show webworkStorageFailureNotice, WebworkStorageStep;
import 'package:tom_forge_kit/tom_forge_kit.dart'
    show ForgeEditor, ForgeStateStore, ForgeTextScope;
import 'package:tom_area_layout/tom_area_layout.dart' show TomAreaMiddleState;

import '../content/attachment.dart' show webworkUiScope;
import '../controller/workspace_controller.dart';
import '../shell/app_state.dart';
import '../tabs/tab_editor.dart';
import '../texts/resolve_text.dart';
import 'continue_flow.dart';

/// Restores the area layout from [store] — the areas' panels, the open
/// documents, the tabs with where the user was in each — with the phone
/// overlay cluster's [overlayCorner] and [overlayArrangement], and then
/// starts writing the overlay's changes (see `WebworkLayoutPersistence`).
/// Without a store the layout is kept for the run only.
///
/// **Continue where you left off** (D4 §4.3): when the last session left
/// unsaved changes on the device, the user is asked first
/// (`webworkAskToContinue`). Continuing reopens, besides the remembered
/// documents, every document with unsaved changes kept on the device — each
/// with its changes applied, through the lifecycle's open. Starting fresh
/// discards them and shows the default layout with nothing open.
Future<void> restoreWebworkWorkspace(
  WebworkAppState app, {
  ForgeStateStore? store,
  WebworkOverlayCorner? overlayCorner,
  WebworkOverlayArrangement? overlayArrangement,
}) async {
  if (overlayCorner != null) app.workspace.setOverlayCorner(overlayCorner);
  if (overlayArrangement != null) {
    app.workspace.setOverlayArrangement(overlayArrangement);
  }
  final continuing = await webworkAskToContinue(app);
  app.tabs.restoresDocuments = continuing;
  try {
    await app.areaLayout.restore(store: store);
  } finally {
    app.tabs.restoresDocuments = true;
  }
  if (continuing) {
    final copies = [...?await app.lifecycle.localCopies?.locators()]..sort();
    for (final locator in copies) {
      await _reopen(app, locator);
    }
  } else {
    await webworkCloseEverything(app);
  }
  app.layoutPersistence.arm();
}

/// The Documents area's own state in the layout (D4 §2.7): the open
/// documents, in the order the Explorer lists them — one with no tab is
/// still open.
///
/// **A restore never prompts.** A document reopens only if the keys and
/// tokens this device already holds open it. One that would need a key or a
/// token typed, or that cannot be opened at all (moved, deleted, offline), is
/// skipped with a notice, and its tabs come back as placeholders that say why
/// and offer to locate it ([webworkTabEditorFor]). A start that raised a
/// dialog per encrypted document before the window had been looked at would
/// be asking for keys to documents nobody has asked to see, in an order
/// nobody chose.
TomAreaMiddleState webworkOpenDocumentsState(WebworkAppState app) =>
    TomAreaMiddleState(
      save: () => {'documents': app.workspace.documents.keys.toList()},
      restore: (state) async {
        // Start fresh: nothing of the last session is reopened.
        if (!app.tabs.restoresDocuments) return;
        final documents = state is Map ? state['documents'] : null;
        if (documents is! List) return;
        for (final locator in {...documents.whereType<String>()}) {
          await _reopen(app, locator);
        }
      },
      // A write that changes nothing is not stored (the device's store).
      changes: app.workspace,
    );

Future<void> _reopen(WebworkAppState app, String locator) async {
  if (locator.isEmpty || app.workspace.handleFor(locator) != null) return;
  final textScope = ForgeTextScope(webworkUiScope());
  final String why;
  try {
    app.workspace.openDocument(
      await app.lifecycle.open(locator),
      reveal: false,
    );
    return;
  } on TomKeyRequiredException {
    why = textScope.text('tabs.needsKeyMessage.text');
    app.tabs.lockedDocuments.add(locator);
  } on TomTokenRequiredException {
    why = textScope.text('tabs.needsTokenMessage.text');
  } on Exception catch (error) {
    why = _sentence(locator, error);
  } on StateError catch (error) {
    why = _sentence(locator, error);
  }
  app.tabs.notReopened[locator] = why;
  final skipped = textScope.text(
    'tabs.notReopenedMessage.text',
    params: {'name': locator},
  );
  final notice = TomDiagnosticNotice(
    operation: 'workspace.restore.skipped',
    fields: {'locator': locator},
    message: '$skipped $why',
  );
  app.diagnostics.log(notice.event);
  app.reportNotice(notice);
}

/// The editor a remembered tab reopens as (D4 §2.7, D36 §5.4): the tab
/// itself when what it shows is there — the section in an open document, the
/// file or folder in its root, the Settings page — a placeholder when its
/// document was not reopened, and nothing (the tab is dropped) when the
/// section, file or view is gone or this root cannot draw it.
Future<ForgeEditor?> webworkTabEditorFor(WebworkAppState app, Uri uri) async {
  final tab = webworkTabOf(uri);
  switch (tab) {
    case null:
      return null;
    case WebworkTab():
      final document = app.workspace.documentAt(tab.documentLocator);
      if (document != null) {
        if (!document.sections.containsKey(tab.sectionId)) return null;
        return app.tabs.adopt(tab);
      }
      final why = app.tabs.notReopened[tab.documentLocator];
      if (why == null) return null;
      return WebworkPlaceholderEditor(
        uri: uri,
        reason: why,
        headline: tab.documentLocator.split('/').last,
        documentLocator: tab.documentLocator,
        locked: app.tabs.lockedDocuments.contains(tab.documentLocator),
      );
    case WebworkFileTab(:final root, :final path) ||
        WebworkViewTab(:final root, :final path):
      final host = app.workspaceHost;
      if (host == null || !await host.exists(root, path)) return null;
      if (tab is WebworkViewTab && !app.paneViews.has(tab.viewId)) {
        return null;
      }
      return app.tabs.adopt(tab);
    case WebworkSettingsTab():
      return app.tabs.adopt(tab);
  }
}

String _sentence(String locator, Object error) => webworkNoticeText(
  webworkStorageFailureNotice(
    step: WebworkStorageStep.open,
    locator: locator,
    error: error,
  ),
);
