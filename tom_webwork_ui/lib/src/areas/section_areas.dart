/// The section areas of the new shell (D4 §2.1): an area whose left panel
/// lists sections of one kind of the open documents — grouped by document,
/// narrowed by a search field — and whose middle panel draws the chosen one
/// with its frame and registered body (`WebworkHostedSection`):
///
/// - **Boards** — every kanban section; the C4 board over items (D8 §7,
///   §11.6) is the registered kanban body.
/// - **Passwords** — the KDBX documents' password sections; the entry view
///   is the registered password body, read-only (D10's write half is
///   `wtwoprp32`). The search reads headlines only, never an entry's field.
/// - **Scripting** — every script section and the run history (D32, D33);
///   the D33 editor in the middle; runs and the last result in the bottom
///   panel's Scripts tab, transcripts in Output.
library;

import 'package:material_ui/material_ui.dart';
import 'package:tom_area_layout/tom_area_layout.dart';
import 'package:tom_forge_kit/tom_forge_kit.dart'
    show ForgeEditor, ForgeTextScope;
import 'package:tom_webwork_core/tom_webwork_core.dart';

import '../actions/new_section_flow.dart' show webworkIsKdbxLocator;
import '../content/attachment.dart' show webworkUiScope;
import '../items/links_panel.dart';
import '../shell/app_state.dart';
import '../shell/areas.dart' show webworkOutputTab, webworkScriptsTab;
import 'hosted_section.dart';

/// The ids of the three section areas and their left tabs.
abstract final class WebworkSectionAreaIds {
  static const boards = 'boards';
  static const boardsTab = 'boards-boards';
  static const boardsLinksTab = 'boards-links';
  static const passwords = 'passwords';
  static const passwordsTab = 'passwords-entries';
  static const scripting = 'scripting';
  static const scriptsTab = 'scripting-scripts';
  static const runsTab = 'scripting-runs';
}

/// A section of an open document.
@immutable
class WebworkSectionRef {
  const WebworkSectionRef(this.locator, this.sectionId);

  final String locator;
  final String sectionId;

  String get key => '$locator#$sectionId';

  @override
  bool operator ==(Object other) =>
      other is WebworkSectionRef && other.key == key;

  @override
  int get hashCode => key.hashCode;
}

/// One section area's choice and search words.
class WebworkSectionAreaState extends ChangeNotifier {
  WebworkSectionRef? _selected;
  String _query = '';

  /// The editor of the section shown, the area's middle-panel editor
  /// ([TomAreaCustomMiddle.editor]): the frame's undo and redo act on its
  /// document.
  final ValueNotifier<ForgeEditor?> editor = ValueNotifier(null);

  @override
  void dispose() {
    editor.dispose();
    super.dispose();
  }

  WebworkSectionRef? get selected => _selected;
  String get query => _query;

  void select(WebworkSectionRef? ref) {
    if (ref == _selected) return;
    _selected = ref;
    notifyListeners();
  }

  set query(String value) {
    if (value == _query) return;
    _query = value;
    notifyListeners();
  }
}

/// What a section area lists.
class WebworkSectionAreaKind {
  const WebworkSectionAreaKind({
    required this.areaId,
    required this.type,
    this.documents,
  });

  final String areaId;

  /// The sections' kind.
  final WebworkBodyKind type;

  /// Which open documents count; null: all.
  final bool Function(String locator)? documents;

  static const boards = WebworkSectionAreaKind(
    areaId: WebworkSectionAreaIds.boards,
    type: WebworkBodyKind.kanban,
  );
  static const passwords = WebworkSectionAreaKind(
    areaId: WebworkSectionAreaIds.passwords,
    type: WebworkBodyKind.password,
    documents: webworkIsKdbxLocator,
  );
  static const scripting = WebworkSectionAreaKind(
    areaId: WebworkSectionAreaIds.scripting,
    type: WebworkBodyKind.script,
  );
}

/// The sections [kind] lists, document by document in document order, whose
/// headline holds [query].
List<WebworkSectionRef> webworkAreaSections(
  WebworkAppState app,
  WebworkSectionAreaKind kind, {
  String query = '',
}) {
  final q = query.trim().toLowerCase();
  return [
    for (final MapEntry(key: locator, value: document)
        in app.workspace.documents.entries)
      if (kind.documents?.call(locator) ?? true)
        for (final section in document.sections.values)
          if (section.type == kind.type &&
              (q.isEmpty || section.headline.toLowerCase().contains(q)))
            WebworkSectionRef(locator, section.id),
  ];
}

/// Whether the area [areaId] is the one shown (its middle panel is on
/// screen). A panel built outside a running layout counts as shown.
bool webworkAreaShown(WebworkAppState app, String areaId) {
  final layout = app.areaLayout;
  if (!layout.areas.any((a) => a.id == areaId)) return true;
  return layout.activeArea.id == areaId;
}

/// The name of [locator]'s document: its root's headline.
String webworkDocumentLabel(WebworkAppState app, String locator) {
  final document = app.workspace.documents[locator];
  return document?.sections[document.rootId]?.headline ?? locator;
}

/// The Boards area.
TomAreaRegistration webworkBoardsArea(WebworkAppState app) {
  final textScope = ForgeTextScope(webworkUiScope());
  return TomAreaRegistration(
    id: WebworkSectionAreaIds.boards,
    title: () => textScope.text('areas.boardsView.title'),
    icon: Icons.view_kanban_outlined,
    grade: () => textScope.auth('areas.boardsView'),
    leftTabs: [
      TomAreaTab(
        id: WebworkSectionAreaIds.boardsTab,
        title: () => textScope.text('areas.boards.boardsTab.text'),
        icon: Icons.view_kanban_outlined,
        grade: () => textScope.auth('areas.boards.boardsTab'),
        builder: (_) => WebworkSectionListPanel(
          app: app,
          kind: WebworkSectionAreaKind.boards,
          state: app.boardsArea,
        ),
      ),
      TomAreaTab(
        id: WebworkSectionAreaIds.boardsLinksTab,
        title: () => textScope.text('areas.boards.linksTab.text'),
        icon: Icons.link,
        grade: () => textScope.auth('areas.boards.linksTab'),
        builder: (_) => WebworkLinksPanel(app: app),
      ),
    ],
    middle: TomAreaCustomMiddle(
      editor: app.boardsArea.editor,
      builder: (_) => WebworkSectionAreaPanel(
        app: app,
        kind: WebworkSectionAreaKind.boards,
        state: app.boardsArea,
      ),
    ),
  );
}

/// The Passwords area.
TomAreaRegistration webworkPasswordsArea(WebworkAppState app) {
  final textScope = ForgeTextScope(webworkUiScope());
  return TomAreaRegistration(
    id: WebworkSectionAreaIds.passwords,
    title: () => textScope.text('areas.passwordsView.title'),
    icon: Icons.key_outlined,
    grade: () => textScope.auth('areas.passwordsView'),
    leftTabs: [
      TomAreaTab(
        id: WebworkSectionAreaIds.passwordsTab,
        title: () => textScope.text('areas.passwords.entriesTab.text'),
        icon: Icons.key_outlined,
        grade: () => textScope.auth('areas.passwords.entriesTab'),
        builder: (_) => WebworkSectionListPanel(
          app: app,
          kind: WebworkSectionAreaKind.passwords,
          state: app.passwordsArea,
        ),
      ),
    ],
    middle: TomAreaCustomMiddle(
      editor: app.passwordsArea.editor,
      builder: (_) => WebworkSectionAreaPanel(
        app: app,
        kind: WebworkSectionAreaKind.passwords,
        state: app.passwordsArea,
      ),
    ),
  );
}

/// The Scripting area.
TomAreaRegistration webworkScriptingArea(WebworkAppState app) {
  final textScope = ForgeTextScope(webworkUiScope());
  return TomAreaRegistration(
    id: WebworkSectionAreaIds.scripting,
    title: () => textScope.text('areas.scriptingView.title'),
    icon: Icons.code,
    grade: () => textScope.auth('areas.scriptingView'),
    leftTabs: [
      TomAreaTab(
        id: WebworkSectionAreaIds.scriptsTab,
        title: () => textScope.text('areas.scripting.scriptsTab.text'),
        icon: Icons.code,
        grade: () => textScope.auth('areas.scripting.scriptsTab'),
        builder: (_) => WebworkSectionListPanel(
          app: app,
          kind: WebworkSectionAreaKind.scripting,
          state: app.scriptingArea,
        ),
      ),
      TomAreaTab(
        id: WebworkSectionAreaIds.runsTab,
        title: () => textScope.text('areas.scripting.runsTab.text'),
        icon: Icons.history,
        grade: () => textScope.auth('areas.scripting.runsTab'),
        builder: (_) => WebworkScriptRunsPanel(app: app),
      ),
    ],
    middle: TomAreaCustomMiddle(
      editor: app.scriptingArea.editor,
      builder: (_) => WebworkSectionAreaPanel(
        app: app,
        kind: WebworkSectionAreaKind.scripting,
        state: app.scriptingArea,
      ),
    ),
    bottomTabs: [webworkScriptsTab(app), webworkOutputTab(app)],
  );
}

/// A section area's left panel: the search field and the sections, grouped
/// by document.
class WebworkSectionListPanel extends StatefulWidget {
  const WebworkSectionListPanel({
    super.key,
    required this.app,
    required this.kind,
    required this.state,
    this.onSelect,
  });

  final WebworkAppState app;
  final WebworkSectionAreaKind kind;
  final WebworkSectionAreaState state;

  /// What choosing a section does besides marking it; null: only marking
  /// it (the area's middle panel shows it).
  final ValueChanged<WebworkSectionRef>? onSelect;

  static ValueKey<String> sectionKey(String areaId, WebworkSectionRef ref) =>
      ValueKey('webwork-$areaId-section-${ref.key}');
  static ValueKey<String> searchKey(String areaId) =>
      ValueKey('webwork-$areaId-search');

  @override
  State<WebworkSectionListPanel> createState() =>
      _WebworkSectionListPanelState();
}

class _WebworkSectionListPanelState extends State<WebworkSectionListPanel> {
  late final TextEditingController _search = TextEditingController(
    text: widget.state.query,
  );

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  String _emptyText(ForgeTextScope textScope) => switch (widget.kind.areaId) {
    WebworkSectionAreaIds.boards => textScope.text(
      'sectionAreas.noBoardsText.label',
    ),
    WebworkSectionAreaIds.passwords => textScope.text(
      'sectionAreas.noPasswordsText.label',
    ),
    _ => textScope.text('sectionAreas.noScriptsText.label'),
  };

  @override
  Widget build(BuildContext context) {
    final app = widget.app;
    return ListenableBuilder(
      listenable: Listenable.merge([app, app.workspace, widget.state]),
      builder: (context, _) {
        final textScope = ForgeTextScope(webworkUiScope());
        final theme = Theme.of(context);
        final refs = webworkAreaSections(
          app,
          widget.kind,
          query: widget.state.query,
        );
        final byDocument = <String, List<WebworkSectionRef>>{};
        for (final ref in refs) {
          (byDocument[ref.locator] ??= []).add(ref);
        }
        return ListView(
          children: [
            if (textScope.auth('sectionAreas.searchField').isVisible)
              Padding(
                padding: const EdgeInsets.all(8),
                child: TextField(
                  enabled: textScope
                      .auth('sectionAreas.searchField')
                      .isInteractive,
                  key: WebworkSectionListPanel.searchKey(widget.kind.areaId),
                  controller: _search,
                  decoration: InputDecoration(
                    isDense: true,
                    prefixIcon: const Icon(Icons.search),
                    hintText: textScope.text('sectionAreas.searchField.label'),
                  ),
                  onChanged: (text) => widget.state.query = text,
                ),
              ),
            if (refs.isEmpty)
              Padding(
                padding: const EdgeInsets.all(12),
                child: Text(
                  _emptyText(textScope),
                  style: theme.textTheme.bodySmall,
                ),
              ),
            for (final MapEntry(key: locator, value: sections)
                in byDocument.entries) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 2),
                child: Text(
                  webworkDocumentLabel(app, locator),
                  style: theme.textTheme.labelLarge,
                ),
              ),
              for (final ref in sections)
                ListTile(
                  key: WebworkSectionListPanel.sectionKey(
                    widget.kind.areaId,
                    ref,
                  ),
                  dense: true,
                  selected: widget.state.selected == ref,
                  title: Text(
                    app
                        .workspace
                        .documents[ref.locator]!
                        .sections[ref.sectionId]!
                        .headline,
                  ),
                  onTap: () {
                    widget.state.select(ref);
                    widget.onSelect?.call(ref);
                  },
                ),
            ],
          ],
        );
      },
    );
  }
}

/// A section area's middle panel: the chosen section (the first listed when
/// none is chosen), or a word saying there is none.
class WebworkSectionAreaPanel extends StatelessWidget {
  const WebworkSectionAreaPanel({
    super.key,
    required this.app,
    required this.kind,
    required this.state,
  });

  final WebworkAppState app;
  final WebworkSectionAreaKind kind;
  final WebworkSectionAreaState state;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([app.workspace, state, app.areaLayout]),
    builder: (context, _) {
      final textScope = ForgeTextScope(webworkUiScope());
      // The layout keeps every area's middle panel built: a section's
      // editor is mounted only while its area is shown.
      if (!webworkAreaShown(app, kind.areaId)) return const SizedBox.shrink();
      final refs = webworkAreaSections(app, kind);
      final selected = state.selected;
      final ref = selected != null && refs.contains(selected)
          ? selected
          : refs.firstOrNull;
      if (ref == null) {
        return Center(
          child: Text(textScope.text('sectionAreas.nothingChosenText.label')),
        );
      }
      return WebworkHostedSection(
        app: app,
        locator: ref.locator,
        sectionId: ref.sectionId,
        editor: state.editor,
      );
    },
  );
}

/// The Scripting area's run history (D32 §6): the runs of this session,
/// newest first; choosing one shows its script and selects the run in the
/// Scripts tab.
class WebworkScriptRunsPanel extends StatelessWidget {
  const WebworkScriptRunsPanel({super.key, required this.app});

  final WebworkAppState app;

  static ValueKey<String> _runKey(int id) => ValueKey('webwork-script-run-$id');

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([app.scripts, app.workspace]),
    builder: (context, _) {
      final textScope = ForgeTextScope(webworkUiScope());
      final runs = app.scripts.history.reversed.toList();
      if (runs.isEmpty) {
        return Padding(
          padding: const EdgeInsets.all(12),
          child: Text(
            textScope.text('sectionAreas.noRunsText.label'),
            style: Theme.of(context).textTheme.bodySmall,
          ),
        );
      }
      return ListView(
        children: [
          for (final run in runs)
            ListTile(
              key: _runKey(run.id),
              dense: true,
              selected: app.scripts.selectedRunId == run.id,
              leading: const Icon(Icons.play_arrow_outlined, size: 18),
              title: Text(
                app
                        .workspace
                        .documents[run.locator]
                        ?.sections[run.sectionId]
                        ?.headline ??
                    run.sectionId,
              ),
              subtitle: Text(
                textScope.text(
                  'sectionAreas.runStartedText.label',
                  params: {
                    'time':
                        '${run.startedAt.toLocal().hour.toString().padLeft(2, '0')}:'
                        '${run.startedAt.toLocal().minute.toString().padLeft(2, '0')}',
                  },
                ),
              ),
              onTap: () {
                app.scripts.selectRun(run.id);
                app.scriptingArea.select(
                  WebworkSectionRef(run.locator, run.sectionId),
                );
              },
            ),
        ],
      );
    },
  );
}

/// The boards of the open documents as a list whose choice opens the board
/// in its tab: the phone's Boards entry (D4 §3.2) and Webforge's Boards
/// view.
class WebworkBoardsListPanel extends StatelessWidget {
  const WebworkBoardsListPanel({super.key});

  @override
  Widget build(BuildContext context) {
    final app = WebworkAppState.of(context);
    return WebworkSectionListPanel(
      app: app,
      kind: WebworkSectionAreaKind.boards,
      state: app.boardsArea,
      onSelect: (ref) =>
          app.tabs.openSection(locator: ref.locator, sectionId: ref.sectionId),
    );
  }
}
