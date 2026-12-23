/// Resolving the text references the pure-Dart Webwork packages hand the
/// shell (the workspace guideline i18n.md § 5,
/// `app_webwork/_agent_guidelines/i18n.md` § The text reference).
///
/// A `tom_webwork_core`, `_export`, `_structure` or `_scripts` reference
/// carries its package in its key (`tom_webwork_core.undo.editContentText.
/// label`), and every root mounts each of those packages once, at the top
/// level, under its name — so one resolver reads them all, from the root
/// scope, through Tom Core's installed texts. A parameter that is itself a
/// reference, or a list of them, is resolved first.
library;

import 'package:tom_basics/diagnostics.dart' show TomDiagnosticNotice;
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart'
    show TomScope, TomTexts;
import 'package:tom_webwork_core/tom_webwork_core.dart';

/// [text] in the words of the installed texts, when it is shown.
///
/// A literal is its own text; a reference with an English fallback (the form
/// of a package not migrated yet, `ForgeText(key, english)`) shows the
/// fallback; an id is read from the root scope with its parameters, in Tom
/// Core's full text language.
String webworkResolveText(ForgeText text) {
  if (text.isLiteral) return text.fallback ?? '';
  final fallback = text.fallback;
  if (fallback != null) return text.fill(fallback, _lookup);
  return TomTexts(TomScope.defaultScope).text(
    text.key,
    params: {
      for (final entry in text.params.entries) entry.key: _value(entry.value),
    },
  );
}

/// An undo label's words: a reference resolved, a module's string as it is
/// (`WebworkUndoStack.labelText`, which Forge's history holds as a string).
String webworkResolveLabel(Object label) =>
    label is ForgeText ? webworkResolveText(label) : '$label';

/// What a notice says: a [WebworkUserFacing] notice's reference resolved,
/// any other notice's sentence as it was written.
String webworkNoticeText(TomDiagnosticNotice notice) =>
    notice is WebworkUserFacing
    ? webworkResolveText((notice as WebworkUserFacing).userMessage)
    : notice.message;

/// [notice] as a module's widget shows it: the same operation, fields and
/// level — so its log form is unchanged — with [webworkNoticeText] as its
/// sentence. For a notice handed to a module that reads `message` (the
/// storage failure dialog), at the moment it is shown.
TomDiagnosticNotice webworkShownNotice(TomDiagnosticNotice notice) =>
    notice is WebworkUserFacing
    ? TomDiagnosticNotice(
        operation: notice.operation,
        fields: notice.fields,
        level: notice.level,
        message: webworkNoticeText(notice),
      )
    : notice;

Object? _value(Object? value) => switch (value) {
  final ForgeText text => webworkResolveText(text),
  final List<Object?> list => [for (final item in list) _value(item)],
  _ => value,
};

String? _lookup(String key) => null;
