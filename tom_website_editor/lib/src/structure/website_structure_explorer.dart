import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:tom_flutter_ui/tom_flutter_ui.dart'
    show
        TomAlertDialog,
        TomFilledButton,
        TomIconButton,
        TomPopupMenuItem,
        TomText,
        TomTextButton,
        TomTextField;
import 'package:tom_forge_kit/tom_forge_kit.dart';

import '../website_texts.dart';
import 'copy_naming.dart';
import 'website_structure_controller.dart';
import 'website_structure_node.dart';

/// Forge view for the §6b website-structure explorer: a filesystem-driven tree
/// of the active website's `content/` directory on the left, and a detail pane
/// on the right naming the editor a selected file routes to.
///
/// All tree state lives in the [WebsiteStructureController]; this view renders
/// it. Tapping a file node opens its backing file through [onOpenFile] (§6b
/// navigation); editor routing is then automatic via each editor's `canHandle`
/// (`.yaml` → `tom_yaml_editor`, `.md` → `tom_md_editor`), so no per-extension
/// branching lives here. The detail pane names the routing target and offers an
/// **Open in editor** button that re-opens the selected file through the same
/// seam. When [onOpenFile] is `null` (e.g. the view rendered in isolation) taps
/// only update the detail pane. When the active website has no `content:` block
/// the view shows a disabled state. The controller is owned by the module
/// (created in `activate`, disposed in `deactivate`) — the view does not dispose
/// it.
class WebsiteStructureExplorer extends ForgeView {
  WebsiteStructureExplorer({
    required this.controller,
    this.onOpenFile,
    ForgeTextScope? textScope,
  }) : textScope = textScope ?? ForgeTextScope();

  /// The scope the explorer's texts are read under (the module's).
  final ForgeTextScope textScope;

  /// Owns the structure tree, refresh, and copy-file creation.
  final WebsiteStructureController controller;

  /// Open-file seam: the host wires this to `ForgeLayoutController.openFile`
  /// so a tap on a file node routes it to the matching editor.
  final void Function(Uri uri)? onOpenFile;

  late final _title =
      ValueNotifier<String>(textScope.text('views.structureView.title'));
  final _titleExtension = ValueNotifier<String?>(null);

  @override
  ValueListenable<String> get title => _title;

  @override
  ValueListenable<String?> get titleExtension => _titleExtension;

  @override
  IconData get icon => Icons.account_tree_outlined;

  @override
  ForgeComponentSizeHints get sizeHints => const ForgeComponentSizeHints(
        minSize: Size(480, 360),
        preferredSize: Size(720, 640),
      );

  @override
  Widget buildMain(BuildContext context) => websiteViewBody(
        context,
        _StructureExplorerBody(
          controller: controller,
          onOpenFile: onOpenFile,
          textScope: textScope,
        ),
      );

  @override
  Widget buildCopy(BuildContext context) => buildMain(context);
}

class _StructureExplorerBody extends StatefulWidget {
  const _StructureExplorerBody({
    required this.controller,
    required this.textScope,
    this.onOpenFile,
  });

  final ForgeTextScope textScope;

  final WebsiteStructureController controller;
  final void Function(Uri uri)? onOpenFile;

  @override
  State<_StructureExplorerBody> createState() => _StructureExplorerBodyState();
}

class _StructureExplorerBodyState extends State<_StructureExplorerBody> {
  StructureNode? _selection;
  String _query = '';

  ForgeTextScope get textScope => widget.textScope;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onChanged);
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onChanged);
    super.dispose();
  }

  void _onChanged() {
    if (!mounted) return;
    // A refresh rebuilds nodes, so a stale selection must be dropped.
    setState(() => _selection = null);
  }

  bool get _canOpen => widget.onOpenFile != null;

  void _open(Uri uri) => widget.onOpenFile?.call(uri);

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    if (!controller.isEnabled) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: TomText(
            tomId: 'structure.disabledText',
            scope: textScope.scope,
            textAlign: TextAlign.center,
          ),
        ),
      );
    }

    final error = controller.error;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (error != null)
          _buildErrorBanner(
            context,
            textScope.resolve(websiteCoreForgeText(error)),
          ),
        Expanded(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(width: 280, child: _buildTreePane(context)),
              const VerticalDivider(width: 1),
              Expanded(child: _buildDetail(context)),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildErrorBanner(BuildContext context, String message) {
    final theme = Theme.of(context);
    return Container(
      color: theme.colorScheme.errorContainer,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Row(
        children: [
          Icon(Icons.error_outline,
              size: 16, color: theme.colorScheme.onErrorContainer),
          const SizedBox(width: 8),
          Expanded(
            child: Text(message,
                style: TextStyle(color: theme.colorScheme.onErrorContainer)),
          ),
        ],
      ),
    );
  }

  Widget _buildTreePane(BuildContext context) {
    final allNodes = widget.controller.nodes;
    final nodes = filterStructureNodes(allNodes, _query);
    final filterGrade = websiteElementGrade(
      context,
      textScope,
      'structure.filterSearchField',
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // The field grades itself; its grade is read here too so that a
        // hidden field leaves no padding behind.
        if (filterGrade.isVisible) Padding(
          padding: const EdgeInsets.all(8),
          child: TomTextField(
            tomId: 'structure.filterSearchField',
            scope: textScope.scope,
            authorizer: ForgeAuthGrade.authorizer(context),
            decoration: const InputDecoration(
              isDense: true,
              prefixIcon: Icon(Icons.search, size: 18),
              border: OutlineInputBorder(),
            ),
            onChanged: (value) => setState(() => _query = value),
          ),
        ),
        Expanded(child: _buildTreeList(context, allNodes, nodes)),
      ],
    );
  }

  Widget _buildTreeList(BuildContext context, List<StructureNode> allNodes,
      List<StructureNode> nodes) {
    if (allNodes.isEmpty) {
      return Center(
        child: TomText(tomId: 'structure.noContentText', scope: textScope.scope),
      );
    }
    if (nodes.isEmpty) {
      return Center(
        child: TomText(tomId: 'structure.noMatchText', scope: textScope.scope),
      );
    }
    return ListView(
      children: [for (final node in nodes) _buildNode(context, node)],
    );
  }

  Widget _buildNode(BuildContext context, StructureNode node) {
    if (node.kind == StructureNodeKind.file) {
      return ListTile(
        dense: true,
        leading: Icon(_iconFor(node), size: 18),
        title: Text(node.label),
        selected: identical(_selection, node),
        trailing: _fileActions(context, node),
        onTap: node.isOpenable
            ? () {
                setState(() => _selection = node);
                _open(node.uri!);
              }
            : null,
      );
    }
    return ExpansionTile(
      dense: true,
      initiallyExpanded: true,
      leading: Icon(_iconFor(node), size: 18),
      title: Row(
        children: [
          Expanded(child: Text(node.label)),
          if (node.uri != null)
            TomIconButton(
              tomId: 'structure.newFileIconButton',
              scope: textScope.scope,
              icon: const Icon(Icons.add, size: 16),
              tooltip: textScope.text(
                'structure.newFileIconButton.tooltip',
                params: {'folder': node.label},
              ),
              visualDensity: VisualDensity.compact,
              onPressed: () => _createIn(context, node),
            ),
        ],
      ),
      childrenPadding: const EdgeInsets.only(left: 12),
      children: [for (final child in node.children) _buildNode(context, child)],
    );
  }

  Widget? _fileActions(BuildContext context, StructureNode node) {
    if (node.uri == null) return null;
    final scope = textScope.scope;
    final grade = websiteElementGrade(
      context,
      textScope,
      'structure.fileActionsIconButton',
    );
    if (!grade.isVisible) return null;
    return PopupMenuButton<String>(
      enabled: grade.isInteractive,
      icon: const Icon(Icons.more_vert, size: 16),
      tooltip: textScope.text('structure.fileActionsIconButton.tooltip'),
      onSelected: (value) {
        if (value == 'rename') _renameFile(context, node);
        if (value == 'delete') _deleteFile(context, node);
      },
      itemBuilder: (_) => [
        TomPopupMenuItem(
          tomId: 'structure.renameMenuItem',
          scope: scope,
          value: 'rename',
          child: TomText(tomId: 'structure.renameMenuItem', scope: scope),
        ),
        TomPopupMenuItem(
          tomId: 'structure.deleteMenuItem',
          scope: scope,
          value: 'delete',
          child: TomText(tomId: 'structure.deleteMenuItem', scope: scope),
        ),
      ],
    );
  }

  Future<void> _createIn(BuildContext context, StructureNode dir) async {
    // The `copy/` section is the grouped node (§16). There a plain file name is
    // not enough — we offer the site-level copy files (home.md, news.md) as
    // one-tap quick-creates so the convention is discoverable, plus a free-form
    // name for everything else.
    if (dir.kind == StructureNodeKind.group) {
      await _createCopy(context, dir);
      return;
    }
    final name = await _promptName(
      context,
      tomId: 'structure.newFileDialog',
      initial: '',
    );
    if (name == null || name.trim().isEmpty) return;
    try {
      await widget.controller.createFile(dir.uri!.resolve(name.trim()));
    } catch (e) {
      _showError(
        textScope.text(
          'structure.createFailedMessage.text',
          params: {'error': '$e'},
        ),
      );
    }
  }

  Future<void> _createCopy(BuildContext context, StructureNode copyGroup) async {
    final existing = copyGroup.children.map((n) => n.label).toSet();
    final result = await showDialog<_CopyCreateResult>(
      context: context,
      builder: (_) =>
          _CopyCreateDialog(existingLabels: existing, textScope: textScope),
    );
    if (result == null) return;
    try {
      final kind = result.kind;
      if (kind != null) {
        await widget.controller.createCopyFile(kind);
      } else {
        final name = result.name!.trim();
        if (name.isEmpty) return;
        await widget.controller.createFile(copyGroup.uri!.resolve(name));
      }
    } catch (e) {
      _showError(
        textScope.text(
          'structure.createCopyFailedMessage.text',
          params: {'error': '$e'},
        ),
      );
    }
  }

  Future<void> _renameFile(BuildContext context, StructureNode node) async {
    final name = await _promptName(
      context,
      tomId: 'structure.renameFileDialog',
      initial: node.label,
    );
    if (name == null) return;
    final trimmed = name.trim();
    if (trimmed.isEmpty || trimmed.contains('/')) {
      _showError(textScope.text('structure.invalidNameMessage.text'));
      return;
    }
    try {
      await widget.controller.renameFile(node.uri!, name);
    } catch (e) {
      _showError(
        textScope.text(
          'structure.renameFailedMessage.text',
          params: {'error': '$e'},
        ),
      );
    }
  }

  Future<void> _deleteFile(BuildContext context, StructureNode node) async {
    if (!await _confirmDelete(context, node.label)) return;
    try {
      await widget.controller.deleteFile(node.uri!);
    } catch (e) {
      _showError(
        textScope.text(
          'structure.deleteFailedMessage.text',
          params: {'error': '$e'},
        ),
      );
    }
  }

  /// Asks for a file name in the dialog [tomId] (its title is the
  /// element's).
  Future<String?> _promptName(BuildContext context,
      {required String tomId, required String initial}) {
    return showDialog<String>(
      context: context,
      builder: (_) =>
          _NameDialog(tomId: tomId, initial: initial, textScope: textScope),
    );
  }

  Future<bool> _confirmDelete(BuildContext context, String label) async {
    final scope = textScope.scope;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => TomAlertDialog(
        tomId: 'structure.deleteFileDialog',
        scope: scope,
        content: TomText(
          tomId: 'structure.deleteFileDialog.questionText',
          scope: scope,
          text: textScope.text(
            'structure.deleteFileDialog.questionText.label',
            params: {'file': label},
          ),
        ),
        actions: [
          TomTextButton(
              tomId: 'structure.deleteFileDialog.cancelButton',
              scope: scope,
              onPressed: () => Navigator.of(ctx).pop(false)),
          TomFilledButton(
              tomId: 'structure.deleteFileDialog.deleteButton',
              scope: scope,
              onPressed: () => Navigator.of(ctx).pop(true)),
        ],
      ),
    );
    return confirmed ?? false;
  }

  void _showError(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  Widget _buildDetail(BuildContext context) {
    final node = _selection;
    if (node == null) {
      return Center(
        child: TomText(tomId: 'structure.selectFileText', scope: textScope.scope),
      );
    }
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(node.label, style: theme.textTheme.titleMedium),
          const SizedBox(height: 4),
          Text(_opensIn(node.editorKind), style: theme.textTheme.bodySmall),
          if (node.uri != null) ...[
            const SizedBox(height: 8),
            SelectableText(node.uri!.path,
                style: theme.textTheme.bodySmall
                    ?.copyWith(fontFamily: 'monospace')),
            const SizedBox(height: 12),
            Align(
              alignment: Alignment.centerLeft,
              child: TomFilledButton(
                tomId: 'structure.openButton',
                scope: textScope.scope,
                onPressed: _canOpen ? () => _open(node.uri!) : null,
                icon: const Icon(Icons.open_in_new, size: 16),
              ),
            ),
          ],
        ],
      ),
    );
  }

  static IconData _iconFor(StructureNode node) => switch (node.kind) {
        StructureNodeKind.directory => Icons.folder_outlined,
        StructureNodeKind.group => Icons.folder_special_outlined,
        StructureNodeKind.file => switch (node.editorKind) {
            FileEditorKind.yaml => Icons.data_object,
            FileEditorKind.markdown => Icons.article_outlined,
            _ => Icons.insert_drive_file_outlined,
          },
      };

  /// Where a file of [kind] opens, as the detail pane says it.
  String _opensIn(FileEditorKind? kind) => switch (kind) {
        FileEditorKind.yaml => textScope.text('structure.opensInYamlText.label'),
        FileEditorKind.markdown =>
          textScope.text('structure.opensInMarkdownText.label'),
        _ => textScope.text('structure.opensInViewerText.label'),
      };
}

/// A small file-name prompt that owns its [TextEditingController] so it is
/// disposed only after the dialog route is fully removed (avoids using a
/// disposed controller during the dialog's exit animation).
class _NameDialog extends StatefulWidget {
  const _NameDialog({
    required this.tomId,
    required this.initial,
    required this.textScope,
  });

  /// The dialog's element (its title).
  final String tomId;

  /// The scope the dialog's texts are read under (the module's).
  final ForgeTextScope textScope;

  final String initial;

  @override
  State<_NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends State<_NameDialog> {
  late final TextEditingController _field =
      TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _field.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scope = widget.textScope.scope;
    return TomAlertDialog(
      tomId: widget.tomId,
      scope: scope,
      content: TomTextField(
        tomId: 'structure.fileNameField',
        scope: scope,
        controller: _field,
        autofocus: true,
        onSubmitted: (value) => Navigator.of(context).pop(value),
      ),
      actions: [
        TomTextButton(
            tomId: 'structure.cancelButton',
            scope: scope,
            onPressed: () => Navigator.of(context).pop()),
        TomFilledButton(
            tomId: 'structure.okButton',
            scope: scope,
            onPressed: () => Navigator.of(context).pop(_field.text)),
      ],
    );
  }
}

/// The outcome of [_CopyCreateDialog]: either a site-level copy [kind] to create
/// at its convention path, or a free-form [name] for any other copy file.
class _CopyCreateResult {
  const _CopyCreateResult.kind(this.kind) : name = null;
  const _CopyCreateResult.named(this.name) : kind = null;

  final CopyFileKind? kind;
  final String? name;
}

/// The §16 copy-file creation dialog: site-level copy files (home.md, news.md)
/// as one-tap quick-creates (disabled when they already exist), plus a free-form
/// name field for per-entity and other copy files.
class _CopyCreateDialog extends StatefulWidget {
  const _CopyCreateDialog({
    required this.existingLabels,
    required this.textScope,
  });

  /// Labels already present in the copy group (e.g. `home`, `news`), used to
  /// disable a quick-create chip for a file that already exists.
  final Set<String> existingLabels;

  /// The scope the dialog's texts are read under (the module's).
  final ForgeTextScope textScope;

  @override
  State<_CopyCreateDialog> createState() => _CopyCreateDialogState();
}

class _CopyCreateDialogState extends State<_CopyCreateDialog> {
  late final TextEditingController _field = TextEditingController();

  @override
  void dispose() {
    _field.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scope = widget.textScope.scope;
    return TomAlertDialog(
      tomId: 'structure.newCopyFileDialog',
      scope: scope,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TomText(
            tomId: 'structure.newCopyFileDialog.siteLevelText',
            scope: scope,
            style: theme.textTheme.labelLarge,
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: [
              for (final kind in siteLevelCopyKinds)
                ActionChip(
                  key: ValueKey('new-copy-${kind.name}'),
                  avatar: const Icon(Icons.article_outlined, size: 16),
                  label: Text(copyFileName(kind)),
                  onPressed: widget.existingLabels.contains(kind.name)
                      ? null
                      : () => Navigator.of(context)
                          .pop(_CopyCreateResult.kind(kind)),
                ),
            ],
          ),
          const SizedBox(height: 16),
          TomText(
            tomId: 'structure.newCopyFileDialog.customNameText',
            scope: scope,
            style: theme.textTheme.labelLarge,
          ),
          const SizedBox(height: 8),
          TomTextField(
            tomId: 'structure.fileNameField',
            scope: scope,
            controller: _field,
            onSubmitted: (value) =>
                Navigator.of(context).pop(_CopyCreateResult.named(value)),
          ),
        ],
      ),
      actions: [
        TomTextButton(
            tomId: 'structure.cancelButton',
            scope: scope,
            onPressed: () => Navigator.of(context).pop()),
        TomFilledButton(
            tomId: 'structure.okButton',
            scope: scope,
            onPressed: () =>
                Navigator.of(context).pop(_CopyCreateResult.named(_field.text))),
      ],
    );
  }
}
