import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:tom_file_system/io.dart';
import 'package:tom_forge_core/tom_forge_core.dart'
    show FileHandlingResult, ForgePanelLocation;
import 'package:tom_forge_file_editors/tom_forge_file_editors.dart';
import 'package:tom_forge_office_lok/tom_forge_office_lok.dart';
import 'package:tom_forge_office_zetaoffice/tom_forge_office_zetaoffice.dart';
import 'package:tom_forge_pdf_pdfium/tom_forge_pdf_pdfium.dart';
import 'package:tom_forge_pdf_pdfjs/tom_forge_pdf_pdfjs.dart';
import 'package:tom_forge_quests/tom_forge_quests.dart';
import 'package:tom_forge_kit/tom_forge_kit.dart';
import 'package:tom_forge_shell/tom_forge_shell.dart'
    show
        DefaultLayoutController,
        DefaultModuleRegistry,
        DefaultShellApi,
        DefaultSystemState,
        ForgeApplication,
        ForgeModule,
        ForgePreferencesService,
        ForgeShellComponents,
        MiddlePanelConfig,
        forgeContributedPanelTabs,
        forgeContributedTerminalTab,
        PanelConfig,
        PanelLayout,
        PanelTabConfig,
        TomForgeShellModule;
import 'package:tom_forge_file_explorer/tom_forge_file_explorer.dart';
import 'package:tom_forge_outline_view/tom_forge_outline_view.dart';
import 'package:tom_forge_output_view/tom_forge_output_view.dart';
import 'package:tom_forge_command_palette/tom_forge_command_palette.dart';
import 'package:tom_forge_problems_view/tom_forge_problems_view.dart';
import 'package:tom_forge_quick_open/tom_forge_quick_open.dart';
import 'package:tom_forge_revision_view/tom_forge_revision_view.dart';
import 'package:tom_forge_search_view/tom_forge_search_view.dart';
import 'package:tom_forge_terminal/tom_forge_terminal.dart';
import 'package:tom_forge_dart_editor/tom_forge_dart_editor.dart';
import 'package:tom_forge_md_editor/tom_forge_md_editor.dart';
import 'package:tom_forge_yaml_editor/tom_forge_yaml_editor.dart';
import 'package:tom_forge_sheet_editor/tom_forge_sheet_editor.dart'
    show forgeSheetEditorType, forgeSheetSectionKind;
import 'package:tom_forge_contacts_editor/tom_forge_contacts_editor.dart'
    show forgeContactsEditorType, forgeContactsSectionKind;
import 'package:tom_forge_board_editor/tom_forge_board_editor.dart'
    show forgeBoardSectionKind;
import 'package:tom_forge_section_documents/tom_forge_section_documents.dart'
    show ForgeSectionDocumentKey, ForgeSectionDocumentsModule;
import 'package:tom_forge_platform_secrets/tom_forge_platform_secrets.dart';
import 'package:tom_forge_desktop_host/tom_forge_desktop_host.dart';
import 'package:tom_website_editor/tom_website_editor.dart';
import 'package:tom_highlight_js/tom_highlight_js.dart'
    show registerHighlightJsLanguages;

import 'app.dart';
import 'forge_app_module.dart';
import 'office_secrets_host.dart';

/// The asset of the Tom Forge application's assembled English texts
/// (`tom_forge_app`'s `buildkit :tom-resources`, from the mounts in its
/// `buildkit.yaml`), installed before the first widget.
const String forgeAppTextResources = 'assets/resources/tom_forge_app_en.json';

/// The asset of the Tom Forge application's assembled authorization file
/// (`tom_forge_app`'s `buildkit :tom-resources`, from the same mounts; no
/// policy), installed before the first widget.
const String forgeAppAuthorization = 'assets/resources/tom_forge_app_auth.json';

/// The scope the panel shell's module is constructed in, which
/// `buildkit.yaml` mounts the shell's texts and authorization declarations
/// under.
const String forgeShellScope = 'shell';

/// The scope the suite's own texts and authorization declarations are
/// mounted under (an application's `buildkit.yaml`), this package's name:
/// the application module ([ForgeAppModule]) is constructed in it, and the
/// tom_forge application's tab titles are read under it.
const String forgeAppScope = 'tom_forge_suite';

/// What a host adds to Tom Forge: modules activated and registered after
/// Forge's own, and applications added after the tom_forge application.
///
/// Both are made from the composed [ForgeSuite], so an extension's
/// application can lay out views of Forge's modules as well as its own.
class ForgeSuiteExtension {
  const ForgeSuiteExtension({
    this.modules,
    this.applications,
    this.fileEditorBuilders,
    this.fileEditorAlternatives,
    this.officePasswords,
  });

  /// The extension's modules; the suite activates and registers each.
  final List<ForgeModule> Function(ForgeSuite suite)? modules;

  /// Editors the extension puts in place of Forge's for a kind of file
  /// (Webwork's rich Markdown editor, say), by the kind's id
  /// ([ForgeKitFileKind.id] of a kind in [forgeSuiteFileKinds], or
  /// [ForgeFileKind.name] of the file editors' own), made once its modules
  /// are registered; a later extension's builder of a kind wins.
  final Map<String, ForgeFileEditorBuilder> Function(ForgeSuite suite)?
  fileEditorBuilders;

  /// Other editors the extension offers for some files beside Forge's editor
  /// of their kind — Open With lists both (Webforge's TomSpecs editor for a
  /// spec document beside the YAML editor).
  final List<ForgeFileEditorAlternative> Function(ForgeSuite suite)?
  fileEditorAlternatives;

  /// The extension's applications, added to `shell.applications` in order.
  final List<ForgeApplication> Function(ForgeSuite suite)? applications;

  /// The extension's password hosts of protected office files, added to the
  /// suite's [ForgeSuite.officePasswords] once its modules are registered
  /// (so a host can reach its module's state): asked after Forge's and the
  /// earlier extensions', and a keeper among them names where it keeps a
  /// file and remembers its password (webwork 07_woneb22).
  final List<TomOfficePasswords> Function(ForgeSuite suite)? officePasswords;
}

/// The modules [composeForgeSuite] can register beside the ones every suite
/// has (the shell module, the app module and the file editors module, the
/// host of the file kinds): one entry per module or file kind, in the order
/// the suite registers them. A module not asked for is not constructed.
///
/// The order of a given set does not matter: the suite registers what it is
/// given in this order (the views' panel order, the office and PDF editors'
/// Open With order follow it).
enum ForgeSuiteModule {
  /// The file explorer (`tom_forge_file_explorer`) over the workspace folder.
  fileExplorer,

  /// The Problems view (`tom_forge_problems_view`).
  problemsView,

  /// The Search view (`tom_forge_search_view`) over the workspace folder.
  searchView,

  /// The Outline view (`tom_forge_outline_view`).
  outlineView,

  /// The Output view (`tom_forge_output_view`).
  outputView,

  /// The Revisions view (`tom_forge_revision_view`).
  revisionView,

  /// Quick open (`tom_forge_quick_open`).
  quickOpen,

  /// The command palette (`tom_forge_command_palette`).
  commandPalette,

  /// The terminals' placement: the bottom panel's Terminal tab
  /// (`tom_forge_terminal`).
  terminal,

  /// The website editor (`tom_website_editor`) and the tom_forge
  /// application's Website and Web Preview tabs.
  websiteEditor,

  /// The quest applications and the Open Quest picker (`tom_forge_quests`).
  quests,

  /// The LibreOfficeKit office editor (`tom_forge_office_lok`); with
  /// [officeZetaOffice] too, ZetaOffice is its alternative route.
  officeLok,

  /// The ZetaOffice office editor (`tom_forge_office_zetaoffice`).
  officeZetaOffice,

  /// The PDFium PDF editor (`tom_forge_pdf_pdfium`).
  pdfium,

  /// The pdf.js PDF view (`tom_forge_pdf_pdfjs`).
  pdfJs,

  /// Single-section Webwork documents (`tom_forge_section_documents`): a
  /// `.webwork` folder, `.webwork.zip` or `.webwork.kdbx` whose root holds
  /// one section, in the sheet, contacts or board kind.
  sectionDocuments,

  /// The Markdown file kind ([forgeMarkdownFileKind]) in the file editors.
  markdownFileKind,

  /// The YAML file kind ([forgeYamlFileKind]) in the file editors.
  yamlFileKind;

  /// Every module: Tom Forge as its application (`tom_forge_app`) builds it.
  static const Set<ForgeSuiteModule> all = {
    fileExplorer,
    problemsView,
    searchView,
    outlineView,
    outputView,
    revisionView,
    quickOpen,
    commandPalette,
    terminal,
    websiteEditor,
    quests,
    officeLok,
    officeZetaOffice,
    pdfium,
    pdfJs,
    sectionDocuments,
    markdownFileKind,
    yamlFileKind,
  };
}

/// Tom Forge composed on a shell: its modules, its application, and what the
/// extensions added.
///
/// The modules the suite was asked for ([modules]) are its own; a getter of
/// one it was not asked for throws a [StateError] ([has] tells first).
class ForgeSuite {
  ForgeSuite._({
    required this.shell,
    required this.navigatorKey,
    required this.workspaceRoot,
    required this.modules,
    required this.shellModule,
    required this.appModule,
    required this.officePasswords,
  });

  final DefaultShellApi shell;

  /// The passwords of protected office files the office editor asks before
  /// the user: the hosts [composeForgeSuite] was given, then the extensions'
  /// ([ForgeSuiteExtension.officePasswords]). The suite's LibreOfficeKit
  /// module takes it as its `passwords`; a host that gives its own module
  /// (`officeLokModule`) makes it with the same object.
  final ForgeOfficePasswordHosts officePasswords;

  /// The navigator the shell's dialogs are routed through, for an extension
  /// module that raises its own; null when the composer was given none.
  final GlobalKey<NavigatorState>? navigatorKey;

  /// The workspace folder the suite edits.
  final String workspaceRoot;

  /// The modules the suite registered beside the ones every suite has.
  final Set<ForgeSuiteModule> modules;

  /// Whether the suite registered [module].
  bool has(ForgeSuiteModule module) => modules.contains(module);

  final TomForgeShellModule shellModule;
  final ForgeAppModule appModule;

  T _module<T extends Object>(T? module, ForgeSuiteModule id) =>
      module ??
      (throw StateError(
        'The suite was composed without ${id.name} '
        '(composeForgeSuite modules: ${modules.map((m) => m.name)})',
      ));

  ForgeFileExplorerModule? _fileExplorerModule;
  ForgeProblemsViewModule? _problemsViewModule;
  ForgeSearchViewModule? _searchViewModule;
  ForgeOutlineViewModule? _outlineViewModule;
  ForgeOutputViewModule? _outputViewModule;
  ForgeRevisionViewModule? _revisionViewModule;
  ForgeQuickOpenModule? _quickOpenModule;
  ForgeCommandPaletteModule? _commandPaletteModule;
  ForgeTerminalModule? _terminalModule;
  WebsiteEditorModule? _websiteModule;
  ForgeQuestsModule? _questsModule;
  ForgeOfficeLokModule? _officeLokModule;
  ForgeZetaOfficeModule? _officeZetaOfficeModule;
  ForgePdfiumModule? _pdfiumModule;
  ForgePdfJsModule? _pdfJsModule;
  ForgeSectionDocumentsModule? _sectionDocumentsModule;

  /// The views, packages of their own, each a kit module placed by its hint:
  /// the file explorer and the Search view over the app module's workspace
  /// folder, Problems, Outline, Output, Revisions (registered after the app
  /// module, in this order).
  ForgeFileExplorerModule get fileExplorerModule =>
      _module(_fileExplorerModule, ForgeSuiteModule.fileExplorer);
  ForgeProblemsViewModule get problemsViewModule =>
      _module(_problemsViewModule, ForgeSuiteModule.problemsView);
  ForgeSearchViewModule get searchViewModule =>
      _module(_searchViewModule, ForgeSuiteModule.searchView);
  ForgeOutlineViewModule get outlineViewModule =>
      _module(_outlineViewModule, ForgeSuiteModule.outlineView);
  ForgeOutputViewModule get outputViewModule =>
      _module(_outputViewModule, ForgeSuiteModule.outputView);
  ForgeRevisionViewModule get revisionViewModule =>
      _module(_revisionViewModule, ForgeSuiteModule.revisionView);

  /// Quick open and the command palette, packages of their own: the overlay
  /// the shell shows when the user opens them (quick open wins; the palette
  /// is what a shell without quick open shows).
  ForgeQuickOpenModule get quickOpenModule =>
      _module(_quickOpenModule, ForgeSuiteModule.quickOpen);
  ForgeCommandPaletteModule get commandPaletteModule =>
      _module(_commandPaletteModule, ForgeSuiteModule.commandPalette);

  /// Where the terminals go: the bottom panel's Terminal tab.
  ForgeTerminalModule get terminalModule =>
      _module(_terminalModule, ForgeSuiteModule.terminal);

  /// The website editor: the site preview, the dev-server / generator panel
  /// and the content catalog.
  WebsiteEditorModule get websiteModule =>
      _module(_websiteModule, ForgeSuiteModule.websiteEditor);

  /// The quest applications: their factory and the Open Quest picker, in the
  /// tom_forge application and every quest application.
  ForgeQuestsModule get questsModule =>
      _module(_questsModule, ForgeSuiteModule.quests);

  /// The LibreOfficeKit office editor (`tom_forge_office_lok`): the default
  /// for the office kinds, under *Open With*, and LibreOffice's External
  /// Tools row; ZetaOffice ([officeZetaOfficeModule]) is its alternative
  /// route when the suite has it. Asked before ZetaOffice, the PDF editors,
  /// the extensions' modules and the file editors.
  ForgeOfficeLokModule get officeLokModule =>
      _module(_officeLokModule, ForgeSuiteModule.officeLok);

  /// The ZetaOffice office editor (`tom_forge_office_zetaoffice`): offered
  /// under *Open With* for the office kinds, and the route the
  /// missing-LibreOffice panel offers.
  ForgeZetaOfficeModule get officeZetaOfficeModule =>
      _module(_officeZetaOfficeModule, ForgeSuiteModule.officeZetaOffice);

  /// The PDFium editor (`tom_forge_pdf_pdfium`): the default for `.pdf`,
  /// under *Open With*. Asked before pdf.js, the extensions' modules and the
  /// file editors.
  ForgePdfiumModule get pdfiumModule =>
      _module(_pdfiumModule, ForgeSuiteModule.pdfium);

  /// The pdf.js view (`tom_forge_pdf_pdfjs`), offered under *Open With* for
  /// `.pdf`.
  ForgePdfJsModule get pdfJsModule =>
      _module(_pdfJsModule, ForgeSuiteModule.pdfJs);

  /// Single-section Webwork documents (`tom_forge_section_documents`) in the
  /// sheet, contacts and board kinds; it hands a document of more than one
  /// section on to the extensions' modules (Webforge's Webwork module).
  ForgeSectionDocumentsModule get sectionDocumentsModule =>
      _module(_sectionDocumentsModule, ForgeSuiteModule.sectionDocuments);

  /// The tom_forge application (Forge's own panel layout).
  late final ForgeApplication forgeApplication;

  /// The file editors: every file a module does not take opens in the editor
  /// of its kind over a `ForgeFileSession` (see [composeForgeSuite]).
  late final ForgeFileEditorsModule fileEditorsModule;

  /// The modules the extensions added, in order.
  final List<ForgeModule> extensionModules = [];

  /// The applications the extensions added, in order.
  final List<ForgeApplication> extensionApplications = [];

  void _register(ForgeModule? module) {
    if (module == null) return;
    module.activate(shell);
    (shell.modules as DefaultModuleRegistry).register(module);
  }

  /// Registers a module written against the kit alone (activated with the
  /// shell's API).
  void _registerKitModule(ForgeKitModule? module) {
    if (module != null) shell.registerModule(module);
  }
}

/// The id of the tom_forge application.
const forgeApplicationId = 'tom-forge';

/// What Tom Forge hands its shells on the desktop: the terminal, the code
/// editors, the sheet (`.csv`) and contacts (`.vcf`) editors, the platform
/// keychain and the desktop host (file dialogs, shells, folders), composed
/// from the shell parts. Each editor type is made in the scope of its
/// package's name, which the application mounts the package under
/// (`buildkit.yaml`).
final ForgeShellComponents _desktopComponents =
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

/// The single-section Webwork documents module: the sheet, contacts and
/// board kinds, each made in its own package's scope (not inside the
/// module's), the module in `tom_forge_section_documents`'s; a KDBX
/// document's key answered by [keyFor], else asked in the key dialog over
/// [navigatorKey].
ForgeSectionDocumentsModule _sectionDocumentsModuleOf(
  GlobalKey<NavigatorState>? navigatorKey,
  ForgeSectionDocumentKey? keyFor,
) {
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

/// The file kinds Tom Forge hands its file editors module, beside the
/// module's own `.env`, todo-file and plain-text kinds: the Markdown and YAML
/// adapters' ([forgeMarkdownFileKind], [forgeYamlFileKind]), asked in this
/// order (each when the suite has it: [ForgeSuiteModule.markdownFileKind],
/// [ForgeSuiteModule.yamlFileKind]), each made in the scope of its
/// package's name.
final List<ForgeKitFileKind> forgeSuiteFileKinds = List.unmodifiable([
  forgeInScope('tom_forge_md_editor', forgeMarkdownFileKind),
  forgeInScope('tom_forge_yaml_editor', forgeYamlFileKind),
]);

/// The Dart editor's summaries of an app built on this library: the two files
/// this package carries (`assets/summaries/`), under its package prefix
/// (what `ForgeDartSummaryAssets.ofPackage('tom_forge_suite')` names). The
/// default of [composeForgeSuite] and [ForgeSuiteLauncher].
const ForgeDartSummaryAssets forgeSuiteDartSummaries = ForgeDartSummaryAssets(
  sdkSummary:
      'packages/tom_forge_suite/${ForgeDartSummaryAssets.sdkSummaryPath}',
  packageSummary:
      'packages/tom_forge_suite/${ForgeDartSummaryAssets.packageSummaryPath}',
);

/// Highlights code blocks in every highlight.js language (`tom_highlight_js`)
/// beyond the ones `tom_text_highlight` has of its own, as Tom Forge always
/// has: the Markdown editor's preview and code-block overlay and the file
/// editors' Markdown renderer ask `highlighterForLanguage`. Tom Forge's
/// `main` calls it once; an application composed differently decides itself.
void useForgeCodeHighlighting() => registerHighlightJsLanguages();

/// Composes Tom Forge on [shell] for [workspaceRoot]: the shell module, the
/// app module, the views, quick open, the command palette, the terminals'
/// placement, the website editor module, the quests module, the office
/// editors (LibreOfficeKit, then ZetaOffice) and the PDF editors (PDFium,
/// then pdf.js) — of these the ones [modules] names —, the tom_forge
/// application, each extension's modules, the file editors module (with the
/// file kinds of [forgeSuiteFileKinds] the suite has and the extensions'
/// [ForgeSuiteExtension.fileEditorBuilders]), then each extension's
/// applications. Applications open at the last
/// exit come back through their factories ([ForgeShellApi.restoreApplications])
/// once everything is registered.
///
/// [dartSummaryAssets] is where the Dart editor reads its summaries: by
/// default this package's ([forgeSuiteDartSummaries]), which every app on
/// the library ships; an app that carries a pair of its own passes it.
///
/// [modules] are the modules registered beside the shell module, the app
/// module and the file editors module, which every suite has: by default
/// all of them ([ForgeSuiteModule.all], Tom Forge as its application builds
/// it); a lighter build names fewer. A module left out is not constructed,
/// its getter on the suite throws, and nothing else asks for it: Open With
/// lists the editors of the modules there are, the tom_forge application
/// leaves out the Website and Web Preview tabs without the website editor,
/// and the LibreOfficeKit module has no alternative route without ZetaOffice.
/// The file editors take the file kinds named ([ForgeSuiteModule.markdownFileKind],
/// [ForgeSuiteModule.yamlFileKind]) beside their own `.env`, todo-file and
/// plain-text kinds.
///
/// [officeLokModule] is the LibreOfficeKit office module; by default the
/// desktop's, which detects LibreOffice at activation with short processes
/// and offers [officeZetaOfficeModule] (by default the desktop's) as its
/// alternative route. A widget test gives one whose `detect` starts no
/// process: their timeouts would stay pending on the test's clock. A given
/// module is used as it is: it has the alternative route it was made with,
/// and the passwords — make it with [officePasswords] so the extensions'
/// password hosts reach it. Either is used only when [modules] names it.
///
/// [officePasswords] are the password hosts of protected office files
/// ([ForgeSuite.officePasswords]; by default empty); the extensions add
/// theirs once their modules are registered. With [officeSecretsPasswords]
/// (the default) the Tom Secrets Manager's host comes last
/// (`forgeOfficeSecretsPasswords`: a file's bytes from the shell's file
/// system, its never list in the shell's state store), so a password an
/// application keeps itself is asked first; false leaves it out (a test, a
/// build without the secrets manager).
///
/// [sectionDocumentKey] answers a single-section `.webwork.kdbx` document's
/// key (`ForgeSuiteModule.sectionDocuments`); without it the module asks in
/// its key dialog over [navigatorKey].
Future<ForgeSuite> composeForgeSuite({
  required DefaultShellApi shell,
  required String workspaceRoot,
  GlobalKey<NavigatorState>? navigatorKey,
  Set<ForgeSuiteModule> modules = ForgeSuiteModule.all,
  List<ForgeSuiteExtension> extensions = const [],
  ForgeDartSummaryAssets dartSummaryAssets = forgeSuiteDartSummaries,
  bool restoreApplications = true,
  ForgeOfficeLokModule? officeLokModule,
  ForgeZetaOfficeModule? officeZetaOfficeModule,
  ForgeOfficePasswordHosts? officePasswords,
  bool officeSecretsPasswords = true,
  ForgeSectionDocumentKey? sectionDocumentKey,
}) async {
  final passwords = officePasswords ?? ForgeOfficePasswordHosts();
  final selected = Set<ForgeSuiteModule>.unmodifiable(modules);
  bool has(ForgeSuiteModule module) => selected.contains(module);
  // The root is set before the modules activate: the website module
  // resolves its config file against it.
  (shell.systemState as DefaultSystemState).setWorkspaceRootPath(workspaceRoot);
  ForgeDartSummariesByHost.set(shell.layout, dartSummaryAssets);
  final openExternal = shell.environment.openExternal;
  final windowFocus = shell.systemState.onWindowFocusChanged.map(
    (e) => e.focused,
  );
  final focusRegained = windowFocus.where((focused) => focused);
  final zeta = !has(ForgeSuiteModule.officeZetaOffice)
      ? null
      : officeZetaOfficeModule ??
            forgeInScope(
              'tom_forge_office_zetaoffice',
              () => ForgeZetaOfficeModule(
                openExternal: openExternal,
                windowFocus: windowFocus,
              ),
            );
  final lok = !has(ForgeSuiteModule.officeLok)
      ? null
      : officeLokModule ??
            forgeInScope(
              'tom_forge_office_lok',
              () => ForgeOfficeLokModule(
                preferences: ForgePreferencesService.instance,
                openExternal: openExternal,
                filePickers: () => ForgeShellComponents.of(shell).pickers,
                windowFocus: windowFocus,
                passwords: passwords,
                // The panel's ZetaOffice button: its label and grade are
                // ZetaOffice's, read under that module's scope.
                alternative: zeta == null
                    ? null
                    : ForgeOfficeAlternativeRoute(
                        choiceId: ForgeZetaOfficeModule.choiceId,
                        label: () => zeta.openLabel,
                        grade: () => zeta.openGrade,
                        open: zeta.open,
                        editors: () => zeta.editors,
                        available: zeta.available,
                        check: zeta.checkAvailable,
                      ),
              ),
            );
  // Constructed in the scope its texts are mounted under (buildkit.yaml).
  final appModule = forgeInScope(
    forgeAppScope,
    () => ForgeAppModule(workspaceRootUri: Directory(workspaceRoot).uri),
  );
  final suite = ForgeSuite._(
    shell: shell,
    navigatorKey: navigatorKey,
    workspaceRoot: workspaceRoot,
    modules: selected,
    // Constructed in the scope its texts are mounted under (buildkit.yaml).
    shellModule: forgeInScope(forgeShellScope, TomForgeShellModule.new),
    appModule: appModule,
    officePasswords: passwords,
  );
  suite
    // The views, packages of their own (CMP-2): placed by their hints.
    .._fileExplorerModule = has(ForgeSuiteModule.fileExplorer)
        ? forgeInScope(
            'explorer',
            () => forgeFileExplorerModule(rootUri: appModule.workspaceRootUri),
          )
        : null
    .._problemsViewModule = has(ForgeSuiteModule.problemsView)
        ? forgeInScope('problems', forgeProblemsViewModule)
        : null
    .._searchViewModule = has(ForgeSuiteModule.searchView)
        ? forgeInScope(
            'search',
            () => forgeSearchViewModule(
              workspaceRoot: appModule.workspaceRootUri.toFilePath(),
            ),
          )
        : null
    .._outlineViewModule = has(ForgeSuiteModule.outlineView)
        ? forgeInScope('outline', forgeOutlineViewModule)
        : null
    .._outputViewModule = has(ForgeSuiteModule.outputView)
        ? forgeInScope('output', forgeOutputViewModule)
        : null
    .._revisionViewModule = has(ForgeSuiteModule.revisionView)
        ? forgeInScope('revisions', forgeRevisionViewModule)
        : null
    .._quickOpenModule = has(ForgeSuiteModule.quickOpen)
        ? forgeInScope('quickOpen', forgeQuickOpenModule)
        : null
    .._commandPaletteModule = has(ForgeSuiteModule.commandPalette)
        ? forgeInScope('commandPalette', forgeCommandPaletteModule)
        : null
    .._terminalModule = has(ForgeSuiteModule.terminal)
        ? forgeInScope('tom_forge_terminal', forgeTerminalModule)
        : null
    .._websiteModule = has(ForgeSuiteModule.websiteEditor)
        ? forgeInScope('tom_website_editor', WebsiteEditorModule.new)
        : null
    .._questsModule = has(ForgeSuiteModule.quests)
        ? forgeInScope('tom_forge_quests', ForgeQuestsModule.new)
        : null
    .._officeLokModule = lok
    .._officeZetaOfficeModule = zeta
    .._pdfiumModule = has(ForgeSuiteModule.pdfium)
        ? forgeInScope(
            'tom_forge_pdf_pdfium',
            () => ForgePdfiumModule(
              openExternal: openExternal,
              windowFocusRegained: focusRegained,
            ),
          )
        : null
    .._pdfJsModule = has(ForgeSuiteModule.pdfJs)
        ? forgeInScope(
            'tom_forge_pdf_pdfjs',
            () => ForgePdfJsModule(
              openExternal: openExternal,
              windowFocusRegained: focusRegained,
            ),
          )
        : null
    .._sectionDocumentsModule = has(ForgeSuiteModule.sectionDocuments)
        ? _sectionDocumentsModuleOf(navigatorKey, sectionDocumentKey)
        : null;
  suite
    .._register(suite.shellModule)
    .._register(suite.appModule)
    // The views, packages of their own (CMP-2): placed by their hints.
    .._registerKitModule(suite._fileExplorerModule)
    .._registerKitModule(suite._problemsViewModule)
    .._registerKitModule(suite._searchViewModule)
    .._registerKitModule(suite._outlineViewModule)
    .._registerKitModule(suite._outputViewModule)
    .._registerKitModule(suite._revisionViewModule)
    // Quick open, the command palette and the terminals' placement.
    .._registerKitModule(suite._quickOpenModule)
    .._registerKitModule(suite._commandPaletteModule)
    .._registerKitModule(suite._terminalModule)
    // The website editor (§9): the site preview, the dev-server / generator
    // panel and the content catalog. It disables itself when the workspace
    // has no tom.website-editor.yaml.
    .._register(suite._websiteModule)
    // The quest applications (one per open quest): registered before the
    // restore below, which recreates the ones open at the last exit.
    .._register(suite._questsModule)
    // The office editors, Forge's own, kit modules (one per route):
    // LibreOfficeKit first (the default; it leaves a file to ZetaOffice
    // when the file-type default names it), then ZetaOffice; after the
    // quests module, before the PDF editors and the extensions' modules (an
    // extension's office editor adds a choice, it does not replace the
    // default) and so before the file editors.
    .._registerKitModule(suite._officeLokModule)
    .._registerKitModule(suite._officeZetaOfficeModule)
    // The PDF editors, Forge's own, kit modules (one per engine): PDFium
    // first (the default), then pdf.js; before the extensions' modules (an
    // extension's PDF editor adds a choice, it does not replace the default)
    // and so before the file editors.
    .._registerKitModule(suite._pdfiumModule)
    .._registerKitModule(suite._pdfJsModule)
    // Single-section Webwork documents: before the extensions' modules, so
    // a single-section document goes through the editor picker (the kinds
    // and an extension's own editors for its body type, the user's default
    // deciding), and one of more than one section is handed on to them
    // (Webforge's Webwork module opens it as a whole).
    .._registerKitModule(suite._sectionDocumentsModule);

  suite.forgeApplication = _forgeApplication(suite);
  shell.applications.add(suite.forgeApplication);

  for (final extension in extensions) {
    for (final module
        in extension.modules?.call(suite) ?? const <ForgeModule>[]) {
      suite._register(module);
      suite.extensionModules.add(module);
    }
  }
  // After the extensions' modules, so a password host can reach its module.
  for (final extension in extensions) {
    for (final host
        in extension.officePasswords?.call(suite) ??
            const <TomOfficePasswords>[]) {
      passwords.add(host);
    }
  }
  // The secrets manager last: an application's own password (a KDBX
  // Webwork document's) wins over the manager's.
  if (officeSecretsPasswords && has(ForgeSuiteModule.officeLok)) {
    passwords.add(
      forgeOfficeSecretsPasswords(
        fileSystem: shell.fileSystem,
        stateStore: shell.stateStore,
      ),
    );
  }
  // After the extensions' modules, so a module that opens its own files (a
  // Webwork document) is asked first.
  // The kinds, builders and alternatives are made first, each in its own
  // package's scope; the module in the scope of its package's name, where
  // the application mounts its texts.
  final fileKinds = ForgeFileKindRegistry([
    if (has(ForgeSuiteModule.markdownFileKind))
      forgeInScope('tom_forge_md_editor', forgeMarkdownFileKind),
    if (has(ForgeSuiteModule.yamlFileKind))
      forgeInScope('tom_forge_yaml_editor', forgeYamlFileKind),
  ]);
  final fileEditorBuilders = {
    for (final extension in extensions)
      ...?extension.fileEditorBuilders?.call(suite),
  };
  final fileEditorAlternatives = [
    for (final extension in extensions)
      ...?extension.fileEditorAlternatives?.call(suite),
  ];
  suite.fileEditorsModule = forgeInScope(
    'tom_forge_file_editors',
    () => ForgeFileEditorsModule(
      fileKinds: fileKinds,
      builders: fileEditorBuilders,
      alternatives: fileEditorAlternatives,
      claims: (uri) => _fileEditorsClaim(shell, fileKinds, uri),
    ),
  );
  suite._register(suite.fileEditorsModule);
  for (final extension in extensions) {
    for (final app
        in extension.applications?.call(suite) ?? const <ForgeApplication>[]) {
      shell.applications.add(app);
      suite.extensionApplications.add(app);
    }
  }
  if (restoreApplications) await shell.restoreApplications();
  return suite;
}

/// Whether the file editors open [uri]: not a file another module's editor
/// takes (the website module's `tom.website-editor.yaml`), not an office
/// file or a PDF (the office and PDF editors modules', even before they have
/// an editor open), not a Webwork document (the single-section documents
/// module's, also one it hands on), not a Dart file (the shell's Dart editor), not a file
/// they would only open as plain text while an editor type of the shell
/// takes its extension (the sheet editor's `.csv`, the contacts editor's
/// `.vcf`; their own kinds — `.env`, todo files and [fileKinds], Markdown
/// and YAML — stay theirs), and not a file whose extension the user gave a
/// default editor of the shell's.
bool _fileEditorsClaim(
  DefaultShellApi shell,
  ForgeFileKindRegistry fileKinds,
  Uri uri,
) {
  // Every module, the kit modules (the office and PDF editors, the views)
  // with the shell's own.
  for (final module in shell.modules.allKitModules) {
    if (module is ForgeOfficeLokModule && module.handles(uri)) return false;
    if (module is ForgeZetaOfficeModule && module.handles(uri)) return false;
    if (module is ForgePdfiumModule && module.handles(uri)) return false;
    if (module is ForgePdfJsModule && module.handles(uri)) return false;
    // A Webwork document (a folder, an archive, an encrypted container):
    // the documents module's, also when it hands one on — never as text.
    if (module is ForgeSectionDocumentsModule && module.handles(uri)) {
      return false;
    }
    // The shell module lists the shell's own open editors, and the file
    // editors module its own: neither takes a file away.
    if (module is TomForgeShellModule || module is ForgeFileEditorsModule) {
      continue;
    }
    for (final editor in module.editors) {
      if (editor.canHandle(uri) == FileHandlingResult.accept) return false;
    }
  }
  final name = uri.pathSegments.isEmpty ? '' : uri.pathSegments.last;
  final dot = name.lastIndexOf('.');
  final extension = dot < 0 ? '' : name.substring(dot + 1).toLowerCase();
  if (extension == 'dart') return false;
  final layout = shell.layout as DefaultLayoutController;
  final plainText =
      forgeFileKindOf(name) == ForgeFileKind.text &&
      fileKinds.kindOf(name) == null;
  if (plainText &&
      layout.editorTypes.any((type) => type.extensions.contains(extension))) {
    return false;
  }
  return layout.getFileTypeDefaultEditor(extension) == null;
}

/// The tom_forge application: its side and bottom panels laid out from the
/// views the registered modules contribute, by their placement hints
/// ([forgeContributedPanelTabs]: Explorer with Revisions and Search on the
/// left, Outline on the right, Problems and Output at the bottom), with the
/// website editor's tabs (when the suite has it) and the terminal tab its
/// terminal module places
/// ([forgeContributedTerminalTab]) added.
ForgeApplication _forgeApplication(ForgeSuite suite) {
  final modules = suite.shell.modules;
  final website = suite._websiteModule;
  // The application's own texts: its tabs, read where they are mounted.
  final texts = forgeInScope(forgeAppScope, ForgeTextScope.new);
  return ForgeApplication(
    id: forgeApplicationId,
    title: 'Tom Forge',
    workspaceFolder: suite.workspaceRoot.split(Platform.pathSeparator).last,
    layout: PanelLayout(
      leftPanel: PanelConfig(
        initialSize: 250,
        tabs: [
          ...forgeContributedPanelTabs(modules, ForgePanelLocation.left),
          if (website != null)
            PanelTabConfig(
              title: texts.text('panels.websiteTab.text'),
              icon: Icons.public,
              sections: [
                website.controlView!,
                website.contentView!,
                website.structureView!,
              ],
            ),
        ],
      ),
      rightPanel: PanelConfig(
        initialSize: 220,
        tabs: forgeContributedPanelTabs(modules, ForgePanelLocation.right),
      ),
      bottomPanel: PanelConfig(
        initialSize: 180,
        tabs: [
          ...forgeContributedPanelTabs(modules, ForgePanelLocation.bottom),
          if (website != null)
            PanelTabConfig(
              title: texts.text('panels.webPreviewTab.text'),
              icon: Icons.web,
              sections: [website.previewView!],
            ),
          ?forgeContributedTerminalTab(modules),
        ],
      ),
      middlePanels: [const MiddlePanelConfig()],
    ),
  );
}

/// The folder a picked folder resolves to and its workspace state: a
/// workspace root detected above the folder is taken only when it can be
/// read (the macOS sandbox grants the picked folder alone), the workspace
/// state initialised over the workspace's file system (which the shell then
/// shares), `.forge/` kept out of git, and the folder remembered as the last
/// workspace.
Future<(String, DefaultWorkspaceStateManager)> resolveForgeWorkspace(
  Directory picked,
) async {
  final state = DefaultWorkspaceStateManager();
  String? detected;
  try {
    detected = await detectForgeWorkspaceRoot(picked.path);
    if (detected != null && detected != picked.path) {
      try {
        await Directory(detected).list(followLinks: false).first;
      } on StateError {
        // Empty but readable — accepted.
      } catch (e) {
        debugPrint('[forge_suite] cannot access detected root $detected: $e');
        detected = null;
      }
    }
  } catch (e) {
    debugPrint('[forge_suite] detectWorkspaceRoot failed: $e');
    detected = null;
  }
  final root = detected ?? picked.path;
  try {
    // The one file system of the workspace: the shell's, and the state's.
    await state.initialize(TomLocalFileSystem(root));
  } catch (e) {
    debugPrint('[forge_suite] workspace initialize failed: $e');
  }
  try {
    // `.forge/` is per-machine state: kept out of git through the clone's
    // own exclude file, never by editing a file the workspace tracks.
    await keepForgeStateOutOfGit(root);
  } catch (e) {
    debugPrint('[forge_suite] keepForgeStateOutOfGit failed: $e');
  }
  final prefs = ForgePreferencesService.instance;
  if (!prefs.isLoaded) await prefs.load();
  prefs.startupPreferences.lastWorkspacePath = root;
  await prefs.save();
  return (root, state);
}

/// The root widget of an app built on Tom Forge: the welcome page until a
/// folder is picked, then the shell over that folder with Tom Forge composed
/// on it and [extensions] added. Tom Forge's own app is this with no
/// extensions; Webforge adds the Webwork full-screen application and the
/// quest extension.
class ForgeSuiteLauncher extends StatefulWidget {
  const ForgeSuiteLauncher({
    super.key,
    this.appName = 'Tom Forge',
    this.extensions = const [],
    this.workspace,
    this.dartSummaryAssets = forgeSuiteDartSummaries,
    this.modules = ForgeSuiteModule.all,
    this.onComposed,
  });

  /// The app's name: the window title and the shell's.
  final String appName;

  final List<ForgeSuiteExtension> extensions;

  /// A folder to open at once instead of showing the welcome page — the
  /// command line's; null shows the welcome page.
  final Directory? workspace;

  /// Where the Dart editor reads its summaries ([composeForgeSuite]).
  final ForgeDartSummaryAssets dartSummaryAssets;

  /// The modules the suite registers ([composeForgeSuite]); all by default.
  final Set<ForgeSuiteModule> modules;

  /// Called once a folder's suite is composed and about to be shown, for a
  /// host that opens files in it (the command line's documents).
  final void Function(ForgeSuite suite)? onComposed;

  @override
  State<ForgeSuiteLauncher> createState() => _ForgeSuiteLauncherState();
}

class _ForgeSuiteLauncherState extends State<ForgeSuiteLauncher> {
  final _navigatorKey = GlobalKey<NavigatorState>();
  late final DefaultShellApi _placeholder = DefaultShellApi.withDefaults(
    fileSystemSeed: const {},
    appName: widget.appName,
    navigatorKey: _navigatorKey,
    components: _desktopComponents,
  );
  DefaultShellApi? _shell;

  @override
  void initState() {
    super.initState();
    final workspace = widget.workspace;
    if (workspace != null) _open(workspace);
  }

  void _open(Directory folder) => unawaited(_openAsync(folder));

  Future<void> _openAsync(Directory folder) async {
    final (root, state) = await resolveForgeWorkspace(folder);
    final fileSystem = state.isInitialized
        ? state.fileSystem
        : TomLocalFileSystem(root);
    final shell = DefaultShellApi.withDefaultsAndFileSystem(
      fileSystem: fileSystem,
      appName: widget.appName,
      navigatorKey: _navigatorKey,
      workspaceState: state,
      storage: await PersistentModuleStorage.open(fileSystem),
      // The terminal, the code editors and the keychain.
      components: _desktopComponents,
    );
    final suite = await composeForgeSuite(
      shell: shell,
      workspaceRoot: root,
      navigatorKey: _navigatorKey,
      extensions: widget.extensions,
      dartSummaryAssets: widget.dartSummaryAssets,
      modules: widget.modules,
    );
    if (!mounted) {
      shell.dispose();
      return;
    }
    final previous = _shell;
    setState(() => _shell = shell);
    widget.onComposed?.call(suite);
    // The previous folder's shell goes once its scaffold has left the tree.
    if (previous != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => previous.dispose());
    }
  }

  @override
  void dispose() {
    _shell?.dispose();
    _placeholder.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ForgeApp(
    title: widget.appName,
    shell: _shell ?? _placeholder,
    navigatorKey: _navigatorKey,
    onWorkspaceSelected: _open,
    workspaceReady: _shell != null,
  );
}
