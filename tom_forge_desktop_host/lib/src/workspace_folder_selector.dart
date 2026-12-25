import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:file_picker/file_picker.dart';
import 'package:tom_flutter_ui/tom_flutter_ui.dart';

import 'package:tom_forge_shell/tom_forge_shell.dart';

/// A dialog for selecting a workspace folder.
///
/// Returns the selected [Directory] or null if cancelled. Its texts are this
/// package's, read in [textScope] (by default the scope it is constructed
/// in), where its fields and buttons are graded too; an application shows it
/// from the scope it mounts this package under (its package name).
class WorkspaceFolderSelector extends StatefulWidget {
  final String? initialPath;

  /// Where the dialog reads its texts and its elements are graded.
  final ForgeTextScope textScope;

  WorkspaceFolderSelector({
    super.key,
    this.initialPath,
    ForgeTextScope? textScope,
  }) : textScope = textScope ?? ForgeTextScope();

  /// Shows the workspace selector dialog, its texts read in the scope [show]
  /// is called in.
  /// Returns the selected directory or null if cancelled.
  static Future<Directory?> show(BuildContext context, {String? initialPath}) {
    final textScope = ForgeTextScope();
    return showDialog<Directory>(
      context: context,
      barrierDismissible: false,
      builder: (context) => WorkspaceFolderSelector(
        initialPath: initialPath,
        textScope: textScope,
      ),
    );
  }

  @override
  State<WorkspaceFolderSelector> createState() =>
      _WorkspaceFolderSelectorState();
}

class _WorkspaceFolderSelectorState extends State<WorkspaceFolderSelector> {
  final _pathController = TextEditingController();
  String? _errorMessage;
  bool _isLoading = false;

  ForgeTextScope get textScope => widget.textScope;

  @override
  void initState() {
    super.initState();
    _pathController.text = widget.initialPath ?? '';
  }

  @override
  void dispose() {
    _pathController.dispose();
    super.dispose();
  }

  Future<void> _browseFolder() async {
    setState(() => _isLoading = true);

    try {
      final result = await FilePicker.getDirectoryPath(
        dialogTitle: textScope.text('workspace.folderSelectionDialog.title'),
        initialDirectory: _pathController.text.isNotEmpty
            ? _pathController.text
            : null,
      );

      if (result != null) {
        _pathController.text = result;
        setState(() {
          _errorMessage = null;
        });
      }
    } finally {
      setState(() => _isLoading = false);
    }
  }

  void _confirmSelection() {
    final path = _pathController.text.trim();

    if (path.isEmpty) {
      setState(
        () => _errorMessage = textScope.text(
          'workspaceDialog.folderField.error.empty',
        ),
      );
      return;
    }

    final dir = Directory(path);
    if (!dir.existsSync()) {
      setState(
        () => _errorMessage = textScope.text(
          'workspaceDialog.folderField.error.missing',
        ),
      );
      return;
    }

    Navigator.of(context).pop(dir);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final scope = textScope.scope;
    // The field reads its texts by id: its error is set by the dialog's own
    // check, which a Tom field does not take.
    final field = textScope.auth('workspaceDialog.folderField');

    return Dialog(
      child: Container(
        width: 500,
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(
                  Icons.folder_open,
                  size: 32,
                  color: isDark ? Colors.blue[300] : Colors.blue[700],
                ),
                const SizedBox(width: 16),
                Text(
                  textScope.text('workspaceDialog.title'),
                  style: theme.textTheme.headlineSmall,
                ),
              ],
            ),
            const SizedBox(height: 24),
            TomText(
              tomId: 'workspaceDialog.promptText',
              scope: scope,
              style: theme.textTheme.bodyMedium,
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                if (field.isVisible)
                  Expanded(
                    child: TextField(
                      controller: _pathController,
                      enabled: field.isInteractive,
                      decoration: InputDecoration(
                        labelText: textScope.text(
                          'workspaceDialog.folderField.label',
                        ),
                        hintText: textScope.text(
                          'workspaceDialog.folderField.hint',
                        ),
                        border: const OutlineInputBorder(),
                        errorText: _errorMessage,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 14,
                        ),
                      ),
                      onSubmitted: (_) => _confirmSelection(),
                    ),
                  ),
                const SizedBox(width: 8),
                TomElevatedButton(
                  tomId: 'workspaceDialog.browseButton',
                  scope: scope,
                  onPressed: _isLoading ? null : _browseFolder,
                  child: _isLoading
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : null,
                ),
              ],
            ),
            const SizedBox(height: 24),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TomTextButton(
                  tomId: 'workspaceDialog.cancelButton',
                  scope: scope,
                  onPressed: () => Navigator.of(context).pop(null),
                ),
                const SizedBox(width: 8),
                TomElevatedButton(
                  tomId: 'workspaceDialog.openButton',
                  scope: scope,
                  onPressed: _confirmSelection,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// A full-screen welcome page for selecting a workspace.
///
/// Its texts are this package's, read in [textScope] (by default the scope
/// it is constructed in), where its tiles, check box and buttons are graded
/// too; an application constructs it in the scope it mounts this package
/// under (its package name).
class WorkspaceWelcomePage extends StatefulWidget {
  final void Function(Directory directory) onFolderSelected;
  final ForgePreferencesService? preferencesService;

  /// Where the page reads its texts and its elements are graded.
  final ForgeTextScope textScope;

  WorkspaceWelcomePage({
    super.key,
    required this.onFolderSelected,
    this.preferencesService,
    ForgeTextScope? textScope,
  }) : textScope = textScope ?? ForgeTextScope();

  @override
  State<WorkspaceWelcomePage> createState() => _WorkspaceWelcomePageState();
}

class _WorkspaceWelcomePageState extends State<WorkspaceWelcomePage> {
  bool _isLoading = false;
  bool _prefsLoaded = false;
  bool _resetUI = false;
  late ForgePreferencesService _prefs;
  List<String> _recentFolders = [];

  ForgeTextScope get textScope => widget.textScope;

  @override
  void initState() {
    super.initState();
    _prefs = widget.preferencesService ?? ForgePreferencesService.instance;
    _loadPreferences();
  }

  Future<void> _loadPreferences() async {
    await _prefs.load();
    if (mounted) {
      setState(() {
        _prefsLoaded = true;
        _recentFolders = _prefs.startupPreferences.recentWorkspaces
            .where((p) => Directory(p).existsSync())
            .toList();
      });
    }
  }

  Future<void> _browseFolder() async {
    setState(() => _isLoading = true);

    try {
      final result = await FilePicker.getDirectoryPath(
        dialogTitle: textScope.text('workspace.folderSelectionDialog.title'),
      );

      if (result != null && mounted) {
        if (_resetUI) await _clearLayoutPreferences();
        await _prefs.addRecentWorkspace(result);
        widget.onFolderSelected(Directory(result));
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _selectFolder(String path) async {
    if (_resetUI) await _clearLayoutPreferences();
    await _prefs.addRecentWorkspace(path);
    widget.onFolderSelected(Directory(path));
  }

  Future<void> _clearLayoutPreferences() async {
    _prefs.clearLayoutState();
    await _prefs.save();
  }

  Future<void> _removeFromRecent(String path) async {
    await _prefs.removeRecentWorkspace(path);
    setState(() {
      _recentFolders = _prefs.startupPreferences.recentWorkspaces
          .where((p) => Directory(p).existsSync())
          .toList();
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final scope = textScope.scope;

    return Scaffold(
      backgroundColor: isDark ? const Color(0xFF1E1E1E) : Colors.grey[100],
      body: Center(
        child: Container(
          width: 600,
          padding: const EdgeInsets.all(48),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header
              Row(
                children: [
                  Icon(
                    Icons.code,
                    size: 48,
                    color: isDark ? Colors.blue[300] : Colors.blue[700],
                  ),
                  const SizedBox(width: 16),
                  TomText(
                    tomId: 'start.appNameText',
                    scope: scope,
                    style: theme.textTheme.headlineLarge?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              TomText(
                tomId: 'start.taglineText',
                scope: scope,
                style: theme.textTheme.titleMedium?.copyWith(
                  color: Colors.grey[500],
                ),
              ),
              const SizedBox(height: 48),

              // Start section
              TomText(
                tomId: 'start.titleText',
                scope: scope,
                style: theme.textTheme.titleLarge,
              ),
              const SizedBox(height: 16),
              _ActionButton(
                icon: Icons.folder_open,
                label: textScope.text('start.openFolderTile.label'),
                subtitle: textScope.text('start.openFolderTile.subtitle'),
                grade: textScope.auth('start.openFolderTile'),
                isLoading: _isLoading,
                onTap: _browseFolder,
                isDark: isDark,
              ),
              const SizedBox(height: 8),
              TomCheckboxListTile(
                tomId: 'start.resetUiCheckbox',
                scope: scope,
                dense: true,
                contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                controlAffinity: ListTileControlAffinity.leading,
                title: Text(
                  textScope.text('start.resetUiCheckbox.label'),
                  style: const TextStyle(fontSize: 13),
                ),
                subtitle: Text(
                  textScope.text('start.resetUiCheckbox.subtitle'),
                  style: const TextStyle(fontSize: 11),
                ),
                value: _resetUI,
                onChanged: (v) => setState(() => _resetUI = v ?? false),
              ),

              // Recent folders
              if (_recentFolders.isNotEmpty) ...[
                const SizedBox(height: 32),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    TomText(
                      tomId: 'quickAccess.titleText',
                      scope: scope,
                      style: theme.textTheme.titleLarge,
                    ),
                    if (_prefsLoaded)
                      TomText(
                        tomId: 'quickAccess.maxText',
                        scope: scope,
                        params: {'max': _prefs.maxRecentWorkspaces},
                        style: TextStyle(fontSize: 12, color: Colors.grey[500]),
                      ),
                  ],
                ),
                const SizedBox(height: 16),
                ..._recentFolders.map(
                  (path) => _RecentFolderItem(
                    path: path,
                    onTap: () => _selectFolder(path),
                    onRemove: () => _removeFromRecent(path),
                    isDark: isDark,
                    textScope: textScope,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// A start tile with its words read by its owner and its own grade: not
/// built for none, inactive under the not-permitted tooltip when the user
/// may not run it.
class _ActionButton extends StatefulWidget {
  final IconData icon;
  final String label;
  final String subtitle;
  final TomAuthState grade;
  final bool isLoading;
  final VoidCallback onTap;
  final bool isDark;

  const _ActionButton({
    required this.icon,
    required this.label,
    required this.subtitle,
    required this.grade,
    required this.isLoading,
    required this.onTap,
    required this.isDark,
  });

  @override
  State<_ActionButton> createState() => _ActionButtonState();
}

class _ActionButtonState extends State<_ActionButton> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    final grade = ForgeAuthGrade.narrow(context, widget.grade);
    if (!grade.isVisible) return const SizedBox.shrink();
    final active = grade.isInteractive;
    final tile = MouseRegion(
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      cursor: active ? SystemMouseCursors.click : SystemMouseCursors.basic,
      child: GestureDetector(
        onTap: widget.isLoading || !active ? null : widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: _isHovered
                ? (widget.isDark ? Colors.grey[800] : Colors.white)
                : (widget.isDark ? Colors.grey[850] : Colors.grey[200]),
            borderRadius: BorderRadius.circular(8),
            boxShadow: _isHovered
                ? [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.1),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ]
                : null,
          ),
          child: Row(
            children: [
              widget.isLoading
                  ? const SizedBox(
                      width: 24,
                      height: 24,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Icon(
                      widget.icon,
                      size: 24,
                      color: widget.isDark
                          ? Colors.blue[300]
                          : Colors.blue[700],
                    ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.label,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w500,
                        color: widget.isDark ? Colors.white : Colors.black87,
                      ),
                    ),
                    Text(
                      widget.subtitle,
                      style: TextStyle(fontSize: 13, color: Colors.grey[500]),
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right, color: Colors.grey[500]),
            ],
          ),
        ),
      ),
    );
    return active
        ? tile
        : Tooltip(message: forgeNotPermittedTooltip(), child: tile);
  }
}

/// A folder of Quick Access (`quickAccess.folderTile`, graded on its own:
/// not built for none, inactive when the user may not open it) with its
/// remove button.
class _RecentFolderItem extends StatefulWidget {
  final String path;
  final VoidCallback onTap;
  final VoidCallback? onRemove;
  final bool isDark;
  final ForgeTextScope textScope;

  const _RecentFolderItem({
    required this.path,
    required this.onTap,
    this.onRemove,
    required this.isDark,
    required this.textScope,
  });

  @override
  State<_RecentFolderItem> createState() => _RecentFolderItemState();
}

/// The folder name a recent workspace's tile shows: the last segment of the
/// host path [path]. On Windows ([windows], default the host's) both `\`
/// and `/` separate; elsewhere only `/`. A trailing separator is ignored.
String workspaceFolderName(String path, {bool? windows}) {
  final separators = (windows ?? Platform.isWindows)
      ? RegExp(r'[\\/]')
      : RegExp('/');
  final segments = path.split(separators).where((s) => s.isNotEmpty);
  return segments.isEmpty ? path : segments.last;
}

class _RecentFolderItemState extends State<_RecentFolderItem> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    final folderName = workspaceFolderName(widget.path);
    final grade = ForgeAuthGrade.narrow(
      context,
      widget.textScope.auth('quickAccess.folderTile'),
    );
    if (!grade.isVisible) return const SizedBox.shrink();
    final active = grade.isInteractive;

    final item = MouseRegion(
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      cursor: active ? SystemMouseCursors.click : SystemMouseCursors.basic,
      child: GestureDetector(
        onTap: active ? widget.onTap : null,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: _isHovered
                ? (widget.isDark ? Colors.grey[800] : Colors.grey[200])
                : null,
            borderRadius: BorderRadius.circular(4),
          ),
          child: Row(
            children: [
              Icon(
                Icons.folder,
                size: 18,
                color: widget.isDark ? Colors.grey[400] : Colors.grey[600],
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      folderName,
                      style: TextStyle(
                        fontSize: 14,
                        color: widget.isDark ? Colors.white : Colors.black87,
                      ),
                    ),
                    Text(
                      widget.path,
                      style: TextStyle(fontSize: 12, color: Colors.grey[500]),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              if (_isHovered && widget.onRemove != null)
                TomIconButton(
                  tomId: 'quickAccess.removeIconButton',
                  scope: widget.textScope.scope,
                  icon: Icon(Icons.close, size: 16, color: Colors.grey[500]),
                  onPressed: widget.onRemove,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(
                    minWidth: 24,
                    minHeight: 24,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
    return active
        ? item
        : Tooltip(message: forgeNotPermittedTooltip(), child: item);
  }
}
