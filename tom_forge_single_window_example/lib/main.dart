import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:tom_file_system/io.dart';
import 'package:tom_forge_kit/tom_forge_kit.dart'
    show forgeInstallAuthorization, forgeInstallTextResources;
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart'
    show tomSetReaderTimeZone;

import 'src/kit_launch.dart';
import 'src/kit_yaml_tool.dart';
import 'src/kit_yaml_window.dart';

export 'src/kit_launch.dart';
export 'src/kit_yaml_tool.dart';
export 'src/kit_yaml_window.dart';
export 'src/sample_file.dart';
export 'src/single_window_host.dart';

/// The example's assembled texts (`buildkit :tom-resources`).
const String kitExampleTextResources =
    'assets/resources/tom_forge_single_window_example_en.json';

/// The example's assembled authorization file, with its policy.
const String kitExampleAuthorization =
    'assets/resources/tom_forge_single_window_example_auth.json';

/// The single-window example: the YAML file the command line names (else
/// the sample file) in a window of its own, on the kit and the shared look
/// only.
Future<void> main(List<String> arguments) async {
  WidgetsFlutterBinding.ensureInitialized();
  final launch = KitLaunch.parse(arguments)..applyTrails();
  // The texts and the grades, before the first component is made.
  await forgeInstallTextResources(kitExampleTextResources);
  // The reader's zone: a time a text formats reads in the device's zone.
  await tomSetReaderTimeZone();
  await forgeInstallAuthorization(
    kitExampleAuthorization,
    principal: launch.principal,
  );
  final file = launch.resolveFile();
  final tool = KitYamlTool.compose(
    fileSystem: TomLocalFileSystem(file.parent.path),
    sampleUri: launch.file == null ? file.uri : null,
  );
  runApp(KitYamlApp(tool: tool));
  unawaited(tool.restore().then((_) => tool.open(file.uri)));
}
