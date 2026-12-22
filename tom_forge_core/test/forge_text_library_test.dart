/// ForgeText.library: a widget library's or a pure-Dart core's text, whose
/// key carries its package and which is read at the root wherever it is
/// shown (the workspace guideline i18n.md section 4.5).
library;

import 'package:test/test.dart';
import 'package:tom_forge_core/tom_forge_core.dart';

void main() {
  test(
    'FTL-1: the key carries the package; no English; marked as a library',
    () {
      const text = ForgeText.library('tom_forge_core', 'a.bText.label');
      expect(text.key, 'tom_forge_core.a.bText.label');
      expect(text.fallback, isNull);
      expect(text.isLibrary, isTrue);
      expect(text.isLiteral, isFalse);
      expect(const ForgeText.id('a.bText.label').isLibrary, isFalse);
      expect(const ForgeText('k', 'K').isLibrary, isFalse);
    },
  );

  test('FTL-2: a package type names the package once', () {
    const text = ForgeCoreText('configuration.validation.requiredMessage.text');
    expect(
      text.key,
      'tom_forge_core.configuration.validation.requiredMessage.text',
    );
    expect(text.isLibrary, isTrue);
  });

  test('FTL-3: parameters keep the library mark; equality sees it', () {
    const text = ForgeText.library('p', 'xText.label');
    final withParams = text.withParams({'n': 1});
    expect(withParams.isLibrary, isTrue);
    expect(withParams.params, {'n': 1});
    expect(text, isNot(const ForgeText.id('p.xText.label')));
    expect(text, const ForgeText.library('p', 'xText.label'));
  });
}
