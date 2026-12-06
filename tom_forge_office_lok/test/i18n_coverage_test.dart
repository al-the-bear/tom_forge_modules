// The package's texts and its code agree (the workspace guideline i18n.md
// section 7): every id the code names is in
// lib/resources/tom_forge_office_lok_en.json, no entry is unused, every
// element has its type suffix and keys, parameters match, and no
// user-visible literal is left in lib/.
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

/// The elevated PowerShell command line an install runs on Windows
/// (`forgeElevatedPowerShellArguments`): code for the shell, never shown
/// as a text.
const _powerShell =
    'the elevated PowerShell command line an install runs on Windows '
    '(a command, not a text)';

/// LibreOffice's applications, named in the native choice's title.
const _application =
    'the name of a LibreOffice application (a product name, the same in '
    'every language)';

void main() {
  test('texts and code agree', () {
    expectTextCoverage(
      'tom_forge_office_lok',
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
        // What failed, for the developers' report; never shown to the user.
        r'^forgeOfficeReport$',
      ],
      allowedLiterals: const [
        AllowedLiteral(
          file: 'lib/src/forge_office_kind.dart',
          text: 'Writer',
          reason: _application,
        ),
        AllowedLiteral(
          file: 'lib/src/forge_office_kind.dart',
          text: 'Calc',
          reason: _application,
        ),
        AllowedLiteral(
          file: 'lib/src/forge_office_kind.dart',
          text: 'Impress',
          reason: _application,
        ),
        AllowedLiteral(
          file: 'lib/src/libreoffice_installer.dart',
          text: r'*> {}; exit $LASTEXITCODE',
          reason: _powerShell,
        ),
        AllowedLiteral(
          file: 'lib/src/libreoffice_installer.dart',
          text: r'$p = Start-Process -FilePath powershell.exe -ArgumentList ',
          reason: _powerShell,
        ),
        AllowedLiteral(
          file: 'lib/src/libreoffice_installer.dart',
          text: "'-NoProfile -ExecutionPolicy Bypass -EncodedCommand {}' ",
          reason: _powerShell,
        ),
        AllowedLiteral(
          file: 'lib/src/libreoffice_installer.dart',
          text: r'-Verb RunAs -Wait -PassThru; exit $p.ExitCode',
          reason: _powerShell,
        ),
        AllowedLiteral(
          file: 'lib/src/libreoffice_installer.dart',
          text: 'Path',
          reason:
              'the name of the environment variable Windows writes PATH '
              'as (a key, not a text)',
        ),
      ],
    );
  });
}
