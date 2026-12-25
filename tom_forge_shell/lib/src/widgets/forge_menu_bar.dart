import 'package:material_ui/material_ui.dart';
import 'package:tom_forge_core/tom_forge_core.dart';
import 'package:tom_forge_kit/tom_forge_kit.dart';
import 'package:tom_forge_shared_ui/tom_forge_shared_ui.dart'
    show ForgeNotPermitted;

import 'package:tom_flutter_ui/tom_flutter_ui.dart';

import '../adapters/tom_forge_shell_module.dart';
import '../text/forge_shell_scope.dart';
import '../defaults/default_shell_api.dart';
import '../defaults/default_system_state.dart';

/// A VS Code-style menu bar with File | Edit | View | Help menus.
class ForgeMenuBar extends StatelessWidget {
  static const String _actionFileNew = 'file.new';
  static const String _actionFileOpenFolder = 'file.openFolder';
  static const String _actionFileSave = 'file.save';
  static const String _actionFileSaveAll = 'file.saveAll';
  static const String _actionFileClose = 'file.close';
  static const String _actionEditCut = 'edit.cut';
  static const String _actionEditCopy = 'edit.copy';
  static const String _actionEditPaste = 'edit.paste';
  static const String _actionEditFind = 'edit.find';
  static const String _actionEditReplace = 'edit.replace';
  static const String _actionEditUndo = 'edit.undo';
  static const String _actionEditRedo = 'edit.redo';

  final DefaultShellApi shellApi;
  final VoidCallback onCommandPalette;
  final VoidCallback? onSettings;
  final ThemeMode currentThemeMode;
  final ValueChanged<ThemeMode>? onThemeModeChanged;

  /// Whether the High Contrast item is checked.
  final bool highContrast;

  /// Called with the new value when High Contrast is toggled.
  final ValueChanged<bool>? onHighContrastChanged;

  const ForgeMenuBar({
    super.key,
    required this.shellApi,
    required this.onCommandPalette,
    this.onSettings,
    this.currentThemeMode = ThemeMode.dark,
    this.onThemeModeChanged,
    this.highContrast = false,
    this.onHighContrastChanged,
  });

  DefaultSystemState get _systemState =>
      shellApi.systemState as DefaultSystemState;

  /// The authorization grade of the registered action [actionId]
  /// ([forgeActionAuth]); full for an id nothing is registered under. Read
  /// while the bar builds, so a refresh shows on the next build.
  TomAuthState _auth(String actionId) {
    final action = shellApi.actionRegistry.getAction(actionId);
    return action == null ? TomAuthState.full : forgeActionAuth(action);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Container(
      height: 28,
      color: isDark ? const Color(0xFF3C3C3C) : const Color(0xFFE8E8E8),
      child: Row(
        children: [
          const SizedBox(width: 8),
          _MenuButton(
            tomId: 'menu.fileMenuItem',
            items: [
              _MenuItem(
                auth: _auth(_actionFileNew),
                tomId: 'menu.file.newFileMenuItem',
                shortcut: '⌘N',
                onTap: () => _executeActionOrInform(
                  context,
                  _actionFileNew,
                  const ForgeText.id('menu.file.newFileMenuItem.label'),
                ),
              ),
              _MenuItem(
                auth: _auth(_actionFileOpenFolder),
                tomId: 'menu.file.openFolderMenuItem',
                shortcut: '⌘O',
                onTap: () => _executeActionOrInform(
                  context,
                  _actionFileOpenFolder,
                  const ForgeText.id('menu.names.openFolderText.label'),
                ),
              ),
              const _MenuDivider(),
              _MenuItem(
                auth: _auth(_actionFileSave),
                tomId: 'menu.file.saveMenuItem',
                shortcut: '⌘S',
                onTap: () => _executeActionOrInform(
                  context,
                  _actionFileSave,
                  const ForgeText.id('menu.file.saveMenuItem.label'),
                ),
              ),
              _MenuItem(
                auth: _auth(_actionFileSaveAll),
                tomId: 'menu.file.saveAllMenuItem',
                shortcut: '⇧⌘S',
                onTap: () => _executeActionOrInform(
                  context,
                  _actionFileSaveAll,
                  const ForgeText.id('menu.file.saveAllMenuItem.label'),
                ),
              ),
              const _MenuDivider(),
              _MenuItem(
                auth: _auth(_actionFileClose),
                tomId: 'menu.file.closeEditorMenuItem',
                shortcut: '⌘W',
                onTap: () => _executeActionOrInform(
                  context,
                  _actionFileClose,
                  const ForgeText.id('menu.file.closeEditorMenuItem.label'),
                ),
              ),
              const _MenuDivider(),
              _MenuItem(
                tomId: 'menu.file.settingsMenuItem',
                shortcut: '⌘,',
                onTap:
                    onSettings ??
                    () => _showNotImplemented(
                      context,
                      const ForgeText.id('menu.names.settingsText.label'),
                    ),
              ),
            ],
            isDark: isDark,
          ),
          _MenuButton(
            tomId: 'menu.editMenuItem',
            items: [
              _MenuItem(
                auth: _auth(_actionEditUndo),
                tomId: 'menu.edit.undoMenuItem',
                shortcut: '⌘Z',
                onTap: () => _executeActionOrInform(
                  context,
                  _actionEditUndo,
                  const ForgeText.id('menu.edit.undoMenuItem.label'),
                ),
              ),
              _MenuItem(
                auth: _auth(_actionEditRedo),
                tomId: 'menu.edit.redoMenuItem',
                shortcut: '⇧⌘Z',
                onTap: () => _executeActionOrInform(
                  context,
                  _actionEditRedo,
                  const ForgeText.id('menu.edit.redoMenuItem.label'),
                ),
              ),
              const _MenuDivider(),
              _MenuItem(
                auth: _auth(_actionEditCut),
                tomId: 'menu.edit.cutMenuItem',
                shortcut: '⌘X',
                onTap: () => _executeActionOrInform(
                  context,
                  _actionEditCut,
                  const ForgeText.id('menu.edit.cutMenuItem.label'),
                ),
              ),
              _MenuItem(
                auth: _auth(_actionEditCopy),
                tomId: 'menu.edit.copyMenuItem',
                shortcut: '⌘C',
                onTap: () => _executeActionOrInform(
                  context,
                  _actionEditCopy,
                  const ForgeText.id('menu.edit.copyMenuItem.label'),
                ),
              ),
              _MenuItem(
                auth: _auth(_actionEditPaste),
                tomId: 'menu.edit.pasteMenuItem',
                shortcut: '⌘V',
                onTap: () => _executeActionOrInform(
                  context,
                  _actionEditPaste,
                  const ForgeText.id('menu.edit.pasteMenuItem.label'),
                ),
              ),
              const _MenuDivider(),
              _MenuItem(
                auth: _auth(_actionEditFind),
                tomId: 'menu.edit.findMenuItem',
                shortcut: '⌘F',
                onTap: () => _executeActionOrInform(
                  context,
                  _actionEditFind,
                  const ForgeText.id('menu.edit.findMenuItem.label'),
                ),
              ),
              _MenuItem(
                auth: _auth(_actionEditReplace),
                tomId: 'menu.edit.replaceMenuItem',
                shortcut: '⌥⌘F',
                onTap: () => _executeActionOrInform(
                  context,
                  _actionEditReplace,
                  const ForgeText.id('menu.edit.replaceMenuItem.label'),
                ),
              ),
            ],
            isDark: isDark,
          ),
          _MenuButton(
            tomId: 'menu.viewMenuItem',
            items: [
              _MenuItem(
                tomId: 'menu.view.commandPaletteMenuItem',
                shortcut: '⌘P',
                onTap: onCommandPalette,
              ),
              const _MenuDivider(),
              _MenuItem(
                tomId: 'menu.view.toggleLeftPanelMenuItem',
                shortcut: '⌘L',
                onTap: () =>
                    shellApi.layout.togglePanel(ForgePanelLocation.left),
              ),
              _MenuItem(
                tomId: 'menu.view.toggleRightPanelMenuItem',
                shortcut: '⌘R',
                onTap: () =>
                    shellApi.layout.togglePanel(ForgePanelLocation.right),
              ),
              const _MenuDivider(),
              _MenuItem(
                tomId: 'menu.view.middlePanel1MenuItem',
                shortcut: '⌘1',
                onTap: () {
                  if (_systemState.middlePanelCount > 0) {
                    shellApi.layout.setActiveMiddlePanelIndex(0);
                  }
                  _systemState.setFocusedPanelLocation(
                    ForgePanelLocation.middle,
                  );
                },
              ),
              _MenuItem(
                tomId: 'menu.view.middlePanel2MenuItem',
                shortcut: '⌘2',
                onTap: () {
                  if (_systemState.middlePanelCount > 1) {
                    shellApi.layout.setActiveMiddlePanelIndex(1);
                  }
                  _systemState.setFocusedPanelLocation(
                    ForgePanelLocation.middle,
                  );
                },
              ),
              _MenuItem(
                tomId: 'menu.view.middlePanel3MenuItem',
                shortcut: '⌘3',
                onTap: () {
                  if (_systemState.middlePanelCount > 2) {
                    shellApi.layout.setActiveMiddlePanelIndex(2);
                  }
                  _systemState.setFocusedPanelLocation(
                    ForgePanelLocation.middle,
                  );
                },
              ),
              _MenuItem(
                tomId: 'menu.view.middlePanel4MenuItem',
                shortcut: '⌘4',
                onTap: () {
                  if (_systemState.middlePanelCount > 3) {
                    shellApi.layout.setActiveMiddlePanelIndex(3);
                  }
                  _systemState.setFocusedPanelLocation(
                    ForgePanelLocation.middle,
                  );
                },
              ),
              const _MenuDivider(),
              const _MenuSubHeader(tomId: 'menu.view.appearanceText'),
              _MenuItem(
                tomId: 'menu.view.darkThemeMenuItem',
                shortcut: currentThemeMode == ThemeMode.dark ? '✓' : '',
                onTap: () => onThemeModeChanged?.call(ThemeMode.dark),
              ),
              _MenuItem(
                tomId: 'menu.view.lightThemeMenuItem',
                shortcut: currentThemeMode == ThemeMode.light ? '✓' : '',
                onTap: () => onThemeModeChanged?.call(ThemeMode.light),
              ),
              _MenuItem(
                tomId: 'menu.view.systemThemeMenuItem',
                shortcut: currentThemeMode == ThemeMode.system ? '✓' : '',
                onTap: () => onThemeModeChanged?.call(ThemeMode.system),
              ),
              _MenuItem(
                tomId: 'menu.view.highContrastMenuItem',
                shortcut: highContrast ? '✓' : '',
                onTap: () => onHighContrastChanged?.call(!highContrast),
              ),
            ],
            isDark: isDark,
          ),
          _MenuButton(
            tomId: 'menu.goMenuItem',
            items: [
              _actionItem(
                tomId: 'menu.go.backMenuItem',
                actionId: TomForgeShellModule.navigateBackActionId,
              ),
              _actionItem(
                tomId: 'menu.go.forwardMenuItem',
                actionId: TomForgeShellModule.navigateForwardActionId,
              ),
              const _MenuDivider(),
              _MenuItem(
                tomId: 'menu.go.goToFileMenuItem',
                shortcut: '⌘P',
                onTap: onCommandPalette,
              ),
              _MenuItem(
                tomId: 'menu.go.goToSymbolMenuItem',
                onTap: () => _showNotImplemented(
                  context,
                  const ForgeText.id('menu.names.goToSymbolText.label'),
                ),
              ),
              _MenuItem(
                tomId: 'menu.go.goToLineMenuItem',
                onTap: () => _showNotImplemented(
                  context,
                  const ForgeText.id('menu.names.goToLineText.label'),
                ),
              ),
            ],
            isDark: isDark,
          ),
          _MenuButton(
            tomId: 'menu.toolsMenuItem',
            items: _buildToolsMenuItems(context),
            isDark: isDark,
          ),
          _MenuButton(
            tomId: 'menu.helpMenuItem',
            items: [
              _MenuItem(
                tomId: 'menu.help.welcomeMenuItem',
                onTap: () => _showNotImplemented(
                  context,
                  const ForgeText.id('menu.help.welcomeMenuItem.label'),
                ),
              ),
              _MenuItem(
                tomId: 'menu.help.documentationMenuItem',
                onTap: () => _showNotImplemented(
                  context,
                  const ForgeText.id('menu.help.documentationMenuItem.label'),
                ),
              ),
              const _MenuDivider(),
              _MenuItem(
                tomId: 'menu.help.aboutMenuItem',
                onTap: () => _showAbout(context),
              ),
            ],
            isDark: isDark,
          ),
          const Spacer(),
        ],
      ),
    );
  }

  List<_MenuItemBase> _buildToolsMenuItems(BuildContext context) {
    final grouped = <String, List<ForgeAction>>{};

    for (final module in shellApi.modules.allKitModules) {
      final actions =
          forgeModuleActions(module)
              .where((action) => action.menu == ForgeMenuLocation.tools)
              .where(forgeActionListed)
              .toList(growable: false)
            ..sort((a, b) {
              final priority = a.priority.compareTo(b.priority);
              if (priority != 0) return priority;
              return a.label.compareTo(b.label);
            });
      if (actions.isNotEmpty) {
        grouped[module.displayName] = actions;
      }
    }

    if (grouped.isEmpty) {
      return [
        _MenuItem(
          tomId: 'menu.tools.noToolsMenuItem',
          onTap: () => _showNotImplemented(
            context,
            const ForgeText.id('menu.toolsMenuItem.label'),
          ),
        ),
      ];
    }

    final items = <_MenuItemBase>[];
    var groupIndex = 0;
    final showModuleHeaders = grouped.length > 1;

    for (final entry in grouped.entries) {
      if (groupIndex > 0) {
        items.add(const _MenuDivider());
      }
      if (showModuleHeaders) {
        items.add(_MenuSubHeader(label: entry.key));
      }
      for (final action in entry.value) {
        items.add(
          _MenuItem(
            auth: forgeActionAuth(action),
            label: action.label,
            onTap: () => _executeActionOrInform(
              context,
              action.id,
              ForgeText.literal(action.label),
            ),
          ),
        );
      }
      groupIndex++;
    }

    return items;
  }

  /// Runs [actionId]; when nothing ran, says that [name] (the entry's
  /// caption) is unavailable.
  void _executeActionOrInform(
    BuildContext context,
    String actionId,
    ForgeText name,
  ) {
    final executed = shellApi.executeAction(actionId);
    if (executed) {
      return;
    }

    ScaffoldMessenger.of(context).showSnackBar(
      TomSnackBar(
        content: Text(
          context.shellTextScope.text(
            'menu.unavailableMessage.text',
            params: {'name': name},
          ),
        ),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  /// A menu entry running the shell action [actionId], showing the key the
  /// shell's table binds it to.
  _MenuItem _actionItem({required String tomId, required String actionId}) =>
      _MenuItem(
        auth: _auth(actionId),
        tomId: tomId,
        shortcut: shellApi.shortcuts
            .getBinding(actionId)
            ?.key
            .toDisplayString(),
        onTap: () => shellApi.executeAction(actionId),
      );

  void _showNotImplemented(BuildContext context, ForgeText feature) {
    ScaffoldMessenger.of(context).showSnackBar(
      TomSnackBar(
        content: Text(
          context.shellTextScope.text(
            'menu.notImplementedMessage.text',
            params: {'feature': feature},
          ),
        ),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  void _showAbout(BuildContext context) {
    final scope = context.shellScope;
    showDialog(
      context: context,
      builder: (context) => TomAlertDialog(
        tomId: 'menu.about.aboutDialog',
        scope: scope,
        content: TomText(tomId: 'menu.about.descriptionText', scope: scope),
        actions: [
          TomTextButton(
            tomId: 'common.okButton',
            scope: scope,
            onPressed: () => Navigator.pop(context),
          ),
        ],
      ),
    );
  }
}

class _MenuButton extends StatefulWidget {
  /// The id of the menu's title (a `MenuItem` element of the shell).
  final String tomId;
  final List<_MenuItemBase> items;
  final bool isDark;

  const _MenuButton({
    required this.tomId,
    required this.items,
    required this.isDark,
  });

  @override
  State<_MenuButton> createState() => _MenuButtonState();
}

class _MenuButtonState extends State<_MenuButton> {
  static OverlayEntry? _currentOverlay;
  static _MenuButtonState? _currentButton;

  bool _isHovered = false;
  bool _isOpen = false;

  void _showMenu() {
    _hideCurrentMenu();

    final overlay = Overlay.of(context);
    // The overlay is above the scaffold: the shell's scope goes with it.
    final textScope = context.shellTextScope;
    final renderBox = context.findRenderObject() as RenderBox;
    final position = renderBox.localToGlobal(Offset.zero);

    _currentOverlay = OverlayEntry(
      builder: (context) => _MenuOverlay(
        position: Offset(position.dx, position.dy + 28),
        items: widget.items,
        textScope: textScope,
        isDark: widget.isDark,
        onDismiss: _hideMenu,
      ),
    );

    overlay.insert(_currentOverlay!);
    _currentButton = this;
    setState(() => _isOpen = true);
  }

  void _hideMenu() {
    if (_currentOverlay != null) {
      _currentOverlay!.remove();
      _currentOverlay = null;
    }
    if (_currentButton == this) {
      _currentButton = null;
      if (mounted) {
        setState(() => _isOpen = false);
      }
    }
  }

  static void _hideCurrentMenu() {
    if (_currentOverlay != null) {
      _currentOverlay!.remove();
      _currentOverlay = null;
    }
    if (_currentButton != null && _currentButton!.mounted) {
      _currentButton!.setState(() => _currentButton!._isOpen = false);
    }
    _currentButton = null;
  }

  @override
  Widget build(BuildContext context) {
    final isActive = _isHovered || _isOpen;

    return MouseRegion(
      onEnter: (_) {
        setState(() => _isHovered = true);
        // If another menu is open, switch to this one
        if (_currentOverlay != null && _currentButton != this) {
          _showMenu();
        }
      },
      onExit: (_) => setState(() => _isHovered = false),
      child: GestureDetector(
        onTap: () {
          if (_isOpen) {
            _hideMenu();
          } else {
            _showMenu();
          }
        },
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          height: 28,
          alignment: Alignment.center,
          color: isActive
              ? (widget.isDark ? Colors.grey[600] : Colors.grey[300])
              : null,
          child: TomText(
            tomId: widget.tomId,
            scope: context.shellScope,
            style: TextStyle(
              color: widget.isDark ? Colors.white : Colors.black87,
              fontSize: 13,
            ),
          ),
        ),
      ),
    );
  }
}

/// [items] without the entries whose action the user may not see, and
/// without the dividers that would then stand first, last or doubled.
List<_MenuItemBase> _permittedItems(
  List<_MenuItemBase> items,
  ForgeTextScope textScope,
) {
  final out = <_MenuItemBase>[];
  for (final item in items) {
    if (item is _MenuItem && !item.gradeUnder(textScope).isVisible) continue;
    if (item is _MenuDivider && (out.isEmpty || out.last is _MenuDivider)) {
      continue;
    }
    out.add(item);
  }
  while (out.isNotEmpty && out.last is _MenuDivider) {
    out.removeLast();
  }
  return out;
}

class _MenuOverlay extends StatelessWidget {
  final Offset position;
  final List<_MenuItemBase> items;

  /// The shell's text scope, which the entries are read and graded under.
  final ForgeTextScope textScope;
  final bool isDark;
  final VoidCallback onDismiss;

  const _MenuOverlay({
    required this.position,
    required this.items,
    required this.textScope,
    required this.isDark,
    required this.onDismiss,
  });

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        // Dismiss layer
        Positioned.fill(
          child: GestureDetector(
            onTap: onDismiss,
            behavior: HitTestBehavior.opaque,
            child: Container(color: Colors.transparent),
          ),
        ),
        // Menu
        Positioned(
          left: position.dx,
          top: position.dy,
          child: Material(
            elevation: 8,
            borderRadius: BorderRadius.circular(4),
            color: isDark ? const Color(0xFF252526) : Colors.white,
            child: IntrinsicWidth(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: _permittedItems(items, textScope).map((item) {
                  if (item is _MenuDivider) {
                    return Divider(
                      height: 1,
                      color: isDark ? Colors.grey[700] : Colors.grey[300],
                    );
                  }
                  if (item is _MenuSubHeader) {
                    return Padding(
                      padding: const EdgeInsets.only(
                        left: 20,
                        right: 20,
                        top: 6,
                        bottom: 2,
                      ),
                      child: _caption(
                        tomId: item.tomId,
                        label: item.label,
                        scope: textScope.scope,
                        style: TextStyle(
                          color: isDark ? Colors.grey[500] : Colors.grey[600],
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          letterSpacing: 0.5,
                        ),
                      ),
                    );
                  }
                  final menuItem = item as _MenuItem;
                  final permitted = menuItem
                      .gradeUnder(textScope)
                      .isInteractive;
                  return ForgeNotPermitted(
                    notPermitted: !permitted,
                    child: _MenuItemWidget(
                      item: menuItem,
                      scope: textScope.scope,
                      isDark: isDark,
                      onTap: permitted
                          ? () {
                              onDismiss();
                              menuItem.onTap();
                            }
                          : null,
                    ),
                  );
                }).toList(),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _MenuItemWidget extends StatefulWidget {
  final _MenuItem item;

  /// The shell's scope, which a fixed entry's caption is read under.
  final TomScope scope;
  final bool isDark;

  /// Runs the item; null: the item is drawn greyed out.
  final VoidCallback? onTap;

  const _MenuItemWidget({
    required this.item,
    required this.scope,
    required this.isDark,
    required this.onTap,
  });

  @override
  State<_MenuItemWidget> createState() => _MenuItemWidgetState();
}

class _MenuItemWidgetState extends State<_MenuItemWidget> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
          color: _isHovered && widget.onTap != null
              ? (widget.isDark
                    ? const Color(0xFF094771)
                    : Colors.blue.withValues(alpha: 0.1))
              : null,
          child: Row(
            children: [
              _caption(
                tomId: widget.item.tomId,
                label: widget.item.label,
                scope: widget.scope,
                style: TextStyle(
                  color: widget.onTap == null
                      ? (widget.isDark ? Colors.grey[600] : Colors.grey[500])
                      : (widget.isDark ? Colors.white : Colors.black87),
                  fontSize: 13,
                ),
              ),
              const SizedBox(width: 40),
              if (widget.item.shortcut != null)
                Text(
                  widget.item.shortcut!,
                  style: TextStyle(
                    color: widget.isDark ? Colors.grey[500] : Colors.grey[600],
                    fontSize: 12,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

abstract class _MenuItemBase {
  const _MenuItemBase();
}

/// The caption of a menu entry or sub header: a fixed one of the shell by
/// its id ([tomId]), one that comes from data (an action's label, a
/// module's name) as it is ([label]).
Widget _caption({
  required String? tomId,
  required String? label,
  required TomScope scope,
  required TextStyle style,
}) => tomId != null
    ? TomText(tomId: tomId, scope: scope, style: style)
    : Text(label ?? '', style: style);

class _MenuItem extends _MenuItemBase {
  /// The id of a fixed entry of the shell (a `MenuItem` element).
  final String? tomId;

  /// The caption of an entry made from data (an action's label).
  final String? label;
  final String? shortcut;
  final VoidCallback onTap;

  /// The grade of the action the item runs: an item of grade none is not
  /// drawn, one of disabled or read is drawn greyed out with the
  /// not-permitted tooltip and does nothing.
  final TomAuthState auth;

  _MenuItem({
    this.tomId,
    this.label,
    this.shortcut,
    required this.onTap,
    this.auth = TomAuthState.full,
  }) : assert((tomId == null) != (label == null)),
       super();

  /// The entry's grade: its action's, narrowed by the grade of the entry
  /// itself under the shell's scope (a fixed entry is an element of the
  /// shell's package).
  TomAuthState gradeUnder(ForgeTextScope textScope) {
    final id = tomId;
    return id == null ? auth : auth.narrow(textScope.auth(id));
  }
}

class _MenuDivider extends _MenuItemBase {
  const _MenuDivider() : super();
}

class _MenuSubHeader extends _MenuItemBase {
  /// The id of a fixed heading of the shell (a `Text` element).
  final String? tomId;

  /// A heading made from data (a module's name).
  final String? label;
  const _MenuSubHeader({this.tomId, this.label})
    : assert((tomId == null) != (label == null)),
      super();
}
