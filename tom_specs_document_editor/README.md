# TomSpecs Document Editor

The model-driven editor of a TomSpecs specification (`*.tomspecs.yaml`), as a
Flutter package of its own (`tom_specs_editor_specification.md` §4.5). It
renders a document from the TomSpecs model and edits it: the document
controller with its undo stack and change log, the compact tree with chips for
empty subtrees and the field editors of every field kind, the root navigator,
the YAML codec, Markdown import and export, and search through
`tom_spec_engine_scripting`.

It has no Forge shell in it and builds for desktop, web, iOS and Android. Two
hosts use it: `tom_specs_editor` (its DocSpecs, CodeSpecs and Implementation
applications, which wrap it in a `ForgeEditor` and a `ForgeView` and bridge its
undo to the shell) and Webwork (its Documents and Review areas). License:
BSD-3-Clause.

## Usage

```dart
import 'package:tom_specs_document_editor/tom_specs_document_editor.dart';

// Made in the scope the host mounts the package's texts under (its name).
final controller = TomScope.withScope(
  'tom_specs_document_editor',
  () => SpecDocumentController(
    modelFuture: loadSpecModelFromAsset(), // the bundled spec model
    review: ReviewStore.inDocument(),
  ),
);
await controller.loadDocSpecsText(await file.readAsString());

// The root navigator beside the document pane.
Row(children: [
  SizedBox(width: 280, child: RootNavigatorList(controller: controller)),
  Expanded(child: SpecDocumentPane(controller: controller)),
]);

// Undo and redo are the controller's; a host binds its own buttons or
// shortcuts to them.
await controller.undo();

// Saving is the host's: the document as YAML, and the new save point.
await file.writeAsString(controller.encodeDocSpecs());
controller.save();

// Search through tom_spec_engine_scripting.
final page = await SpecDocumentSearch(controller).search(
  const SpecQuery(text: 'order'),
);
```

- **The model** is bundled (`assets/spec_model.json`, written by
  `tomspecs :model-json --target editor` or `tomspecs :editor-build`);
  `loadSpecModelFromAsset` reads it under the same key in every app.
- **Texts and authorization** are Tom Core's: the package's texts are in
  `lib/resources/tom_specs_document_editor_en.json` and its interactive
  elements are declared in `lib/resources/tom_specs_document_editor_auth.json`
  (the elements that change the document are tagged `edit`, export and save
  `export`). Every view reads them through the controller's `texts`
  (`SpecDocumentTexts`), captured in the scope the controller is constructed
  in: a host constructs it in the scope it mounts the package under
  (`buildkit.yaml`, `tom-resources`, by default the package's name) and gives
  that accessor to the review controls it shows outside the pane
  (`ReviewControls.texts`). An element under the grade `none` is not built,
  one under `disabled` is shown inactive, one under `read` shows its value
  and takes no input.
- **Read-only** is the host's switch, `controller.readOnly`: while it is set
  the controller refuses every edit (`SpecDocumentReadOnlyError`), from the
  tree and from an agent's tools alike, the fields stay selectable and
  copyable, and the changing controls are disabled under the tooltip the host
  passes to `SpecDocumentPane` (`readOnlyTooltip`, else the editor's own
  "Not permitted"); reading, searching,
  validating and exporting keep working. Forge sets it from the user's
  authorization grade.
- **The change log** (`controller.changeLog`, `SpecChange`) records every edit
  with its turn and tool call, for a host's three-way review; the package
  names no agent.
- **Code fields** (`@ContentType('code*')`) use `tom_dart_editor` with
  summary-backed analysis once the host has registered its summary scopes
  (`tom_dart_analysis`), else a plain text field.
- **Flutter-layout fields** (`@ContentType('layout' | 'flutter' |
  'flutter-layout' | 'd4rt-flutter')`) are rendered live by
  `SpecLayoutPreview`. Its source is interpreted by `FlutterD4rt`
  (`tom_d4rt_flutter` 3.0.3 or later), one implementation on every platform,
  with the source read-only below:
  - the host is material_ui, as the interpreter's bridges are;
  - the interpreter has no permission, so a layout that reaches for `dart:io`
    is refused and the refusal is shown;
  - a layout that fails shows why;
  - the web build compiles it, but in a browser the run fails in tom_d4rt (it
    reads `dart:io`'s `Platform.environment`), so the field shows that reason
    with the source until tom_d4rt is fixed.

  An application embedding the package builds releases with
  `--no-tree-shake-icons`.
- **Rich Markdown** in labels and values (tables, math, mermaid, images) is
  rendered by the MD Browser component (`tom_md_browser_editor`), constructed
  under the scope `tom_md_browser_editor`; a host mounts that package's texts
  there.
- **Markdown import and export**: one root exports as `<root section
  id>.tomspecs.md`. An import of a stripped rendition (a readable header with
  a `drop` list) is not overwritten blindly: the dialog offers to cancel, to
  merge it back onto the open document (`mergeReadableMarkdown`; three ways
  from the document at the header's commit when the document moved since,
  read by the host's `SpecDocumentPane(readableBase:)`), or to import it as
  it is after naming the kinds it deletes.
- **The reading notation** (fenced divs, bracketed spans, citation shapes) in
  a value is shown as a read view while the field is not edited
  (`SpecNotationView`): each element in the mode the reader chose for its kind
  (`controller.readingModes`, the runtime's `NotationReadingModes`; the host
  keeps them in its preferences), with a *show all marked text* switch in the
  toolbar. A tap on the read view shows the source in the field. In strict
  mode the notation's findings (an unclosed div, a stray fence, ...) are on
  the field's diagnostics badge (`notationFindings`).

The example (`example/`) shows the navigator and the pane over a new document
on every platform; `test/web_build_test.dart` builds it with dart2js.

## The full editor: review, search, reading

`SpecEditorSession` is one open document (`tom_specs_editor_specification.md`
§23); `SpecDocumentPane(controller:, session:)` shows it.

- **Two modes** over one controller and one undo stack: *authoring* (the
  compact tree) and *review*, the document read in a **reading view**
  (`SpecReadingController`, `SpecReadingView`): the active root's rendition
  in the MD Browser component, which renders the review notation natively
  and takes answers and options, proposed answers, comment paragraphs,
  inline comments, mark decisions (one, by author, all), tracked edits and
  conflict decisions with the team bar. Every write lands in the document on its YAML
  form: the edited rendition is read back by the runtime and applied to the
  root's values as one review step. No rendition is written to disk.
- **Track changes** follows the mode — on in review, off in authoring — and
  a per-document switch overrides it (`SpecEditorSession.trackChanges`,
  remembered by the host's `MdBrowserTrackingMemory`): the reading view's
  track-changes button in review, the *Track changes* chip of the mode bar in
  authoring. While it is on in authoring, a value typed in the tree is shown
  as typed (added text underlined, removed text struck through) and written,
  when the field loses the focus, as the reviewer's tracked change: through
  the runtime's `setMarked`, or, where the value holds another author's
  mark, as the tracked text marks it, so an edit inside that mark is a mark
  of the reviewer's beside it (`SpecDocumentReview.writeTracked`).
- **The review API** on the YAML form, `SpecDocumentReview`: the runtime's
  `SpecReviewAnnotations` operations (answers, comments, mark decisions,
  `setMarked`, conflict decisions on their line, `removeAllAnnotations` to
  end a round) as undoable review steps; a host's quick actions use it. A
  read-only document takes nothing typed; its marks stay decidable.
- **Reading options** (`SpecReadingOptions`, remembered per document by a
  `SpecReadingOptionsMemory`): empty sections as chips, review annotations
  shown or read as accepted, secondary prose shown, unmarked or hidden
  (the runtime's strip), the reading column and the font size. While
  annotations or secondary prose are hidden the view is read only.
- **Search** (`SpecSearchBar` over `SpecDocumentSearch`): text (substring or
  pattern, case-insensitive), section id (exact or prefix), model class,
  kind and empty state, combined; the hits are stepped through and revealed,
  each with its matched text highlighted (`SpecDocumentController.searchHit`)
  in the tree's value and in the reading view. A section a projection root
  shares with the Solution Blueprint is one hit, under the root shown
  (`SpecDocumentSearch.searchAll`).
- **Collapsing** per section, to a level, all and none; kept with the
  review state in the document's `review:` pass and restored on open.
- **Review badges** beside a section's headline (open questions, comments,
  marks, conflicts) and *previous* / *next* through the open items
  (`SpecReviewItems`).
- **Links**: inside the specification they open in the reading view with
  back and forward; an external Markdown document goes to
  `onExternalMarkdown` — `SpecDocumentPane(markdownLoader:)` opens it in the
  MD Browser component in a window of its own (`showSpecMarkdownWindow`);
  any other link goes to `onLink`.
- **Navigation contract** (what a host builds its outline and review-item
  list on): `session.reveal(path)`,
  `session.readingPosition`, `session.changed`.

`test/review/review_form_equivalence_test.dart` runs the SOM conformance
cases of review annotations in the YAML form (`review_form_cases.json`, with
the demo model, in `test/fixtures/conformance/`) through the review API and
through the reading view, and both leave the YAML the corpus records.

## Dependencies

`tom_som_dart_runtime`, `tom_spec_engine_scripting` (the scripting plane
without the memory plane), `tom_md_browser_editor`, `tom_dart_editor` and `tom_dart_analysis`,
`tom_editors_shared`, `tom_forge_core` (its platform-neutral
`tom_forge_undo.dart` door only), `tom_file_system` and Flutter. Not
`tom_forge_ui`, `tom_forge_shell`, `tom_forge_kit`, `tom_forge_agentic`, the
terminal, Forge's editor adapters or a webview, and nothing that resolves
`tom_core_agentic`, a `tom_brain_*` package or `tom_agentic_ui`.

## Debug mode

`kSpecsDocumentEditorDebug` (`lib/src/specs_document_editor_trail.dart`, off by
default, switchable at run time) prints the trail with the prefix `[SD`: edits
with their kind, path and turn, undo and redo, loads, saves, imports, root
switches, searches, a heartbeat and Flutter errors. The example switches it on
with `--trail=specs`.
