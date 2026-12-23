/// W2 of the Webwork modules: **reading and export over documents of
/// sections.**
///
/// - The D2 §5 search index ([WebworkSearch]), fed by the §8.2 change stream
///   and queried through the D8 §5.2 condition grammar.
/// - The D2 §6 table of contents ([WebworkTocVisitor]) and its generators.
/// - The D5 §7 serialize visitor ([WebworkSerializeVisitor]): the one walk
///   that flattens a section tree, and the entry points every consumer goes
///   through — print ([webworkRenderPrint]), copy with formatting
///   ([webworkRenderClipboard]), plain text ([webworkRenderText]), the AI
///   context ([webworkRenderContext]) — with the HTML emitters, the D22 slide
///   list and the later-wave export backends' stream.
/// - The D13 §3 AI context assembler and the request a task is sent as, which
///   read a document through that same walk.
///
/// The model it reads — the document, its sections, each section type's own
/// projection into blocks (`WebworkSectionProjection`, the serialized block
/// set, the plain-text emitter a type's search text is drawn with) — is
/// `tom_webwork_core`'s (W1): W2 depends on W1, never the other way round.
///
/// The Webwork modules: W1 `tom_webwork_core` (the document model), W2 this
/// package, W3 `tom_webwork_structure` (structural operations), W4
/// `tom_webwork_scripts` (the script DOM and the agent document tools), W5
/// `tom_webwork_documents` (the section frame and editors).
///
/// Plain Dart: no Flutter, no `dart:io`, so every root links it, the browser
/// included.
///
/// License: BSD-3-Clause.
library;

export 'src/ai/ai_provider.dart';
export 'src/ai/context_assembler.dart';
export 'src/search/search.dart';
export 'src/serialize/export_backend.dart';
export 'src/serialize/html_document_emitter.dart';
export 'src/serialize/html_emitter.dart';
export 'src/serialize/print_job.dart';
export 'src/serialize/serialize_visitor.dart';
export 'src/serialize/slide_list.dart';
export 'src/toc/toc.dart';
export 'src/texts/export_text.dart';
