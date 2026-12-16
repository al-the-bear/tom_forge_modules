/// Tom Forge Shell — Forge's panel shell: its interfaces, components,
/// services and widgets, without the terminal, the code editors or the
/// platform keychain.
///
/// Those come as packages of their own (`tom_forge_terminal`, the editor
/// adapters `tom_forge_md_editor`, `tom_forge_dart_editor` and
/// `tom_forge_yaml_editor`, `tom_forge_platform_secrets`) and plug into the
/// shell through [ForgeShellComponents]; `package:tom_forge_ui` is all of
/// them together, with `useForgeDesktopComponents()` registering them.
library;

// ── The kit ──
// The layout-free part of Forge — components, editors, modules, actions,
// shortcuts, the kit API, the editor host port and the default services —
// is package:tom_forge_kit. Re-exported for one release so the shell's
// consumers keep compiling; new code imports the kit itself.
export 'package:tom_forge_kit/tom_forge_kit.dart';
// The store the shell keeps its preferences in by default
// (ForgePreferencesService): shared_preferences, outside the kit so a
// kit-only application carries no preferences plugin.
export 'package:tom_forge_kit_preferences/tom_forge_kit_preferences.dart';

// ── Components the shell is assembled from ──
export 'src/text/forge_shell_scope.dart';
export 'src/shell/forge_shell_components.dart';
export 'src/shell/forge_tab_editor_host.dart';

// ── Actions ──
export 'src/actions/status_bar_item.dart';

// ── Adapters ──
export 'src/adapters/tom_forge_shell_module.dart';

// ── Components ──
export 'src/components/forge_editor_choice.dart';

// ── Configuration ──
// The shell's own options (Shell, Terminal) as a configuration description,
// its storage bindings and the module contributing it.
export 'src/configuration/forge_files_tools_configuration.dart';
export 'src/configuration/forge_shell_configuration.dart';
export 'src/configuration/forge_shell_setting_bindings.dart';
export 'src/configuration/forge_shortcut_configuration.dart';

// ── Model ──
export 'src/model/forge_application.dart';
export 'src/model/forge_config.dart';

// ── Module ──
export 'src/module/forge_config_panel.dart';
export 'src/module/forge_module.dart';

// ── Shell ──
export 'src/shell/forge_contributed_panels.dart';
export 'src/shell/forge_layout_controller.dart';
export 'src/shell/forge_module_registry.dart';
export 'src/shell/forge_shell_api.dart';
export 'src/shell/forge_status_bar_controller.dart';
export 'src/shell/forge_system_state.dart';

// ── Services ──
export 'src/services/forge_environment.dart';
export 'src/services/forge_preferences_service.dart';
export 'src/services/forge_secret_storage.dart';
export 'src/services/forge_terminal_manager.dart';
export 'src/services/forge_virtual_document_manager.dart';

// The test doubles (ForgeTestDocument, ForgeTestTextEditor, ForgeTestModule,
// ForgeTestWorkspace) and the undo conformance harness are in
// package:tom_forge_ui_testing, a dev dependency of the suites using them.

// ── Defaults ──
export 'src/defaults/default_layout_controller.dart';
export 'src/defaults/default_module_registry.dart';
export 'src/defaults/default_navigation_history.dart';
export 'src/defaults/default_shell_api.dart';
export 'src/defaults/forge_shell_editor_picker.dart';
export 'src/defaults/default_status_bar_controller.dart';
export 'src/defaults/default_system_state.dart';
export 'src/defaults/shell_autosave_controller.dart';
export 'src/defaults/stub_services.dart';

// ── Widgets ──
export 'src/widgets/forge_chord_overlay.dart';
export 'src/widgets/forge_configuration_panel.dart';
export 'src/widgets/forge_drag_data.dart';
export 'src/widgets/forge_drop_zone_overlay.dart';
export 'src/widgets/forge_editor_tab_bar.dart';
export 'src/widgets/forge_menu_bar.dart';
export 'src/widgets/forge_open_with_dialog.dart';
export 'src/widgets/forge_panel_widget.dart';
export 'src/widgets/forge_shell_scaffold.dart';
export 'src/widgets/forge_shortcut_menu_popup.dart';
export 'src/widgets/forge_status_bar_widget.dart';

// ── Theme ──
export 'package:tom_forge_shared_ui/tom_forge_shared_ui.dart';
