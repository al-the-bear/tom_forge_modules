# Tom Markdown DocSpecs

DocSpecs schemas for the Markdown editor (`tom_md_editor`), through
`tom_doc_specs` and `tom_doc_scanner`: validation as you type, typed sections
with their templates, id prefixes and patterns, tags and required fields,
schema-aware insert menus and drag and drop, quick fixes, scaffolding of
required sections, for-each sync with a registry, forms for form-type
sections, and the schema panels (for-each banner, info panel, validation
prompts, character counter).

```dart
import 'package:tom_md_docspecs/tom_md_docspecs.dart';

controller.setSchema(schema); // a DocSpecSchema
controller.schema;            // the schema attached, or null
await controller.scaffoldMissingSections();
```

`setSchema` attaches `MdDocSpecsSupport`, the package's implementation of the
core's schema extension point (`MdSchemaSupport`). Importing the package
registers nothing; without a schema the editor shows plain Markdown.

## The reading notation

`MdNotationPlugin` reads the DocSpecs reading notation in the preview: fenced
divs (`::: {.provenance}` … `:::`), bracketed spans (`[text]{.aside}`) and
citation shapes (`(-> FRE-12)`, `(<- source)`). Each element is shown in the
mode its kind has in the reader's `NotationReadingModes` (from
`tom_som_dart_runtime`): a collapsed block is one line `▸ <kind> — …` that
opens on a tap, a marker a superscript `†` with the text on hover, a dimmed
span muted, a compact block smaller, a shown element without its markers.
The extent and kind of every element come from the runtime's scanner, so an
unclosed div runs to the end of the text as the validator reads it.

```dart
MdEditor(
  controller: controller,
  plugins: [
    MdNotationPlugin(
      modes: const NotationReadingModes().withShowAll(true),
    ),
  ],
);
```

## License

BSD-3-Clause — see [LICENSE](LICENSE).
