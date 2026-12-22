// The package's texts and its code agree (the workspace guideline i18n.md
// section 7): every id the code names is in
// lib/resources/tom_webwork_export_en.json, no entry is unused, parameters
// match, and no user-visible literal is left in lib/ but the ones below, each
// with why it is not translated. The HTML and CSS the emitters write through
// `write`/`writeln` are markup, not text, and the check skips those calls.
import 'package:test/test.dart';
import 'package:tom_webwork_testkit/text_coverage.dart';

const _html = 'HTML and CSS the emitters write: markup, not text';
const _toString = "a type's toString, a developer's form";
const _productName =
    'the product name, the same in every language (the title of a document '
    'that has none)';

void main() {
  test('texts and code agree', () {
    expectWebworkTextCoverage(
      'tom_webwork_export',
      nonUserCalls: [r'(^|\.)writeln?$'],
      allowedLiterals: const [
        AllowedLiteral(
          file: 'lib/src/ai/context_assembler.dart',
          text: r'WebworkAiPasswordContextError: password section {} rendered ',
          reason: _toString,
        ),
        AllowedLiteral(
          file: 'lib/src/ai/context_assembler.dart',
          text:
              r'{} lines of AI context; a password section contributes its title ',
          reason: _toString,
        ),
        AllowedLiteral(
          file: 'lib/src/ai/context_assembler.dart',
          text: r'and nothing else (D13 §4 rule 1).',
          reason: _toString,
        ),
        AllowedLiteral(
          file: 'lib/src/serialize/html_document_emitter.dart',
          text: r'Webwork',
          reason: _productName,
        ),
        AllowedLiteral(
          file: 'lib/src/serialize/html_document_emitter.dart',
          text:
              '\n'
              r''':root { color-scheme: light; }
body {
  font-family: Georgia, 'Times New Roman', serif;
  font-size: 11pt; line-height: 1.45; color: #111; background: #fff;
  margin: 0 auto; padding: 1.5rem; max-width: 46rem;
}
h1, h2, h3, h4, h5, h6 { font-family: Helvetica, Arial, sans-serif; line-height: 1.2; }
pre { background: #f5f5f5; padding: .6em .8em; overflow-x: auto; }
pre, code { font-family: 'SFMono-Regular', Menlo, Consolas, monospace; font-size: .9em; }
table { border-collapse: collapse; width: 100%; }
th, td { border: 1px solid #bbb; padding: .3em .5em; text-align: left; vertical-align: top; }
thead th { background: #eee; }
blockquote { border-left: 3px solid #ccc; margin-left: 0; padding-left: .8em; color: #444; }
ul, ol { padding-left: 1.4em; }
li input[type=checkbox] { margin-right: .4em; }
img { max-width: 100%; }
.webwork-embed { border-left: 2px solid #e0e0e0; padding-left: .8em; }
.webwork-marker { color: #8a6d00; font-style: italic; }
.webwork-running-head, .webwork-running-foot {
  font-family: Helvetica, Arial, sans-serif; font-size: 9pt; color: #555;
  border-bottom: 1px solid #ddd; padding-bottom: .4em; margin-bottom: 1.2em;
  display: flex; gap: 1em; justify-content: space-between;
}
.webwork-running-foot { border-bottom: 0; border-top: 1px solid #ddd; padding: .4em 0 0; margin: 1.6em 0 0; }
.webwork-page-break { break-before: page; page-break-before: always; height: 0; }
@media print {
  body { padding: 0; max-width: none; }
  .webwork-break-before { break-before: page; page-break-before: always; }
  .webwork-running-head, .webwork-running-foot { position: fixed; left: 0; right: 0; }
  .webwork-running-head { top: 0; }
  .webwork-running-foot { bottom: 0; }
}
@page {
  margin: 18mm 16mm;
{}
}
''',
          reason: _html,
        ),
        AllowedLiteral(
          file: 'lib/src/serialize/html_emitter.dart',
          text: r'<input type="checkbox" disabled',
          reason: _html,
        ),
        AllowedLiteral(
          file: 'lib/src/serialize/html_emitter.dart',
          text: r'<span style="{}">{}</span>',
          reason: _html,
        ),
        AllowedLiteral(
          file: 'lib/src/serialize/slide_list.dart',
          text: r'<section class="webwork-slide"',
          reason: _html,
        ),
      ],
    );
  });
}
