import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart';
import 'package:tom_flutter_ui/tom_flutter_ui.dart' show TomTextField;
import 'package:tom_forge_core/tom_forge_core.dart' show ForgePanelLocation;
import 'package:tom_forge_kit/tom_forge_kit.dart';

/// A VS Code-style command palette overlay.
///
/// Shows a searchable list of available commands/actions: those of [api]'s
/// action registry and of its modules ([forgeKitModulesOf]), with their
/// shortcuts, and the palette's own (close, toggle the left and right
/// panel). It works on the kit alone.
class ForgeCommandPalette extends StatefulWidget {
  static bool debugEnabled = false;

  /// The application's API.
  final ForgeKitApi api;
  final VoidCallback onDismiss;

  /// Shows or hides a side panel (Toggle Left / Right Panel); null runs the
  /// application's `forge.toggleLeftPanel` / `forge.toggleRightPanel`
  /// actions instead.
  final void Function(ForgePanelLocation location)? onTogglePanel;

  /// The scope the palette's texts are read and its own commands graded
  /// under: its module's; null: the scope it is constructed in.
  final ForgeTextScope? textScope;

  const ForgeCommandPalette({
    super.key,
    required this.api,
    required this.onDismiss,
    this.onTogglePanel,
    this.textScope,
  });

  /// The command palette an application asks for with [request] (what
  /// [forgeCommandPaletteModule] contributes, for the all and actions
  /// modes).
  factory ForgeCommandPalette.fromRequest(
    ForgeQuickOpenRequest request, {
    Key? key,
    ForgeTextScope? textScope,
  }) => ForgeCommandPalette(
    key: key,
    textScope: textScope,
    api: request.api,
    onDismiss: request.onDismiss,
  );

  @override
  State<ForgeCommandPalette> createState() => _ForgeCommandPaletteState();
}

class _ForgeCommandPaletteState extends State<ForgeCommandPalette> {
  // The scope it was constructed in, when no module scope is given.
  late final ForgeTextScope _textScope = widget.textScope ?? ForgeTextScope();

  final _searchController = TextEditingController();
  final _focusNode = FocusNode();
  final _listFocusNode = FocusNode();
  List<_CommandItem> _allCommands = [];
  List<_CommandItem> _filteredCommands = [];
  int _selectedIndex = 0;

  @override
  void initState() {
    super.initState();
    _buildCommandList();
    _filteredCommands = _allCommands;
    _focusNode.requestFocus();
  }

  void _buildCommandList() {
    try {
      if (ForgeCommandPalette.debugEnabled) {
        debugPrint('[ForgeCommandPalette] building command list');
      }

      final commandsById = <String, _CommandItem>{};

      // An action the user may not see is not listed; one he may see but
      // not run is listed greyed out and does nothing (UI authorization).
      _CommandItem itemOf(ForgeAction action) {
        final binding = widget.api.shortcuts.getBinding(action.id);
        final shortcutText = binding != null
            ? binding.displayString
            : _formatShortcut(action.defaultShortcut);
        return _CommandItem(
          id: action.id,
          label: action.label,
          shortcut: shortcutText,
          icon: action.icon ?? Icons.play_arrow,
          notPermitted: !forgeActionPermitted(action),
          onExecute: () {
            if (!forgeActionMayRun(action, where: 'commandPalette')) return;
            if (!widget.api.executeAction(action.id)) {
              action.execute({});
            }
          },
        );
      }

      for (final action in widget.api.actionRegistry.allActions) {
        if (forgeActionAuth(action).isVisible) {
          commandsById[action.id] = itemOf(action);
        }
      }

      // Include module actions that may not yet be in registry.
      for (final module
          in forgeKitModulesOf(widget.api)?.allKitModules ??
              const <ForgeKitModule>[]) {
        for (final action in forgeModuleActions(module)) {
          if (!forgeActionAuth(action).isVisible) continue;
          commandsById.putIfAbsent(action.id, () => itemOf(action));
        }
      }

      // Add built-in commands: elements of the palette, graded by their
      // own ids (UI authorization).
      final textScope = _textScope;
      final closeGrade = textScope.auth('commands.closePaletteAction');
      final leftGrade = textScope.auth('commands.toggleLeftPanelAction');
      final rightGrade = textScope.auth('commands.toggleRightPanelAction');
      final commands = <_CommandItem>[
        ...commandsById.values,
        if (closeGrade.isVisible)
        _CommandItem(
          id: 'palette.close',
          label: textScope.text('commands.closePaletteAction.label'),
          notPermitted: !closeGrade.isInteractive,
          shortcut: 'Escape',
          icon: Icons.close,
          onExecute: widget.onDismiss,
        ),
        if (leftGrade.isVisible)
        _CommandItem(
          id: 'view.toggleLeftPanel',
          label: textScope.text('commands.toggleLeftPanelAction.label'),
          notPermitted: !leftGrade.isInteractive,
          shortcut: _primaryLabel(LogicalKeyboardKey.keyL),
          icon: Icons.view_sidebar,
          onExecute: () {
            _togglePanel(ForgePanelLocation.left, 'forge.toggleLeftPanel');
            widget.onDismiss();
          },
        ),
        if (rightGrade.isVisible)
        _CommandItem(
          id: 'view.toggleRightPanel',
          label: textScope.text('commands.toggleRightPanelAction.label'),
          notPermitted: !rightGrade.isInteractive,
          shortcut: _primaryLabel(LogicalKeyboardKey.keyR),
          icon: Icons.view_sidebar_outlined,
          onExecute: () {
            _togglePanel(ForgePanelLocation.right, 'forge.toggleRightPanel');
            widget.onDismiss();
          },
        ),
      ];

      _allCommands = commands;

      if (ForgeCommandPalette.debugEnabled) {
        debugPrint('[ForgeCommandPalette] command count: ${_allCommands.length}');
      }
    } catch (error, stackTrace) {
      debugPrint('[ForgeCommandPalette] build list failed: $error');
      debugPrint('$stackTrace');
      rethrow;
    }
  }

  void _togglePanel(ForgePanelLocation location, String actionId) {
    final toggle = widget.onTogglePanel;
    if (toggle != null) {
      toggle(location);
    } else {
      widget.api.executeAction(actionId);
    }
  }

  String? _formatShortcut(ForgeShortcutKey? key) {
    if (key == null) return null;

    final parts = <String>[];
    final mac = defaultTargetPlatform == TargetPlatform.macOS;
    if (key.control && mac) parts.add('⌃');
    if (key.primaryModifier || (key.control && !mac)) {
      parts.add(mac ? '⌘' : 'Ctrl');
    }
    if (key.alt) parts.add('Alt');
    if (key.shift) parts.add('Shift');
    parts.add(_formatKey(key.key));
    return parts.join('+');
  }

  String _primaryLabel(LogicalKeyboardKey key) {
    final modifier =
        defaultTargetPlatform == TargetPlatform.macOS ? '⌘' : 'Ctrl';
    return '$modifier+${_formatKey(key)}';
  }

  String _formatKey(LogicalKeyboardKey key) {
    // Return readable key name
    final label = key.keyLabel;
    if (label.isNotEmpty) return label.toUpperCase();
    return key.debugName ?? '?';
  }

  void _filterCommands(String query) {
    setState(() {
      if (query.isEmpty) {
        _filteredCommands = _allCommands;
      } else {
        final lowerQuery = query.toLowerCase();
        _filteredCommands = _allCommands.where((cmd) {
          return cmd.label.toLowerCase().contains(lowerQuery) ||
              cmd.id.toLowerCase().contains(lowerQuery);
        }).toList();
      }
      _selectedIndex = 0;
    });
  }

  void _executeSelected() {
    if (_filteredCommands.isNotEmpty && _selectedIndex < _filteredCommands.length) {
      final cmd = _filteredCommands[_selectedIndex];
      if (cmd.notPermitted) return;
      cmd.onExecute();
      widget.onDismiss();
    }
  }

  void _moveSelection(int delta) {
    setState(() {
      _selectedIndex = (_selectedIndex + delta).clamp(0, _filteredCommands.length - 1);
    });
  }

  KeyEventResult _handleKeyEvent(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;

    if (event.logicalKey == LogicalKeyboardKey.escape) {
      widget.onDismiss();
      return KeyEventResult.handled;
    }

    if (event.logicalKey == LogicalKeyboardKey.arrowDown) {
      _moveSelection(1);
      return KeyEventResult.handled;
    }

    if (event.logicalKey == LogicalKeyboardKey.arrowUp) {
      _moveSelection(-1);
      return KeyEventResult.handled;
    }

    if (event.logicalKey == LogicalKeyboardKey.enter) {
      _executeSelected();
      return KeyEventResult.handled;
    }

    return KeyEventResult.ignored;
  }

  @override
  void dispose() {
    _searchController.dispose();
    _focusNode.dispose();
    _listFocusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return GestureDetector(
      onTap: widget.onDismiss,
      behavior: HitTestBehavior.opaque,
      child: Container(
        color: Colors.black54,
        child: Align(
          alignment: const Alignment(0, -0.3),
          child: GestureDetector(
            onTap: () {}, // Prevent dismiss when tapping palette
            child: FocusScope(
              autofocus: true,
              child: Focus(
              onKeyEvent: _handleKeyEvent,
              child: Container(
                width: 500,
                constraints: const BoxConstraints(maxHeight: 400),
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF252526) : Colors.white,
                  borderRadius: BorderRadius.circular(8),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.3),
                      blurRadius: 16,
                      offset: const Offset(0, 8),
                    ),
                  ],
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Search field
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        border: Border(
                          bottom: BorderSide(
                            color: isDark ? Colors.grey[700]! : Colors.grey[300]!,
                          ),
                        ),
                      ),
                      // A hint-only field: its hint is read from the
                      // resource, it shows no label.
                      child: TomTextField(
                        tomId: 'palette.commandSearchField',
                        scope: _textScope.scope,
                        authorizer: ForgeAuthGrade.authorizer(context),
                        controller: _searchController,
                        focusNode: _focusNode,
                        style: TextStyle(
                          color: isDark ? Colors.white : Colors.black,
                          fontSize: 14,
                        ),
                        decoration: InputDecoration(
                          hintStyle: TextStyle(
                            color: isDark ? Colors.grey[500] : Colors.grey[600],
                          ),
                          prefixIcon: Icon(
                            Icons.search,
                            color: isDark ? Colors.grey[500] : Colors.grey[600],
                            size: 20,
                          ),
                          border: InputBorder.none,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 12,
                          ),
                        ),
                        onChanged: _filterCommands,
                        onSubmitted: (_) => _executeSelected(),
                      ),
                    ),
                    // Command list
                    Flexible(
                      child: ListView.builder(
                        shrinkWrap: true,
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        itemCount: _filteredCommands.length,
                        itemBuilder: (context, index) {
                          final cmd = _filteredCommands[index];
                          final isSelected = index == _selectedIndex;

                          final row = InkWell(
                            key: ValueKey('forge.palette.${cmd.id}'),
                            onTap: cmd.notPermitted
                                ? null
                                : () {
                                    cmd.onExecute();
                                    widget.onDismiss();
                                  },
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 8,
                              ),
                              color: isSelected
                                  ? (isDark
                                      ? const Color(0xFF094771)
                                      : Colors.blue.withValues(alpha: 0.1))
                                  : null,
                              child: Row(
                                children: [
                                  Icon(
                                    cmd.icon,
                                    size: 18,
                                    color: isDark
                                        ? Colors.grey[400]
                                        : Colors.grey[700],
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Text(
                                      cmd.label,
                                      style: TextStyle(
                                        color: cmd.notPermitted
                                            ? Colors.grey[600]
                                            : isDark
                                            ? Colors.white
                                            : Colors.black,
                                        fontSize: 13,
                                      ),
                                    ),
                                  ),
                                  if (cmd.shortcut != null)
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 6,
                                        vertical: 2,
                                      ),
                                      decoration: BoxDecoration(
                                        color: isDark
                                            ? Colors.grey[700]
                                            : Colors.grey[200],
                                        borderRadius: BorderRadius.circular(4),
                                      ),
                                      child: Text(
                                        cmd.shortcut!,
                                        style: TextStyle(
                                          color: isDark
                                              ? Colors.grey[400]
                                              : Colors.grey[600],
                                          fontSize: 11,
                                          fontFamily: 'monospace',
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          );
                          return cmd.notPermitted
                              ? Tooltip(
                                  message: forgeNotPermittedTooltip(),
                                  child: row,
                                )
                              : row;
                        },
                      ),
                    ),
                    if (_filteredCommands.isEmpty)
                      Padding(
                        padding: const EdgeInsets.all(16),
                        child: Text(
                          _textScope.text('palette.noCommandsText.label'),
                          style: TextStyle(
                            color: isDark ? Colors.grey[500] : Colors.grey[600],
                            fontSize: 13,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CommandItem {
  final String id;
  final String label;
  final String? shortcut;
  final IconData icon;
  final VoidCallback onExecute;

  /// Whether the user sees the command but may not run it: its row is
  /// greyed out with the not-permitted tooltip and does nothing.
  final bool notPermitted;

  _CommandItem({
    required this.id,
    required this.label,
    this.shortcut,
    required this.icon,
    required this.onExecute,
    this.notPermitted = false,
  });
}
