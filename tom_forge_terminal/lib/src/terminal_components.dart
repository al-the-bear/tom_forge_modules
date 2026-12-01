import 'package:tom_file_system/io.dart' show TomLocalFileSystem;
import 'package:tom_forge_kit/tom_forge_kit.dart' show ForgeTextScope;
import 'package:tom_forge_shell/tom_forge_shell.dart' show ForgeShellComponents;

import 'default_terminal_manager.dart';
import 'forge_terminal_view.dart';
import 'pty_terminal.dart';

/// The terminal as [ForgeShellComponents]: PTY-backed terminals
/// ([PtyTerminalManager]) for a shell over a folder on disk, process-backed
/// ones ([DefaultTerminalManager]) otherwise, each shown in a
/// [SingleTerminalView].
///
/// Each call makes new components in the current scope, where the
/// terminals' names, their output-channel lines and the views' actions are
/// read and the actions graded: an application calls it in the scope it
/// mounts this package under (by default the package name,
/// `tom_forge_terminal`).
ForgeShellComponents forgeTerminalComponents() {
  final textScope = ForgeTextScope();
  return ForgeShellComponents(
    terminalManager: (fileSystem) => fileSystem is TomLocalFileSystem
        ? PtyTerminalManager(textScope: textScope)
        : DefaultTerminalManager(textScope: textScope),
    terminalView: (terminal) =>
        SingleTerminalView(terminal: terminal, textScope: textScope),
  );
}
