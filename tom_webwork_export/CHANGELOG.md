# Changelog

## 0.1.0

- Texts as references (webwork 05d_woneb3): the markers, warnings and notes the walk writes are `WebworkExportText` / `WebworkCoreText` references, resolved through `WebworkSerializeProfile.text` and the `text:` of every entry point (`webworkRenderPrint`, `webworkRenderClipboard`, `webworkRenderText`, `webworkRenderContext`, `webworkRenderBackendStream`, the slide list, the AI context and request), so a stream's blocks hold the reader's words (D5 §7 amendment 05d_woneb3); warnings stay references. Coverage tests added.

- Format 2.0 (webwork 05a_woneb1): the serialize visitor and the table of
  contents skip a list's inline light items, which its own projection renders,
  instead of reading them as unresolved references.
- W2 of the Webwork modules, out of `tom_webwork_core`: the D2 §5 search
  index, the D2 §6 table of contents, the D5 §7 serialize visitor with its
  entry points and emitters, the slide list, the export backends' stream, and
  the D13 §3 AI context and request built from the same walk (webwork
  04d_woneb2). Licensed under the BSD 3-Clause License.
