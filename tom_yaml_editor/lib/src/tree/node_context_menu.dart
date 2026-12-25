import 'package:material_ui/material_ui.dart';
import 'package:tom_editors_shared/tom_editors_shared.dart';

import '../yaml_editor_theme.dart';
import 'editor_trail.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart'
    show TomAuthState, TomTexts;

import '../text/yaml_editor_texts.dart';

/// Context menu actions available for map entry nodes.
enum MapContextAction {
  /// Expand this node.
  expand,

  /// Collapse this node.
  collapse,

  /// Expand this subtree recursively.
  expandAll,

  /// Collapse this subtree recursively.
  collapseAll,

  /// Move this key one position up within its parent map.
  moveUp,

  /// Move this key one position down within its parent map.
  moveDown,

  /// Insert a new key above the current key.
  insertKeyAbove,

  /// Insert a new key below the current key.
  insertKeyBelow,

  /// Remove this key.
  removeKey,

  /// Edit value as raw YAML.
  inspectAsYaml,

  /// Add a new key to this map value (the value at this entry is itself a map).
  addKey,
}

/// Context menu actions available for list item nodes.
enum ListContextAction {
  /// Expand this node.
  expand,

  /// Collapse this node.
  collapse,

  /// Expand this subtree recursively.
  expandAll,

  /// Collapse this subtree recursively.
  collapseAll,

  /// Move item up one position.
  moveUp,

  /// Move item down one position.
  moveDown,

  /// Move item to the top of the list.
  moveToTop,

  /// Move item to the bottom of the list.
  moveToBottom,

  /// Insert a new item above this one.
  insertAbove,

  /// Insert a new item below this one.
  insertBelow,

  /// Duplicate this item.
  duplicate,

  /// Remove this item.
  remove,

  /// Add a key to this container item (when the item is a map).
  addKey,
}

/// Shows a context menu for a map entry node.
///
/// Returns the selected [MapContextAction], or null if dismissed. While
/// [isReadOnly] the menu keeps expanding, collapsing and the inspector; the
/// items that change the document are left out, or shown disabled with
/// [readOnlyTooltip] when one is given.
/// Integration actions (from [ForgeEditorIntegration.supportedActions])
/// are executed directly via `onTap` and return null.
Future<MapContextAction?> showMapContextMenu({
  required BuildContext context,
  required Offset position,
  required YamlEditorTheme theme,
  required List<String> suggestedKeys,
  List<ForgeAction>? integrationActions,
  bool canRemove = true,
  bool canInspect = false,
  bool canExpand = false,
  bool isExpanded = false,
  bool canExpandAll = false,
  bool canCollapseAll = false,
  bool canMoveUp = false,
  bool canMoveDown = false,
  bool canAddKey = false,
  bool isReadOnly = false,
  String? readOnlyTooltip,
}) async {
  trailEvent(
    'mapContextMenu: open canAddKey=$canAddKey isReadOnly=$isReadOnly',
  );
  final texts = YamlEditorTexts.of(context);
  final showChanging = !isReadOnly || readOnlyTooltip != null;
  PopupMenuItem<MapContextAction>? changing(
    MapContextAction value,
    IconData icon,
    String label,
    TomAuthState grade,
    Color color, {
    bool enabled = true,
  }) =>
      _menuItem(
        texts: texts,
        value: value,
        icon: icon,
        label: label,
        grade: grade,
        color: color,
        enabled: enabled && !isReadOnly,
        tooltip: isReadOnly ? readOnlyTooltip : null,
      );

  // An item graded none is null, and dropped before the menu is shown.
  var items = <PopupMenuEntry<MapContextAction>?>[];

  if (canExpand) {
    items.add(
      _menuItem(
        texts: texts,
        value: isExpanded ? MapContextAction.collapse : MapContextAction.expand,
        icon: isExpanded ? Icons.unfold_less : Icons.unfold_more,
        label: isExpanded
            ? texts.text('mapMenu.collapseMenuItem.label')
            : texts.text('mapMenu.expandMenuItem.label'),
        grade: isExpanded
            ? texts.auth('mapMenu.collapseMenuItem')
            : texts.auth('mapMenu.expandMenuItem'),
        color: theme.colors.keyColor,
      ),
    );
  }

  if (canExpandAll || canCollapseAll) {
    items.add(
      _menuItem(
        texts: texts,
        value: MapContextAction.expandAll,
        icon: Icons.unfold_more,
        label: texts.text('mapMenu.expandAllMenuItem.label'),
        grade: texts.auth('mapMenu.expandAllMenuItem'),
        color: theme.colors.keyColor,
        enabled: canExpandAll,
      ),
    );
    items.add(
      _menuItem(
        texts: texts,
        value: MapContextAction.collapseAll,
        icon: Icons.unfold_less,
        label: texts.text('mapMenu.collapseAllMenuItem.label'),
        grade: texts.auth('mapMenu.collapseAllMenuItem'),
        color: theme.colors.keyColor,
        enabled: canCollapseAll,
      ),
    );
  }

  if (items.isNotEmpty) {
    items.add(const PopupMenuDivider(height: 4));
  }

  if (showChanging) {
    // Reorder actions (only when the parent map has more than one key)
    if (canMoveUp || canMoveDown) {
      items.addAll([
        changing(
          MapContextAction.moveUp,
          Icons.arrow_upward,
          texts.text('mapMenu.moveUpMenuItem.label'),
          texts.auth('mapMenu.moveUpMenuItem'),
          theme.colors.keyColor,
          enabled: canMoveUp,
        ),
        changing(
          MapContextAction.moveDown,
          Icons.arrow_downward,
          texts.text('mapMenu.moveDownMenuItem.label'),
          texts.auth('mapMenu.moveDownMenuItem'),
          theme.colors.keyColor,
          enabled: canMoveDown,
        ),
        const PopupMenuDivider(height: 4),
      ]);
    }

    items.addAll([
      changing(
        MapContextAction.insertKeyAbove,
        Icons.arrow_upward,
        texts.text('mapMenu.insertKeyAboveMenuItem.label'),
        texts.auth('mapMenu.insertKeyAboveMenuItem'),
        theme.structureColors.addButton,
      ),
      changing(
        MapContextAction.insertKeyBelow,
        Icons.arrow_downward,
        texts.text('mapMenu.insertKeyBelowMenuItem.label'),
        texts.auth('mapMenu.insertKeyBelowMenuItem'),
        theme.structureColors.addButton,
      ),
      const PopupMenuDivider(height: 4),
    ]);

    if (canAddKey) {
      items.addAll([
        changing(
          MapContextAction.addKey,
          Icons.add,
          texts.text('mapMenu.addKeyMenuItem.label'),
          texts.auth('mapMenu.addKeyMenuItem'),
          theme.structureColors.addButton,
        ),
        const PopupMenuDivider(height: 4),
      ]);
    }

    if (canRemove) {
      items.add(
        changing(
          MapContextAction.removeKey,
          Icons.delete_outline,
          texts.text('mapMenu.removeMenuItem.label'),
          texts.auth('mapMenu.removeMenuItem'),
          theme.structureColors.removeButton,
        ),
      );
    }
  }

  if (canInspect) {
    items.add(_menuItem(
      texts: texts,
      value: MapContextAction.inspectAsYaml,
      icon: Icons.code,
      label: texts.text('mapMenu.editAsYamlMenuItem.label'),
      grade: texts.auth('mapMenu.editAsYamlMenuItem'),
      color: theme.colors.hintColor,
    ));
  }

  // Integration actions (self-executing, return null when selected)
  final filteredActions = integrationActions
      ?.where((a) => a.showInContextMenu && a.isEnabled())
      .toList();
  if (filteredActions != null && filteredActions.isNotEmpty) {
    items.add(const PopupMenuDivider(height: 4));
    for (final action in filteredActions) {
      items.add(_integrationMenuItem<MapContextAction>(
        action: action,
        color: theme.colors.keyColor,
      ));
    }
  }

  final entries = [...items.nonNulls];
  _dropTrailingDivider(entries);
  if (entries.isEmpty) return null;

  return showMenu<MapContextAction>(
    context: context,
    position: RelativeRect.fromLTRB(
      position.dx,
      position.dy,
      position.dx + 1,
      position.dy + 1,
    ),
    items: entries,
  );
}

/// Shows a context menu for a list item node.
///
/// Returns the selected [ListContextAction], or null if dismissed. While
/// [isReadOnly] the menu keeps expanding and collapsing; the items that
/// change the document are left out, or shown disabled with
/// [readOnlyTooltip] when one is given.
/// Integration actions (from [ForgeEditorIntegration.supportedActions])
/// are executed directly via `onTap` and return null.
Future<ListContextAction?> showListContextMenu({
  required BuildContext context,
  required Offset position,
  required YamlEditorTheme theme,
  required int currentIndex,
  required int listLength,
  List<ForgeAction>? integrationActions,
  bool canExpand = false,
  bool isExpanded = false,
  bool canExpandAll = false,
  bool canCollapseAll = false,
  bool isReadOnly = false,
  String? readOnlyTooltip,
  bool isContainer = false,
}) async {
  var isFirst = currentIndex == 0;
  var isLast = currentIndex == listLength - 1;
  final texts = YamlEditorTexts.of(context);
  final showChanging = !isReadOnly || readOnlyTooltip != null;
  PopupMenuItem<ListContextAction>? changing(
    ListContextAction value,
    IconData icon,
    String label,
    TomAuthState grade,
    Color color, {
    bool enabled = true,
  }) =>
      _menuItem(
        texts: texts,
        value: value,
        icon: icon,
        label: label,
        grade: grade,
        color: color,
        enabled: enabled && !isReadOnly,
        tooltip: isReadOnly ? readOnlyTooltip : null,
      );

  // An item graded none is null, and dropped before the menu is shown.
  var items = <PopupMenuEntry<ListContextAction>?>[
    if (canExpand)
      _menuItem(
        texts: texts,
        value:
            isExpanded ? ListContextAction.collapse : ListContextAction.expand,
        icon: isExpanded ? Icons.unfold_less : Icons.unfold_more,
        label: isExpanded
            ? texts.text('listMenu.collapseMenuItem.label')
            : texts.text('listMenu.expandMenuItem.label'),
        grade: isExpanded
            ? texts.auth('listMenu.collapseMenuItem')
            : texts.auth('listMenu.expandMenuItem'),
        color: theme.colors.keyColor,
      ),
    if (canExpandAll || canCollapseAll)
      _menuItem(
        texts: texts,
        value: ListContextAction.expandAll,
        icon: Icons.unfold_more,
        label: texts.text('listMenu.expandAllMenuItem.label'),
        grade: texts.auth('listMenu.expandAllMenuItem'),
        color: theme.colors.keyColor,
        enabled: canExpandAll,
      ),
    if (canExpandAll || canCollapseAll)
      _menuItem(
        texts: texts,
        value: ListContextAction.collapseAll,
        icon: Icons.unfold_less,
        label: texts.text('listMenu.collapseAllMenuItem.label'),
        grade: texts.auth('listMenu.collapseAllMenuItem'),
        color: theme.colors.keyColor,
        enabled: canCollapseAll,
      ),
    if (canExpand || canExpandAll || canCollapseAll)
      const PopupMenuDivider(height: 4),
    if (showChanging) ...[
      // Reorder actions
      changing(
        ListContextAction.moveUp,
        Icons.arrow_upward,
        texts.text('listMenu.moveUpMenuItem.label'),
        texts.auth('listMenu.moveUpMenuItem'),
        theme.colors.keyColor,
        enabled: !isFirst,
      ),
      changing(
        ListContextAction.moveDown,
        Icons.arrow_downward,
        texts.text('listMenu.moveDownMenuItem.label'),
        texts.auth('listMenu.moveDownMenuItem'),
        theme.colors.keyColor,
        enabled: !isLast,
      ),
      changing(
        ListContextAction.moveToTop,
        Icons.vertical_align_top,
        texts.text('listMenu.moveToTopMenuItem.label'),
        texts.auth('listMenu.moveToTopMenuItem'),
        theme.colors.keyColor,
        enabled: !isFirst,
      ),
      changing(
        ListContextAction.moveToBottom,
        Icons.vertical_align_bottom,
        texts.text('listMenu.moveToBottomMenuItem.label'),
        texts.auth('listMenu.moveToBottomMenuItem'),
        theme.colors.keyColor,
        enabled: !isLast,
      ),

      const PopupMenuDivider(height: 4),

      // Insert actions
      changing(
        ListContextAction.insertAbove,
        Icons.add,
        texts.text('listMenu.insertAboveMenuItem.label'),
        texts.auth('listMenu.insertAboveMenuItem'),
        theme.structureColors.addButton,
      ),
      changing(
        ListContextAction.insertBelow,
        Icons.add,
        texts.text('listMenu.insertBelowMenuItem.label'),
        texts.auth('listMenu.insertBelowMenuItem'),
        theme.structureColors.addButton,
      ),
      changing(
        ListContextAction.duplicate,
        Icons.copy,
        texts.text('listMenu.duplicateMenuItem.label'),
        texts.auth('listMenu.duplicateMenuItem'),
        theme.structureColors.addButton,
      ),

      const PopupMenuDivider(height: 4),

      // Remove
      changing(
        ListContextAction.remove,
        Icons.delete_outline,
        texts.text('listMenu.removeMenuItem.label'),
        texts.auth('listMenu.removeMenuItem'),
        theme.structureColors.removeButton,
      ),

      // Add key (only for container map items)
      if (isContainer) ...[
        const PopupMenuDivider(height: 4),
        changing(
          ListContextAction.addKey,
          Icons.add,
          texts.text('listMenu.addKeyMenuItem.label'),
          texts.auth('listMenu.addKeyMenuItem'),
          theme.structureColors.addButton,
        ),
      ],
    ],
  ];

  // Integration actions (self-executing, return null when selected)
  final filteredActions = integrationActions
      ?.where((a) => a.showInContextMenu && a.isEnabled())
      .toList();
  if (filteredActions != null && filteredActions.isNotEmpty) {
    items.add(const PopupMenuDivider(height: 4));
    for (final action in filteredActions) {
      items.add(_integrationMenuItem<ListContextAction>(
        action: action,
        color: theme.colors.keyColor,
      ));
    }
  }

  final entries = [...items.nonNulls];
  _dropTrailingDivider(entries);
  if (entries.isEmpty) return null;

  return showMenu<ListContextAction>(
    context: context,
    position: RelativeRect.fromLTRB(
      position.dx,
      position.dy,
      position.dx + 1,
      position.dy + 1,
    ),
    items: entries,
  );
}

/// Helper to show a key selection sub-menu for insert operations.
Future<String?> showKeySelectionMenu({
  required BuildContext context,
  required Offset position,
  required List<String> keys,
}) async {
  if (keys.isEmpty) return null;
  if (keys.length == 1) return keys.first;

  return showMenu<String>(
    context: context,
    position: RelativeRect.fromLTRB(
      position.dx,
      position.dy,
      position.dx + 1,
      position.dy + 1,
    ),
    items: keys.map((key) {
      return PopupMenuItem<String>(
        value: key,
        height: 32,
        child: Text(key, style: const TextStyle(fontSize: 12)),
      );
    }).toList(),
  );
}

/// A menu left with nothing after its last divider (the read-only menu
/// without the items that change the document) ends without it.
void _dropTrailingDivider<T>(List<PopupMenuEntry<T>> items) {
  while (items.isNotEmpty && items.last is PopupMenuDivider) {
    items.removeLast();
  }
}

/// A menu item; [tooltip], when given, says why a disabled item may not be
/// chosen.
PopupMenuItem<T>? _menuItem<T>({
  required TomTexts texts,
  required T value,
  required IconData icon,
  required String label,
  TomAuthState grade = TomAuthState.full,
  Color? color,
  bool enabled = true,
  String? tooltip,
}) {
  // An element of the editor: left out for none, disabled under the
  // not-permitted text below full.
  if (!grade.isVisible) return null;
  if (!grade.isInteractive) {
    enabled = false;
    tooltip = texts.text('editor.notPermittedText.label');
  }
  final row = Row(
    children: [
      Icon(icon, size: 16, color: enabled ? color : null),
      const SizedBox(width: 8),
      Text(
        label,
        style: TextStyle(fontSize: 12, color: enabled ? null : Colors.grey),
      ),
    ],
  );
  return PopupMenuItem<T>(
    value: value,
    height: 32,
    enabled: enabled,
    child: tooltip == null ? row : Tooltip(message: tooltip, child: row),
  );
}

/// Creates a menu item for a [ForgeAction] that self-executes on tap.
///
/// Returns `null` value so the caller's enum-based handler ignores it.
/// The action is executed via `onTap` before the menu closes.
PopupMenuItem<T> _integrationMenuItem<T>({
  required ForgeAction action,
  Color? color,
}) {
  return PopupMenuItem<T>(
    value: null as T,
    height: 32,
    onTap: () {
      trailEvent('contextMenu: integration action ${action.id}');
      action.execute({});
    },
    child: Row(
      children: [
        Icon(action.icon ?? Icons.play_arrow, size: 16, color: color),
        const SizedBox(width: 8),
        Text(
          action.label,
          style: const TextStyle(fontSize: 12),
        ),
      ],
    ),
  );
}
