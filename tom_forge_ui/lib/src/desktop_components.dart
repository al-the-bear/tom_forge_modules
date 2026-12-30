import 'package:flutter/widgets.dart' show GlobalKey, NavigatorState;
import 'package:tom_forge_board_editor/tom_forge_board_editor.dart';
import 'package:tom_forge_command_palette/tom_forge_command_palette.dart';
import 'package:tom_forge_contacts_editor/tom_forge_contacts_editor.dart';
import 'package:tom_forge_dart_editor/tom_forge_dart_editor.dart';
import 'package:tom_forge_desktop_host/tom_forge_desktop_host.dart';
import 'package:tom_forge_file_explorer/tom_forge_file_explorer.dart';
import 'package:tom_forge_md_editor/tom_forge_md_editor.dart';
import 'package:tom_forge_outline_view/tom_forge_outline_view.dart';
import 'package:tom_forge_output_view/tom_forge_output_view.dart';
import 'package:tom_forge_platform_secrets/tom_forge_platform_secrets.dart';
import 'package:tom_forge_problems_view/tom_forge_problems_view.dart';
import 'package:tom_forge_quick_open/tom_forge_quick_open.dart';
import 'package:tom_forge_revision_view/tom_forge_revision_view.dart';
import 'package:tom_forge_search_view/tom_forge_search_view.dart';
import 'package:tom_forge_section_documents/tom_forge_section_documents.dart';
import 'package:tom_forge_sheet_editor/tom_forge_sheet_editor.dart';
import 'package:tom_forge_shell/tom_forge_shell.dart';
import 'package:tom_forge_terminal/tom_forge_terminal.dart';
import 'package:tom_forge_yaml_editor/tom_forge_yaml_editor.dart';

/// Forge on the desktop: the terminal, the Markdown, Dart, YAML, sheet
/// (`.csv`) and contacts (`.vcf`) editor types of the editor adapters, the platform keychain and the desktop host
/// (file dialogs, shells, folders) together, as [ForgeShellComponents]. Each
/// editor type is made in the scope of its package's name, which Tom Forge
/// mounts the package's texts and authorization declarations under.
final ForgeShellComponents forgeDesktopComponents =
    forgeInScope('tom_forge_terminal', forgeTerminalComponents)
        .mergedWith(
          ForgeShellComponents(
            editorTypes: [
              forgeInScope('tom_forge_md_editor', forgeMarkdownEditorType),
              forgeInScope('tom_forge_dart_editor', forgeDartEditorType),
              forgeInScope('tom_forge_yaml_editor', forgeYamlEditorType),
              forgeInScope('tom_forge_sheet_editor', forgeSheetEditorType),
              forgeInScope(
                'tom_forge_contacts_editor',
                forgeContactsEditorType,
              ),
            ],
          ),
        )
        .mergedWith(forgePlatformSecretComponents)
        .mergedWith(forgeDesktopHostComponents);

/// Registers [forgeDesktopComponents]: every shell made afterwards without
/// components of its own has the terminal, the code editors and the
/// keychain. An application calls it once at start; a test package calls it
/// in its `flutter_test_config.dart`.
void useForgeDesktopComponents() =>
    ForgeShellComponents.register(forgeDesktopComponents);

/// The modules of the views, packages of their own — Explorer, Problems,
/// Search, Outline, Output, Revisions, then quick open, the command palette
/// and the terminals' placement — new for one shell: each view made at
/// activation from the shell's API and placed by its hint
/// (`forgeContributedPanelTabs`), the overlay the shell shows for quick open
/// asked of the registry (quick open over the palette), the terminal tab
/// made from the terminal module's placement (`forgeContributedTerminalTab`). The file explorer and the Search view show
/// [workspaceRootUri] (default: the shell state's workspace folder). A host
/// registers them (`DefaultShellApi.registerModule`) and lays its panels out
/// from the registry; the shell itself names none of them.
List<ForgeKitModule> forgeDesktopViewModules({Uri? workspaceRootUri}) => [
  // The views are constructed in the scopes an application mounts their
  // texts under (`explorer`, `problems`, `search`, `outline`, `output`,
  // `revisions`, `quickOpen`, `commandPalette`, as Tom Forge's buildkit.yaml
  // does).
  forgeInScope(
    'explorer',
    () => forgeFileExplorerModule(rootUri: workspaceRootUri),
  ),
  forgeInScope('problems', forgeProblemsViewModule),
  forgeInScope(
    'search',
    () => forgeSearchViewModule(workspaceRoot: workspaceRootUri?.toFilePath()),
  ),
  forgeInScope('outline', forgeOutlineViewModule),
  forgeInScope('output', forgeOutputViewModule),
  forgeInScope('revisions', forgeRevisionViewModule),
  forgeInScope('quickOpen', forgeQuickOpenModule),
  forgeInScope('commandPalette', forgeCommandPaletteModule),
  forgeInScope('tom_forge_terminal', forgeTerminalModule),
];

/// The single-section Webwork documents module (`tom_forge_section_documents`):
/// a `.webwork` folder, `.webwork.zip` or `.webwork.kdbx` whose root holds
/// one section opens in the sheet, contacts or board kind, through the
/// editor picker by its body type. Each kind is made in its own package's
/// scope (not inside the module's), the module in
/// `tom_forge_section_documents`'s; a KDBX document's key dialog is shown
/// over [navigatorKey] (the application's), unless [keyFor] answers it. A
/// host registers it before the modules of an application composed into
/// Forge, so a document of more than one section is handed on to them.
ForgeSectionDocumentsModule forgeSectionDocumentsModule({
  GlobalKey<NavigatorState>? navigatorKey,
  ForgeSectionDocumentKey? keyFor,
}) {
  final kinds = [
    forgeInScope('tom_forge_sheet_editor', forgeSheetSectionKind),
    forgeInScope('tom_forge_contacts_editor', forgeContactsSectionKind),
    forgeInScope('tom_forge_board_editor', forgeBoardSectionKind),
  ];
  return forgeInScope(
    'tom_forge_section_documents',
    () => ForgeSectionDocumentsModule(
      kinds: kinds,
      keyFor: keyFor,
      navigatorKey: navigatorKey,
    ),
  );
}
