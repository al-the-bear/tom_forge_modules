/// Resolving a text reference in the words of Tom Core's installed texts.
///
/// The one resolver of a [ForgeText] for code that runs where texts are
/// installed: the shell (`tom_webwork_ui`'s `webworkResolveText` is this),
/// and a script's worker isolate, which installs the root's assembled texts
/// the host hands it with each run (`WebworkScriptPayload.texts`). Plain
/// Dart, so the worker can link it.
library;

import 'package:tom_core_kernel_base/tom_core_kernel_base.dart'
    show TomScope, TomTexts;
import 'package:tom_webwork_core/tom_webwork_core.dart';

/// [text] in the words of the installed texts.
///
/// A literal is its own text; a reference with an English fallback (the form
/// of a package not migrated yet) shows the fallback filled; an id is read
/// from the root scope with its parameters, in Tom Core's full text language.
/// A parameter that is itself a reference, or a list of them, is resolved
/// first.
///
/// Throws when no texts are installed — a bootstrap bug, which Tom Core
/// reports at the first read. A caller that may run without texts (a worker
/// given none) resolves with [webworkUnresolvedText] instead.
String webworkInstalledText(ForgeText text) {
  if (text.isLiteral) return text.fallback ?? '';
  final fallback = text.fallback;
  if (fallback != null) return text.fill(fallback, (_) => null);
  return TomTexts(TomScope.defaultScope).text(
    text.key,
    params: {
      for (final entry in text.params.entries) entry.key: _value(entry.value),
    },
  );
}

Object? _value(Object? value) => switch (value) {
  final ForgeText text => webworkInstalledText(text),
  final List<Object?> list => [for (final item in list) _value(item)],
  _ => value,
};
