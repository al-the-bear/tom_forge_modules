/// Webwork document (rich text) content type — the rich-text editor of
/// `tom_rich_text_editor` over Webwork's own persistence (the Webwork strategy,
/// section 2.3 C1):
///
/// * [WebworkDocumentEditor] — the editor over one `text` section: the
///   section is the stored text, written through the D2 §2.3 mutation API,
///   the document's one history, the shell's formatting group;
/// * [WebworkBlocksCodec] — the editor's blocks stored as YAML in
///   `content.blocks` (the Webwork strategy, section 5.3), normalized as D6
///   stores them;
/// * [WebworkTextSectionBody] — the type's registered body, the stored blocks
///   drawn as widgets, scope-rebasing its headings by the depth of the Webwork
///   strategy, section 3.7;
/// * the `webwork-embed` block — a `$ref` payload rendered inline through
///   `WebworkSectionView`, the scope-aware frame (the Webwork strategy,
///   section 3.7) — as the editor's plugin ([webworkEmbedPlugin]).
///
/// The editor, its blocks, the formatting commands and the Markdown file editor
/// are the module's; what is here is what only a Webwork section knows. The
/// **frame** (the Webwork strategy, section 3.7) is not here either: it
/// dispatches over every section type, so it belongs to no single one of them
/// and lives in `tom_webwork_ui` beside the registry it shares a job with; the
/// body renders one type's blocks and belongs to the package that owns that
/// type.
library;

export 'src/blocks_codec.dart';
export 'src/document_editor.dart';
export 'src/embed_block.dart';
export 'src/markdown_export.dart';
export 'src/text_body.dart';
