import 'package:tom_forge_kit/tom_forge_kit.dart' show forgeInScope;
import 'package:tom_forge_office_lok/tom_forge_office_lok.dart';
import 'package:tom_tool_installer/io.dart'
    show TomInstallHttp, TomRouteInstaller, TomToolPlatform;
import 'package:tom_tool_installer/testing.dart';

// The fakes are tom_tool_installer's; this package's tests and its users
// take them from here, through the one import of this package.
export 'package:tom_tool_installer/testing.dart'
    show FakeInstallHttp, FakeInstallProcess, FakeInstallStarter;

/// An install runner for tests on [platform] (default macOS): processes
/// through [starter] (default: a [FakeInstallStarter] whose processes exit
/// 1), `PATH` `/usr/bin:/bin` and only [executables] on disk (default
/// Homebrew's `brew`), HTTP through [http]. It never runs a real install.
/// It is constructed under the package's scope, so its messages read the
/// package's texts as the module's installer does.
TomRouteInstaller forgeOfficeTestInstaller({
  FakeInstallStarter? starter,
  TomInstallHttp? http,
  TomToolPlatform platform = TomToolPlatform.macos,
  Set<String> executables = const {'/opt/homebrew/bin/brew'},
}) => forgeInScope(
  'tom_forge_office_lok',
  () => forgeLibreOfficeInstaller(
    startProcess:
        (starter ?? FakeInstallStarter(onStart: (p) => p.exit(1))).call,
    http: http ?? FakeInstallHttp(),
    environment: const {'PATH': '/usr/bin:/bin'},
    platform: platform,
    executableExists: executables.contains,
  ),
);
