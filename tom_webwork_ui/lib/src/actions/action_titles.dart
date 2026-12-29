/// The titles of the `webwork.*` actions (D12 §3.3), as both hosts show
/// them — the standalone shell's kit and Forge's module — in the reader's
/// words (the workspace guidelines `i18n.md` and `ui_authorization.md`): one
/// text id per action in `lib/resources/tom_webwork_ui_en.json`, read under
/// this package's scope ([webworkActionTextScope]), and its element
/// (`actions.<x>Action`) the action's authorization path in
/// `tom_webwork_ui_auth.json`.
///
/// The ids are written out here rather than built from the action ids, so
/// the coverage checks see every one of them and a new action without a
/// title fails [webworkActionTitle] instead of reaching a menu as an id.
library;

import 'package:tom_forge_kit/tom_forge_kit.dart'
    show ForgeText, ForgeTextScope;

import '../content/attachment.dart' show webworkUiScope;
import 'action_table.dart';

/// The scope the action titles are read and graded under: a kit action's
/// `textResolver`.
ForgeTextScope webworkActionTextScope() => ForgeTextScope(webworkUiScope());

/// The title of the `webwork.*` action [id]: a shared action of
/// `webworkActions`, a host action (`webworkHostActions`), a formatting
/// command (`webworkFormattingActions`) or one of the standalone frame's.
///
/// Throws an [ArgumentError] for an id without a title.
ForgeText webworkActionTitle(String id) => switch (id) {
  // The shared vocabulary (D12 §3.3).
  webworkExtractId => const ForgeText.id('actions.extractAction.label'),
  webworkInlineId => const ForgeText.id('actions.inlineAction.label'),
  webworkInsertReferenceId => const ForgeText.id(
    'actions.insertReferenceAction.label',
  ),
  webworkNewSectionId => const ForgeText.id('actions.newSectionAction.label'),
  webworkAddFileId => const ForgeText.id('actions.addFileAction.label'),
  webworkAnnotateId => const ForgeText.id('actions.annotateAction.label'),
  webworkToggleFoldId => const ForgeText.id('actions.toggleFoldAction.label'),
  webworkSheetInsertRowAbove => const ForgeText.id(
    'actions.sheetInsertRowAboveAction.label',
  ),
  webworkSheetInsertRowBelow => const ForgeText.id(
    'actions.sheetInsertRowBelowAction.label',
  ),
  webworkSheetDeleteRow => const ForgeText.id(
    'actions.sheetDeleteRowAction.label',
  ),
  webworkSheetInsertColumnLeft => const ForgeText.id(
    'actions.sheetInsertColumnLeftAction.label',
  ),
  webworkSheetInsertColumnRight => const ForgeText.id(
    'actions.sheetInsertColumnRightAction.label',
  ),
  webworkSheetDeleteColumn => const ForgeText.id(
    'actions.sheetDeleteColumnAction.label',
  ),
  webworkBoardMoveCardId => const ForgeText.id(
    'actions.boardMoveCardAction.label',
  ),
  webworkCalendarAddAppointmentId => const ForgeText.id(
    'actions.calendarAddAppointmentAction.label',
  ),
  // The host actions Forge offers.
  'webwork.newDocument' => const ForgeText.id(
    'actions.newDocumentAction.label',
  ),
  'webwork.save' => const ForgeText.id('actions.saveAction.label'),
  'webwork.saveAs' => const ForgeText.id('actions.saveAsAction.label'),
  'webwork.saveAll' => const ForgeText.id('actions.saveAllAction.label'),
  'webwork.importICalendar' => const ForgeText.id(
    'actions.importICalendarAction.label',
  ),
  'webwork.splitRight' => const ForgeText.id('actions.splitRightAction.label'),
  'webwork.toggleSource' => const ForgeText.id(
    'actions.toggleSourceAction.label',
  ),
  'webwork.syncNow' => const ForgeText.id('actions.syncNowAction.label'),
  'webwork.showFormatting' => const ForgeText.id(
    'actions.showFormattingAction.label',
  ),
  'webwork.commandSearch' => const ForgeText.id(
    'actions.commandSearchAction.label',
  ),
  'webwork.openDocument' => const ForgeText.id(
    'actions.openDocumentAction.label',
  ),
  'webwork.openBundle' => const ForgeText.id('actions.openBundleAction.label'),
  'webwork.exportMarkdown' => const ForgeText.id(
    'actions.exportMarkdownAction.label',
  ),
  'webwork.openSectionTab' => const ForgeText.id(
    'actions.openSectionTabAction.label',
  ),
  'webwork.showConflicts' => const ForgeText.id(
    'actions.showConflictsAction.label',
  ),
  'webwork.print' => const ForgeText.id('actions.printAction.label'),
  'webwork.copyFormatted' => const ForgeText.id(
    'actions.copyFormattedAction.label',
  ),
  'webwork.exportICalendar' => const ForgeText.id(
    'actions.exportICalendarAction.label',
  ),
  // The formatting group (D6 §4).
  'webwork.format.bold' => const ForgeText.id('actions.formatBoldAction.label'),
  'webwork.format.italic' => const ForgeText.id(
    'actions.formatItalicAction.label',
  ),
  'webwork.format.underline' => const ForgeText.id(
    'actions.formatUnderlineAction.label',
  ),
  'webwork.format.strikethrough' => const ForgeText.id(
    'actions.formatStrikethroughAction.label',
  ),
  'webwork.format.code' => const ForgeText.id('actions.formatCodeAction.label'),
  'webwork.format.link' => const ForgeText.id('actions.formatLinkAction.label'),
  'webwork.format.textColor' => const ForgeText.id(
    'actions.formatTextColorAction.label',
  ),
  'webwork.format.backgroundColor' => const ForgeText.id(
    'actions.formatBackgroundColorAction.label',
  ),
  'webwork.format.paragraph' => const ForgeText.id(
    'actions.formatParagraphAction.label',
  ),
  'webwork.format.heading1' => const ForgeText.id(
    'actions.formatHeading1Action.label',
  ),
  'webwork.format.heading2' => const ForgeText.id(
    'actions.formatHeading2Action.label',
  ),
  'webwork.format.heading3' => const ForgeText.id(
    'actions.formatHeading3Action.label',
  ),
  'webwork.format.quote' => const ForgeText.id(
    'actions.formatQuoteAction.label',
  ),
  'webwork.format.bulletedList' => const ForgeText.id(
    'actions.formatBulletedListAction.label',
  ),
  'webwork.format.numberedList' => const ForgeText.id(
    'actions.formatNumberedListAction.label',
  ),
  'webwork.format.todoList' => const ForgeText.id(
    'actions.formatTodoListAction.label',
  ),
  'webwork.format.outdent' => const ForgeText.id(
    'actions.formatOutdentAction.label',
  ),
  'webwork.format.indent' => const ForgeText.id(
    'actions.formatIndentAction.label',
  ),
  'webwork.format.codeBlock' => const ForgeText.id(
    'actions.formatCodeBlockAction.label',
  ),
  'webwork.format.divider' => const ForgeText.id(
    'actions.formatDividerAction.label',
  ),
  'webwork.format.pageBreak' => const ForgeText.id(
    'actions.formatPageBreakAction.label',
  ),
  _ => throw ArgumentError.value(id, 'id', 'no title for this action'),
};
