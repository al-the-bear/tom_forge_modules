import 'package:tom_forge_kit/tom_forge_kit.dart' show forgeInScope;
import 'package:tom_specs_document_editor/tom_specs_document_editor.dart'
    show SpecDocumentTexts;

/// The scope the application mounts `tom_specs_document_editor`'s texts and
/// authorization declarations under (`buildkit.yaml`, `tom-resources`).
const String kSpecDocumentEditorScope = 'tom_specs_document_editor';

/// The document editor's texts and grades, made in the scope the application
/// mounts the package under: given to every document controller and to the
/// structure browser's review controls.
SpecDocumentTexts specDocumentEditorTexts() =>
    forgeInScope(kSpecDocumentEditorScope, SpecDocumentTexts.new);
