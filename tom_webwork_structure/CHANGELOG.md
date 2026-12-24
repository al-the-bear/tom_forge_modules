# Changelog

## 0.1.0

- Takes `tom_todo_model ^8.0.0` again: the transitional `'>=7.9.0 <9.0.0'` is gone now that `tom_d4rt_dcli` 2.11.0 takes 8 (webwork todomodel8).
- Texts as references (webwork 05d_woneb3): every refusal carries a `WebworkStructureText` reason and implements `WebworkUserFacing`; the annotation-follow notice is a `WebworkDiagnosticNotice`; undo labels are references. Coverage tests added.

- Format 2.0 (webwork 05a_woneb1): extraction, inlining, promotion and
  templates move a list's items as inline light items in its `children`; a
  template's light items get fresh ids with their holder.
- W3 of the Webwork modules, out of `tom_webwork_core`: extraction and
  inlining with the annotations that follow them, todo promotion, section
  references, integration on save, template instantiation, reference
  relocation, ingestion, and sections in cells (row and column shifts carried
  to readers and anchors, the cell clipboard) (webwork 04d_woneb3). Licensed
  under the BSD 3-Clause License.
