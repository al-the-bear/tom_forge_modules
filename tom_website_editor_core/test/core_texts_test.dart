// The messages the core hands to the editor read as English sentences when
// resolved under the scope the package is mounted at: the text references
// name entries of lib/resources/tom_website_editor_core_en.json with the
// parameters their sentences hold, and a count picks its plural form.
import 'package:test/test.dart';
import 'package:tom_core_kernel/tom_core_kernel.dart' show TomTexts;
import 'package:tom_resource_testing/tom_resource_testing.dart';
import 'package:tom_website_editor_core/tom_website_editor_core.dart';

String _read(WebsiteCoreText text) =>
    TomTexts().text(text.id, params: text.params);

void main() {
  test('a validation issue reads as its sentence', () {
    final result = loadWebsiteEditorConfig('''
version: 1
websites:
  - id: ef
    paths: { websiteRoot: "/a" }
    extra: 1
''');
    final texts = withPackageTexts(
      'tom_website_editor_core',
      () => [for (final issue in result.issues) _read(issue.text)],
    );
    expect(texts, contains('unknown key "extra"'));
  });

  test('a minimum item count picks its plural form', () {
    List<String> read(int minItems) {
      final issues = <ConfigIssue>[];
      ListSpec(const StringSpec(), minItems: minItems)
          .validateNode(const <Object?>[], 'websites', issues);
      return withPackageTexts(
        'tom_website_editor_core',
        () => [for (final issue in issues) _read(issue.text)],
      );
    }

    expect(read(1), ['must contain at least 1 item']);
    expect(read(2), ['must contain at least 2 items']);
  });

  test('a failed placeholder carries its sentence and a developer message', () {
    final resolver = PlaceholderResolver(
      websiteScope: const {},
      defaults: const {},
      environment: const {},
    );
    try {
      resolver.resolve('{env:TOKEN}', location: 'websites[0].cwd');
      fail('an unset variable must throw');
    } on PlaceholderException catch (e) {
      expect(
        withPackageTexts('tom_website_editor_core', () => _read(e.text)),
        'environment variable "TOKEN" is not set',
      );
      expect(e.message, contains('TOKEN'));
    }
  });
}
