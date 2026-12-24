/// This package's text references resolved in a test, as a root resolves
/// them: `lib/resources/tom_webwork_core_en.json` mounted under the package
/// name, read from the root scope. The testkit's `webwork_texts.dart` does
/// the same for the other Webwork packages; this package's test graph cannot
/// take the testkit (see webwork_coverage_process.dart), so it reads Tom
/// Core's texts directly. The calendar model's file is mounted beside it:
/// the appointment's print paragraph and the iCalendar warnings are its
/// sentences (webwork 05d_woneb17).
library;

import 'dart:convert';
import 'dart:io';

import 'package:tom_core_kernel_base/tom_core_kernel_base.dart'
    show TomScope, TomTextResourceProvider, TomTexts;
import 'package:tom_basics/diagnostics.dart' show TomDiagnosticNotice;
import 'package:tom_webwork_core/tom_webwork_core.dart'
    show ForgeText, WebworkUserFacing;

bool _installed = false;

/// Installs this package's English texts and the calendar model's, each
/// under its package name at the root (once per test run).
void installCoreTexts() {
  if (_installed) return;
  TomTextResourceProvider.setAppResourceProvider(
    TomTextResourceProvider.from({
      ..._json('lib/resources/tom_webwork_core_en.json'),
      ..._json(
        _packageFile(
          'tom_calendar_model',
          'lib/resources/tom_calendar_model_en.json',
        ),
      ),
    }),
  );
  _installed = true;
}

Map<String, dynamic> _json(String path) =>
    jsonDecode(File(path).readAsStringSync()) as Map<String, dynamic>;

/// [relative] inside [package], where this package's configuration resolves
/// it.
String _packageFile(String package, String relative) {
  final config =
      _json('.dart_tool/package_config.json')['packages'] as List<dynamic>;
  final entry = config.cast<Map<String, dynamic>>().firstWhere(
    (e) => e['name'] == package,
  );
  final root = Uri.parse(entry['rootUri'] as String);
  final dir = root.isAbsolute
      ? root.toFilePath()
      : Uri.directory(
          '${Directory.current.path}/.dart_tool/',
        ).resolveUri(root).toFilePath();
  return '$dir${dir.endsWith('/') ? '' : '/'}$relative';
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
