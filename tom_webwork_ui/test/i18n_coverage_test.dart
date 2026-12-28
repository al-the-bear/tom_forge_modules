// The package's texts and its code agree (the workspace guideline i18n.md
// section 7) for the code that reads its texts from
// lib/resources/tom_webwork_ui_en.json: the attachment view, the drop target
// (D2 §2.5), the section editors' grade, the AI's "not configured" and the
// AI install notice's and settings section's words, the frame's areas, and
// the Documents area's tabs and their restore (placeholders), the icon bar,
// the action titles and the status line. Every id that code names
// is in the file, no entry is
// unused, every element has its type suffix and keys, parameters match, and no
// user-visible literal is left in it.
//
// The rest of the shell still words its texts in code; the webwork quest's
// Webwork text migration (05d_woneb) moves them, and then this test checks
// the whole package with expectTextCoverage.
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_webwork_testkit/text_coverage.dart';

/// The code that reads its texts from the resource file.
bool migrated(String file) =>
    file == 'lib/src/content/attachment.dart' ||
    file == 'lib/src/files/kit_editor_close.dart' ||
    file == 'lib/src/files/kit_file_panel.dart' ||
    file == 'lib/src/shell/section_editor_grade.dart' ||
    file == 'lib/src/ai/ai_not_configured.dart' ||
    file == 'lib/src/ai/ai_words.dart' ||
    file == 'lib/src/shell/areas.dart' ||
    file == 'lib/src/shell/desktop_shell.dart' ||
    file.startsWith('lib/src/tabs/') ||
    file == 'lib/src/shell/icon_bar.dart' ||
    file == 'lib/src/shell/status_line.dart' ||
    file == 'lib/src/lifecycle/unsaved_dialogs.dart' ||
    file == 'lib/src/lifecycle/continue_flow.dart' ||
    file.startsWith('lib/src/notifications/') ||
    file.startsWith('lib/src/problems/') ||
    file.startsWith('lib/src/items/') ||
    file == 'lib/src/area_documents/area_documents.dart' ||
    file == 'lib/src/areas/gathering.dart' ||
    file == 'lib/src/areas/location_walk.dart' ||
    file.startsWith('lib/src/areas/todos/') ||
    file.startsWith('lib/src/areas/reminders/') ||
    file.startsWith('lib/src/areas/journal/') ||
    file.startsWith('lib/src/areas/calendar/') ||
    file.startsWith('lib/src/areas/contacts/') ||
    file.startsWith('lib/src/contacts/') ||
    file == 'lib/src/areas/section_areas.dart' ||
    file == 'lib/src/areas/hosted_section.dart' ||
    file == 'lib/src/shell/create_dialog.dart' ||
    file == 'lib/src/shell/welcome_pane.dart' ||
    file == 'lib/src/lifecycle/recent_documents.dart' ||
    file == 'lib/src/shell/panels/toc_panel.dart' ||
    file.startsWith('lib/src/output/') ||
    file.startsWith('lib/src/configuration/') ||
    file == 'lib/src/scripting/scripts_panel.dart' ||
    file == 'lib/src/lifecycle/autosave.dart' ||
    file == 'lib/src/actions/kit_actions.dart' ||
    file == 'lib/src/actions/action_titles.dart' ||
    file == 'lib/src/lifecycle/restore_flow.dart' ||
    file.startsWith('lib/resources/');

void main() {
  test('texts and code agree', () {
    final report = checkWebworkTextCoverage(
      'tom_webwork_ui',
      allowedLiterals: const [
        AllowedLiteral(
          file: 'lib/src/areas/gathering.dart',
          text: 'webwork: update a todo file',
          reason:
              'the commit message of a todo file written back to its '
              'repository, in the repository\'s history like the document '
              'store\'s "webwork: save" messages',
        ),
      ],
    );
    final findings = [
      for (final finding in report.findings)
        if (migrated(finding.file)) finding,
    ];
    expect(findings, isEmpty, reason: findings.join('\n'));
  });
}
