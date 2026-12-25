import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:tom_flutter_ui/tom_flutter_ui.dart';
import '../text/forge_shell_scope.dart';

import 'package:tom_forge_shared_ui/tom_forge_shared_ui.dart';
import 'package:tom_forge_kit/tom_forge_kit.dart';
import '../components/forge_editor_choice.dart';
import 'forge_drag_data.dart';

/// Callback for when a tab is dropped onto this tab bar from another panel.
/// [isCopy] is true when SHIFT was held during the drop (copy semantics).
typedef EditorDropCallback = void Function(ForgeEditor editor, {bool isCopy});

/// Callback for when a view section is dropped onto the editor tab bar.
typedef ViewDropCallback = void Function(SectionDragData data);

/// Callback for when a panel tab is dropped onto the editor tab bar.
typedef PanelTabDropCallback = void Function(PanelTabDragData data);

/// Tab bar for the editor area.
///
/// Shows open editor tabs with file name, dirty indicator (*),
/// close button, and active tab highlight. Tabs can be dragged
/// between panels.
class ForgeEditorTabBar extends StatefulWidget {
  final List<ForgeEditor> editors;
  final ForgeEditor? activeEditor;
  final ValueChanged<ForgeEditor> onSelect;
  final ValueChanged<ForgeEditor> onClose;

  /// Called when an editor tab from another panel is dropped here.
  final EditorDropCallback? onEditorDropped;

  /// Called when a view section is dropped here from a side/bottom panel.
  final ViewDropCallback? onViewDropped;

  /// Called when a panel tab is dropped here from a side/bottom panel.
  final PanelTabDropCallback? onPanelTabDropped;

  /// Called when "Close Others" is selected (receives list to close).
  final void Function(List<ForgeEditor>)? onCloseMultiple;

  /// Called when "Edit Action Bar" is selected.
  final ValueChanged<ForgeEditor>? onEditActionBar;

  /// Index of the panel this tab bar belongs to (for drag identity).
  final int panelIndex;

  /// The editor picker the tab menu's **Open With ▸** submenu is built from
  /// ([forgeOpenWithMenuEntry]): drawn when the tab's file has more than one
  /// editor, an editor chosen opening in this tab bar's panel. Null draws no
  /// submenu.
  final ForgeEditorPicker? editorPicker;

  const ForgeEditorTabBar({
    super.key,
    required this.editors,
    this.activeEditor,
    required this.onSelect,
    required this.onClose,
    this.onEditorDropped,
    this.onViewDropped,
    this.onPanelTabDropped,
    this.onCloseMultiple,
    this.onEditActionBar,
    this.panelIndex = 0,
    this.editorPicker,
  });

  @override
  State<ForgeEditorTabBar> createState() => _ForgeEditorTabBarState();
}

class _ForgeEditorTabBarState extends State<ForgeEditorTabBar> {
  ForgeEditor? _hoveredEditor;
  ForgeEditor? _hoveredCloseEditor;
  bool _isDragOver = false;
  final FocusNode _focusNode = FocusNode();

  /// Editor whose tab is currently expanded to show action icons.
  ForgeEditor? _expandedEditor;

  /// Timer that fires after 2 seconds of hover to expand the tab.
  Timer? _expandTimer;

  @override
  void dispose() {
    _focusNode.dispose();
    _expandTimer?.cancel();
    super.dispose();
  }

  void _handleKeyEvent(KeyEvent event) {
    if (event is! KeyDownEvent) return;
    final editors = widget.editors;
    if (editors.isEmpty) return;

    final activeIdx = widget.activeEditor != null
        ? editors.indexOf(widget.activeEditor!)
        : -1;

    if (event.logicalKey == LogicalKeyboardKey.arrowLeft) {
      final next = (activeIdx - 1).clamp(0, editors.length - 1);
      widget.onSelect(editors[next]);
    } else if (event.logicalKey == LogicalKeyboardKey.arrowRight) {
      final next = (activeIdx + 1).clamp(0, editors.length - 1);
      widget.onSelect(editors[next]);
    } else if (event.logicalKey == LogicalKeyboardKey.delete ||
        event.logicalKey == LogicalKeyboardKey.backspace) {
      if (activeIdx >= 0) {
        widget.onClose(editors[activeIdx]);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      container: true,
      label: context.shellTextScope.text('editorTabs.tabsMessage.text'),
      child: KeyboardListener(
        focusNode: _focusNode,
        onKeyEvent: _handleKeyEvent,
        child: DragTarget<ForgeDragData>(
      onWillAcceptWithDetails: (details) {
        final accepted = switch (details.data) {
          TabDragData d => d.sourcePanelIndex != widget.panelIndex,
          SectionDragData _ => true, // Accept view drops from side panels
          PanelTabDragData _ => true, // Accept panel tab drops to middle
        };
        if (accepted) setState(() => _isDragOver = true);
        return accepted;
      },
      onLeave: (_) => setState(() => _isDragOver = false),
      onAcceptWithDetails: (details) {
        setState(() => _isDragOver = false);
        switch (details.data) {
          case TabDragData data:
            final isCopy = HardwareKeyboard.instance.logicalKeysPressed
                .contains(LogicalKeyboardKey.shiftLeft) ||
                HardwareKeyboard.instance.logicalKeysPressed
                .contains(LogicalKeyboardKey.shiftRight);
            widget.onEditorDropped?.call(data.editor, isCopy: isCopy);
          case SectionDragData data:
            widget.onViewDropped?.call(data);
          case PanelTabDragData data:
            widget.onPanelTabDropped?.call(data);
        }
      },
      builder: (context, candidateData, rejectedData) {
        final shellTheme = Theme.of(context).extension<ForgeShellTheme>();
        return AnimatedContainer(
          duration: ForgeAnimations.dropZoneFade,
          height: 32,
          decoration: BoxDecoration(
            color: _isDragOver
                ? (shellTheme?.dropZoneHighlight ?? theme.colorScheme.primary.withValues(alpha: 0.2))
                : theme.colorScheme.surface,
            border: _isDragOver
                ? Border(
                    bottom: BorderSide(
                      color: shellTheme?.dropZoneValid ?? theme.colorScheme.primary,
                      width: 2,
                    ),
                  )
                : null,
          ),
          child: Row(
            children: [
              Expanded(
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  primary: false,
                  physics: const ClampingScrollPhysics(),
                  children: [
                    for (final editor in widget.editors)
                      _buildTab(context, editor),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    ),
    ),
    );
  }

  Widget _buildTab(BuildContext context, ForgeEditor editor) {
    final isActive = editor == widget.activeEditor;
    final isHovered = _hoveredEditor == editor;
    final isCloseHovered = _hoveredCloseEditor == editor;
    final theme = Theme.of(context);
    final tabBackground = isActive
        ? theme.colorScheme.surfaceContainerHighest
        : (isHovered
            ? theme.colorScheme.surfaceContainer.withValues(alpha: 0.45)
            : Colors.transparent);

    final closeColor = isCloseHovered
        ? theme.colorScheme.error
        : theme.colorScheme.onSurface.withValues(alpha: 0.55);

    final tabContent = MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) {
        setState(() => _hoveredEditor = editor);
        // Start 2-second timer for tab expansion if editor has header actions.
        if (editor.headerActions.isNotEmpty) {
          _expandTimer?.cancel();
          _expandTimer = Timer(const Duration(seconds: 2), () {
            if (mounted && _hoveredEditor == editor) {
              setState(() => _expandedEditor = editor);
            }
          });
        }
      },
      onExit: (_) => setState(() {
        if (_hoveredEditor == editor) {
          _hoveredEditor = null;
        }
        if (_hoveredCloseEditor == editor) {
          _hoveredCloseEditor = null;
        }
        if (_expandedEditor == editor) {
          _expandedEditor = null;
        }
        _expandTimer?.cancel();
      }),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () => widget.onSelect(editor),
          hoverColor: theme.colorScheme.surfaceContainer.withValues(alpha: 0.35),
          child: AnimatedContainer(
            duration: ForgeAnimations.tabTransition,
            curve: ForgeAnimations.tabCurve,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: BoxDecoration(
              color: tabBackground,
              border: isActive
                  ? Border(
                      top: BorderSide(
                        color: theme.colorScheme.primary,
                        width: 2,
                      ),
                    )
                  : Border(
                      top: BorderSide(
                        color: Colors.transparent,
                        width: 2,
                      ),
                    ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(editor.icon, size: 14),
                const SizedBox(width: 6),
                ValueListenableBuilder<String>(
                  valueListenable: editor.title,
                  builder: (context, title, _) {
                    return ValueListenableBuilder<bool>(
                      valueListenable: editor.isDirty,
                      builder: (context, isDirty, _) {
                        // The tab's accessible identity lives on the title:
                        // one merged node carrying the editor name (label),
                        // its selected state, and the active/inactive hint.
                        // The close button stays a separate actionable node.
                        return MergeSemantics(
                          child: Semantics(
                            selected: isActive,
                            hint: isActive
                                ? context.shellTextScope.text(
                                    'editorTabs.activeTabMessage.text',
                                  )
                                : context.shellTextScope.text(
                                    'editorTabs.tabMessage.text',
                                  ),
                            child: Text(
                              isDirty ? '$title *' : title,
                              style: theme.textTheme.bodySmall?.copyWith(
                                fontWeight: isActive
                                    ? FontWeight.bold
                                    : FontWeight.normal,
                              ),
                            ),
                          ),
                        );
                      },
                    );
                  },
                ),
                const SizedBox(width: 6),
                // Show action icons when tab is expanded (after 2s hover)
                if (_expandedEditor == editor)
                  for (final action
                      in editor.headerActions.where(forgeActionListed))
                    Padding(
                      padding: const EdgeInsets.only(right: 2),
                      child: Tooltip(
                        message: forgeActionPermitted(action)
                            ? action.label
                            : forgeNotPermittedTooltip(),
                        child: InkResponse(
                          radius: 12,
                          onTap:
                              forgeActionPermitted(action) &&
                                  action.isEnabled()
                              ? () => forgeRunHeaderAction(action)
                              : null,
                          child: Icon(
                            action.icon ?? Icons.play_arrow,
                            size: 14,
                            color:
                                forgeActionPermitted(action) &&
                                    action.isEnabled()
                                ? theme.colorScheme.onSurface
                                    .withValues(alpha: 0.6)
                                : theme.colorScheme.onSurface
                                    .withValues(alpha: 0.2),
                          ),
                        ),
                      ),
                    ),
                MouseRegion(
                  cursor: SystemMouseCursors.click,
                  onEnter: (_) => setState(() => _hoveredCloseEditor = editor),
                  onExit: (_) => setState(() {
                    if (_hoveredCloseEditor == editor) {
                      _hoveredCloseEditor = null;
                    }
                  }),
                  child: TomTooltip(
                    tomId: 'editorTabs.closeTooltip',
                    scope: context.shellScope,
                    child: InkResponse(
                      radius: 14,
                      onTap: () => widget.onClose(editor),
                      child: AnimatedContainer(
                        duration: ForgeAnimations.tabTransition,
                        curve: ForgeAnimations.tabCurve,
                        padding: const EdgeInsets.all(2),
                        decoration: BoxDecoration(
                          color: isCloseHovered
                              ? theme.colorScheme.errorContainer
                                  .withValues(alpha: 0.35)
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Icon(
                          Icons.close,
                          size: 14,
                          color: closeColor,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    // Wrap tab in Draggable for cross-panel tab moves. The tab's accessible
    // identity (name, selected state, active/inactive hint) lives on the
    // merged title node inside `tabContent`; the outer widget only adds the
    // context-menu gesture and drag behavior, so it carries no Semantics of
    // its own (a second label node here would duplicate the title node).
    return GestureDetector(
      onSecondaryTapUp: (details) => _showTabContextMenu(
        details.globalPosition,
        editor,
      ),
      child: Draggable<TabDragData>(
        data: TabDragData(editor: editor, sourcePanelIndex: widget.panelIndex),
        feedback: MouseRegion(
          cursor: SystemMouseCursors.grabbing,
          child: Material(
            elevation: 4,
            borderRadius: BorderRadius.circular(4),
            child: Opacity(
              opacity: 0.85,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(editor.icon, size: 14, color: theme.colorScheme.onSurface),
                    const SizedBox(width: 6),
                    ValueListenableBuilder<String>(
                      valueListenable: editor.title,
                      builder: (context, title, _) => Text(
                        title,
                        style: theme.textTheme.bodySmall,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        childWhenDragging: Opacity(
          opacity: 0.35,
          child: tabContent,
        ),
        child: tabContent,
      ),
    );
  }

  /// Shows the tab context menu.
  Future<void> _showTabContextMenu(
    Offset globalPosition,
    ForgeEditor editor,
  ) async {
    final overlay =
        Overlay.of(context).context.findRenderObject() as RenderBox?;
    if (overlay == null) return;

    final editors = widget.editors;
    final editorIndex = editors.indexOf(editor);
    final hasOthers = editors.length > 1;
    final hasToRight = editorIndex >= 0 && editorIndex < editors.length - 1;

    // Open With ▸ for a file with more than one editor; an editor chosen
    // opens in this panel.
    final picker = widget.editorPicker;
    ForgeContextMenuEntry? openWith;
    if (picker != null) {
      final choices = await picker.choicesFor(ForgeContentItem(editor.uri));
      if (!mounted) return;
      openWith = forgeOpenWithMenuEntry(
        picker,
        choices,
        open: (choice) => picker.runOpen(
          choices.item,
          choices.gradeOf(choice),
          () => choice is ForgeEditorChoice
              ? choice.open(editor.uri, middlePanelIndex: widget.panelIndex)
              : choice.open(editor.uri),
        ),
      );
    }

    // The shell's scope, read before the menu's route takes over.
    final scope = context.shellScope;
    final selected = await showMenu<Object>(
      context: context,
      position: RelativeRect.fromRect(
        Rect.fromLTWH(globalPosition.dx, globalPosition.dy, 1, 1),
        Offset.zero & overlay.size,
      ),
      items: [
        TomPopupMenuItem<String>(
          tomId: 'editorTabs.closeMenuItem',
          scope: scope,
          value: 'close',
          child: TomText(tomId: 'editorTabs.closeMenuItem', scope: scope),
        ),
        TomPopupMenuItem<String>(
          tomId: 'editorTabs.closeOthersMenuItem',
          scope: scope,
          value: 'closeOthers',
          enabled: hasOthers,
          child: TomText(tomId: 'editorTabs.closeOthersMenuItem', scope: scope),
        ),
        TomPopupMenuItem<String>(
          tomId: 'editorTabs.closeToRightMenuItem',
          scope: scope,
          value: 'closeToRight',
          enabled: hasToRight,
          child: TomText(tomId: 'editorTabs.closeToRightMenuItem', scope: scope),
        ),
        const PopupMenuDivider(),
        TomPopupMenuItem<String>(
          tomId: 'editorTabs.closeAllMenuItem',
          scope: scope,
          value: 'closeAll',
          child: TomText(tomId: 'editorTabs.closeAllMenuItem', scope: scope),
        ),
        if (openWith != null) ...[
          const PopupMenuDivider(),
          ...forgeContextMenuItems([openWith]),
        ],
        const PopupMenuDivider(),
        TomPopupMenuItem<String>(
          tomId: 'editorTabs.editActionBarMenuItem',
          scope: scope,
          value: 'editActionBar',
          child: TomText(tomId: 'editorTabs.editActionBarMenuItem', scope: scope),
        ),
      ],
    );

    if (!mounted || selected == null) return;
    if (selected is ForgeContextMenuEntry) {
      await runForgeContextMenuEntry(
        context,
        selected,
        globalPosition: globalPosition,
      );
      return;
    }

    switch (selected) {
      case 'close':
        widget.onClose(editor);
      case 'closeOthers':
        final toClose = editors.where((e) => e != editor).toList();
        if (widget.onCloseMultiple != null) {
          widget.onCloseMultiple!(toClose);
        } else {
          for (final e in toClose) {
            widget.onClose(e);
          }
        }
      case 'closeToRight':
        if (editorIndex >= 0) {
          final toClose = editors.sublist(editorIndex + 1);
          if (widget.onCloseMultiple != null) {
            widget.onCloseMultiple!(toClose);
          } else {
            for (final e in toClose) {
              widget.onClose(e);
            }
          }
        }
      case 'closeAll':
        if (widget.onCloseMultiple != null) {
          widget.onCloseMultiple!(List.from(editors));
        } else {
          for (final e in List.from(editors)) {
            widget.onClose(e);
          }
        }
      case 'editActionBar':
        widget.onEditActionBar?.call(editor);
    }
  }
}
