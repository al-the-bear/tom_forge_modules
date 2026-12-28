/// Forge's LibreOfficeKit office adapter: [ForgeOfficeLokModule], a kit
/// module that opens office files in [ForgeOfficeEditor] (LibreOfficeKit,
/// `office.lok`, the default) over [ForgeOfficeHost], offers it under Open
/// With and contributes [ForgeLibreOfficeTool], LibreOffice's row in External
/// Tools. The missing-LibreOffice panel and the row show LibreOffice's install
/// help while it is missing, too old or unusable, and
/// [forgeLibreOfficeInstaller] (tom_tool_installer's `TomRouteInstaller`)
/// runs the route the user confirms. Another route
/// (ZetaOffice) joins it as a [ForgeOfficeAlternativeRoute]. Desktop only (a
/// helper process). No webview, no shell.
library;

export 'src/forge_office_editor.dart';
export 'src/forge_office_host.dart';
export 'src/forge_office_kind.dart';
export 'src/forge_office_trail.dart' show kForgeOfficeDebug;
export 'src/libreoffice_install_runner.dart';
export 'src/libreoffice_tool.dart';
export 'src/office_lok_module.dart';
export 'src/office_password_hosts.dart';
// What the module's `detect` answers, for a host or test giving its own.
export 'package:tom_office_editor/tom_office_editor.dart'
    show LibreOfficeInstallation, LibreOfficeState;
// What a host hands the module's `passwords`: the application's passwords of
// protected files, and where it can remember one (webwork 07_woneb17).
export 'package:tom_office_editor/tom_office_editor.dart'
    show TomOfficePasswords, TomOfficePasswordKeeper, TomOfficePasswordPlace;
