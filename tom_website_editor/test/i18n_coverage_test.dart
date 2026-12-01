// The package's texts and its code agree (the workspace guideline i18n.md
// section 7): every id the code names is in
// lib/resources/tom_website_editor_en.json, no entry is unused, every
// element has its type suffix and keys, parameters match, and no
// user-visible literal is left in lib/. Process output shown in the log is
// runtime content and stays as it comes.
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

void main() {
  test('texts and code agree', () {
    expectTextCoverage(
      'tom_website_editor',
      carriers: const [
        TextIdCarrier.call(
          r'\bForgeText\.id',
          includesKey: true,
          paramsArgument: 'params',
        ),
        TextIdCarrier.call(
          r'[tT]extScope\.text',
          includesKey: true,
          paramsArgument: 'params',
        ),
      ],
      nonUserCalls: const [
        r'^ForgeText\.literal$',
        // A programming error of the caller, never shown to the user.
        r'^ArgumentError\.value$',
      ],
      allowedLiterals: const [
        AllowedLiteral(
          file: 'lib/src/website_process_runner.dart',
          text: r'use POSIX qw(setsid); setsid() or die "setsid: $!"; ',
          reason: 'a perl script the process runner executes',
        ),
        AllowedLiteral(
          file: 'lib/src/website_process_runner.dart',
          text: r'exec(@ARGV) or die "exec: $!";',
          reason: 'a perl script the process runner executes',
        ),
        AllowedLiteral(
          file: 'lib/src/structure/website_structure_controller.dart',
          text: 'Home',
          reason:
              "the heading written into a new home.md: the website's own "
              'content, in its language, not the editor\'s',
        ),
        AllowedLiteral(
          file: 'lib/src/structure/website_structure_controller.dart',
          text: 'News',
          reason:
              "the heading written into a new news.md: the website's own "
              'content, in its language, not the editor\'s',
        ),
      ],
    );
  });
}
