/// The grade of a section tab's editor in Webwork's own shell
/// (`app_webwork/_agent_guidelines/ui_authorization.md` § The grades of a
/// Webwork editor).
///
/// Each body type has one section editor, `editors.<type>Editor` in
/// `tom_webwork_ui` (`lib/resources/tom_webwork_ui_auth.json`), graded where
/// every root mounts the package. The shell holds a tab's document read-only
/// while its editor is graded below `full` ([WebworkAppState.syncTabGrade]):
/// `read` and `disabled` open it read-only, `none` shows the not-permitted
/// text instead of the body.
library;

import 'package:material_ui/material_ui.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart'
    show TomAuthState, TomAuthorization, TomTexts;
import 'package:tom_flutter_ui/tom_flutter_ui.dart' show TomAuthorizationScope;
import 'package:tom_ui_support/tom_ui_support.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';

import '../content/attachment.dart' show webworkUiScope;
import '../controller/workspace_controller.dart';
import 'app_state.dart';
import 'section_editor.dart';

/// The element id of [kind]'s section editor: `editors.<type>Editor`.
String webworkSectionEditorAuthId(WebworkBodyKind kind) =>
    'editors.${kind.name}Editor';

/// How the user may use [kind]'s section editor: its element's grade under
/// `tom_webwork_ui`.
TomAuthState webworkSectionEditorGrade(WebworkBodyKind kind) =>
    TomAuthorization.resolveAuth(
      TomTexts(webworkUiScope()).path(webworkSectionEditorAuthId(kind)),
    );

/// [kind]'s section editor by its name, in the reader's words.
String webworkSectionEditorTitle(WebworkBodyKind kind) {
  final texts = TomTexts(webworkUiScope());
  return switch (kind) {
    WebworkBodyKind.richtext => texts.text('editors.richtextEditor.title'),
    WebworkBodyKind.md => texts.text('editors.mdEditor.title'),
    WebworkBodyKind.spreadsheet => texts.text(
      'editors.spreadsheetEditor.title',
    ),
    WebworkBodyKind.list => texts.text('editors.listEditor.title'),
    WebworkBodyKind.kanban => texts.text('editors.kanbanEditor.title'),
    WebworkBodyKind.calendar => texts.text('editors.calendarEditor.title'),
    WebworkBodyKind.password => texts.text('editors.passwordEditor.title'),
    WebworkBodyKind.dataset => texts.text('editors.datasetEditor.title'),
    WebworkBodyKind.script => texts.text('editors.scriptEditor.title'),
    WebworkBodyKind.journal => texts.text('editors.journalEditor.title'),
    WebworkBodyKind.mindmap => texts.text('editors.mindmapEditor.title'),
    WebworkBodyKind.smartlist => texts.text('editors.smartlistEditor.title'),
    WebworkBodyKind.contacts => texts.text('editors.contactsEditor.title'),
    WebworkBodyKind.container => texts.text('editors.containerEditor.title'),
    WebworkBodyKind.foreign => texts.text('editors.foreignEditor.title'),
  };
}

/// A section tab of the shell, graded by its editor: the section frame
/// ([WebworkSectionEditor]) while the user may see it, the not-permitted text
/// at `none`. Below `full` the tab holds its document read-only, and lets go
/// when the grade comes back or the tab closes.
class WebworkGradedSectionEditor extends StatefulWidget {
  /// The tab shown.
  final WebworkTab tab;

  /// Switches the tab's view; null hides the toggle.
  final ValueChanged<WebworkViewMode>? onViewMode;

  const WebworkGradedSectionEditor({
    super.key,
    required this.tab,
    this.onViewMode,
  });

  @override
  State<WebworkGradedSectionEditor> createState() =>
      _WebworkGradedSectionEditorState();
}

class _WebworkGradedSectionEditorState
    extends State<WebworkGradedSectionEditor> {
  @override
  Widget build(BuildContext context) {
    final app = WebworkAppState.of(context);
    // Built again when the grades change (TomAuthorization.refresh).
    TomAuthorizationScope.revisionOf(context);
    final tab = widget.tab;
    final grade = app.tabGrade(tab);
    // Reported after the build: the hold tells the app's listeners.
    tomRunAfterBuild(() {
      if (mounted) app.syncTabGrade(tab);
    });
    if (grade != null && !grade.isVisible) {
      final kind = app
          .workspace
          .documents[tab.documentLocator]!
          .sections[tab.sectionId]!
          .type;
      final texts = TomTexts(webworkUiScope());
      return Center(
        key: const Key('webwork-section-not-permitted'),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            texts.text(
              'editors.notPermittedText.label',
              params: {'editor': webworkSectionEditorTitle(kind)},
            ),
            textAlign: TextAlign.center,
          ),
        ),
      );
    }
    return WebworkSectionEditor(
      target: tab.target,
      viewMode: tab.viewMode,
      onViewMode: widget.onViewMode,
      // D4 §4.3: the block the user was in, kept with the tab.
      focusBlockId: tab.selection,
      onBlockSelected: (block) => app.tabs.setPlace(tab, selection: block),
    );
  }
}
