// Section references: tom_website_editor_specification.md

// The per-website `content:` block (`tom_website_editor_specification.md` §6a): loader parsing + schema/validator
// agreement (single source of truth). A website omits `content:` to disable
// the content browser; when present, `dir` is the only required key.
import 'package:tom_website_editor_core/tom_website_editor_core.dart';
import 'package:test/test.dart';

/// A minimal valid config with a [content] block injected verbatim.
String _withContent(String contentBlock) => '''
version: 1
websites:
  - id: ef
    paths:
      websiteRoot: "/code/ef/website"
$contentBlock
''';

void main() {
  group('content block — loader', () {
    test('TWEC-CONT-01: parses every key', () {
      final result = loadWebsiteEditorConfig(_withContent('''
    content:
      dir: "{websiteRoot}/content"
      components: "components/*.yaml"
      site: "site.yaml"
      pages: "pages/*.md"
      editableFields: [tagline, summary, enables]
      manualPin: "# @manual"
'''));
      expect(result.isValid, isTrue, reason: result.issues.toString());
      final content = result.config!.websites.single.content!;
      expect(content.dir, '{websiteRoot}/content');
      expect(content.components, 'components/*.yaml');
      expect(content.site, 'site.yaml');
      expect(content.pages, 'pages/*.md');
      expect(content.editableFields, ['tagline', 'summary', 'enables']);
      expect(content.manualPin, '# @manual');
    });

    test('TWEC-CONT-02: omitted keys fall back to the conventional defaults',
        () {
      final result = loadWebsiteEditorConfig(_withContent('''
    content:
      dir: "{websiteRoot}/content"
'''));
      expect(result.isValid, isTrue, reason: result.issues.toString());
      final content = result.config!.websites.single.content!;
      expect(content.dir, '{websiteRoot}/content');
      expect(content.components, kDefaultContentComponents);
      expect(content.site, kDefaultContentSite);
      expect(content.pages, kDefaultContentPages);
      expect(content.editableFields, kDefaultEditableFields);
      expect(content.manualPin, kDefaultManualPin);
    });

    test('TWEC-CONT-03: a website without a content block opts out (null)', () {
      final result = loadWebsiteEditorConfig(_withContent(''));
      expect(result.isValid, isTrue, reason: result.issues.toString());
      expect(result.config!.websites.single.content, isNull);
    });

    test('TWEC-CONT-07: parses the copy/areas globs (live §7.4/§7.5 shape)', () {
      // The live enterprise_flutter_web config adds editorial `copy` (§7.4)
      // and auto-discovered `areas` (§7.5) globs alongside components/pages.
      final result = loadWebsiteEditorConfig(_withContent('''
    content:
      dir: "{websiteRoot}/content"
      components: "components/*.yaml"
      copy: "copy/*.md"
      areas: "areas/*.md"
      site: "site.yaml"
      pages: "pages/*.md"
      editableFields: [tagline, summary, enables]
      manualPin: "# @manual"
'''));
      expect(result.isValid, isTrue, reason: result.issues.toString());
      final content = result.config!.websites.single.content!;
      expect(content.copy, 'copy/*.md');
      expect(content.areas, 'areas/*.md');
    });

    test('TWEC-CONT-08: copy/areas fall back to the conventional defaults', () {
      final result = loadWebsiteEditorConfig(_withContent('''
    content:
      dir: "{websiteRoot}/content"
'''));
      expect(result.isValid, isTrue, reason: result.issues.toString());
      final content = result.config!.websites.single.content!;
      expect(content.copy, kDefaultContentCopy);
      expect(content.areas, kDefaultContentAreas);
    });
  });

  group('content block — validator/schema agreement', () {
    test('TWEC-CONT-04: missing required dir — validator + schema agree', () {
      const yaml = '''
version: 1
websites:
  - id: ef
    paths:
      websiteRoot: "/code/ef/website"
    content:
      site: "site.yaml"
''';
      final result = loadWebsiteEditorConfig(yaml);
      expect(result.isValid, isFalse);
      expect(
          result.issues.any((i) =>
              i.path.endsWith('content.dir') &&
              i.text ==
                  const WebsiteCoreText('config.missingKeyMessage.text',
                      params: {'key': 'dir'})),
          isTrue,
          reason: result.issues.toString());

      // The JSON Schema requires `dir` on the content object too.
      final contentSchema = (((websiteEditorJsonSchema()['properties']
              as Map)['websites'] as Map)['items'] as Map)['properties']
          as Map;
      final content = contentSchema['content'] as Map;
      expect(content['required'], contains('dir'));
    });

    test('TWEC-CONT-05: wrong type for editableFields — rejected', () {
      final result = loadWebsiteEditorConfig(_withContent('''
    content:
      dir: "{websiteRoot}/content"
      editableFields: "tagline"
'''));
      expect(result.isValid, isFalse);
      expect(
          result.issues.any((i) => i.path.contains('editableFields')), isTrue,
          reason: result.issues.toString());
    });

    test('TWEC-CONT-06: unknown key inside content is rejected (typo guard)',
        () {
      final result = loadWebsiteEditorConfig(_withContent('''
    content:
      dir: "{websiteRoot}/content"
      componnts: "components/*.yaml"
'''));
      expect(result.isValid, isFalse);
      expect(
          result.issues.any((i) =>
              i.text ==
              const WebsiteCoreText('config.unknownKeyMessage.text',
                  params: {'key': 'componnts'})),
          isTrue,
          reason: result.issues.toString());
    });
  });
}
