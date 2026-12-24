# Changelog

## 0.8.1

- Track changes: a stretch of the author's own changes that shares its line
  with another author's mark is marked in that line. `MdTrackedText.marked`
  passes the runtime the line's text around the stretch
  (`markChangeText(old, new, before:, after:)`, `tom_som_dart_runtime`
  1.35.0, SOM §11.9.3 rule 7), so typing ` only` after `{++ on kiosks ++}` in
  front of `…` is marked inline instead of with whole-line marks that wrote
  a line break into the text. A stretch is split at its unchanged line
  breaks; a whole line keeps the whole-line rules.

## 0.8.0

- The component's embedding contract (Tom Forge EC-4): a README `## Usage`
  section and `test/web_build_test.dart`, which builds the example with
  dart2js through `tom_web_build_probe`.
- Mermaid: class diagrams (classes with their annotation, attributes and
  methods; inheritance, composition, aggregation, association, dependency,
  realization and links with cardinalities and labels), entity-relationship
  diagrams (entities with typed attributes, keys and comments; relationships
  with crow's-foot cardinalities, dashed when not identifying) and gantt
  charts (sections, tasks by date, duration or `after`, done / active /
  critical tasks, milestones, a date axis) are drawn natively; class and
  entity boxes are laid out by the flowchart layout (`MermaidFlowLayout.of`
  takes a `nodeSize`). State diagrams gain composite states (a group entered
  at its start and left at its end), notes, `<<choice>>`, `<<fork>>` and
  `<<join>>`; an unreadable state line is reported.

## 0.7.0

- Edits in a release in work, as the VS Code extension's host writes them:
  `MdBrowserController.release` (`MdBrowserRelease`, the change items and an
  optional writer), accepted proposals and text edits written as release
  change marks through the runtime's `SpecChangeWriter`, a mixed edit refused
  (`MdEditProblem.mixedEdit`); `md_release_writing.dart` with the host's
  functions (`mdDecideMarksInRelease`, `mdDecideMarkInRelease`,
  `mdDecideChangesInRelease`, `mdReleaseTextEdit`). The replay gains a
  release scenario and a paragraph edit step.

## 0.6.1

- Track changes: a stretch of the author's own changes against white space
  alone (often just the space before an edit) is marked by the runtime's
  `markChangeText` like any other stretch; `tom_som_dart_runtime` 1.32.1 marks
  it, so the component's own marking of that case is gone.

## 0.6.0

- A search hit's matched text highlighted: `MdSearchHighlight` (the terms,
  their case, the lines), `MdBrowserController.searchHighlight` and
  `highlightSection`, drawn on `MdBrowserStyle.searchHitBackground`.
  `mdInlineToken` exported.

## 0.5.1

- `MdBrowserController.setReadOnly` (a host switches read-only at run time;
  the view follows); `mdbConflictEdit`, `mdbDecisionLineEdit` and
  `MdConflictEdit` exported.

## 0.5.0

- Team review consolidation: `MdTeamReviewBar` (the round's state and merge
  report from `review.yaml` / `merge-report.json`, earlier round folders
  too; the members' legend and filter; Accept / Reject per member; the
  counter and Next unresolved); conflict blocks decided from their bar (a
  choice per alternative, Keep base, Rewrite…, Keep open…) with the page's
  edits, checked through the runtime; team answers prefilled with the most
  chosen option, questions kept open with the members' positions.
- Fixed: after the document changed, the view forgot which blocks it had
  built, so the selection's menu offered no comment after a paragraph and
  revealing estimated positions; the context menu now reads the click's
  position once.

## 0.4.0

- Edit mode and track changes: a text block edited in place; with track
  changes on every typed change is shown as typed (added underlined, removed
  struck through, in the author's review colour) and written as marks
  through the runtime's `markChangeText`, signed by the author — typing on
  in one's own mark updates it, a change inside another author's mark stands
  beside it, code is never marked. On by default when reviewing (`reviewing`,
  or a document holding review marks), remembered per document by the host
  (`MdBrowserTrackingMemory`); the changes are decided singly, by author or
  all.

## 0.3.0

- Inline comments: a selected passage (mouse, keyboard, touch; Ctrl+Alt+M)
  is commented as a commented highlight with its attribution token,
  answered with comment marks after it, resolved by quoting its passage
  (`| resolved`), opened again and removed; shown with a numbered badge and
  a card in the margin (below the paragraph when narrow). A selection
  crossing paragraphs is cut to one with a notice; code refuses a comment.

## 0.2.0

- Editing as the MD Browser page edits, through a host store
  (`MdBrowserStore`) with guarded line edits: answers and options,
  proposed answers, comment paragraphs, inline marks one by one, by member
  and all (through `tom_som_dart_runtime`); the review team from a review's
  `review.yaml`, a round's `round.yaml` or a SOM document; the page's member colours.

## 0.1.0

- The MD Browser component: Markdown with mermaid (drawn in Dart) and math,
  the review notation rendered natively, link navigation with back and
  forward to the reading position, live mode, and the navigation API
  (`reveal`, `readingPosition`, `changed`) for an outline and a review-item
  list.
