import 'dart:async';

import 'package:tom_forge_kit/tom_forge_kit.dart';
import 'package:tom_forge_shell/tom_forge_shell.dart'
    show ForgeModule, ForgeShellApi;
import 'package:tom_yaml_editor/tom_yaml_editor.dart';

import 'content/website_content_browser.dart';
import 'content/website_content_controller.dart';
import 'content/website_content_fs.dart';
import 'structure/website_structure_controller.dart';
import 'structure/website_structure_explorer.dart';
import 'website_config_editor.dart';
import 'website_control_controller.dart';
import 'website_control_view.dart';
import 'website_editor_configuration.dart';
import 'website_editor_controller.dart';
import 'website_process_runner.dart';
import 'website_preview_controller.dart';
import 'website_preview_view.dart';
import 'website_texts.dart';

/// Forge module that loads `tom.website-editor.yaml` and describes the
/// website selection, the configuration file's actions and its load status
/// (§9.2, [WebsiteEditorConfiguration]).
///
/// The module is intentionally thin: the registry semantics live in
/// `tom_website_editor_core` and the reload/selection state lives in
/// [WebsiteEditorController]. On [activate] the module resolves the config file
/// at the workspace root, wires the controller's reader to the shell file
/// system, and kicks off the initial load.
///
/// The preview view (§9.3), control view (§9.4), content/structure browsers
/// (§6a/§6b), and the dedicated [WebsiteConfigEditor] (§6) are all contributed
/// here on the shared [controller].
///
/// Its texts are `tom_website_editor`'s, read under the scope the module was
/// constructed in ([textScope]): an application constructs it inside the
/// scope it mounts the package at (`forgeInScope('tom_website_editor',
/// WebsiteEditorModule.new)`) and mounts the core's texts below it
/// ([websiteCoreScope]). The controllers and views made in [activate] get
/// that scope, wherever the host activates the module.
class WebsiteEditorModule extends ForgeModule
    implements ForgeModuleExtrasProvider {
  WebsiteEditorModule({
    this.configFileName = 'tom.website-editor.yaml',
    WebsiteProcessRunner runner = const DartIoWebsiteProcessRunner(),
  }) : _runner = runner;

  /// Name of the config file resolved against the workspace root.
  final String configFileName;

  /// Spawns the external generator/build/dev-server processes (§5). Injectable
  /// so tests can drive the control panel without starting real processes.
  final WebsiteProcessRunner _runner;

  ForgeShellApi? _shell;
  Uri? _configUri;
  WebsiteConfigEditor? _configEditor;
  ForgeDiagnosticCollection? _configDiagnostics;
  WebsiteEditorController? _controller;
  WebsitePreviewController? _previewController;
  WebsitePreviewView? _previewView;
  WebsiteControlController? _controlController;
  WebsiteControlView? _controlView;
  WebsiteContentController? _contentController;
  WebsiteContentBrowser? _contentView;
  WebsiteStructureController? _structureController;
  WebsiteStructureExplorer? _structureView;

  /// The active controller, available after [activate].
  WebsiteEditorController? get controller => _controller;

  /// The dev-server / generator control controller (§5), available after
  /// [activate]. Exposed so a host (or test) can drive command runs directly.
  WebsiteControlController? get controlController => _controlController;

  /// The content catalog controller (§6a), available after [activate].
  WebsiteContentController? get contentController => _contentController;

  /// The filesystem structure controller (§6b), available after [activate].
  WebsiteStructureController? get structureController => _structureController;

  /// The embedded site preview (§9.3), available after [activate].
  ///
  /// Exposed individually so a host shell can place each surface in the panel
  /// that fits its shape (e.g. the wide preview across the bottom, the
  /// management views in a side panel) rather than parsing [views] by title.
  WebsitePreviewView? get previewView => _previewView;

  /// The dev-server / generator control panel (§9.4), available after [activate].
  WebsiteControlView? get controlView => _controlView;

  /// The content catalog browser (§6a), available after [activate].
  WebsiteContentBrowser? get contentView => _contentView;

  /// The filesystem-driven structure explorer (§6b), available after [activate].
  WebsiteStructureExplorer? get structureView => _structureView;

  @override
  String get displayName => textScope.text('module.nameText.label');

  @override
  void activate(ForgeShellApi shell) {
    _shell = shell;
    final configUri = _resolveConfigUri(shell);
    _configUri = configUri;
    final controller = WebsiteEditorController(
      configReader: () => shell.fileSystem.readText(configUri),
      configSource: configFileName,
    );
    _controller = controller;
    // §6 config editor: built on ForgeYamlEditor, self-loads the on-disk config,
    // and on save reloads the registry (an invalid save is rejected, last-good
    // kept). Its schema/placeholder diagnostics are forwarded to the shell.
    final configEditor = WebsiteConfigEditor(
      controller: YamlEditorController(uri: configUri),
      module: this,
      textScope: textScope,
      configFileName: configFileName,
      onSaveReload: controller.reload,
      configReader: () => shell.fileSystem.readText(configUri),
    );
    _configEditor = configEditor;
    final diagnostics = shell.diagnostics.createCollection(
      'website-editor-config',
    );
    _configDiagnostics = diagnostics;
    configEditor.configDiagnostics.addListener(_pushConfigDiagnostics);
    _pushConfigDiagnostics();
    final previewController = WebsitePreviewController(editor: controller);
    _previewController = previewController;
    _previewView = WebsitePreviewView(
      controller: previewController,
      textScope: textScope,
    );
    final controlController = WebsiteControlController(
      editor: controller,
      runner: _runner,
      // Auto-refresh the embedded preview when the dev server signals a
      // completed rebuild (§5, §9.5).
      onRebuildComplete: previewController.refresh,
      // After a control-panel generate run, refresh the content tree and the
      // structure explorer from disk so they reflect what the generator wrote
      // (§5) — no manual reload needed.
      onContentRegenerated: _refreshContentTrees,
      textScope: textScope,
    );
    _controlController = controlController;
    _controlView = WebsiteControlView(
      controller: controlController,
      textScope: textScope,
    );
    final contentController = WebsiteContentController(
      editor: controller,
      fileSystem: ForgeContentFs(shell.fileSystem),
    );
    _contentController = contentController;
    _contentView = WebsiteContentBrowser(
      controller: contentController,
      onOpenFile: _openFile,
      textScope: textScope,
    );
    final structureController = WebsiteStructureController(
      editor: controller,
      fileSystem: ForgeContentFs(shell.fileSystem),
    );
    _structureController = structureController;
    _structureView = WebsiteStructureExplorer(
      controller: structureController,
      onOpenFile: _openFile,
      textScope: textScope,
    );
    // Every view is graded in the module's scope wherever a host draws it
    // (`forgeViewBody`): the host places them itself, without placement hints.
    for (final (view, authId) in [
      (_previewView!, 'views.previewView'),
      (_controlView!, 'views.controlView'),
      (_contentView!, 'views.contentView'),
      (_structureView!, 'views.structureView'),
    ]) {
      forgeBindViewAuth(view, textScope, authId);
    }
    unawaited(controller.load());
  }

  /// Opens `tom.website-editor.yaml` in the dedicated [WebsiteConfigEditor]
  /// (§6). Routing matches on the filename via [WebsiteConfigEditor.canHandle].
  void _openConfigEditor() {
    final shell = _shell;
    final uri = _configUri;
    if (shell != null && uri != null) shell.layout.openFile(uri);
  }

  /// Opens [uri] in the shell, routing to the matching editor via `canHandle`.
  ///
  /// The shared open seam (item 1) the content/structure browsers call so a tap
  /// on a content file routes through `ForgeLayoutController.openFile`.
  void _openFile(Uri uri) => _shell?.layout.openFile(uri);

  /// Refreshes the content tree and structure explorer from disk after a
  /// control-panel generate run (§5). Both controllers already debounce to the
  /// active website, so this is a cheap no-op when nothing on disk changed.
  void _refreshContentTrees() {
    unawaited(_contentController?.refresh());
    unawaited(_structureController?.refresh());
  }

  /// Forwards the config editor's schema/placeholder diagnostics to the shell.
  void _pushConfigDiagnostics() {
    final uri = _configUri;
    final editor = _configEditor;
    if (uri != null && editor != null) {
      _configDiagnostics?.set(uri, editor.configDiagnostics.value);
    }
  }

  @override
  void deactivate() {
    final uri = _configUri;
    _configEditor?.configDiagnostics.removeListener(_pushConfigDiagnostics);
    if (uri != null) _configDiagnostics?.set(uri, const []);
    _configEditor?.dispose();
    _configEditor = null;
    _configDiagnostics = null;
    _configUri = null;
    _shell = null;
    _structureView = null;
    _structureController?.dispose();
    _structureController = null;
    _contentView = null;
    _contentController?.dispose();
    _contentController = null;
    _controlView = null;
    _controlController?.dispose();
    _controlController = null;
    _previewView = null;
    _previewController?.dispose();
    _previewController = null;
    _controller?.dispose();
    _controller = null;
  }

  Uri _resolveConfigUri(ForgeShellApi shell) {
    final root = shell.systemState.workspaceRootPath;
    return Uri.directory(root).resolve(configFileName);
  }

  @override
  List<ForgeEditor> get editors => [?_configEditor];

  @override
  List<ForgeView> get views => [
    ?_previewView,
    ?_controlView,
    ?_contentView,
    ?_structureView,
  ];

  @override
  List<ForgeAction> get actions => const [];

  @override
  List<ForgeShortcutBinding> get shortcuts => const [];

  @override
  late final List<ForgeModuleExtra> ownExtras = [
    ForgeConfigurationDescriptionsExtra([
      WebsiteEditorConfiguration.description,
    ]),
    ForgeConfigurationBindingsExtra([
      WebsiteSelectionBinding(() => _controller),
    ]),
    ForgeConfigurationHooksExtra(
      WebsiteEditorConfiguration.hooks(
        () => _controller,
        texts: textScope,
        onEditConfiguration: _openConfigEditor,
      ),
    ),
  ];
}
