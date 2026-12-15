# tom_webwork_documents

Webwork's **document (rich text) content type** — the rich-text editor of
`tom_rich_text_editor` (`tom_ai/modules`) over Webwork's own persistence
(strategy §2.3 C1).

The editor itself is the module's: an editor with no history of its own, every
transaction written through and never debounced, reloading when the stored text
changes underneath it, the `code` and page-break blocks, the block codec that
keeps every block's id, the formatting commands with their tool bar, and the
Markdown file editor — see its README. **Kept here, not moved into W5's other
packages,** is what only a Webwork section knows; the package stays the `text`
content type beside the other type packages, which the content-view
registration (`tom_webwork_views`) names one by one.

- **`WebworkBlocksCodec`** — the editor's blocks (the module's
  `TomRichTextCodec`, ids kept) stored as **YAML** in a text section's
  `content.blocks` (`format: appflowy-doc/1`, §5.3), so the plaintext bundle
  stays genuinely YAML. What it writes is **normalized** as D6 stores a body
  (core's `webworkNormalizeTextBlocks`, seam S20): adjacent
  identically-attributed runs merge, a `webwork_embed` block is stored without
  children (§3.1), and a valid D29 `web_embed` block's `html` is stored
  sanitized (D29 §9.3). An unknown block and an unknown inline attribute are
  written back as they were read. `storeDocumentInSection` writes through
  core's `webworkWriteTextBody`, so an embed block the edit deleted takes its
  child slot with it, in the same undo group (§3.3). It is the **editor's**
  bridge and not a reader: to get a section's *text* — for a search index, a
  print, an export or a script — use `WebworkRichTextCodec` in
  `tom_webwork_core`, which walks a body once.
- **`WebworkDocumentEditor`** — the D6 editor a composition root registers for
  `text` **at depth 0** (a tab, a D5 §5 merge pane): the module's
  `TomRichTextEditor` over the section. The section is the stored text, read
  through the codec and written through the D2 §2.3 mutation API, so a shell
  undo, a merge or a script is visible in the editor. It keeps **one history,
  the document's** (D2 §7, D6 §4): the editor's undo and redo keys go to the
  `WebworkHistoryCommandSink` the shell binds on the tab's
  `WebworkContentViewContext.history` — the same call the icon bar, the
  shell's own Ctrl-Z and Forge's `forge.edit.undo` make; with none bound they
  pass to the shell's binding. The **shell's formatting group** (D6 §4, the
  module's tool bar) commands the editor through the sink it registers. The
  D2 §4.1 block anchor is the block the selection starts in when the section
  carries its id. It **requires a bounded height**, so it is built only at
  depth 0, and the §3.7 frame draws the text body instead. Its "/" menu
  (`WebworkDocumentEditor.menuItemsFor`) makes blocks of the D6 §2.2 set and
  no other, with "Embed section…" where there is a shell to run it.
- **`WebworkTextSectionBody`** — the blocks drawn as widgets, which is what a
  section embedded **inside a host** gets. It draws what core's one walk of
  the body hands over (the D5 §7 projection, the same one print and export
  render), so it covers every block of the D6 §2.2 set and cannot fall behind
  it. It rebases stored heading levels by the §3.7 depth, which an editor
  cannot do, and draws an embed at the list depth it sits at (D5 §6). A page
  break is the module's `TomPageBreakRule`. It is not an HTML target: a D29
  `web_embed` is drawn in its degrade form. It never calls
  `onBlockSelected` (D2 §4.1), and renders where nothing bounds its height —
  the `text` type's unbounded rendering.
- **The `webwork-embed` block, the editor's plugin** (`webworkEmbedPlugin`, D6
  §3) — a `$ref` payload `[<document-locator>]#<section-uuid>` rendered inline
  through Webwork's own frame (`WebworkSectionView`), the referenced section of
  any type, at the host's real depth, path and categories; nested embeds
  compose through the referenced sections' own content, and the node carries
  no children. A missing or malformed `ref` draws the placeholder. Its "/"
  entry, "Embed section…" (`webworkEmbedMenuItem`), inserts nothing itself: it
  hands `WebworkContentViewContext.onEmbedSection` the id of the outermost
  block the caret is in, and the shell's picker and core's one write do the
  rest. The block is written against the editor's types through
  `package:tom_rich_text_editor/appflowy.dart`, so the fork is pinned once, in
  the module.

The **scope-aware frame** the embed block draws through — `WebworkSectionView`
/ `WebworkHeadline` — is **not this package's**: it dispatches over every
section type through the one `WebworkContentViewRegistry`, so it lives in
`tom_webwork_ui` beside the registry. The **names** of the format — the
`appflowy-doc/1` tag and the `webwork_embed` block type and `ref` key — are
declared once, in `tom_webwork_core`, because the D5 §7 serialize visitor runs
headless and has to recognise an embed to expand it.

## Item stores

Two Webwork stores implement `tom_todo_model`'s `TomItemStore` (D2 §2.4),
beside the generic ones of that package:

- **`WebworkDocumentItemStore`** — an open document, bundle, ZIP or KDBX. It
  holds every field; an item's home container is its holder (a light item's
  list, a section's parent slot). A write goes through
  `WebworkDocument.writeItem`, so it is one undoable step and reaches the
  container on the user's Save; `watch` compares the items after each event
  of the document's change stream, so a change made anywhere is reported once.
- **`WebworkSidecarItemStore`** — a folder's collaboration todos over its
  `TomAnnotationStore`, each at home in the section it is anchored on. It
  holds the base fields; an item read here carries the envelope's author,
  editor and dates as its provenance; every write is a
  `TomTodoAnnotationEdit` handed to `onEdit` for the host's history. The
  annotation backend (a sidecar file or GitHub Issues) is the annotation
  store's.

## Texts

The embed entry's name is in `lib/resources/tom_webwork_documents_en.json`,
read under the package's scope, which every root mounts; the editor's texts and
grades are the module's (scope `tom_rich_text_editor`). The package names no
interactive element of its own, so it carries no authorization file.

## Entry point

`package:tom_webwork_documents/tom_webwork_documents.dart` — the only one. It
pulls in `tom_rich_text_editor` (and through it `appflowy_editor`) and
Flutter.

## Example

```dart
import 'package:tom_webwork_core/tom_webwork_core.dart';
import 'package:tom_webwork_documents/tom_webwork_documents.dart';

void main() {
  const codec = WebworkBlocksCodec();

  // A text section — YAML on disk, the editor's block JSON in memory,
  // converted losslessly in both directions.
  final section = WebworkSection(
    id: '22222222-2222-4222-8222-222222222222',
    headline: 'Note',
    type: WebworkBodyKind.richtext,
    content: {
      'format': 'appflowy-doc/1',
      'blocks': [
        {
          'type': 'paragraph',
          'id': 'b1',
          'data': {
            'delta': [
              {'insert': 'Hello '},
              {
                'insert': 'Webwork',
                'attributes': {'bold': true},
              },
            ],
          },
        },
      ],
    },
  );

  final document = codec.documentFromSection(section);
  print(document.root.children.first.type); // paragraph
  print(document.root.children.first.id); // b1 — the block keeps its id
}
```

The compiled form of this section is
[`example/readme_example.dart`](example/readme_example.dart): every fence above
appears there verbatim, so a snippet that drifts from the API fails a test
rather than a reader.

License: BSD-3-Clause (see `LICENSE`).

Quest context: `_ai/quests/webwork/` (D6; strategy §2.3 C1, §3.7, §5.3).

Status: 0.2.0 — green under `flutter test`, with no network, credential or
device needed.
