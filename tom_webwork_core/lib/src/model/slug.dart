/// Human-readable part/entry naming: `<headline-slug>--<short-id>`.
///
/// File and entry names embed the section headline so humans can identify
/// sections by name, while references stay UUID-stable — the filename is
/// never the identity.
library;

import 'package:meta/meta.dart' show visibleForTesting;
import 'package:tom_document_format/tom_document_format.dart';


/// Canonical section file name inside a bundle:
/// `<headline-slug>--<short-id>.webwork.yaml` (format spec §5.2).
String webworkSectionFileName(String id, String headline) =>
    tomDocumentPartFileName(id, headline);

/// The short id of §5.2: the first eight hexadecimal digits of a UUID-shaped
/// id, or of the SHA-256 of any other id's UTF-8 bytes — so a date-code id
/// still names a portable file.
@visibleForTesting
String webworkPartShortId(String id) => tomDocumentPartShortId(id);
