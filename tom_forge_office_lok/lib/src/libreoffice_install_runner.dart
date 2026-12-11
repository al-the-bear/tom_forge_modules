import 'package:tom_forge_kit/tom_forge_kit.dart' show ForgeTextScope;
import 'package:tom_tool_installer/io.dart';

import 'forge_office_trail.dart';

/// LibreOffice's route runner in Forge: `tom_tool_installer`'s
/// [TomRouteInstaller] for [TomLibreOfficeTool.standard], its messages read
/// in the package's texts ([forgeInstallMessages]), its steps in the office
/// trail and its errors reported as the adapter's. Each parameter defaults
/// to the desktop's (see [TomRouteInstaller]); tests give fakes
/// (`tom_forge_office_lok_testing`).
TomRouteInstaller forgeLibreOfficeInstaller({
  TomInstallProcessStarter? startProcess,
  TomInstallHttp? http,
  Map<String, String>? environment,
  TomToolPlatform? platform,
  bool Function(String path)? executableExists,
  ForgeTextScope? textScope,
}) => TomRouteInstaller(
  startProcess: startProcess,
  http: http,
  environment: environment,
  platform: platform,
  executableExists: executableExists,
  installable: TomLibreOfficeTool.standard,
  messages: forgeInstallMessages(textScope ?? ForgeTextScope()),
  onTrail: forgeOfficeTrail,
  onError: forgeOfficeReport,
);

/// A run's messages read under [textScope] (the package's `install.`
/// section); an id the package has no text for reads in English.
TomInstallMessages forgeInstallMessages(ForgeTextScope textScope) =>
    (id, params) => switch (id) {
      'byHandMessage' => textScope.text('install.byHandMessage.text'),
      'stoppedMessage' => textScope.text('install.stoppedMessage.text'),
      'commandFailedMessage' => textScope.text(
        'install.commandFailedMessage.text',
        params: {'command': params['command'], 'code': params['code']},
      ),
      'logUnreadableMessage' => textScope.text(
        'install.logUnreadableMessage.text',
        params: {'path': params['path'], 'error': params['error']},
      ),
      'noDownloadMessage' => textScope.text('install.noDownloadMessage.text'),
      'downloadingMessage' => textScope.text(
        'install.downloadingMessage.text',
        params: {'url': params['url']},
      ),
      'progressMessage' => textScope.text(
        'install.progressMessage.text',
        params: {
          'percent': params['percent'],
          'megabytes': params['megabytes'],
        },
      ),
      'checkingHashMessage' => textScope.text(
        'install.checkingHashMessage.text',
        params: {'url': params['url']},
      ),
      'hashUnreadableMessage' => textScope.text(
        'install.hashUnreadableMessage.text',
      ),
      'hashMismatchMessage' => textScope.text(
        'install.hashMismatchMessage.text',
        params: {'published': params['published'], 'actual': params['actual']},
      ),
      'hashMatchesMessage' => textScope.text(
        'install.hashMatchesMessage.text',
        params: {'actual': params['actual']},
      ),
      'unpackFailedMessage' => textScope.text(
        'install.unpackFailedMessage.text',
      ),
      'noPackagesMessage' => textScope.text(
        'install.noPackagesMessage.text',
        params: {'glob': params['glob']},
      ),
      'packagesMessage' => textScope.text(
        'install.packagesMessage.text',
        params: {'count': params['count']},
      ),
      _ => englishInstallMessage(id, params),
    };
