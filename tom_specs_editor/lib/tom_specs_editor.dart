/// The TomSpecs editor as a library for other Forge apps: the spec document
/// editor over one `*.docspecs.yaml` / `*.tomspecs.yaml` file of a shell
/// ([SpecFileEditor], [isTomSpecsFile]) and the spec model it needs
/// ([loadSpecModelFromAsset], from the document editor package
/// `tom_specs_document_editor`).
library;

export 'src/document/spec_file_editor.dart';

export 'package:tom_specs_document_editor/tom_specs_document_editor.dart'
    show SpecModel, loadSpecModelFromAsset, specModelAssetKey;
