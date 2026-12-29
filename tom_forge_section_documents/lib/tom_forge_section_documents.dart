/// Single-section Webwork documents in Forge: a `.webwork` folder, a
/// `.webwork.zip` or a `.webwork.kdbx` file whose root holds one section,
/// opened by [ForgeSectionDocumentsModule] in the editor of the section's
/// kind ([ForgeSectionKind]) and saved back into the same container
/// ([ForgeSectionDocument]). The format is `tom_document_format`'s; the
/// kinds are the adapters' (the sheet, contacts and board editors).
library;

export 'src/section_document.dart';
export 'src/section_documents_module.dart';
export 'src/section_kind.dart';
