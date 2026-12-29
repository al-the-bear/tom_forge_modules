# Changelog

## 0.1.0

- Single-section Webwork documents in Forge (webwork 07_woneb25): `ForgeSectionDocumentsModule`, which claims a `.webwork` folder, `.webwork.zip` or `.webwork.kdbx` file holding one section, asks a KDBX document's key (kept for the session), and opens it through the editor picker as content of its body type; `ForgeSectionKind`, `ForgeSectionEditorRequest` and `ForgeSectionDocument` (read, `save` into the same container).
