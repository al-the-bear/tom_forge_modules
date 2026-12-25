# Tom MD Browser Editor

The MD Browser as a Flutter component, shared by Webwork, Tom Forge's quest
applications and the runtime remote-control application. It shows a
Markdown document — CommonMark with the GitHub extensions, mermaid diagrams
and math — and the review notation of the TomSpecs runtime, all rendered
natively: no webview, on desktop, the web, iOS and Android.

- **Markdown:** headings (a SOM document's id badges and levels past six
  included), lists and task lists, tables (SOM form tables compact),
  code, quotes, images, links.
- **Mermaid**, drawn in Dart: flowcharts, state diagrams (composite states,
  notes, choices), sequence diagrams, pie charts, class diagrams (members,
  relations with their markers and cardinalities), entity-relationship
  diagrams (attributes, crow's feet) and gantt charts (sections, tasks on a
  date axis, milestones); another diagram type shows its source with a note.
- **Math** (`$…$`, `$$…$$`, ` ```math `) with `flutter_math_fork`.
- **The review notation** (SOM §11.9): question blocks with their options
  (the recommended one starred, the chosen one checked), the members'
  answers and the team answer; proposed answers; comment paragraphs;
  inline marks (insertions, deletions, substitutions, highlights, comments)
  with their attribution tokens; team-review chips named and coloured by the
  review team; conflict blocks of a merged round.
- **Navigation:** links to Markdown documents are followed, back and forward
  return to each document at the reading position; anchors, SOM section ids
  and record rows are link targets; plain-text section references and `.md`
  paths are links, as in the VS Code extension's MD Browser; other links go
  to the host. **Live mode** keeps the end of a growing file in view until
  the reader scrolls up.

```dart
import 'package:tom_md_browser_editor/tom_md_browser_editor.dart';

final controller = MdBrowserController(
  path: '/docs/review.md',
  loader: (path) => fileSystem.readText(path),
  onLink: (link) => host.open(link), // URLs, files for editors, references
);
await controller.reload();

MdBrowserView(controller: controller);      // the document
MdBrowserToolbar(controller: controller);   // back, forward, live mode
```

## Usage

Add the package (a path dependency inside the workspace) and install the
application's text resources before the first widget: the component reads its
texts under the scope its controller is constructed in, so an application
mounts `tom_md_browser_editor` (its `buildkit.yaml` `tom-resources`, `scope:
tom_md_browser_editor`) and constructs the controller in that scope.

```dart
import 'package:material_ui/material_ui.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart' show TomScope;
import 'package:tom_md_browser_editor/tom_md_browser_editor.dart';

final controller = TomScope.withScope(
  'tom_md_browser_editor',
  () => MdBrowserController(
    path: '/docs/index.md',
    loader: (path) => fileSystem.readText(path), // the documents links reach
    onLink: (link) => host.open(link), // what the browser does not follow
  ),
);
await controller.reload();

Scaffold(
  appBar: AppBar(actions: [MdBrowserToolbar(controller: controller)]),
  body: MdBrowserView(controller: controller),
);
```

`MdBrowserMemoryStore` (or a store of the host's) passed as `store:` makes the
document editable, with `author:` naming who writes the review annotations;
`readOnly: true` keeps it a reader. `example/` is a complete application.

## The navigation API

For an outline and a review-item list beside the document. The items are
computed by the host from the text through `tom_som_dart_runtime`; the
component names nothing of the host.

```dart
final annotations = mdBrowserAnnotations(controller.text); // the runtime's list
final targets = MdBrowserTarget.forAnnotations(annotations);

await controller.reveal(targets[3]);                 // scroll there, highlight
await controller.reveal(controller.document.headings[2].target);
controller.readingPosition.addListener(...);         // the heading in view
controller.changed.listen((document) => relist());   // the text changed
```

An item is addressed by the runtime's position of it (`MdBrowserTarget`): its
line in the text, and for an inline mark its index among the marks starting
on that line.

A host's search hit shows its matched text: `controller.highlightSection(line,
terms)` draws the terms on the search-hit background wherever they occur in
the section whose heading is on `line` (`MdSearchHighlight`, ignoring case
unless asked); `controller.searchHighlight = null` clears it.

## Editing, as the MD Browser edits

With a store the browser changes the document as the VS Code extension's
MD Browser does, and writes the same bytes:

- **answers** typed into a question's answer field or picked from its
  options (`**Answer (<time>):**` records the change time);
- **proposed answers** accepted, edited or discarded;
- **comment paragraphs** added after any block (its button on hover, or
  *Comment after this paragraph* in the selection's menu), edited, removed — ids `C-<n>` from the document's highest, signed
  with the controller's `author`;
- **inline marks** accepted, rejected or (comments, highlights) removed,
  commented, their comments edited — through `tom_som_dart_runtime` on the
  block's text, as the extension's host decides them; every change of one
  member (from the member's chip) or of the document (Accept all, Reject
  all) at once; release change marks are never decided;
- the **review team** and its colours from a review's `review.yaml` (the
  reviews folder of webwork D39 §11.2), an earlier round folder's
  `round.yaml` (`MdBrowserReviewTeam.fromReview`; `teamFiles` names where to
  look for a document) or a SOM document (`MdBrowserReviewTeam.fromDocument`).

In a **release in work** (a document of `releases/<version>/documents/`
whose release marks its writes) the host sets `controller.release`
(`MdBrowserRelease`: the active change items, optionally its own
`writerFor`) and the browser writes as the extension's host does there,
through the runtime's `SpecChangeWriter`: an accepted change proposal — one,
a member's, all — becomes a release change mark naming the change items; a
text edit is written as release change marks against the round original;
an edit of annotations only (an answer, a comment, a proposal) is written as
it is; a text edit that also adds or removes a comment or question block is
refused (`MdEditProblem.mixedEdit`). Rejections stay plain.

## Inline comments

A passage selected with the mouse, the keyboard or a touch gets a comment
from the selection's menu (*Comment*) or with Ctrl+Alt+M (Cmd+Alt+M). It is
written as a commented highlight with the author's attribution token
(SOM §11.9.3, §11.9.8, §11.9.10) and checked by reading it back through
`tom_som_dart_runtime`:

```text
The limit {== applies per customer ==}{>> Per customer? <<}{@alice 2026-11-20T09:30+01:00}
```

- **Answers** are comment marks right after it, each with its own token:
  `…{@alice …}{>> Per account. <<}{@bob …}`.
- **Resolved**, the highlight goes and the comment stays, quoting its
  passage: `applies per customer{>> [== applies per customer ==| resolved] Per customer? <<}{@alice …}`;
  opened again, the passage is highlighted again.
- **Removed**, the thread's marks are accepted away, its answers with it.

On screen the passage is highlighted with a numbered badge, and the comment
stands beside the paragraph in the margin (below it in a view narrower than
`kMdMarginMinWidth`), with Answer, Resolve or Reopen, and Remove. A
selection crossing into another paragraph is cut to the part in one
paragraph, with a notice; code refuses a comment. `mdInlineThreads` reads
the threads of a text; the controller's `addInlineComment`,
`answerInlineComment`, `resolveInlineComment`, `reopenInlineComment` and
`removeInlineComment` are the API behind the view.
`test/fixtures/md_inline_comments/` holds the written form, its read-back by
the TypeScript runtime (`tool/md_inline_comments_readback.cjs`) and the
page's `mdbSelectionMark` output for the same selections.

## Edit mode and track changes

The toolbar's edit mode (`controller.editMode`) gives every text block an
edit button; the block is edited in place. With **track changes** on
(`controller.tracking`, the toolbar's switch) every typed change is kept as
the user's change:

- **shown as typed**: added text underlined, removed text struck through and
  left where it was, each in its author's review colour
  (`MdTrackedTextController` over `MdTrackedText`);
- **written** as marks against the text before them, through the runtime's
  `markChangeText` — whole words, changes at most two words apart in one
  mark, nothing in code — each signed with the user's attribution token
  (`{@bob <time>}`): `The {-- order --}{@bob …}limit applies`. Typing on in
  one's own mark updates it; a change typed inside another author's mark
  becomes a mark of its own beside it, the other mark split around it;
  comments and highlights are not edited there;
- **decided** like every change: singly from the mark's menu, by author from
  the member's chip, or all from the toolbar.

Track changes is on by default when reviewing — a controller made with
`reviewing: true` (a document opened from a review set), or a document
holding review marks — and off for ordinary text. The switch is remembered
per document by the host's `MdBrowserTrackingMemory` (`MdBrowserTrackingMap`
keeps it in memory). With track changes off, the edit is made.

## Team review consolidation

A merged team round (SOM §11.9.8) is consolidated in the browser, as the
extension's MD Browser consolidates it:

- **`MdTeamReviewBar`** (placed by the host, like the toolbar): the round's
  state and merge report, read by `controller.loadReviewRound()` from the
  review's `review.yaml` and `round-<n>/consolidated/merge-report.json`
  (webwork D39 §11.2; an earlier round folder's `round.yaml` and
  `merged/merge-report.json` too, `MdReviewRound`); the members' legend in
  their colours — a member's chip shows only that member's marks, comments
  and answers (`controller.teamFilter`), the others dimmed — with Accept and
  Reject of all of a member's changes; the counter of what is left
  (`4 ⚖ · 3 ? · 2 ±`: conflicts, questions without a team answer, changes)
  and Next unresolved.
- **Conflict blocks** offer a choice per alternative (its members' chips),
  Keep base, Rewrite… (starting from the chosen text), Decide and Keep
  open… (`open:` with every member's position by name).
  `controller.decideConflict` writes the page's edit — the chosen text into
  the paragraph and the block removed, or the decision line — after the
  runtime has read the result as decided.
- **Team answers** open prefilled with the option most members chose
  (`teamAnswerInitial`); a question the members answered differently can be
  kept open with their positions (`keepQuestionOpen`).

`tool/make_consolidation_round_fixture.dart` merges a round of two members
and a guest with the runtime's `mergeReviews` into both layouts
(`test/fixtures/md_team_review/`, `test/fixtures/md_browser_edits/
round_consolidation/`); the round is consolidated through the page by
`tool/md_browser_edit_replay.cjs` and through the component by
`test/edits_replay_equivalence_test.dart`, byte for byte.

## Guarded writes

Every change is one guarded line edit (`MdLineEdit`) written through the
host's `MdBrowserStore`: refused when the lines no longer hold what was shown
(the file changed elsewhere), and the document is then read again.
`MdBrowserTextStore` puts the guard over a plain read and write;
`MdBrowserMemoryStore` holds documents in memory. A `readOnly` controller
takes no typed edit and still decides marks.

```dart
final controller = MdBrowserController(
  path: '/docs/review.md',
  store: MdBrowserTextStore(reader: session.readText, writer: session.writeText),
  author: 'alice',
);
await controller.answer(question, '(b) also CHF');      // the API behind the view
await controller.decideAllChanges(accept: true, author: 'bob');
```

## Texts, authorization, debug mode

Texts come from Tom Core's text resources
(`lib/resources/tom_md_browser_editor_en.json`), read under the scope the
controller is constructed in; the interactive elements (back, forward,
live mode, a diagram's source button, the copy button of code) are declared
in `lib/resources/tom_md_browser_editor_auth.json`. Debug mode:
`kMdBrowserDebug` (`lib/src/md_browser_trail.dart`), prefix `[MB`.

## Equivalence with the MD Browser page

`tool/md_browser_page_summary.cjs` renders each fixture document with the
VS Code extension's MD Browser page (its own scripts in a JSDOM, after the
host's heading rewrite) and writes what it shows beside the fixtures in
`test/fixtures/md_browser/`. The fixtures are the component's own documents
there and the documents of the page's shared fixture set
(`tom_ai/vscode/tom_vscode_extension/conformance/md_browser/documents/`, run by
every host of the page) that `shared_documents.json` names: the large SOM
document is the shared `som/large.tomspecs.md`; `test/fixtures_page_equivalence_test.dart` holds the component's
rendering to it. The goldens in `test/goldens/` pin the look.

`tool/md_browser_edit_replay.cjs` replays the review rounds of
`test/fixtures/md_browser_edits/` through the page: each step done there as a
user does it, its message applied with the extension host's own functions,
the file after every step recorded; `test/edits_replay_equivalence_test.dart`
replays them through the component and compares the files byte for byte.

## Example

`example/`: the component with an outline and a review-item list driving
its navigation API (see its README).

## License

BSD-3-Clause — see [LICENSE](LICENSE).
