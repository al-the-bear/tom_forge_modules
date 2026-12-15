# tom_webwork_structure

W3 of the Webwork modules: **the structural operations over documents of
sections** — the operations that change a document's structure across
sections and documents. Each is a function over W1's D2 §2.3 mutation API,
one undo group, refusing before it writes anything:

- extracting a selection into an embedded section (`webworkExtractSelection`,
  the D5 §2 type matrix `webworkExtractionTargets`, `webworkExtractToEmbedded`),
  promoting todo items into a section (`webworkPromoteTodoItems`), and
  inlining an embedded section back (`webworkInlineEmbedded`), with the D11
  annotations following both (`webworkFollowExtraction`, `webworkFollowInline`);
- inserting a section reference (`webworkInsertReference`) with its cycle and
  backend checks;
- integrating external references on save (`webworkIntegrateReferences`);
- instantiating a template (`webworkInstantiateTemplate`);
- relocating and retargeting references when a document is saved elsewhere
  (`webworkRelocateReferences`, `webworkRetargetReferences`);
- ingesting sections from an external source (`webworkIngestGroup`);
- sections in spreadsheet cells: a row or column shift carried to every
  reader and annotation anchor (`webworkRestructureSheet`,
  `webworkRewriteForeignSheetReferences`, `webworkReanchorSheetAnnotations`),
  and the cell clipboard (`webworkPasteSheetCells` and its siblings).

## Where W3 sits among the Webwork modules

| Module | Package | Holds |
| --- | --- | --- |
| W1 | `tom_webwork_core` | the document model: sections, the mutation API, undo, the merge, the stores and codecs, the references a body holds |
| W2 | `tom_webwork_export` | reading and export: search, the table of contents, the serialize visitor and its emitters, the AI context |
| **W3** | **`tom_webwork_structure`** | **the structural operations** |
| W4 | `tom_webwork_scripts` | the script DOM and the D35 agent document tools, and behind `d4rt.dart` the D4rt host |
| W5 | `tom_webwork_documents` | the section frame and the editors |

W3 depends on W1 and never the other way round; it may use W2 (none of its
operations needs the serialize walk today, so its pubspec names W2 only for
the tests that print a result). Its reach is W1, W2, the packages of
`tom_ai/basics/`, the shared models a section body is made of
(`tom_formula`, `tom_sheet`, `tom_calendar_model`, `tom_todo_model`) and `meta` — no
Flutter, no `dart:io`, no KDBX or GitHub layer — held by the seam audit in
`tom_webwork_core/tool/package_seams.dart` (W3-REACH and the entry-point
rule).

## Which files came here, and which stayed in W1

The test, per file of what was core's `lib/src/ops/`: *does it change a
document's structure across sections and documents?*

| File | Where | Why |
| --- | --- | --- |
| `extract.dart`, `extraction.dart` | W3 | a selection becomes a section of its own, with a slot pointing at it |
| `inline.dart` | W3 | an embedded section's content comes back into its host |
| `promote_todo.dart` | W3 | todo items leave a body for a new section (the D5 §2 todo row) |
| `annotation_follow.dart` | W3 | the annotations of moved units follow them to the section they went to |
| `reference.dart` | W3 | a new reference between sections, refused when it would close a cycle |
| `integrate.dart` | W3 | sections of other documents copied in and their references rewritten |
| `instantiate.dart` | W3 | a template's subtree copied under fresh ids |
| `relocate.dart` | W3 | every reference of a document rewritten for a new location |
| `ingest.dart` | W3 | sections created in batch from an external source |
| `sheet_structure.dart` | W3, apart from the shift value | a row or column shift carried to other sheets, other documents and the anchors |
| core's `formula/sheet_clipboard.dart` | W3 | pasting a section cell adds a reference and its slot |
| `section_refs.dart` | W1 | it reads the references a body holds (`webworkOutgoingRefs`, `webworkBodyRefs`, the script markers); W1's script model and W2's serialize visitor use it, so it cannot move above them |
| `resolve_conflict.dart` | W1 | a resolution is a write into one section |
| `WebworkSheetShiftRecord`, `webworkSheetNamesSection`, the shift's `label` | W1 (`model/sheet_shift.dart`) | a shift (`tom_sheet`'s `SheetShift`, which also says what it does to one sheet body) as Webwork records it; the script host contract reports the shifts a run made |
| `webworkDropPasswordSections` | W1 (`model/password_exclusion.dart`) | D1 §9.3's password rule applied at Save as, which the document store runs |

## Extraction, inlining and references (D5 §1–§3)

**Structural operations (D5 §1–§5)** are functions over the D2 mutation API,
each one undo group and each refusing before it writes anything. Which D2
calls each one is, D5 §9's table, is asserted against what each records
(`WONEQR45-2m`):

- `webworkExtractSelection` performs the whole D5 §2 matrix. A selection is
  one of six shapes (`WebworkBlockRange`, `WebworkCellRange`,
  `WebworkItemSelection`, `WebworkAppointmentSelection`, `WebworkChildRange`,
  `WebworkLineRange`), and `webworkExtractionTargets` is the matrix itself —
  exhaustive over the section types, so a type added later has to be given a
  row. An unlisted pair raises `WebworkExtractionRefused` with its reason;
  `webworkPromoteTodoItems` (D8 §3.4) is the todo row. A selection that holds
  an embedded section is refused with the units named — an embed block in a
  text range, an embed marker in a script range, a **section cell** in a sheet
  range — since an embedded section is already a part (§1.2).
- `webworkInlineEmbedded` is the inverse: extract-then-inline returns the body
  it started from. A part of another type is converted by the same matrix,
  read from the part's side, except where inlining would destroy what
  extraction only sets aside — a sheet's formulas, or a script's source.
  `webworkReferenceSites` answers who else references a part, which is the
  sharing question a caller asks first.
- `webworkInsertReference` adds a reference to a section that already exists
  and refuses one that would make a section embed itself, naming the cycle
  (`webworkReferenceCycle`). Every refusal is typed
  (`WebworkReferenceRefused.kind`): a password host, a target on another
  storage backend (D3 §2.2), one that does not resolve, a cycle, or an
  occupied sheet cell.
**Annotations follow the content** (D5 §1.1, §3.1). `webworkFollowExtraction`
moves every annotation anchored on a moved unit into the bucket of the
section the unit went to: a unit whose id survived keeps its anchor, a sheet
cell moves by the range offset (top-left onto A1), a unit converted under a
new id anchors on the new section as a whole; a reply goes where its thread
root goes, and section-level annotations stay with the host.
`webworkFollowInline` is the inverse when the inline deleted the part —
everything on it, appointments included, comes to the host. Each move is an
add and a remove through `WebworkAnnotationEdit`, returned for the caller to
record in the same `WebworkUndoStack.group` as the operation, so one undo
returns block and comment. A store write that fails stops the follow and is
returned (`WebworkAnnotationFollow.error`), never thrown: the operation
stands, a half-made move is taken back, and the rest stay where they were.
`webworkAnnotationFollowNotice` is its D3 §7 finding.

Every extraction leaves an **embedded child slot**. A host whose body is
positional also marks the place in the body — a `webwork_embed` block in a
text body, a section cell in a sheet, a `// webwork:embed` marker in a script
— and `webworkOutgoingRefs` lists every reference a section holds, wherever it
holds it. The serialize visitor expands an embed once, where the body places
it.

A calendar target refuses a selection containing an undated unit and names it
(D5 §2 rule 1): `CalendarAppointment` requires `start` and `end`, so the
extraction neither invents a date nor extracts only the dated half.

## Sections in cells: the clipboard (D7 §2.2, §5.4)

Copy, paste and fill (D7 §2.2, §5.4) are the other consumer of the `$`
markers, in `lib/src/ops/sheet_clipboard.dart`, over `tom_sheet`'s cell
operations: `sheetShiftFormula` moves every relative row and column by the
offset and keeps every `$` part — where a structural rewrite keeps *every*
reference on its cell — and a reference shifted off the sheet is `#REF!`.
`webworkCopySheetCells` takes a rectangle's sources plus a plain-text flavor
of its computed values (a section cell's text, a range as the projection's
table) as a `WebworkSheetClip`, a `tom_sheet` `SheetClip` that remembers its
document; `webworkPasteSheetCells` writes any `SheetClip` shifted — a clip of
text copied elsewhere is `SheetClip.fromText` — a section cell as another
transclusion with the embedded slot it needs, rebasing locators into another
document and refusing, before any write, a section that would make the sheet
embed itself. `webworkFillSheetCells`, `webworkClearSheetCells` (a section
cell loses its `$ref`, the section and its slot stay),
`webworkSetSheetRowHeight` and `webworkSetSheetColumnWidth` complete the set;
each write is one undo group. `Sheet.heightOf` is D7 §6's row height: the
override, else 4× base for a row holding a section cell, else base.

## Stamping a template (D27 §3)

`webworkInstantiateTemplate` is the twelfth D2 §2.3 operation: a deep copy of a
template's subtree under fresh UUIDs, slotted under a parent, returning the new
root's id. It composes `attachSection` and `setChildren` inside one group, so it
is one undo entry, emits the ordinary `added` / `childrenChanged` events, and
adds no mutation kind.

The subtree is what the template's internal **child slots** reach; a password
section is never copied (its slot keeps pointing at the original). A reference
is remapped iff it is internal and its target was copied — in child slots
(keeping `embedded` and `alias`), `webwork_embed` blocks, sheet section cells,
the sheet a formula names, and script embed markers — and everything else is
copied verbatim, a broken reference included. The template is only read.
`clearTemplateFlag` (default true) leaves the instance root an ordinary
section. From another open document, pass it as `source` with a `resolver`
that places both documents: every reference the copies hold is then written
as the receiving document reads it (D1 §4.1) — one that leaves the copied
subtree names the source document relative to the target, one the template
held into a third document is re-relativized from the target, one back into
the target becomes internal, an absolute one stays absolute, and one that never
resolved from the source (another storage backend) is kept as written. A stamp
whose references would have to cross into another backend is refused before
anything is written (`WebworkTemplateRefused`); a resolver that cannot place
the source is an `ArgumentError`. The copies bring their images (D21 §8).
`webworkTemplateSubtree` answers which sections a stamp copies, in the order it
mints their ids — what the D32 DOM uses to mint them before its command
crosses an isolate, so a script's replica and the owner end up with the same
sections. Placeholder substitution (D27 §4) is wave-2 work and not performed.

## Integrating references on save (D5 §4)

`webworkIntegrateReferences` turns external references into internal content.
The save flow hands it a list of `WebworkIntegration`s — a source locator as
the resolver keys it, the section UUIDs to bring in (null: every section the
saving document references there), and `deep` or `shallow` per source — plus
the resolver it reads the sources through and whether the saving document is
encrypted.

- **Collect.** `shallow` takes exactly the selected sections; `deep` follows
  them through child slots **and** body references — `webwork_embed` blocks,
  sheet section cells, script markers (`webworkOutgoingRefs`).
- **Dedupe.** A UUID the saving document already holds, or one an earlier
  integration in the same set copied, is kept as it is: the existing copy wins
  and is never overwritten (`dedupedIds`).
- **Rewrite.** Every reference is resolved from the document that holds it.
  A reference to a collected section becomes `#<uuid>` — a slot and the body
  reference beside it together (`webworkRemapBodyRefs`, the rewriter template
  stamping uses too). From a copy, a reference to an uncollected section of
  the source becomes `<source>#<uuid>`, and one into a third document stays
  external with its locator re-relativized against the saving document
  (`webworkRelativeLocator`); one back into the saving document becomes
  internal.
- **Passwords.** A plaintext document never takes a password section (D10
  §3.4): it stays an external reference and is reported in `keptExternal` as
  "kept external: passwords cannot be integrated into a plaintext document".
- **One act.** The whole set is one undo group. Every source, selected section
  and backend is checked before the first write — `WebworkIntegrationRefused`
  for a source that cannot be read or a selection that is not referenced,
  `WebworkReferenceRefused` for a source on another storage backend — and any
  later failure rolls the whole set back.

`webworkIntegrationSources` lists what a dialog offers: every external document
the saving document references (across storage backends and self-references
left out), with the sections it references there and the document when it is
loaded. `webworkPreviewIntegration` runs the same plan without writing, so a
dialog can say what a selection would keep external.

## Row and column operations (D7 §6)

`lib/src/ops/sheet_structure.dart`. A `SheetShift` (`tom_sheet`) is one insert or
delete of rows or columns at a **0-based** index, and it moves everything that
names a cell by address:

- the sheet's cells, its column definitions (re-lettered, widths travel with
  their columns) and its `rows:` heights;
- every reference to a moved cell — `$`-absolute ones too, since `$` governs
  copy and fill and not structure; the markers are kept. A reference to a
  deleted cell becomes the `#REF!` literal, which the formula grammar reads
  back. A range keeps what survives of it, and is `#REF!` only when nothing
  does;
- the annotation anchors (D7 §7): an anchor on a deleted cell is made
  section-level rather than left naming whatever moved into its address.

The halves live where their stores are. `webworkRestructureSheet` writes the
sheet and every sheet **of the same document** that reads it, as one D2 §2.3
group — this is what a script run performs. `webworkRewriteForeignSheetReferences`
rewrites readers in **other documents** with their inverses *captured*, and
`WebworkUndoStack.recordForeign` joins them to the history of the document the
gesture was made in, so a reading document gains no entry of its own.
`webworkReanchorSheetAnnotations` moves the anchors as D11 §3.5 edits. The
shell's `runWebworkSheetShift` puts all three into one Undo. Sheets that are
not loaded are not rewritten — the documented D7 §6 limitation.

## Entry point

`package:tom_webwork_structure/tom_webwork_structure.dart` — the only one. It
is plain Dart and every root may import it.

## Example

```dart
import 'package:tom_webwork_core/tom_webwork_core.dart';
import 'package:tom_webwork_structure/tom_webwork_structure.dart';

const idRoot = '00000000-0000-4000-8000-000000000001';
const idNotes = '00000000-0000-4000-8000-000000000002';

void main() {
  final document = WebworkDocument(rootId: idRoot)
    ..createSection(
      id: idRoot,
      headline: 'Handbook',
      type: WebworkSectionType.container,
    )
    ..createSection(
      id: idNotes,
      headline: 'Notes',
      type: WebworkSectionType.container,
    );
  final root = document.sections[idRoot]!;
  final notes = document.sections[idNotes]!;

  // A reference is one undo group, checked before anything is written.
  var n = 0;
  String newId() =>
      '00000000-0000-4000-8000-${(++n).toString().padLeft(12, '0')}';
  webworkInsertReference(
    host: root,
    ref: const WebworkRef.section(idNotes),
    newId: newId,
  );
  print(
    webworkOutgoingRefs(root).map((r) => r.sectionId),
  ); // (00000000-0000-4000-8000-000000000002)

  // One that would make a section embed itself is refused, naming the cycle.
  try {
    webworkInsertReference(
      host: notes,
      ref: const WebworkRef.section(idRoot),
      newId: newId,
    );
  } on WebworkReferenceRefused catch (refused) {
    print(refused.kind); // WebworkReferenceRefusal.cycle
  }
}
```

The compiled form of this section is
[`example/readme_example.dart`](example/readme_example.dart): every fence above
appears there verbatim, so a snippet that drifts from the API fails a test
rather than a reader.

License: BSD-3-Clause (see `LICENSE`).

Quest context: `_ai/quests/webwork/` (D5 §1–§4; D7 §2.2, §5, §6; D27 §3;
D1 §9, S18; the W1…W5 module split).

Status: 0.1.0 — green under `dart test`, which needs no network and no
credential.
