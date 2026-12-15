/// Webwork's names for the annotation module: the namespace its collaboration
/// files, journals and issue markers are written under, and the scope serving
/// a document.
library;

import 'package:tom_annotations/tom_annotations.dart';

/// The names Webwork's annotations are stored under: `collaboration.webwork.*`
/// beside the documents, `.webwork/` journals, `webwork:` issue labels and
/// markers (D11 §2, §6).
const webworkCollaborationNames = TomCollaborationNames('webwork');

/// The annotation scope serving the document at [documentLocator] (D11 §4.1):
/// the folder it sits in, under [webworkCollaborationNames].
TomAnnotationScope webworkAnnotationScopeFor(String documentLocator) =>
    TomAnnotationScope.forDocument(
      documentLocator,
      names: webworkCollaborationNames,
    );
