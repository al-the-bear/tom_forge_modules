import 'package:material_ui/material_ui.dart';
import 'package:tom_file_system/io.dart';
import 'package:tom_forge_kit/tom_forge_kit.dart'
    show forgeInstallAuthorization, forgeInstallTextResources;
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart'
    show tomSetReaderTimeZone;

import 'src/lite_launch.dart';
import 'src/lite_shell.dart';

export 'src/lite_launch.dart';
export 'src/lite_shell.dart';
export 'src/sample_workspace.dart';

/// The light panel shell example: the workspace folder the command line
/// names (else the current directory, else the bundled sample folder) in
/// Forge's panel shell, with the file explorer and the YAML editor.
Future<void> main(List<String> arguments) async {
  WidgetsFlutterBinding.ensureInitialized();
  // The texts every component reads when it is constructed (buildkit
  // :tom-resources, from the mounts in buildkit.yaml).
  await forgeInstallTextResources(
    'assets/resources/tom_forge_lite_example_en.json',
  );
  // The reader's zone: a time a text formats reads in the device's zone.
  await tomSetReaderTimeZone();
  // The grades every component presents, from the same mounts: the
  // packages' defaults (the example ships no policy).
  await forgeInstallAuthorization(
    'assets/resources/tom_forge_lite_example_auth.json',
  );
  final launch = LiteLaunch.parse(arguments)..applyTrails();
  final root = launch.resolveWorkspace();
  final lite = LiteForgeShell.compose(
    fileSystem: TomLocalFileSystem(root),
    workspaceRoot: root,
  );
  runApp(LiteForgeApp(lite: lite));
}
