/// This package's text references resolved in a test, as a root resolves
/// them: `lib/resources/tom_webwork_core_en.json` mounted under the package
/// name, read from the root scope. The testkit's `webwork_texts.dart` does
/// the same for the other Webwork packages; this package's test graph cannot
/// take the testkit (see webwork_coverage_process.dart), so it reads Tom
/// Core's texts through the published package `tom_build_kit` brings.
library;

import 'dart:convert';
import 'dart:io';

import 'package:tom_core_kernel_base/tom_core_kernel_base.dart'
    show TomScope, TomTextResourceProvider, TomTexts;
import 'package:tom_basics/diagnostics.dart' show TomDiagnosticNotice;
import 'package:tom_webwork_core/tom_webwork_core.dart'
    show ForgeText, WebworkUserFacing;

bool _installed = false;

/// Installs this package's English texts (once per test run).
void installCoreTexts() {
  if (_installed) return;
  TomTextResourceProvider.setAppResourceProvider(
    TomTextResourceProvider.from(
      jsonDecode(
            File('lib/resources/tom_webwork_core_en.json').readAsStringSync(),
          )
          as Map<String, dynamic>,
    ),
  );
  _installed = true;
}

/// [text] in this package's English: a reference resolved with its
/// parameters, a string as it is.
String coreText(Object? text) {
  if (text is! ForgeText) return '$text';
  installCoreTexts();
  if (text.isLiteral) return text.fallback ?? '';
  final fallback = text.fallback;
  if (fallback != null) return text.fill(fallback);
  return TomTexts(TomScope.defaultScope).text(
    text.key,
    params: {
      for (final entry in text.params.entries) entry.key: _value(entry.value),
    },
  );
}

Object? _value(Object? value) => switch (value) {
  final ForgeText text => coreText(text),
  final List<Object?> list => [for (final item in list) _value(item)],
  _ => value,
};

/// What [notice] says in this package's English: a [WebworkUserFacing]
/// notice's reference resolved, any other notice's sentence as written.
String noticeText(TomDiagnosticNotice notice) => notice is WebworkUserFacing
    ? coreText((notice as WebworkUserFacing).userMessage)
    : notice.message;
