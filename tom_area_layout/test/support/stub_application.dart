// A stub application of two areas on the layout, for the widget, grade and
// golden tests: "Notes" (two left tabs, one a harmonium; the layout's panes;
// a bottom panel of two tabs) and "Board" (one left tab; a middle panel of
// its own that keeps a counter across restarts), with one global right tab
// and both pinned entries.
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tom_area_layout/tom_area_layout.dart';
import 'package:tom_forge_core/tom_forge_core.dart' show FileHandlingResult;
import 'package:tom_forge_kit/tom_forge_kit.dart';
import 'package:tom_forge_shared_ui/tom_forge_shared_ui.dart'
    show ForgeActionGroup, ForgeActionItem, ForgeStatusItem;

/// A kit editor of one URI: its view is a text field (so its state can be
/// seen surviving a switch) and it can be made dirty.
class StubEditor extends ForgeEditor {
  StubEditor(this.uri);

  @override
  final Uri uri;

  final ValueNotifier<bool> dirty = ValueNotifier(false);
  final TextEditingController text = TextEditingController();

  @override
  ValueListenable<bool> get isDirty => dirty;

  @override
  void markClean() => dirty.value = false;

  @override
  ValueListenable<String> get title => ValueNotifier(uri.pathSegments.last);

  @override
  ValueListenable<String?> get titleExtension => ValueNotifier(null);

  @override
  IconData get icon => Icons.description_outlined;

  @override
  ForgeComponentSizeHints get sizeHints => const ForgeComponentSizeHints();

  @override
  Widget buildMain(BuildContext context) => Padding(
    padding: const EdgeInsets.all(8),
    child: TextField(
      key: ValueKey('stub.editor.${uri.pathSegments.last}'),
      controller: text,
    ),
  );

  @override
  Widget buildCopy(BuildContext context) => buildMain(context);

  @override
  FileHandlingResult canHandle(Uri uri) => FileHandlingResult.accept;

  /// The field's text, kept with the layout (empty: nothing kept).
  @override
  Map<String, dynamic>? saveState() =>
      text.text.isEmpty ? null : {'text': text.text};

  @override
  void restoreState(Map<String, dynamic> state) {
    if (state['text'] case final String value) text.text = value;
  }
}

/// The Board area's own middle panel: a counter kept with the layout.
class BoardCounter extends ChangeNotifier {
  int value = 0;

  void increment() {
    value++;
    notifyListeners();
  }
}

/// The stub application's parts.
class StubApplication {
  StubApplication({this.boardGrade, this.notesBadge, this.problemsBadge}) {
    controller = TomAreaLayoutController(
      areas: [
        TomAreaRegistration(
          id: 'notes',
          title: () => 'Notes',
          icon: Icons.note_outlined,
          badge: notesBadge,
          leftTabs: [
            TomAreaTab(
              id: 'list',
              title: () => 'List',
              icon: Icons.list,
              builder: (context) => const Padding(
                padding: EdgeInsets.all(8),
                child: TextField(key: ValueKey('stub.notes.filter')),
              ),
            ),
            TomAreaTab.sections(
              id: 'outline',
              title: () => 'Outline',
              icon: Icons.toc,
              sections: [
                TomHarmoniumSection(
                  id: 'headings',
                  title: () => 'Headings',
                  builder: (context) => const Text('Heading list'),
                ),
                TomHarmoniumSection(
                  id: 'figures',
                  title: () => 'Figures',
                  builder: (context) => const Text('Figure list'),
                ),
              ],
            ),
          ],
          middle: TomAreaPanes(
            emptyState: (context) => const Center(child: Text('No notes open')),
          ),
          bottomTabs: [
            TomAreaTab(
              id: 'problems',
              title: () => 'Problems',
              icon: Icons.error_outline,
              builder: (context) => const Text('No problems'),
              badge: problemsBadge,
            ),
            TomAreaTab(
              id: 'output',
              title: () => 'Output',
              icon: Icons.terminal,
              builder: (context) => const Text('Output log'),
            ),
          ],
        ),
        TomAreaRegistration(
          id: 'board',
          title: () => 'Board',
          icon: Icons.view_kanban_outlined,
          grade: boardGrade,
          leftTabs: [
            TomAreaTab(
              id: 'boards',
              title: () => 'Boards',
              icon: Icons.dashboard_outlined,
              builder: (context) => const Text('Board list'),
            ),
          ],
          middle: TomAreaCustomMiddle(
            builder: (context) => ListenableBuilder(
              listenable: counter,
              builder: (context, _) => Center(
                child: TextButton(
                  key: const ValueKey('stub.board.counter'),
                  onPressed: counter.increment,
                  child: Text('Cards ${counter.value}'),
                ),
              ),
            ),
            state: TomAreaMiddleState(
              save: () => {'cards': counter.value},
              restore: (state) async {
                if (state is Map && state['cards'] is int) {
                  counter.value = state['cards'] as int;
                }
              },
              changes: counter,
            ),
          ),
        ),
      ],
      configuration: TomPinnedArea(
        tabs: [
          TomAreaTab(
            id: 'settings',
            title: () => 'Settings',
            icon: Icons.tune,
            builder: (context) => const Text('Settings tiles'),
          ),
        ],
      ),
      account: TomPinnedArea(
        tabs: [
          TomAreaTab(
            id: 'identity',
            title: () => 'Identity',
            icon: Icons.badge_outlined,
            builder: (context) => const Text('Signed in as tester'),
          ),
        ],
      ),
      rightTabs: [
        ForgeRightPanelTab(
          id: 'activity',
          title: 'Activity',
          icon: Icons.notifications_outlined,
          subpanels: [ForgeRightPanelSubpanel(id: 'feed', view: _FeedView())],
        ),
      ],
      editorFor: (uri) async => StubEditor(uri),
    );
  }

  final TomAreaGrade? boardGrade;
  final ValueListenable<int>? notesBadge;

  /// The Problems bottom tab's count.
  final ValueListenable<int>? problemsBadge;
  final BoardCounter counter = BoardCounter();
  late final TomAreaLayoutController controller;

  /// The application's window: the layout with an icon bar of one group and
  /// a status line of one item.
  Widget app({ThemeMode themeMode = ThemeMode.light}) => MaterialApp(
    debugShowCheckedModeBanner: false,
    themeMode: themeMode,
    theme: ThemeData(useMaterial3: true),
    darkTheme: ThemeData(useMaterial3: true, brightness: Brightness.dark),
    home: Scaffold(
      body: TomAreaLayout(
        controller: controller,
        iconBarGroups: (context) => [
          ForgeActionGroup(
            id: 'file',
            items: [
              ForgeActionItem(
                id: 'new',
                icon: Icons.note_add_outlined,
                label: 'New note',
                onInvoke: () {},
              ),
            ],
          ),
        ],
        statusItems: (context) => [
          ForgeStatusItem(
            text: ValueNotifier('Area: ${controller.activeArea.title()}'),
          ),
        ],
        statusRebuild: controller,
      ),
    ),
  );

  void dispose() {
    controller.dispose();
    counter.dispose();
  }
}

class _FeedView extends ForgeView {
  @override
  ValueListenable<String> get title => ValueNotifier('Feed');

  @override
  ValueListenable<String?> get titleExtension => ValueNotifier(null);

  @override
  IconData get icon => Icons.dynamic_feed_outlined;

  @override
  ForgeComponentSizeHints get sizeHints => const ForgeComponentSizeHints();

  @override
  Widget buildMain(BuildContext context) => const Text('Nothing new');

  @override
  Widget buildCopy(BuildContext context) => buildMain(context);
}
