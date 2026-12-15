# tom_webwork_export

W2 of the Webwork modules: **reading and export over documents of sections.**
It reads a document built with W1 and writes it out, and holds nothing a
document is made of:

- the D2 §5 search index (`WebworkSearch`), fed by the §8.2 change stream and
  queried through the D8 §5.2 condition grammar;
- the D2 §6 table of contents (`WebworkTocVisitor`) and its generators;
- the D5 §7 serialize visitor (`WebworkSerializeVisitor`), the one walk that
  flattens a section tree, with the entry points every consumer goes through —
  print (`webworkRenderPrint`), copy with formatting (`webworkRenderClipboard`),
  plain text (`webworkRenderText`), the AI context (`webworkRenderContext`) —
  and the HTML emitters, the D22 slide list and the later-wave export
  backends' stream;
- the D13 §3 AI context assembler (`WebworkAiContextAssembler`) and the
  request a task is sent as (`webworkAiRequest`, `WebworkAiTask`), which read a
  document through that same walk.

## Where W2 sits among the Webwork modules

| Module | Package | Holds |
| --- | --- | --- |
| W1 | `tom_webwork_core` | the document model: sections, the mutation API, the stores and codecs, each section type's projection into blocks |
| **W2** | **`tom_webwork_export`** | **reading and export: search, the table of contents, the serialize visitor and its emitters, the AI context** |
| W3 | `tom_webwork_structure` | the structural operations (extract, inline, references, templates, integrate on save, sections in cells) |
| W4 | `tom_webwork_scripts` | the script DOM and the D35 agent document tools, and behind `d4rt.dart` the D4rt host |
| W5 | `tom_webwork_documents` | the section frame and the editors |

W2 depends on W1 and never the other way round. What a document is made of
stays in W1, including what each section type contributes to a reading: its
projection into blocks (`WebworkSectionProjection`), the serialized block set
and the plain-text emitter a type's search text is drawn with. W2 is the
walks over that. Its reach is W1, `tom_query`, the packages of
`tom_ai/basics/` and `meta` — no Flutter, no `dart:io`, no KDBX or GitHub
layer — so every root links it, the browser included; the seam audit in
`tom_webwork_core/tool/package_seams.dart` holds both the entry point
(S26) and the pubspec (W2-REACH) to that.

## Serialize / flatten (D5 §7–§8)

`WebworkSerializeVisitor` is the **one** thing in Webwork that turns a section
subtree into a single formatted stream. Copy-with-formatting, print, PDF/HTML
export and the D23 office backends all consume it; none of them walks the tree
itself, because none of them is handed a tree — they are handed the visitor's
sealed block list, and the plain-text (Markdown-structured) and HTML flavors are
**emitters over that list**, not second walks.

The visitor owns the traversal, the §6 heading/indent rebasing, the §8 tree cut
(subtree vs this-page) and the assembly. It owns **no per-type formatting at
all**: how a todo line, a sheet row or a fenced script region looks belongs to
the type, next to the type, bound through a registry that is total over the
section types. So adding a section type adds a projection beside that type and
changes nothing here — and print output cannot drift from clipboard output,
because there is only one rendering of each.

That negative claim is enforced rather than documented:
`test/woneprpb7_serialize_visitor_test.dart` asserts line-for-line equality
against each type's own projection, substitutes a sentinel projection to prove
there is no second path, and guards the visitor's **source text** against any
mention of `WebworkSectionType` — so a `switch (section.type)` fails the suite.

**The IR carries inline runs, not just block structure.** §7 says "text → rich
text verbatim"; it was verbatim in structure only, because the projection
concatenated each block's delta runs into one string and the formatting was gone
before the IR existed. `WebworkInlineSpan` carries the D6 §2.3 attribute set —
closed by seam S20, with unknown attributes preserved verbatim — and one nesting
order serves both flavors, so the HTML and the Markdown cannot disagree about
which mark wraps which. Code is innermost and nothing goes inside it; underline
and colours have no CommonMark spelling, so the plain flavor renders their text
unmarked rather than emitting HTML into the flavor whose purpose is not to be
HTML.

The reason this cost the other eight content types nothing is one property:
**`text` is still the plain concatenation and `spans` defaults to empty.** A
projection that hands over a string gets one unstyled run, and the §5.2
extractors, the D11 quote projection and the woneprpb7 equality assertions see
exactly what they always saw.

**Adjacent identical runs merge in one place** (seam S20).
`webworkMergeAdjacentRuns` is the one merge: the projection uses it for its
spans (`webworkMergeSpans`), and the write path uses it for the stored delta
(`webworkNormalizeDelta`, via `webworkNormalizeTextBlocks`, which the editor
package's codec applies to every body it writes). The stored form compares a
run's attributes whole, unknown ones included, so normalizing never loses or
invents one; a non-text insert is kept and never merged across.

**An embed has no children** (D6 §3.1). Nesting comes from the referenced
section's own content: the projection does not walk nodes stored under a
`webwork_embed` block, `webworkBodyRefs` does not read them, and
`webworkNormalizeTextBlocks` drops them on write. A `ref` that is missing or
not a §4.1 reference projects as a marker naming what was stored
(`webworkEmbedRef`, `webworkInvalidEmbedLabel`) — never an exception.

**An embed contributes its headline only** to the D6 §5 plain-text projection
and to search: `plainTextLines` / `textLines` take a `resolve` callback, and an
embed whose reference resolves contributes the section's headline as one line.
The search extractor resolves through the section's own document, so a body is
found under its own section and not a second time under every host. The §7
visitor still expands an embed in place for print, export and the clipboard.
The TOC is section headlines only; heading blocks in a body never reach it.

**Deleting an embed deletes its slot** (D6 §3.3). `webworkWriteTextBody` writes
a text body and, in the same undo group, removes one `embedded` child slot per
`webwork_embed` block the write took out — only the reference; the section
stays. It is the editor package's write path.

**Where an embedded section expands is the D5 §1.1 placement rule**, and the
visitor takes it from `webworkUnplacedEmbeds` — the function the frame asks —
so a print and the page put each embed in one place. A body that marks the
place of a reference projects an unexpanded `WebworkEmbedBlock` there and the
visitor expands it there: a text body at its `webwork_embed` block; a sheet at
its **section cell**, in the one form a table allows — the cell shows the
reference label, `↳` and a space, and the section's headline (the reference as written when
it does not resolve), and the section follows **immediately after the table**,
before anything else of the host, in row-major cell order (D7 §7); a script at
its `// webwork:embed` **marker**, which splits the fence — the code before is
one region, the section stands where the line stood, the code after is the next
region (D33 §7); a region a first- or last-line marker leaves empty is not
emitted, and the marker's indentation is code, not list depth. Only the slots no
body places — all of a checklist's, a calendar's, a container's or a board's —
expand after the body, in slot order, less any the body drew as a placeholder:
a script's marker with no slot is the D5 §3.3 placeholder at its line and is
never resolved (the slot is the authority), and its slot with no marker is the
placeholder after the source (`webworkScriptUnmatchedMarkerLabel`,
`webworkScriptUnmarkedSlotLabel`, the sentences the script body draws). The
emitters change nothing for any of this: the stream already carries two code
regions and an embed between them. Cycles, the depth-8 limit, a withheld
document and an unresolved reference are decided in the one `_expand`, so a
section cell's cycle is the same `[cycle: …]` marker a text embed's is.

A **table** carries runs per cell on the same terms. `WebworkTableBlock(rows)`
takes a grid of strings and stays `const`, which is what the sheet and dataset
projections build — their cells are values. `WebworkTableBlock.rich(cells)`
takes a grid of runs, which is what a D6 §2.2 `table` block projects to, so a
bold word or a link in a cell reaches both flavors. `rows` is always the words
and `runsAt(row, column)` always the runs, one unstyled run for a plain cell.

A Markdown table row is one line and a `|` ends a cell, so the plain-text flavor
makes every cell safe to sit in one, whichever projection built the table
(`WebworkPlainTextEmitter` escapes each cell privately): a pipe is written `\|`, including inside
a code span or a link target, and a line break becomes a space. The HTML flavor
renders the pipe as it is and the break as `<br>`.

**A cross-document reference resolves through a port, not a map.** §7 requires
the visitor to be pure and synchronous *and* calls for lazy ref resolution;
those fit together only if loading happens outside the walk. The map that used
to carry it asked the caller for the transitive closure of the ref graph before
the walk that computes it — a question nobody can answer, whose wrong answer
produced a rendering that looked finished with a marker where content should
have been. `WebworkDocumentResolver` asks one synchronous question instead, and
the run **reports what it reached for** (`unloadedDocuments`), so a caller
converges on the closure by rendering, loading what was named, and rendering
again — no second walk. "Not loaded" and "not there" stay distinct: the first is
fixable by loading something and is recorded, the second is a broken reference
that stays broken and is not, because retrying it would loop forever.

**The port is base-aware.** A reference records its document relative to the
document that holds it (`../handbook.webwork#<uuid>`, format spec §4.1), and a
resolver keys documents by the locator each is loaded under — so a locator as
written is not a key. The port answers both directions (`documentAt` for a key,
`locatorOf` for the base), and every walk resolves through
`WebworkDocument.resolveRef`, which joins the reference to its **holder's**
locator with `webworkAbsoluteLocator` (`resolver.documentFrom(holder, …)`). As
a walk crosses into another document the holder changes with it: the serialize
visitor, the TOC, the script splice and a cross-document sheet's formulas all
read a referenced section's own references from that section's document, so a
nested `#<uuid>` and `appendix/x.webwork` mean what they mean *there*. The
locator recorded in `unloadedDocuments` is the joined one — exactly what the
next pass will look up. A holder the resolver cannot place has no base, and its
locators are taken as written.

**A reference stays on one storage backend** (D3 §2.2). A locator's backend is
its scheme — `github`, `mem`, or the local filesystem for a path
(`webworkLocatorBackend`) — and a reference whose locator, joined to its
holder's, names another backend than the holder's
(`webworkCrossBackendReference`) is refused at every authoring path
(`webworkCheckReferenceBackend` (in `tom_webwork_structure`, W3): insert-reference, the section picker, a
script's DOM insert, whose sinks carry the run's document locator) and never
resolves on load, whatever is open. Another GitHub repository is the same
backend. `WebworkReferenceResolution.unresolvedFrom` says why any reference
does not resolve — `crossBackend`, `notLoaded`, `missingSection` or
`unreadablePart` (the section is bound to a part that could not be read,
D33 §2.5, with the `WebworkPartLoadError` attached) — and is what the
serialize visitor's markers and warnings, and the shell's frame and Explorer,
render from. A crossing is not reported in `unloadedDocuments`:
loading cannot resolve it.

**Totality is not enough on its own**, which is the one thing that registry
taught. The `dataset` entry was registered, total and returned an empty block
list, so the assertion passed while a dataset section printed as nothing — the
exact silent outcome totality exists to prevent, with the guard satisfied. A
projection that has something to report now has somewhere to report it:
`WebworkProjectionContext` carries a `warn` sink wired to the same `warnings`
list the visitor's own exclusions use, so a §8 flow has one list to surface. It
defaults to a const no-op rather than being nullable, for the reason
`TomNullDiagnostics` does.

The dataset projection is what that sink is for, and the line it reports across
is **stored vs computed** — D25 §3.1's own line, not a wave boundary. A body
carrying `records` holds its whole table in the section and prints without an
index; `formula`/`rollup` columns are **omitted and named in a warning** rather
than shown blank, because a declared column with empty cells reads as "no
values", which is false; and a §2.3 section-backed dataset renders a marker,
because an empty table would assert "no rows" about a dataset that has them.

A record's id is a UUID (D25 §2.2): a row without one is refused by the reader
into `refusedRecords`, left out of the table with a warning, and preserved in
the body on save. `WebworkDocument.resolveRecordRef` resolves a `#<uuid>`
naming a stored record to a `WebworkRecordRef` — the dataset section and the
record — beside `resolveRef`, which stays the section path every walk takes and
answers null for a record id. Saved view descriptors read as
`WebworkDatasetView` (`id, name, renderer, filter, sort, groupBy`, unknown keys
kept in `extra`); wave 1 reads and writes them and does nothing else with one.
The codec writes a dataset body in D25 §10.2's order — schema in listed order
with each definition's keys in `WebworkDatasetProperty.keyOrder`, records and
views **by `id`** — through the same ordering functions the models' `toMap`
use, so the two cannot write different bytes for one body.

The §5.2 **search extractors** carry the same totality guard for the same
reason. D2 §5.2's table predated D25 and D33, so `dataset` and `script` were
absent from the map and indexed as the empty string — indistinguishable from a
body with no text. Contributing nothing stays a legitimate answer (`container`,
`password`); it is now spelled `_extractNone` rather than omitted. The D2 §4.1
**anchor** path gained the dataset too: a record's id is minted in the one UUID
space (D25 §2.2), so a D11 annotation quotes `#<section>!<record>` exactly as it
quotes a checklist row — through the same codec the §7 table uses, so a quote
and a printed row show the same cells in the same order.

The map has **one consumer**, `WebworkSearch`, which runs it twice — once on
the bulk index and again on every §8.2 `contentChanged` event, so an extractor
registered for one path only would leave a typing user unable to find what
they just wrote. It spreads the defaults before any caller-supplied overrides,
so a partial override map narrows nothing.

**What a model is given is not this map.** `WebworkAiContextAssembler` (D13 §3)
holds no walk and no per-type table: its text is the D5 §7 rendering, through
`webworkRenderContext`, the third entrance to the one walk beside
`webworkRenderPrint` and `webworkRenderClipboard`. So a model is told what a
reader is shown — a sheet's computed values rather than its formula sources, a
task's status, priority and due date rather than its bare title, a script as a
fenced region — where search indexes what a search is for. The assembler adds
what only a context needs: a budget, under which whole sections are dropped
from the end of the walk and named, and the D13 §4 check that a password
section's page is its title and nothing else — a check that runs in every
build over every page, including pages reached through a `$ref` into another
document (each page carries the section it renders), and throws
`WebworkAiPasswordContextError`, never an `assert` a release build would
strip. A reference that does not resolve, and a cycle, are marker
lines: a model is told that something is not there. The `context` target
differs from the others in one place only — a password section reached by the
walk contributes its title, which D13 §4 permits, where print and copy leave it
out.

**A document that opted out of AI contributes nothing** (D13 §4.2 rule 2,
§5.5). `WebworkWithholdingResolver` wraps any resolver and withholds the
documents its `admits` predicate refuses; to a projection or a formula such a
document is simply not loaded, and the visitor renders a reference into it as
nothing at all — no page, no marker — listing the section it left out in
`excludedSectionIds`. Every other resolver withholds nothing, so print and copy
keep their markers. The assembler reports both kinds of absence in
`WebworkAiContextMetadata`: `elidedSectionIds` (dropped for the budget) and
`excludedSectionIds` (withheld), and a focus whose own document is withheld
assembles to no text with the focus excluded. `webworkAiRequest` — the one
place an integration point builds a request — puts the assembled text in the
model's system channel and `webworkAiElisionNote` after it, the one sentence
that tells the model what the context leaves out, by section id only, since an
excluded section's headline is content too. The metadata also lists
`includedSectionIds`, the sections whose pages the text carries, and the
request summarises all of it for the trail as `tom_llm`'s
`LlmContextSummary`: the ids included, counts of what was elided and excluded,
the length — never the text.

**The provider port is `tom_llm`'s.** A provider is an `LlmProvider`, a
request an `LlmRequest`, and a run a stream of the `LlmEvent` union — the same
contract the brain's providers and the Agent SDK provider in
`tom_core_agentic` implement, so Webwork declares no provider interface of its
own. What Webwork adds is what a request is *for*: `WebworkAiTask`, which
`webworkAiRequest` carries as the request's purpose (the prompt's role), so the
provider and the session registry route on it without naming Webwork. The
instruction is the user channel; the model and session the request names are
its options; a request that draws on an encrypted document keeps its trail in
memory. `AgentToolBinding` is an `LlmToolBinding` — the declarations
and the call a tool-capable provider relays — and `WebworkBundleTrailMedium` and
`webworkTrailLog` give `tom_llm`'s trail file writer Webwork's storage
medium and its D3 §7 log.

The run events, the sessions, the trails, the trail view's fold and the trail
files are `tom_llm`'s too, documented in its README: `LlmTrails` keeps
every session's records on the main isolate, `llmSessionFor` puts the agent
run in `chat` and every other purpose in `default`, `LlmSessionRegistry` holds
the sessions a user makes (stored under the device key `aiSessions`),
`llmTrailEntries` folds records into what the trail view shows, and
`LlmTrailFileWriter` keeps one `live-trail.<session>.md` per session in the VS
Code extension's format, with a quest session's history entries in its quest
folder. Every completed run carries the `LlmCallReport` it is attributed by,
kept from the run's own events by an `LlmRunAccount`.

This is also why the **sheet model and the formula engine live here** rather
than in `tom_webwork_spreadsheets`: §7 requires a sheet to project computed
values, not formulas, and the visitor runs headless in export backends, print
jobs and D35 agent tools, none of which can reach an evaluator parked behind a
Flutter widget package.

## Decks (D22 §3, §8.1)

`webworkSlideList` builds the slide-list IR — the `(sectionUuid, slideIndex)`
sequence a presentation view and every exporter consume. It is a filter over
the serialize visitor's own page stream, not a walk of its own: the root's own
page is slide 0, child sections follow depth-first, an embedded section stays
inside its host's slide. Under `filter: slides` only sections marked
`presentation.slide: true` become slides. A broken ordinary reference keeps its
slot as a placeholder under `all` and is skipped with a warning under
`slides`. A password section is never a slide, and a password **root** is an
empty deck — stricter than print, which shows its Title.

`webworkRenderPresentation` is the D5 §8 presentation profile over that IR: a
self-contained HTML deck, one `<section>` per slide and one slide per printed
page in the 16:9 or 4:3 box, speaker notes never on the face. It takes the IR
and no document, so an exporter cannot walk the tree. A `#RRGGBB` background is
drawn; a template id or an asset id travels as `data-background`.

## Later-wave backends (D5 S21/S22)

The page stream is a published IR. `webworkRenderBackendStream` returns the
`WebworkSerializedStream` for a `WebworkBackendTarget` — `office` (D23) or
`htmlSite` (D29) — under the same visitor, projections and password exclusion
as every other entrance, so a backend this build does not have consumes the
page IR (and the slide-list IR through `webworkSlideList`) without naming the
visitor (S10). `WebworkExportBackendAvailability` is the S22 report a caller
decides link-vs-warning from: total over its target enum, each line available
or unavailable with a reason. `forPrint` reports the §8 destinations from what
the host can do, and the shell's print flow reads it; `forBackends` reports the
office and site writers, which wave 1 does not have.

## The table of contents (D2 §6)

`WebworkTocVisitor` walks the rendered tree depth-first, pre-order, following
child slots in list order and driving a pluggable `WebworkTocGenerator`; each
call is handed a `WebworkTocPlace` — depth, `WebworkTreePath`, the rebased
heading and whether the slot is `embedded`. Every entry's heading comes from
`WebworkRebasedHeading` (below), so the TOC and print name the same level and
clamp at the same place. An **embedded** slot is part of its host's page: it
carries its body and its own embeds, not its child sections, so below an
embedded slot the walk follows embedded slots only — what the serialize visitor
and the embed frame draw. A reference resolves in the document that holds it,
so the children of a section reached through an external reference resolve in
that section's own document. `WebworkTocGeneratorKind` declares the generators
the roaming `tocGenerators` preference can name — `headlines` (shipped),
`figures` and `citations` (declared, deferred) — and `generate` runs the
shipped ones over one walk.

## Entry point

`package:tom_webwork_export/tom_webwork_export.dart` — the only one. It is
plain Dart and every root may import it.

## Example

```dart
import 'package:tom_webwork_core/tom_webwork_core.dart';
import 'package:tom_webwork_export/tom_webwork_export.dart';

const idRoot = '00000000-0000-4000-8000-000000000001';

void main() {
  final document = WebworkDocument(rootId: idRoot)
    ..attachSection(
      WebworkSection(
        id: idRoot,
        headline: 'Handbook',
        type: WebworkSectionType.text,
        content: {
          'format': webworkDocFormat,
          'blocks': [
            {
              'type': 'paragraph',
              'data': {
                'delta': [
                  {'insert': 'Every release is tagged.'},
                ],
              },
            },
          ],
        },
      ),
    );

  // What a reader is shown: the one walk, through one of its entry points.
  print(webworkRenderText(document: document, rootId: idRoot).text);
  // Every release is tagged.

  // The search index over the same document.
  final search = WebworkSearch()..addDocument('handbook.webwork', document);
  final hits = search.query(const WebworkSearchQuery(text: 'release'));
  print(hits.single.headline); // Handbook
}
```

The compiled form of this section is
[`example/readme_example.dart`](example/readme_example.dart): every fence above
appears there verbatim, so a snippet that drifts from the API fails a test
rather than a reader.

License: BSD-3-Clause (see `LICENSE`).

Quest context: `_ai/quests/webwork/` (D2 §5, §6; D5 §7, §8; D13 §3; D22;
the W1…W5 module split).

Status: 0.1.0 — green under `dart test`, which needs no network and no
credential.
