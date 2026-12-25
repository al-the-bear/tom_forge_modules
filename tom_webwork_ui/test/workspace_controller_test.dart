/// swd20 — the workspace's open documents and dirty tracking, and the
/// Documents area's tabs over them (`WebworkTabs`): panes, split, moves,
/// view mode (spec_app_shell §2).
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tom_area_layout/tom_area_layout.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';
import 'package:tom_webwork_ui/tom_webwork_ui.dart';

const idRoot = '00000000-0000-4000-8000-000000000001';
const idA = '00000000-0000-4000-8000-000000000002';
const idB = '00000000-0000-4000-8000-000000000003';

WebworkDocument doc({String root = idRoot}) {
  final d = WebworkDocument.of(
    rootId: root,
    sections: [
      WebworkSection(
        id: root,
        headline: 'Root',
        type: WebworkBodyKind.container,
        children: [
          WebworkChild(ref: WebworkRef(sectionId: idA)),
          WebworkChild(ref: WebworkRef(sectionId: idB)),
        ],
      ),
      WebworkSection(id: idA, headline: 'A', type: WebworkBodyKind.richtext),
      WebworkSection(id: idB, headline: 'B', type: WebworkBodyKind.richtext),
    ],
  );
  return d;
}

/// A save handle for a document that has never been written. A null head means
/// "no container yet", which is exactly what a document these tests never
/// persist should carry.
WebworkOpenDocument opened(String locator, [WebworkDocument? document]) =>
    WebworkOpenDocument(locator: locator, document: document ?? doc());

/// The workspace and the tabs over a layout with one Documents area, as the
/// shell holds them.
(WebworkWorkspaceController, WebworkTabs) shell() {
  final c = WebworkWorkspaceController();
  final layout = TomAreaLayoutController(
    areas: [
      TomAreaRegistration(
        id: 'documents',
        title: () => 'Documents',
        icon: Icons.description_outlined,
      ),
    ],
  );
  final tabs = WebworkTabs(layout: layout, workspace: c);
  addTearDown(() {
    tabs.dispose();
    layout.dispose();
    c.dispose();
  });
  return (c, tabs);
}

void main() {
  group('documents', () {
    test('openDocument reveals the root section as a tab', () {
      final (c, tabs) = shell();
      c.openDocument(opened('a.webwork'));
      expect(c.documents.keys, ['a.webwork']);
      expect(tabs.activeTab!.sectionId, idRoot);
    });

    test('closeDocument drops model and its tabs, collapsing empty panes', () {
      final (c, tabs) = shell();
      c.openDocument(opened('a.webwork'));
      tabs.openSection(locator: 'a.webwork', sectionId: idA, split: true);
      expect(tabs.panes, hasLength(2));
      c.closeDocument('a.webwork');
      expect(c.documents, isEmpty);
      expect(tabs.panes, hasLength(1));
      expect(tabs.activeTab, isNull);
    });
  });

  group('tabs', () {
    test('openSection reveals an existing tab instead of duplicating', () {
      final (c, tabs) = shell();
      c.openDocument(opened('a.webwork'));
      tabs.openSection(locator: 'a.webwork', sectionId: idA);
      tabs.openSection(locator: 'a.webwork', sectionId: idA);
      expect(tabs.activePane.tabs, hasLength(2)); // root + A, not root + A + A
    });

    test('the same section can be open in two panes as distinct tabs', () {
      final (c, tabs) = shell();
      c.openDocument(opened('a.webwork'));
      final first = tabs.activeTab!;
      final second = tabs.openSection(
        locator: 'a.webwork',
        sectionId: idRoot,
        split: true,
      );
      expect(identical(first, second), isFalse);
      expect(tabs.panes, hasLength(2));
    });

    test('removing a tab prunes an emptied non-last pane', () {
      final (c, tabs) = shell();
      c.openDocument(opened('a.webwork'));
      final a = tabs.openSection(
        locator: 'a.webwork',
        sectionId: idA,
        split: true,
      );
      tabs.remove(a);
      expect(tabs.panes, hasLength(1));
    });

    test('moveTab within one pane reorders it', () {
      final (c, tabs) = shell();
      c.openDocument(opened('a.webwork'));
      tabs.openSection(locator: 'a.webwork', sectionId: idA);
      tabs.moveTab(tabs.panes[0].tabs[0], toPaneIndex: 0, toTabIndex: 2);
      expect(tabs.activePane.sectionTabs.first.sectionId, idA);
    });

    test('moveTab across panes removes the emptied source pane', () {
      final (c, tabs) = shell();
      c.openDocument(opened('a.webwork'));
      final a = tabs.openSection(
        locator: 'a.webwork',
        sectionId: idA,
        split: true,
      );
      // Pane 1 has one tab (A); move it back to pane 0.
      tabs.moveTab(a, toPaneIndex: 0);
      expect(tabs.panes, hasLength(1));
      expect(
        tabs.activePane.sectionTabs.map((t) => t.sectionId),
        containsAll([idRoot, idA]),
      );
    });
  });

  group('panes', () {
    test('splitRight refuses a 5th pane', () {
      final (c, tabs) = shell();
      c.openDocument(opened('a.webwork'));
      expect(tabs.splitRight(), 1);
      expect(tabs.splitRight(), 2);
      expect(tabs.splitRight(), 3);
      expect(tabs.splitRight(), -1);
      expect(tabs.panes, hasLength(TomAreaLayoutController.maxPanes));
    });
  });

  group('view mode & dirty', () {
    test('view mode is per tab, and kept with the layout', () {
      final (c, tabs) = shell();
      c.openDocument(opened('a.webwork'));
      final tab = tabs.activeTab!;
      tabs.setViewMode(tab, WebworkViewMode.source);
      expect(tab.viewMode, WebworkViewMode.source);
      expect(tabs.editorOf(tab)!.saveState(), {'view': 'source'});
    });

    test('dirty tracking is a projection of the documents themselves', () {
      final (c, tabs) = shell();
      final open = opened('a.webwork');
      c.openDocument(open);
      expect(c.hasDirtyDocuments, isFalse);

      // No shell-side marking: a §2.3 mutation is the only way a document
      // becomes dirty, and the controller reads the document.
      open.document.updateHeadline(open.document.rootId, 'Edited');
      expect(c.isDirty('a.webwork'), isTrue);
      expect(c.dirtyDocuments, {'a.webwork'});

      // What a save does, from the controller's point of view.
      open.document.markClean();
      expect(c.hasDirtyDocuments, isFalse);

      // And a document that is not open is not dirty, whatever its model says.
      open.document.updateHeadline(open.document.rootId, 'Edited again');
      c.closeDocument('a.webwork');
      expect(c.isDirty('a.webwork'), isFalse);
      expect(c.hasDirtyDocuments, isFalse);
    });
  });
}
