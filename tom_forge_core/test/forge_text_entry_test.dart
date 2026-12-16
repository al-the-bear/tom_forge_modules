// The narrow entry point holds the text reference and reaches no dart:io, so
// a web-linkable package can take it (tom_webwork_core's default entry point).
import 'dart:io';

import 'package:test/test.dart';
import 'package:tom_forge_core/tom_forge_text.dart';

void main() {
  test('FORGETEXT-ENTRY-1: the entry point exports the reference and its '
      'resolver interface', () {
    const text = ForgeText.id('save.failedMessage.text', params: {'n': 2});
    expect(text.resolve((key) => 'Saved ${r'${n}'} of 3'), 'Saved 2 of 3');
    final ForgeTextResolver resolver = _Upper();
    expect(resolver.resolve(const ForgeText.literal('x')), 'X');
  });

  test('FORGETEXT-ENTRY-2: it imports nothing but the reference', () {
    final source = File('lib/tom_forge_text.dart').readAsStringSync();
    final directives = RegExp(
      r'''^(?:import|export)\s+'([^']+)';''',
      multiLine: true,
    ).allMatches(source).map((m) => m[1]).toList();
    expect(directives, ['src/configuration/forge_text.dart']);
    final reference = File(
      'lib/src/configuration/forge_text.dart',
    ).readAsStringSync();
    expect(reference, isNot(contains('import ')));
  });
}

class _Upper implements ForgeTextResolver {
  @override
  String resolve(ForgeText text) => text.resolve().toUpperCase();
}
