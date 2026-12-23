/// Every user-visible text of `tom_md_docspecs` is an entry of
/// `lib/resources/tom_md_docspecs_en.json`, and every entry is read (the
/// workspace guideline `i18n.md`).
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

const _scannerPhrase =
    'a phrase matched against tom_doc_specs\'s validation message to pick '
    'the quick fixes; never shown';

void main() {
  test('texts and code agree', () {
    expectTextCoverage(
      'tom_md_docspecs',
      carriers: const [
        // The package's texts below the editor's scope (a widget's
        // MdEditorTexts.forPackage, the support's and helpers' texts).
        TextIdCarrier.call(
          r'\b_?texts\.(text|word)',
          includesKey: true,
          paramsArgument: 'params',
        ),
        // Count texts: one entry per plural form.
        TextIdCarrier.call(
          r'\b_?texts\.count',
          paramsArgument: 'params',
          implicitParams: {'count'},
        ),
        // Messages of the pure-Dart helpers, resolved where they are shown.
        TextIdCarrier.call(
          r'\bForgeText\.id',
          includesKey: true,
          paramsArgument: 'params',
        ),
      ],
      // Logs and error contexts: never shown to a user.
      nonUserCalls: const [
        r'^MdEditorDebug\.logger\.',
        r'logger\.(info|debug|error|warn|warning|trace)$',
        r'^debugPrint$',
        r'^ErrorDescription$',
      ],
      allowedLiterals: const [
        AllowedLiteral(
          file: 'lib/src/widgets/md_quick_fix_menu.dart',
          text: 'missing required',
          reason: _scannerPhrase,
        ),
        AllowedLiteral(
          file: 'lib/src/widgets/md_quick_fix_menu.dart',
          text: 'not found',
          reason: _scannerPhrase,
        ),
        AllowedLiteral(
          file: 'lib/src/widgets/md_quick_fix_menu.dart',
          text: 'too many',
          reason: _scannerPhrase,
        ),
        AllowedLiteral(
          file: 'lib/src/widgets/md_quick_fix_menu.dart',
          text: 'too short',
          reason: _scannerPhrase,
        ),
        AllowedLiteral(
          file: 'lib/src/widgets/md_quick_fix_menu.dart',
          text: 'not allowed',
          reason: _scannerPhrase,
        ),
      ],
    );
  });
}
