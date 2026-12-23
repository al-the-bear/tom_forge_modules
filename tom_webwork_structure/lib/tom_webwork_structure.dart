/// W3 of the Webwork modules: **the structural operations over documents of
/// sections** — the operations that change a document's structure across
/// sections and documents.
///
/// - D5 §1–§2: extracting a selection into an embedded section
///   ([webworkExtractSelection], the type matrix [webworkExtractionTargets],
///   [webworkExtractToEmbedded]), promoting todo items into a section of their
///   own ([webworkPromoteTodoItems]), and inlining an embedded section back
///   ([webworkInlineEmbedded]), with the D11 annotations following both
///   ([webworkFollowExtraction], [webworkFollowInline]).
/// - D5 §3: inserting a section reference ([webworkInsertReference]) with its
///   cycle and backend checks.
/// - D5 §4: integrating external references on save
///   ([webworkIntegrateReferences]).
/// - D27 §3: instantiating a template ([webworkInstantiateTemplate]).
/// - D1 §9, D5 §3.4: relocating and retargeting references when a document is
///   saved elsewhere ([webworkRelocateReferences],
///   [webworkRetargetReferences]).
/// - D1 S18: ingesting sections from an external source
///   ([webworkIngestGroup]).
/// - D7 §5–§6: sections in spreadsheet cells — a row or column shift carried
///   to every reader and annotation anchor ([webworkRestructureSheet],
///   [webworkRewriteForeignSheetReferences],
///   [webworkReanchorSheetAnnotations]) and the cell clipboard.
///
/// What a document is — the mutation API, undo, the merge and the per-section
/// operations, the references a body holds (`webworkOutgoingRefs`,
/// `webworkBodyRefs`, the script markers), a sheet shift as a value — is
/// `tom_webwork_core`'s (W1). W3 depends on W1, never the other way round.
///
/// The Webwork modules: W1 `tom_webwork_core` (the document model), W2
/// `tom_webwork_export` (reading and export), W3 this package, W4
/// `tom_webwork_scripts` (the script DOM and the agent document tools), W5
/// `tom_webwork_documents` (the section frame and editors).
///
/// Plain Dart: no Flutter, no `dart:io`, so every root links it, the browser
/// included.
///
/// License: BSD-3-Clause.
library;

export 'src/ops/annotation_follow.dart';
export 'src/ops/extract.dart';
export 'src/ops/extraction.dart';
export 'src/ops/ingest.dart';
export 'src/ops/inline.dart';
export 'src/ops/instantiate.dart';
export 'src/ops/integrate.dart';
export 'src/ops/promote_todo.dart';
export 'src/ops/reference.dart';
export 'src/ops/relocate.dart';
export 'src/ops/sheet_clipboard.dart';
export 'src/ops/sheet_structure.dart';
export 'src/texts/structure_text.dart';
