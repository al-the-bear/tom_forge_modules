/// Human-readable part/entry naming: `<headline-slug>--<short-id>`.
///
/// File and entry names embed the section headline so humans can identify
/// sections by name, while references stay UUID-stable — the filename is
/// never the identity.
library;

import 'package:tom_basics/utilities.dart';

import 'ref.dart';

/// Canonical section file name inside a bundle:
/// `<headline-slug>--<short-id>.webwork.yaml` (format spec §5.2).
String webworkSectionFileName(String id, String headline) =>
    '${tomSlugify(headline)}--${webworkPartShortId(id)}.webwork.yaml';

/// The short id of §5.2: the first eight hexadecimal digits of a UUID-shaped
/// id, or of the SHA-256 of any other id's UTF-8 bytes — so a date-code id
/// still names a portable file.
String webworkPartShortId(String id) =>
    webworkIsUuid(id) ? tomShortId(id) : tomSha256OfText(id).substring(0, 8);
