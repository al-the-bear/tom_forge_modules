import 'dart:async';
import 'dart:ui' show AppExitResponse, AppExitType;

import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:tom_configuration_ui/tom_configuration_ui.dart'
    show ForgeConfigurationLabels;
import 'package:tom_forge_core/tom_forge_core.dart';
import 'package:tom_editors_shared/text_types.dart' show StandardEditingActions;
import 'package:tom_file_system/tom_file_system.dart';
import 'package:tom_forge_shared_ui/tom_forge_shared_ui.dart';
import 'package:tom_forge_kit/tom_forge_kit.dart';
import 'package:tom_flutter_ui/tom_flutter_ui.dart';
import '../configuration/forge_files_tools_configuration.dart';
import '../configuration/forge_shell_configuration.dart';
import '../components/forge_editor_choice.dart';

import '../adapters/tom_forge_shell_module.dart';
import '../module/forge_module.dart';
import '../defaults/default_layout_controller.dart';
import '../defaults/default_shell_api.dart';
import '../defaults/default_system_state.dart';
import '../model/forge_application.dart';
import '../services/forge_preferences_service.dart';
import '../shell/forge_layout_controller.dart';
import '../shell/forge_shell_components.dart';
import '../shell/forge_status_bar_controller.dart';
import '../text/forge_shell_scope.dart';
import 'forge_configuration_panel.dart';
import 'forge_context_menu.dart';
import 'forge_drag_data.dart';
import 'forge_drop_zone_overlay.dart';
import 'forge_editor_tab_bar.dart';
import 'forge_menu_bar.dart';
import 'forge_open_with_dialog.dart';
import 'forge_panel_visible_width.dart';
import 'forge_panel_widget.dart';
import 'forge_shortcut_menu_popup.dart';
import 'forge_status_bar_widget.dart';

/// Root shell layout widget.
///
/// Layout structure per concept doc §2:
/// ```
/// Column:
///   TitleBar
///   MenuBar (optional)
///   Expanded(
///     Row:
///       LeftPanel (with vertical icon strip)
///       Column:
///         MiddleEditorPanels
///         BottomPanel (between left/right)
///       RightPanel (with vertical icon strip)
///   )
///   StatusBar
/// ```
class ForgeShellScaffold extends StatefulWidget {
  final DefaultShellApi shell;
  final DefaultLayoutController layoutController;
  final DefaultSystemState systemState;
  final ForgeStatusBarController statusBarController;
  final DefaultNotificationManager notificationManager;
  final ForgePreferencesService? preferencesService;

  /// Callback invoked when the user selects File > Open Folder.
  /// The path of the selected folder is passed to the callback so the parent
  /// can reinitialise the workspace. When null, the action is a no-op; the
  /// folder is picked with the shell's [ForgeFilePickers].
  final void Function(String path)? onOpenFolder;

  const ForgeShellScaffold({
    super.key,
    required this.shell,
    required this.layoutController,
    required this.systemState,
    required this.statusBarController,
    required this.notificationManager,
    this.preferencesService,
    this.onOpenFolder,
  });

  @override
  State<ForgeShellScaffold> createState() => _ForgeShellScaffoldState();
}

class _ForgeShellScaffoldState extends State<ForgeShellScaffold> {
  static bool debugEnabled = false;
  static const Duration _layoutPersistDebounce = Duration(milliseconds: 500);

  static const String _actionEditorFind = forgeFindActionId;
  static const String _actionEditReplace = 'edit.replace';
  static const String _actionEditFormatDocument = 'edit.formatDocument';
  static const String _actionForgeCut = 'forge.edit.cut';
  static const String _actionForgeCopy = 'forge.edit.copy';
  static const String _actionForgePaste = 'forge.edit.paste';

  static const ForgeDecorationType _findMatchesDecoration = ForgeDecorationType(
    key: 'shell.find.matches',
    backgroundColorValue: 0x3069A8FF,
  );

  static const ForgeDecorationType _findCurrentMatchDecoration =
      ForgeDecorationType(
        key: 'shell.find.current',
        backgroundColorValue: 0x66F2C94C,
        underlineStyle: ForgeUnderlineStyle.solid,
        underlineColorValue: 0xFFF2C94C,
      );

  DefaultLayoutController get _layout => widget.layoutController;
  bool _showCommandPalette = false;
  ForgeQuickOpenMode? _quickOpenMode;
  final TextEditingController _quickOpenSearchController =
      TextEditingController();
  final FocusNode _quickOpenFocusNode = FocusNode();

  /// Key event handler for the search field focus node.
  /// Intercepts palette shortcuts (F1, Ctrl+Shift+P) and Escape so they
  /// work even when the text field has focus.
  KeyEventResult _handleSearchFieldKeyEvent(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;

    // Escape closes the palette when open.
    if (key == LogicalKeyboardKey.escape && _quickOpenMode != null) {
      _closeQuickOpen();
      return KeyEventResult.handled;
    }

    // F1 toggles the command palette.
    if (key == LogicalKeyboardKey.f1) {
      _toggleCommandPalette();
      return KeyEventResult.handled;
    }

    // Ctrl+Shift+P (or Cmd+Shift+P) toggles the command palette.
    final pressed = HardwareKeyboard.instance.logicalKeysPressed;
    final useMeta = !kIsWeb && defaultTargetPlatform == TargetPlatform.macOS;
    final hasPrimary = useMeta
        ? pressed.contains(LogicalKeyboardKey.metaLeft) ||
              pressed.contains(LogicalKeyboardKey.metaRight)
        : pressed.contains(LogicalKeyboardKey.controlLeft) ||
              pressed.contains(LogicalKeyboardKey.controlRight);
    final hasShift =
        pressed.contains(LogicalKeyboardKey.shiftLeft) ||
        pressed.contains(LogicalKeyboardKey.shiftRight);
    if (hasPrimary && hasShift && key == LogicalKeyboardKey.keyP) {
      _toggleCommandPalette();
      return KeyEventResult.handled;
    }

    // Ctrl+P (or Cmd+P) toggles the actions-only quick open.
    if (hasPrimary && !hasShift && key == LogicalKeyboardKey.keyP) {
      if (_quickOpenMode == ForgeQuickOpenMode.actions) {
        _closeQuickOpen();
      } else {
        _openQuickOpen(ForgeQuickOpenMode.actions);
      }
      return KeyEventResult.handled;
    }

    return KeyEventResult.ignored;
  }

  final GlobalKey _searchBoxKey = GlobalKey();
  final GlobalKey _quickOpenWidgetKey = GlobalKey();
  ForgeShortcutKey? _chordFirstKeyForQuickOpen;
  List<ForgeShortcutBinding> _chordCompletionsForQuickOpen = const [];
  bool _showFindReplaceBar = false;
  bool _showReplaceFields = false;
  Widget? _dialogOverlay;

  /// Draws the kit's quick pick and input box into [_dialogOverlay].
  late final ForgeDialogPresenter _dialogPresenter = ForgeDialogPresenter(
    show: (overlay) {
      if (mounted) setState(() => _dialogOverlay = overlay);
    },
  );
  late final ForgePreferencesService _preferences;
  final TextEditingController _findQueryController = TextEditingController();
  final TextEditingController _replaceValueController = TextEditingController();
  final FocusNode _findFieldFocusNode = FocusNode();
  final FocusNode _replaceFieldFocusNode = FocusNode();
  List<ForgeTextRange> _findMatches = const [];
  int _activeFindMatchIndex = -1;

  /// The non-text editor the find bar searches now, with its status
  /// listened to.
  ForgeFindTarget? _findTarget;
  ForgeTextEditor? _decoratedFindEditor;
  StreamSubscription<Uri>? _saveSubscription;
  StreamSubscription<EditorListChangeEvent>? _editorChangeSubscription;
  StreamSubscription<DirtyStateEvent>? _dirtyStateSubscription;
  StreamSubscription<WindowFocusEvent>? _windowFocusSubscription;
  StreamSubscription<ConfigChangeEvent>? _configChangeSubscription;
  StreamSubscription<ForgeChordEvent>? _chordSubscription;
  StreamSubscription<ForgeShortcutMenuEvent>? _menuSubscription;
  StreamSubscription<ForgeTerminal>? _terminalOpenSubscription;
  StreamSubscription<ForgeTerminal>? _terminalCloseSubscription;
  StreamSubscription<ForgeTerminal?>? _terminalActiveSubscription;
  StreamSubscription<void>? _selectionChangeSubscription;
  Timer? _autoSaveTimer;
  Timer? _layoutPersistTimer;

  /// Minimum interval between revisions for the same file (throttle).
  static const _revisionMinInterval = Duration(seconds: 30);

  /// Tracks the last revision timestamp per URI to throttle revision creation.
  final Map<Uri, DateTime> _lastRevisionTime = {};

  /// Stable view instances for terminal sections, keyed by terminal identity:
  /// made by the shell's terminal view builder
  /// ([ForgeShellComponents.terminalView]).
  final Map<ForgeTerminal, ForgeView> _terminalSectionViews = {};

  /// The view of [terminal]: the registered terminal view, else its name.
  ForgeView _terminalView(ForgeTerminal terminal) =>
      widget.shell.components.terminalView?.call(terminal) ??
      _TerminalNameView(terminal);

  /// Flex factors for middle editor panels (1.0 per panel by default).
  /// Adjusted during drag-resize of middle panel dividers.
  List<double> _middlePanelFlex = [];

  /// Cached pixel width of the middle editor area for accurate drag-resize.
  double _middleAreaWidth = 0;

  /// Active tab indices per panel for persistence.
  int _leftPanelActiveTab = 0;
  bool _leftPanelShowConfig = false;
  int _rightPanelActiveTab = 0;
  int _bottomPanelActiveTab = 0;

  /// Accordion section state per panel area and tab index.
  final Map<String, Map<int, AccordionSectionState>> _accordionStates = {
    'left': {},
    'right': {},
    'bottom': {},
  };

  /// True while restoring layout state from preferences — suppresses
  /// persistence so we don't overwrite the saved state with a
  /// partially-restored snapshot.
  bool _isRestoringLayout = false;

  /// Notifier to externally open/close the left panel configuration tab.
  final ValueNotifier<bool> _configPanelVisible = ValueNotifier<bool>(false);

  /// Target accordion section index to expand when the config panel opens.
  final ValueNotifier<int?> _configSectionTarget = ValueNotifier<int?>(null);

  /// The values of the modules' configuration descriptions, over the
  /// shell's state store; made again when the descriptions change.
  ForgeConfigurationValues? _configurationValues;
  List<ForgeConfigurationDescription> _configurationDescriptions = const [];

  /// The application on show: the registry's active one
  /// (`shell.applications`), followed as it changes. Null while no
  /// application has been added.
  ForgeApplication? _application;

  /// The panel application the panel area shows: the active one, or — while a
  /// full-screen application is active — the last panel application shown,
  /// whose panel area stays in the tree offstage. Null until a panel
  /// application has been shown.
  ForgeApplication? _panelApplication;

  /// The full-screen applications shown so far, each with the focus scope its
  /// view runs in. Their views stay in the tree offstage while another
  /// application is shown, so switching back finds them as they were.
  final Map<ForgeApplication, FocusScopeNode> _fullScreenScopes = {};

  /// The focus scope of the panel area, so focus returns to where it was when
  /// a panel application is shown again.
  final FocusScopeNode _panelScope = FocusScopeNode(debugLabel: 'forge.panels');

  /// The panels the panel area renders.
  PanelLayout get _panels =>
      _panelApplication?.panelLayout ?? const PanelLayout();

  /// Records [application] as shown: the panel area follows a panel
  /// application, a full-screen application gets its focus scope.
  void _noteApplication(ForgeApplication application) {
    if (application.isFullScreen) {
      _fullScreenScopes.putIfAbsent(
        application,
        () => FocusScopeNode(debugLabel: 'forge.app.${application.id}'),
      );
    } else if (!identical(application, _panelApplication)) {
      final previous = _panelApplication;
      if (previous != null) {
        _sidePanelStates[previous.id] = (
          leftTab: _leftPanelActiveTab,
          leftShowsConfig: _leftPanelShowConfig,
          rightTab: _rightPanelActiveTab,
          bottomTab: _bottomPanelActiveTab,
          accordions: {
            for (final entry in _accordionStates.entries)
              entry.key: {...entry.value},
          },
        );
      }
      final saved = _sidePanelStates.remove(application.id);
      _leftPanelActiveTab = saved?.leftTab ?? 0;
      _leftPanelShowConfig = saved?.leftShowsConfig ?? false;
      _rightPanelActiveTab = saved?.rightTab ?? 0;
      _bottomPanelActiveTab = saved?.bottomTab ?? 0;
      for (final area in _accordionStates.keys) {
        _accordionStates[area] = {...?saved?.accordions[area]};
      }
      _panelApplication = application;
      // Its first show in this session, with a layout a previous one saved:
      // the layout controller has laid out its middle groups already; the
      // side panels follow.
      final persisted = _unshownPanelSnapshots.remove(application.id);
      if (persisted != null) {
        unawaited(
          _applyPanelSnapshot(persisted, application).then((_) {
            if (mounted) setState(() {});
          }),
        );
      }
    }
  }

  /// The side panels' state — active tabs and accordion sections — of each
  /// panel application not shown, by id: the panel area is rebuilt for the
  /// application on show and starts from what it left.
  final Map<
    String,
    ({
      int leftTab,
      bool leftShowsConfig,
      int rightTab,
      int bottomTab,
      Map<String, Map<int, AccordionSectionState>> accordions,
    })
  >
  _sidePanelStates = {};

  /// The busy badges listened to, one per open application.
  final Map<ForgeApplication, ValueListenable<String?>> _busyBadges = {};

  /// What the applications not shown are busy with, one line each, or null
  /// when none is: the switcher's badge, so background work is visible from
  /// the application on show.
  String? _busyElsewhere() {
    final lines = [
      for (final app in widget.shell.applications.all)
        if (!identical(app, _application))
          if (app.lifecycle.busy.value case final busy?) '${app.title}: $busy',
    ];
    return lines.isEmpty ? null : lines.join('\n');
  }

  void _onBusyChanged() {
    if (mounted) setState(() {});
  }

  /// Listens to the busy badge of every open application and of no other.
  void _followBusyBadges(Set<ForgeApplication> open) {
    for (final app in _busyBadges.keys.toList()) {
      if (!open.contains(app)) {
        _busyBadges.remove(app)!.removeListener(_onBusyChanged);
      }
    }
    for (final app in open) {
      if (_busyBadges.containsKey(app)) continue;
      final badge = app.lifecycle.busy;
      badge.addListener(_onBusyChanged);
      _busyBadges[app] = badge;
    }
  }

  void _unfollowBusyBadges() {
    for (final badge in _busyBadges.values) {
      badge.removeListener(_onBusyChanged);
    }
    _busyBadges.clear();
  }

  /// Asks whether to close [application] although its lifecycle vetoed with
  /// [reason] — the registry's [ForgeApplicationRegistry.confirmClose].
  Future<bool> _confirmClose(
    ForgeApplication application,
    String reason,
  ) async {
    if (!mounted) return false;
    final close = await showDialog<bool>(
      context: context,
      builder: (context) => TomAlertDialog(
        tomId: 'applications.close.closeDialog',
        scope: _scope,
        titleText: _shellTextScope.text(
          'applications.close.closeDialog.title',
          params: {'name': application.title},
        ),
        // The application's own words for why it objects.
        content: Text(reason),
        actions: [
          TomTextButton(
            tomId: 'applications.close.keepOpenButton',
            scope: _scope,
            onPressed: () => Navigator.of(context).pop(false),
          ),
          TomTextButton(
            tomId: 'applications.close.closeAnywayButton',
            scope: _scope,
            onPressed: () => Navigator.of(context).pop(true),
          ),
        ],
      ),
    );
    return close ?? false;
  }

  /// Asks whether to quit although [objections] stand — the registry's
  /// [ForgeApplicationRegistry.confirmQuit]: one dialog listing each
  /// objecting application with its reason and its unsaved editors.
  Future<bool> _confirmQuit(List<ForgeQuitObjection> objections) async {
    if (!mounted) return false;
    final quit = await showDialog<bool>(
      context: context,
      builder: (context) {
        final theme = Theme.of(context);
        return TomAlertDialog(
          key: const Key('forge-quit-dialog'),
          tomId: 'applications.quit.quitDialog',
          scope: _scope,
          scrollable: true,
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final objection in objections)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        objection.application.title,
                        style: theme.textTheme.titleSmall,
                      ),
                      if (objection.reason case final reason?) Text(reason),
                      if (objection.unsavedEditors.isNotEmpty)
                        TomText(
                          tomId: 'applications.quit.unsavedText',
                          scope: _scope,
                          text: _shellTextScope.text(
                            'applications.quit.unsavedText.label',
                            params: {
                              'editors': objection.unsavedEditors
                                  .map((e) => e.title.value)
                                  .join(', '),
                            },
                          ),
                        ),
                    ],
                  ),
                ),
            ],
          ),
          actions: [
            TomTextButton(
              key: const Key('forge-quit-cancel'),
              tomId: 'common.cancelButton',
              scope: _scope,
              onPressed: () => Navigator.of(context).pop(false),
            ),
            TomTextButton(
              key: const Key('forge-quit-anyway'),
              tomId: 'applications.quit.quitAnywayButton',
              scope: _scope,
              onPressed: () => Navigator.of(context).pop(true),
            ),
          ],
        );
      },
    );
    return quit ?? false;
  }

  /// The platform's request to quit (a window close, the macOS Quit item,
  /// the File menu's Quit): answered by the registry's [quit], so an
  /// application with background work or unsaved editors is asked about
  /// first. Registered for the scaffold's whole life.
  late final AppLifecycleListener _exitListener = AppLifecycleListener(
    onExitRequested: () async {
      if (!mounted) return AppExitResponse.exit;
      return await widget.shell.applications.quit()
          ? AppExitResponse.exit
          : AppExitResponse.cancel;
    },
  );

  void _attachApplications(DefaultShellApi shell) {
    shell.applications
      ..confirmClose = _confirmClose
      ..confirmQuit = _confirmQuit
      ..listenable.addListener(_onApplicationsChanged);
  }

  void _detachApplications(DefaultShellApi shell) {
    final applications = shell.applications;
    applications.listenable.removeListener(_onApplicationsChanged);
    if (identical(applications.confirmClose, _confirmClose)) {
      applications.confirmClose = null;
    }
    if (identical(applications.confirmQuit, _confirmQuit)) {
      applications.confirmQuit = null;
    }
    _unfollowBusyBadges();
  }

  void _registerApplicationActions() {
    widget.shell.actionRegistry.registerAction(
      ForgeAction(
        id: 'forge.application.close',
        title: const ForgeText.id('actions.closeApplicationAction.label'),
        textResolver: _shellTextScope,
        menu: ForgeMenuLocation.file,
        execute: (_) async {
          final active = widget.shell.applications.active;
          if (active != null) await widget.shell.applications.close(active.id);
          return null;
        },
        isEnabled: () => widget.shell.applications.all.length > 1,
        isVisible: () => true,
      ),
    );
    // Quitting is the platform's exit request, so it is asked the one way a
    // window close is (the exit listener above). macOS has the app menu's
    // Quit item for it; the web has no exit.
    widget.shell.actionRegistry.registerAction(
      ForgeAction(
        id: 'forge.application.quit',
        title: const ForgeText.id('actions.quitAction.label'),
        textResolver: _shellTextScope,
        menu: ForgeMenuLocation.file,
        execute: (_) async {
          await ServicesBinding.instance.exitApplication(
            AppExitType.cancelable,
          );
          return null;
        },
        isEnabled: () => true,
        isVisible: () =>
            !kIsWeb && defaultTargetPlatform != TargetPlatform.macOS,
      ),
    );
  }

  /// Follows the registry: the active application on show, closed
  /// applications dropped, a rename or an addition redrawn in the switcher.
  void _onApplicationsChanged() {
    final applications = widget.shell.applications;
    final open = applications.all.toSet();
    _followBusyBadges(open);
    _sidePanelStates.removeWhere((id, _) => applications.byId(id) == null);
    _unshownPanelSnapshots.removeWhere(
      (id, _) => applications.byId(id) == null,
    );
    for (final app in _fullScreenScopes.keys.toList()) {
      if (!open.contains(app)) _fullScreenScopes.remove(app)!.dispose();
    }
    if (_panelApplication != null && !open.contains(_panelApplication)) {
      _panelApplication = null;
    }
    final active = applications.active;
    final switched = !identical(active, _application);
    _application = active;
    if (active != null) _noteApplication(active);
    if (switched) _focusShownApplication();
    if (mounted) setState(() {});
  }

  /// Gives the focus to the shown application's scope, which restores the
  /// child that had it when the application was last shown.
  void _focusShownApplication() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final application = _application;
      if (application == null) return;
      final scope = application.isFullScreen
          ? _fullScreenScopes[application]
          : _panelScope;
      scope?.requestFocus();
    });
  }

  @override
  void initState() {
    super.initState();
    // Grades are read while the shell builds; a refresh (a sign-in, new
    // roles, a reloaded policy) rebuilds it.
    TomAuthorization.addListener(_authorizationRefreshed);
    // The wording of what the user may not do, in the shell's words under
    // the scope the shell is mounted with (also when the application
    // registers a shell module of its own in place of TomForgeShellModule).
    _previousNotPermittedTooltip = forgeNotPermittedTooltipText;
    _previousEditorNotPermitted = forgeEditorNotPermittedMessageText;
    forgeNotPermittedTooltipText = _notPermittedTooltip;
    forgeEditorNotPermittedMessageText = _editorNotPermitted;
    // Tom Core's text resources, which the configuration labels resolve
    // through: an empty bundle (every label its fallback) unless the
    // application installed its own.
    ForgeConfigurationLabels.ensureResources();
    // The shell's own options (Shell, Terminal) as a configuration
    // description, contributed like any module's.
    ForgeShellConfigurationModule.ensureRegistered(widget.shell);
    HardwareKeyboard.instance.addHandler(_recordKeyDown);
    _exitListener;
    _application = widget.shell.applications.active;
    if (_application != null) _noteApplication(_application!);
    _attachApplications(widget.shell);
    _followBusyBadges(widget.shell.applications.all.toSet());
    // The preferences of the shell's store: the shared_preferences
    // singleton unless the host gave the shell a store of its own.
    _preferences =
        widget.preferencesService ??
        ForgePreferencesService.forStore(widget.shell.stateStore);
    _preferences.addListener(_onPreferencesChanged);
    _findQueryController.addListener(_onFindQueryChanged);
    widget.systemState.activeEditorListenable.addListener(
      _onActiveEditorChanged,
    );
    _registerFindReplaceActions();
    _registerApplicationActions();
    _registerShellShortcuts();
    _initializePreferences();
    widget.shell.contextMenus.presenter = _presentContextMenu;
    _quickOpenSearchController.addListener(_onSearchFieldChanged);
    _wireDialogCallbacks();
    _wireTerminalCallbacks();
    _listenForSaveRevisions();
    _listenForEditorChanges();
    _listenForAutoSave();
    _listenForConfigChanges();
    _listenForLayoutChanges();
    _listenForChordCompletions();
    _listenForMenuSelections();
  }

  @override
  void didUpdateWidget(covariant ForgeShellScaffold oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.shell != widget.shell) {
      _detachApplications(oldWidget.shell);
      _attachApplications(widget.shell);
      _registerApplicationActions();
      _onApplicationsChanged();

      // The shell changed (e.g. placeholder → real shell).
      // Re-wire ALL shell-dependent listeners.

      // Layout listeners.
      _detachLayoutListeners();
      _listenForLayoutChanges();
      _layoutPersistTimer?.cancel();

      // Terminal subscriptions.
      _terminalOpenSubscription?.cancel();
      _terminalCloseSubscription?.cancel();
      _terminalActiveSubscription?.cancel();
      _terminalSectionViews.clear();
      _wireTerminalCallbacks();

      // Save and revision subscriptions (depend on fileSystem/systemState).
      _autoSaveTimer?.cancel();
      _saveSubscription?.cancel();
      _dirtyStateSubscription?.cancel();
      _windowFocusSubscription?.cancel();
      _listenForSaveRevisions();
      _listenForAutoSave();

      // Editor change tracking (depends on systemState).
      _editorChangeSubscription?.cancel();
      _listenForEditorChanges();

      // Config change persistence (depends on workspaceState/config).
      _configChangeSubscription?.cancel();
      _listenForConfigChanges();

      // Chord and menu subscriptions (depend on shortcutManager).
      _chordSubscription?.cancel();
      _menuSubscription?.cancel();
      _listenForChordCompletions();
      _listenForMenuSelections();

      // Active editor listener (depends on systemState).
      oldWidget.systemState.activeEditorListenable.removeListener(
        _onActiveEditorChanged,
      );
      widget.systemState.activeEditorListenable.addListener(
        _onActiveEditorChanged,
      );

      // Dialog callbacks (depend on shell.dialogs).
      _wireDialogCallbacks();

      // Re-register shell shortcut overrides on the new shell's action registry.
      _registerShellShortcuts();

      // Restore layout from preferences into the new controller.
      _initializePreferences();
    }
  }

  /// The text scope the shell's own elements are read and graded under:
  /// the scope the application mounted the shell's module with.
  String Function()? _previousNotPermittedTooltip;
  String Function(String name)? _previousEditorNotPermitted;

  String _notPermittedTooltip() =>
      _shellTextScope.text('actions.notPermittedTooltip.tooltip');

  String _editorNotPermitted(String name) => _shellTextScope.text(
    'editors.notPermittedMessage.text',
    params: {'name': name},
  );

  /// The `TomScope` the shell's `tom_flutter_ui` components are given.
  TomScope get _scope => _shellTextScope.scope;

  /// The header's quick-open box as the element [tomId] (a `SearchField`:
  /// its hint from the resource, no label). Every mode builds the same
  /// widget type at the same place, so the field keeps its state, controller
  /// and focus when the mode, and with it the element, changes.
  Widget _buildQuickOpenSearchField(ThemeData theme, {required String tomId}) {
    return TomTextField(
      tomId: tomId,
      scope: _scope,
      controller: _quickOpenSearchController,
      focusNode: _quickOpenFocusNode,
      style: theme.textTheme.bodyMedium?.copyWith(
        color: theme.colorScheme.onSurface,
      ),
      decoration: InputDecoration(
        // The theme's muted text colour: a hint is text, held to 4.5:1.
        hintStyle: theme.textTheme.bodyMedium?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
        border: InputBorder.none,
        contentPadding: const EdgeInsets.symmetric(vertical: 8),
        isDense: true,
      ),
    );
  }

  ForgeTextScope get _shellTextScope =>
      forgeShellTextScopeOf(widget.shell.modules.allModules);

  void _authorizationRefreshed() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    TomAuthorization.removeListener(_authorizationRefreshed);
    if (forgeNotPermittedTooltipText == _notPermittedTooltip) {
      forgeNotPermittedTooltipText = _previousNotPermittedTooltip;
    }
    if (forgeEditorNotPermittedMessageText == _editorNotPermitted) {
      forgeEditorNotPermittedMessageText = _previousEditorNotPermitted;
    }
    HardwareKeyboard.instance.removeHandler(_recordKeyDown);
    _exitListener.dispose();
    _detachApplications(widget.shell);
    for (final scope in _fullScreenScopes.values) {
      scope.dispose();
    }
    _panelScope.dispose();
    if (identical(widget.shell.contextMenus.presenter, _presentContextMenu)) {
      widget.shell.contextMenus.presenter = null;
    }
    _dialogPresenter.detach();
    _autoSaveTimer?.cancel();
    _saveSubscription?.cancel();
    _editorChangeSubscription?.cancel();
    _dirtyStateSubscription?.cancel();
    _windowFocusSubscription?.cancel();
    _configChangeSubscription?.cancel();
    _chordSubscription?.cancel();
    _menuSubscription?.cancel();
    _terminalOpenSubscription?.cancel();
    _terminalCloseSubscription?.cancel();
    _terminalActiveSubscription?.cancel();
    _selectionChangeSubscription?.cancel();
    _layoutPersistTimer?.cancel();
    _detachLayoutListeners();
    widget.systemState.activeEditorListenable.removeListener(
      _onActiveEditorChanged,
    );
    _findQueryController.removeListener(_onFindQueryChanged);
    _clearFindDecorations();
    _findQueryController.dispose();
    _replaceValueController.dispose();
    _findFieldFocusNode.dispose();
    _replaceFieldFocusNode.dispose();
    _quickOpenSearchController.removeListener(_onSearchFieldChanged);
    _quickOpenSearchController.dispose();
    _quickOpenFocusNode.dispose();
    _configPanelVisible.dispose();
    _configSectionTarget.dispose();
    _configurationValues?.dispose();
    _preferences.removeListener(_onPreferencesChanged);
    _saveAllEditorStates();
    _saveLayoutState();
    _saveWorkspaceState();
    widget.shell.dispose();
    super.dispose();
  }

  Future<void> _initializePreferences() async {
    try {
      if (!_preferences.isLoaded) {
        await _preferences.load();
      }
      _applyPreferenceTextSettings();
      _applyPreferenceFileTypeDefaults();
      _applyPreferenceShortcutOverrides();
      _isRestoringLayout = true;
      try {
        await _restoreLayoutState();
        await _restoreWorkspaceState();
      } finally {
        _isRestoringLayout = false;
      }
      if (mounted) setState(() {});
    } catch (error, stackTrace) {
      _isRestoringLayout = false;
      debugPrint('[ForgeShellScaffold] initialize preferences failed: $error');
      debugPrint('$stackTrace');
    }
  }

  /// Wires [DefaultDialogManager] callbacks to actual widget-layer UI: the
  /// quick pick and the input box are drawn by the shared
  /// [ForgeDialogPresenter] into the scaffold's dialog slot; the file
  /// dialogs by the shell's pickers.
  void _wireDialogCallbacks() {
    final dialogs = widget.shell.dialogs;
    if (dialogs is! DefaultDialogManager) return;

    _dialogPresenter.attach(dialogs);

    dialogs.onOpenDialog =
        ({
          String? title,
          bool canSelectMany = false,
          bool canSelectFolders = false,
          List<FileFilter>? filters,
        }) async {
          final extensions = filters != null && filters.isNotEmpty
              ? filters.expand((f) => f.extensions).toList()
              : null;
          final paths = await widget.shell.components.pickers.pickFiles(
            title: title ?? _shellTextScope.text('files.openFileDialog.title'),
            allowMultiple: canSelectMany,
            extensions: extensions,
          );
          if (paths.isEmpty) return null;
          return paths.map(Uri.file).toList();
        };

    dialogs.onSaveDialog =
        ({String? title, Uri? defaultUri, List<FileFilter>? filters}) async {
          // The caller writes the file; the picker only says where.
          final location = await widget.shell.components.pickers
              .pickSaveLocation(
                title:
                    title ?? _shellTextScope.text('files.saveFileDialog.title'),
                suggestedName: defaultUri?.pathSegments.isNotEmpty == true
                    ? defaultUri!.pathSegments.last
                    : null,
                filters: filters ?? const <FileFilter>[],
              );
          if (location == null) return null;
          return Uri.file(location);
        };
  }

  /// Wires terminal lifecycle events to scaffold-level behavior:
  /// auto-opens the bottom panel on terminal creation, updates
  /// status when the active terminal changes, and keeps the
  /// Terminal tab's sections list in sync with the terminal manager.
  void _wireTerminalCallbacks() {
    final terminals = widget.shell.terminals;

    // Initial sync of terminal sections.
    _syncTerminalSections();

    _terminalOpenSubscription = terminals.onDidOpen.listen((terminal) {
      // Auto-show bottom panel when a terminal is created.
      _layout.openPanel(ForgePanelLocation.bottom);
      _syncTerminalSections();
      if (mounted) setState(() {});
    });

    _terminalCloseSubscription = terminals.onDidClose.listen((terminal) {
      // Notify user when a terminal is closed.
      widget.shell.notifications.showInformation(
        'Terminal "${terminal.name}" closed',
      );
      _syncTerminalSections();
      if (mounted) setState(() {});
    });

    _terminalActiveSubscription = terminals.onDidChangeActive.listen((
      terminal,
    ) {
      // Refresh state to update status bar or other reactive UI.
      if (mounted) setState(() {});
    });

    // Listen for editor state changes (e.g. selection, undo stack) so the
    // action bar re-evaluates enablement via EditorActionProvider.
    _subscribeToEditorStateChanges();
  }

  /// The bottom-panel tab that holds the terminals
  /// ([PanelTabConfig.terminalSections]; `forgeContributedTerminalTab` makes
  /// it from the placement a terminal module contributes), or null.
  PanelTabConfig? get _terminalTab {
    final tabs = _panels.bottomPanel.tabs;
    for (final tab in tabs) {
      if (tab.terminalSections) return tab;
    }
    return null;
  }

  /// Synchronises the Terminal tab's sections list with the terminal
  /// manager's current terminals, keeping stable terminal views
  /// instances across rebuilds.
  void _syncTerminalSections() {
    final tab = _terminalTab;
    if (tab == null) return;
    final terminals = widget.shell.terminals;

    // Remove views for terminals no longer in the manager.
    _terminalSectionViews.removeWhere(
      (t, _) => !terminals.terminals.contains(t),
    );

    // Add views for newly opened terminals.
    for (final t in terminals.terminals) {
      _terminalSectionViews.putIfAbsent(t, () => _terminalView(t));
    }

    // Update the sections list preserving terminal manager order.
    // Some layouts declare tabs/sections with const constructors, making
    // `tab.sections` unmodifiable at runtime. In that case we replace the
    // terminal tab entry with a new mutable sections list.
    final nextSections = terminals.terminals
        .map((t) => _terminalSectionViews[t]!)
        .toList();
    try {
      tab.sections
        ..clear()
        ..addAll(nextSections);
    } on UnsupportedError {
      final tabs = _panels.bottomPanel.tabs;
      final index = tabs.indexOf(tab);
      if (index >= 0) {
        try {
          tabs[index] = PanelTabConfig(
            title: tab.title,
            icon: tab.icon,
            sections: nextSections,
            terminalSections: true,
          );
        } on UnsupportedError {
          // If the tabs list itself is immutable, skip syncing instead of
          // crashing the scaffold. Existing sections remain as-is.
        }
      }
    }
  }

  void _onPreferencesChanged() {
    try {
      _applyPreferenceTextSettings();
      _applyPreferenceFileTypeDefaults();
      _applyPreferenceShortcutOverrides();
      _propagateSettingsToActiveEditors();
      ForgeAnimations.reduceMotion = _preferences.reduceMotion;
      if (mounted) {
        setState(() {});
      }
    } catch (error, stackTrace) {
      debugPrint('[ForgeShellScaffold] apply preferences failed: $error');
      debugPrint('$stackTrace');
    }
  }

  /// Pushes current text settings from the shell to any open text editors,
  /// converting [ForgeTextSettings] to [ForgeTextEditorOptions].
  void _propagateSettingsToActiveEditors() {
    for (final editor in widget.systemState.openEditors) {
      final typeId = _editorTypeId(editor);
      if (typeId == null) continue;
      final settings = widget.shell.getTextSettings(typeId);
      final options = ForgeTextEditorOptions(
        tabSize: settings.tabSize,
        insertSpaces: settings.insertSpaces,
        wordWrap: settings.wordWrap ? ForgeWordWrap.on : ForgeWordWrap.off,
        fontFamily: settings.fontFamily,
        fontSize: settings.fontSize,
        lineHeight: settings.lineHeight,
        showLineNumbers: settings.showLineNumbers,
        highlightCurrentLine: settings.highlightCurrentLine,
      );
      if (editor is ForgeTextOptionsReceiver) {
        (editor as ForgeTextOptionsReceiver).updateOptions(options);
      }
    }
  }

  /// The editor type [editor] is ([ForgeEditorOfType]): the key of its text
  /// settings and its action bar.
  String? _editorTypeId(ForgeEditor editor) => forgeEditorTypeIdOf(editor);

  void _applyPreferenceTextSettings() {
    final settings = _preferences.editorTextSettings;
    for (final entry in settings.entries) {
      widget.shell.setTextSettings(entry.key, entry.value);
    }
    // Also propagate editor-specific config.
    for (final editorTypeId in ['dart', 'md', 'yaml']) {
      final config = _preferences.getEditorSpecificConfig(editorTypeId);
      if (config.isNotEmpty) {
        widget.shell.setEditorSpecificConfig(editorTypeId, config);
      }
    }
    if (debugEnabled) {
      debugPrint(
        '[ForgeShellScaffold] applied persisted settings: ${settings.length}',
      );
    }
  }

  void _applyPreferenceFileTypeDefaults() {
    final defaults = _preferences.fileTypeDefaultEditors;
    for (final entry in defaults.entries) {
      widget.shell.setFileTypeDefault(entry.key, entry.value);
    }
  }

  void _applyPreferenceShortcutOverrides() {
    final shortcuts = widget.shell.shortcuts;
    final isDeferrable = shortcuts is DefaultShortcutManager;

    // Load user-deleted bindings so rebind() skips them.
    if (isDeferrable) {
      shortcuts.loadSuppressedActions(_preferences.deletedBindings);
      // Clear deferred overrides before re-populating from current
      // preferences so removed overrides are cleaned up.
      shortcuts.clearDeferredOverrides();
    }

    final overrides = _preferences.shortcutOverrides;
    for (final entry in overrides.entries) {
      // Always store in deferred map so rebind() uses the override
      // even when modules re-register actions later.
      if (isDeferrable && !entry.key.startsWith('*.')) {
        shortcuts.setDeferredShortcutOverride(entry.key, entry.value);
      }
      final binding = shortcuts.getBinding(entry.key);
      if (binding != null) {
        shortcuts.rebind(binding.action, entry.value);
      } else if (entry.key.startsWith('*.')) {
        // Wildcard action override: create a placeholder action for
        // the wildcard binding. The actual dispatch happens in
        // DefaultShellApi.executeAction which resolves the wildcard.
        final suffix = entry.key.substring(2);
        final wildcardAction = ForgeAction(
          id: entry.key,
          title: ForgeText.id(
            'actions.allEditorsAction.label',
            params: {'action': suffix},
          ),
          textResolver: _shellTextScope,
          menu: ForgeMenuLocation.commandPalette,
          execute: (_) async => null,
          isEnabled: () => true,
          isVisible: () => true,
        );
        widget.shell.actionRegistry.registerAction(wildcardAction);
        shortcuts.rebind(wildcardAction, entry.value);
      }
    }
    final chordOverrides = _preferences.chordOverrides;
    for (final entry in chordOverrides.entries) {
      if (isDeferrable) {
        // Unsuppress the action so rebindChord doesn't skip it
        // (chord override takes precedence over a previous deletion).
        shortcuts.unsuppressAction(entry.key);
        // Always store in deferred map so rebind() redirects to
        // rebindChord() even when modules re-register actions later.
        shortcuts.setDeferredChordOverride(entry.key, entry.value);
      }
      final binding = shortcuts.getBinding(entry.key);
      if (binding != null) {
        shortcuts.rebindChord(binding.action, entry.value);
      } else {
        // Action may be registered in the action registry but have no
        // shortcut binding yet. Look it up and create a chord binding
        // directly instead of deferring.
        final action = widget.shell.actionRegistry.getAction(entry.key);
        if (action != null) {
          shortcuts.rebindChord(action, entry.value);
        }
      }
    }
  }

  /// Restores the layout: with a workspace open, each panel application's
  /// from its `.forge/state/apps/` file ([_restoreApplicationLayouts]);
  /// without one, the device-wide layout the preferences keep.
  Future<void> _restoreLayoutState() async {
    // If the user checked "Reset UI", skip all restoration.
    if (_preferences.layoutResetRequested) {
      _preferences.clearLayoutResetRequest();
      return;
    }
    if (widget.shell.workspaceState.isInitialized) {
      await _restoreApplicationLayouts();
      return;
    }

    final savedSnapshot = _preferences.layoutSnapshot;
    if (savedSnapshot.isNotEmpty) {
      await _applyLayoutSnapshot(savedSnapshot);
      return;
    }

    for (final entry in _preferences.layoutPanelSizes.entries) {
      final location = _panelLocationFromName(entry.key);
      if (location != null) {
        _layout.setPanelSize(location, entry.value);
      }
    }
    for (final entry in _preferences.layoutPanelVisibility.entries) {
      final location = _panelLocationFromName(entry.key);
      if (location != null) {
        if (entry.value) {
          _layout.openPanel(location);
        } else {
          _layout.closePanel(location);
        }
      }
    }
    for (final uriStr in _preferences.layoutOpenEditors) {
      try {
        _layout.openFile(Uri.parse(uriStr));
      } catch (e) {
        if (debugEnabled) {
          debugPrint(
            '[ForgeShellScaffold] restore editor failed for $uriStr: $e',
          );
        }
      }
    }
  }

  /// The side-panel part of the saved layouts of panel applications not yet
  /// shown in this session, by id: applied on the application's first show,
  /// after the layout controller has laid out the saved middle groups.
  final Map<String, Map<String, dynamic>> _unshownPanelSnapshots = {};

  /// Reads the saved layout of every open panel application and hands it to
  /// the layout controller: the one on show is laid out now, every other on
  /// its first show, instead of its declared layout. An application never
  /// saved keeps its declared layout.
  Future<void> _restoreApplicationLayouts() async {
    final wsState = widget.shell.workspaceState;
    final layouts = <String, Map<String, dynamic>>{};
    for (final application in widget.shell.applications.all) {
      if (application.isFullScreen) continue;
      try {
        final layout = (await wsState.loadApplicationState(
          application.id,
        ))?['layout'];
        if (layout is Map<String, dynamic> && _isLayoutSnapshot(layout)) {
          layouts[application.id] = layout;
        }
      } catch (e) {
        debugPrint(
          '[ForgeShellScaffold] load layout of "${application.id}" failed: $e',
        );
      }
    }
    if (!mounted) return;
    _layout.adoptSavedLayouts(layouts);
    final shown = _panelApplication;
    for (final MapEntry(key: id, value: layout) in layouts.entries) {
      if (id == shown?.id) {
        await _applyPanelSnapshot(layout, shown!);
      } else if (_layout.hasUnshownSavedLayout(id)) {
        _unshownPanelSnapshots[id] = layout;
      }
    }
  }

  /// Restores the workspace configuration from `.forge/config.json` on
  /// startup.
  Future<void> _restoreWorkspaceState() async {
    final wsState = widget.shell.workspaceState;
    if (!wsState.isInitialized) return;

    // Restore config from .forge/config.json. On parse failure, notify
    // the user and continue with default configuration (CF001).
    try {
      final configData = await wsState.loadConfig();
      if (configData != null) {
        final configManager = widget.shell.config;
        if (configManager is DefaultConfigManager) {
          configManager.loadFromJson(configData);
        }
      }
    } catch (e) {
      if (debugEnabled) {
        debugPrint('[ForgeShellScaffold] restore config failed: $e');
      }
      unawaited(
        widget.shell.notifications.showWarningText(
          _shellTextScope,
          ForgeText.id(
            'configuration.loadFailedMessage.text',
            params: {'reason': '$e'},
          ),
        ),
      );
    }
  }

  /// Persists the device-wide layout to the preferences: panel sizes,
  /// visibility and open editor URIs, for a shell without a workspace. With
  /// one, each application's layout is its own ([_saveWorkspaceState]).
  void _saveLayoutState() {
    if (widget.shell.workspaceState.isInitialized) return;
    final shown = _panelApplication;
    try {
      if (shown != null) {
        final snapshot = _captureApplicationSnapshot(shown);
        if (snapshot != null) _preferences.setLayoutSnapshot(snapshot);
      }

      for (final location in ForgePanelLocation.values) {
        if (location == ForgePanelLocation.middle) continue;
        final config = _layout.getPanelConfig(location);
        if (config != null) {
          final name = location.name;
          _preferences.setLayoutPanelSize(name, config.size);
          _preferences.setLayoutPanelVisibility(name, config.isVisible);
        }
      }

      final openUris = widget.systemState.openEditors
          .map((e) => e.uri.toString())
          .toList();
      _preferences.setLayoutOpenEditors(openUris);

      unawaited(_preferences.save());

      if (debugEnabled) {
        debugPrint('[ForgeShellScaffold] saved layout state');
      }
    } catch (error, stackTrace) {
      debugPrint('[ForgeShellScaffold] save layout state failed: $error');
      debugPrint('$stackTrace');
    }
  }

  ForgePanelLocation? _panelLocationFromName(String name) {
    for (final loc in ForgePanelLocation.values) {
      if (loc.name == name) return loc;
    }
    return null;
  }

  /// Listens for file save events and creates revision snapshots.
  void _listenForSaveRevisions() {
    final wsState = widget.shell.workspaceState;
    if (!wsState.isInitialized) return;
    _saveSubscription = widget.shell.fileSystem.onDidSave.listen((uri) async {
      // Throttle: skip if a revision was created less than 30s ago.
      final now = DateTime.now();
      final lastTime = _lastRevisionTime[uri];
      if (lastTime != null && now.difference(lastTime) < _revisionMinInterval) {
        _scheduleLayoutPersistence();
        return;
      }
      try {
        final content = await widget.shell.fileSystem.readText(uri);
        await wsState.createRevision(uri, content);
        await wsState.pruneRevisions(uri);
        _lastRevisionTime[uri] = now;
      } catch (e) {
        if (debugEnabled) {
          debugPrint('[ForgeShellScaffold] revision on save failed: $e');
        }
      }

      _scheduleLayoutPersistence();
    });
  }

  /// Listens for editor open/close events to save/restore per-editor state.
  void _listenForEditorChanges() {
    final wsState = widget.shell.workspaceState;
    if (!wsState.isInitialized) return;
    _editorChangeSubscription = widget.systemState.onEditorsChanged.listen((
      event,
    ) async {
      // Save state for editors being closed.
      for (final closed in event.closed) {
        if (closed is ForgeEditor) {
          try {
            final state = closed.saveState();
            if (state != null) {
              await wsState.saveEditorState(closed.uri, state);
            }
          } catch (e) {
            if (debugEnabled) {
              debugPrint('[ForgeShellScaffold] save editor state failed: $e');
            }
          }
        }
      }
      // Restore state for editors being opened.
      for (final opened in event.opened) {
        if (opened is ForgeEditor) {
          try {
            final state = await wsState.loadEditorState(opened.uri);
            if (state != null) {
              opened.restoreState(state);
            }
            // Restore undo history metadata.
            final undoEntries = await wsState.loadUndoHistory(opened.uri);
            if (undoEntries.isNotEmpty) {
              opened.restoreUndoHistoryMetadata(undoEntries);
            }
          } catch (e) {
            if (debugEnabled) {
              debugPrint(
                '[ForgeShellScaffold] restore editor state failed: $e',
              );
            }
          }
        }
      }

      _scheduleLayoutPersistence();
    });
  }

  /// Sets up auto-save based on configuration.
  ///
  /// Auto-save triggers:
  /// - After idle delay when editor becomes dirty
  /// - On window focus loss (if enabled in config)
  void _listenForAutoSave() {
    final config = widget.shell.config.current;
    if (!config.autoSave.enabled) return;

    // Listen for dirty state changes to trigger auto-save timer.
    _dirtyStateSubscription = widget.systemState.onDirtyStateChanged.listen((
      event,
    ) {
      if (event.isDirty) {
        _scheduleAutoSave(config.autoSave.idleDelay);
      }
    });

    // Listen for window focus loss to trigger auto-save.
    if (config.autoSave.saveOnFocusLoss) {
      _windowFocusSubscription = widget.systemState.onWindowFocusChanged.listen(
        (event) {
          if (!event.focused && widget.systemState.hasUnsavedChanges) {
            _performAutoSave(TomSaveReason.focusLoss);
          }
        },
      );
    }
  }

  /// Schedules auto-save after the given delay.
  void _scheduleAutoSave(Duration delay) {
    _autoSaveTimer?.cancel();
    _autoSaveTimer = Timer(
      delay,
      () => _performAutoSave(TomSaveReason.autoSave),
    );
  }

  /// Performs auto-save on all dirty editors.
  Future<void> _performAutoSave(TomSaveReason reason) async {
    final dirtyEditors = widget.systemState.dirtyEditors.toList();
    for (final editor in dirtyEditors) {
      // A document the user may only read is never written, whatever its
      // editor did with it (UI authorization).
      if (editor.authorizationReadOnly.value) continue;
      if (saveOwnedEditor(editor, trigger: ForgeSaveTrigger.automatic) !=
          null) {
        continue;
      }
      try {
        final content = editor.getContent();
        if (content != null) {
          await widget.shell.fileSystem.writeText(editor.uri, content);
        }
        await widget.shell.fileSystem.save(editor.uri);
        editor.markClean();
        if (debugEnabled) {
          debugPrint(
            '[ForgeShellScaffold] auto-saved: ${editor.uri} (reason: $reason)',
          );
        }
      } catch (e) {
        if (debugEnabled) {
          debugPrint(
            '[ForgeShellScaffold] auto-save failed for ${editor.uri}: $e',
          );
        }
      }
    }
  }

  /// Saves the active editor's content to the file system and marks it clean.
  void _saveActiveEditor() {
    final editor = widget.systemState.activeEditor;
    if (editor == null || !editor.isDirty.value) return;
    if (editor.authorizationReadOnly.value) return;
    if (saveOwnedEditor(editor) != null) return;
    final content = editor.getContent();
    if (content == null) return;
    widget.shell.fileSystem
        .writeText(editor.uri, content)
        .then((_) {
          return widget.shell.fileSystem.save(editor.uri);
        })
        .then((_) {
          editor.markClean();
          if (debugEnabled) {
            debugPrint('[ForgeShellScaffold] saved: ${editor.uri}');
          }
        })
        .catchError((Object e) {
          if (debugEnabled) {
            debugPrint(
              '[ForgeShellScaffold] save failed for ${editor.uri}: $e',
            );
          }
        });
  }

  /// Saves all dirty editors' content to the file system and marks them clean.
  void _saveAllDirtyEditors() {
    final dirtyEditors = widget.systemState.dirtyEditors.toList();
    for (final editor in dirtyEditors) {
      if (editor.authorizationReadOnly.value) continue;
      if (saveOwnedEditor(editor) != null) continue;
      final content = editor.getContent();
      if (content == null) continue;
      widget.shell.fileSystem
          .writeText(editor.uri, content)
          .then((_) {
            return widget.shell.fileSystem.save(editor.uri);
          })
          .then((_) {
            editor.markClean();
            if (debugEnabled) {
              debugPrint('[ForgeShellScaffold] saved all: ${editor.uri}');
            }
          })
          .catchError((Object e) {
            if (debugEnabled) {
              debugPrint(
                '[ForgeShellScaffold] save all failed for ${editor.uri}: $e',
              );
            }
          });
    }
  }

  /// Listens for config changes and persists to `.forge/config.json`.
  void _listenForConfigChanges() {
    final wsState = widget.shell.workspaceState;
    if (!wsState.isInitialized) return;
    final configManager = widget.shell.config;
    _configChangeSubscription = configManager.onDidChange.listen((_) async {
      try {
        if (configManager is DefaultConfigManager) {
          await wsState.saveConfig(configManager.toJson());
        }
      } catch (e) {
        if (debugEnabled) {
          debugPrint('[ForgeShellScaffold] save config failed: $e');
        }
      }
    });
  }

  /// Saves all open editor states to `.forge/state/editors/` on shutdown.
  void _saveAllEditorStates() {
    final wsState = widget.shell.workspaceState;
    if (!wsState.isInitialized) return;
    for (final editor in widget.systemState.openEditors) {
      try {
        final state = editor.saveState();
        if (state != null) {
          wsState.saveEditorState(editor.uri, state);
        }
        // Persist undo history metadata for this editor.
        final undoEntries = editor.getUndoHistoryMetadata();
        if (undoEntries != null && undoEntries.isNotEmpty) {
          wsState.saveUndoHistory(editor.uri, undoEntries);
        }
      } catch (e) {
        if (debugEnabled) {
          debugPrint('[ForgeShellScaffold] save editor state failed: $e');
        }
      }
    }
  }

  /// Saves the layout of every open panel application shown in this session
  /// to `.forge/state/apps/` on shutdown: the one on show, and the ones kept
  /// while another was shown. An application not shown since its layout was
  /// read keeps its file as it is; one never shown and never saved has none.
  void _saveWorkspaceState() {
    final wsState = widget.shell.workspaceState;
    if (!wsState.isInitialized) return;
    for (final application in widget.shell.applications.all) {
      if (application.isFullScreen ||
          _layout.hasUnshownSavedLayout(application.id)) {
        continue;
      }
      final layout = _captureApplicationSnapshot(application);
      if (layout == null) continue;
      unawaited(
        wsState
            .saveApplicationState(application.id, <String, dynamic>{
              'layout': layout,
            })
            .catchError((Object e) {
              debugPrint(
                '[ForgeShellScaffold] save layout of "${application.id}" '
                'failed: $e',
              );
            }),
      );
    }
  }

  Future<void> _openSettings() async {
    // Ensure the left panel is visible.
    final leftPanel = _layout.leftPanel.value;
    if (!leftPanel.isVisible) {
      _layout.openPanel(ForgePanelLocation.left);
    }
    // Ensure the right panel is visible so the user sees the full layout.
    final rightPanel = _layout.rightPanel.value;
    if (!rightPanel.isVisible) {
      _layout.openPanel(ForgePanelLocation.right);
    }
    // Toggle the config panel inside the left side panel.
    _configPanelVisible.value = true;
  }

  /// Resets all panel sizes (left, right, bottom) to their defaults.
  void _resetPanelSizes() {
    _layout.resetPanelSizes(
      leftSize: _preferences.leftPanelDefaultWidth,
      rightSize: _preferences.rightPanelDefaultWidth,
      bottomSize: _preferences.bottomPanelDefaultHeight,
    );
    setState(() {});
  }

  /// Moves cross-panel items back to their original locations:
  /// - Editors that were dragged to side/bottom panels return to the middle.
  /// - Views that were dragged to the middle panel are closed there.
  void _resetPanelLocations() {
    final layout = _panels;

    // Collect editors wrapped as views in side/bottom panels and move back.
    for (final panel in [
      layout.leftPanel,
      layout.rightPanel,
      layout.bottomPanel,
    ]) {
      for (final tab in panel.tabs) {
        final adapters = tab.sections.whereType<_EditorViewAdapter>().toList();
        for (final adapter in adapters) {
          tab.sections.remove(adapter);
          // Re-open the wrapped editor in the middle panel.
          _layout.moveComponent(adapter.editor, _layout.activeMiddlePanelIndex);
        }
      }
    }

    // Close view-wrapping adapters from the middle panel.
    final middlePanels = _layout.middlePanels.value;
    for (final panel in middlePanels) {
      final viewAdapters = panel.whereType<_ViewEditorAdapter>().toList();
      for (final adapter in viewAdapters) {
        _layout.closeEditor(adapter);
      }
    }

    setState(() {});
  }

  ForgeTextEditor? get _activeTextEditor {
    final active = widget.systemState.activeEditor;
    return active is ForgeTextEditor ? active : null;
  }

  /// The active editor when it is searched as a [ForgeFindTarget] (a
  /// non-text editor: a PDF).
  ForgeFindTarget? get _activeFindTarget {
    final active = widget.systemState.activeEditor;
    return active is ForgeFindTarget && active is! ForgeTextEditor
        ? active as ForgeFindTarget
        : null;
  }

  /// Whether the find bar can search the active editor.
  bool get _canFind => _activeTextEditor != null || _activeFindTarget != null;

  void _onFindStatus() {
    if (mounted) setState(() {});
  }

  /// Makes [target] the find bar's target (null: none), moving the status
  /// listener and clearing the old target's search.
  void _setFindTarget(ForgeFindTarget? target) {
    if (identical(target, _findTarget)) return;
    final old = _findTarget;
    if (old != null) {
      old.findStatus.removeListener(_onFindStatus);
      try {
        old.clearFind();
      } catch (_) {
        // The editor may be gone (closed while the bar was open).
      }
    }
    _findTarget = target;
    target?.findStatus.addListener(_onFindStatus);
  }

  void _searchFindTarget(ForgeFindTarget target) {
    _setFindTarget(target);
    target.find(_findQueryController.text);
  }

  void _registerFindReplaceActions() {
    widget.shell.actionRegistry.registerAction(
      ForgeAction(
        id: _actionEditorFind,
        title: const ForgeText.id('actions.findAction.label'),
        textResolver: _shellTextScope,
        menu: ForgeMenuLocation.edit,
        execute: (_) async {
          _openFindReplaceBar(showReplaceFields: false);
          return null;
        },
        isEnabled: () => _canFind,
        isVisible: () => true,
      ),
    );

    widget.shell.actionRegistry.registerAction(
      ForgeAction(
        id: _actionEditReplace,
        title: const ForgeText.id('actions.replaceAction.label'),
        textResolver: _shellTextScope,
        menu: ForgeMenuLocation.edit,
        execute: (_) async {
          _openFindReplaceBar(showReplaceFields: true);
          return null;
        },
        isEnabled: () => _activeTextEditor != null,
        isVisible: () => true,
      ),
    );
  }

  /// Overrides the placeholder execute callbacks registered by
  /// [TomForgeShellModule] with widget-level implementations that have
  /// access to scaffold state (command palette, find bar, layout, etc.).
  ///
  /// The module provides the actions and shortcut bindings so they appear
  /// in the Shortcut Editor.  This method only replaces the execute logic.
  void _registerShellShortcuts() {
    void overrideAction(
      String id,
      ForgeText title,
      VoidCallback handler, {
      bool Function()? isEnabled,
    }) {
      final action = ForgeAction(
        id: id,
        title: title,
        textResolver: _shellTextScope,
        menu: ForgeMenuLocation.commandPalette,
        execute: (_) async {
          handler();
          return null;
        },
        isEnabled: isEnabled ?? () => true,
        isVisible: () => true,
      );
      widget.shell.actionRegistry.registerAction(action);
    }

    overrideAction(
      'forge.commandPalette',
      const ForgeText.id('actions.commandPaletteAction.label'),
      _toggleCommandPalette,
    );
    overrideAction(
      'forge.openSettings',
      const ForgeText.id('actions.openSettingsAction.label'),
      _openSettings,
    );
    overrideAction(
      'forge.toggleLeftPanel',
      const ForgeText.id('actions.toggleLeftPanelAction.label'),
      () => widget.shell.layout.togglePanel(ForgePanelLocation.left),
    );
    overrideAction(
      'forge.toggleRightPanel',
      const ForgeText.id('actions.toggleRightPanelAction.label'),
      () => widget.shell.layout.togglePanel(ForgePanelLocation.right),
    );
    overrideAction(
      'forge.toggleBottomPanel',
      const ForgeText.id('actions.toggleBottomPanelAction.label'),
      () => widget.shell.layout.togglePanel(ForgePanelLocation.bottom),
    );
    overrideAction(
      'forge.focusSearch',
      const ForgeText.id('actions.focusSearchAction.label'),
      () => _openFindReplaceBar(showReplaceFields: false),
      isEnabled: () => _canFind,
    );
    overrideAction(
      'forge.focusPanel1',
      const ForgeText.id('actions.focusPanel1Action.label'),
      () {
        if ((_layout.middlePanels.value).isNotEmpty) {
          _layout.setActiveMiddlePanelIndex(0);
        }
        widget.systemState.setFocusedPanelLocation(ForgePanelLocation.middle);
      },
    );
    overrideAction(
      'forge.focusPanel2',
      const ForgeText.id('actions.focusPanel2Action.label'),
      () {
        if ((_layout.middlePanels.value).length > 1) {
          _layout.setActiveMiddlePanelIndex(1);
        }
        widget.systemState.setFocusedPanelLocation(ForgePanelLocation.middle);
      },
    );
    overrideAction(
      'forge.focusPanel3',
      const ForgeText.id('actions.focusPanel3Action.label'),
      () {
        if ((_layout.middlePanels.value).length > 2) {
          _layout.setActiveMiddlePanelIndex(2);
        }
        widget.systemState.setFocusedPanelLocation(ForgePanelLocation.middle);
      },
    );
    overrideAction(
      'forge.focusPanel4',
      const ForgeText.id('actions.focusPanel4Action.label'),
      () {
        if ((_layout.middlePanels.value).length > 3) {
          _layout.setActiveMiddlePanelIndex(3);
        }
        widget.systemState.setFocusedPanelLocation(ForgePanelLocation.middle);
      },
    );
    overrideAction(
      'forge.saveAll',
      const ForgeText.id('actions.saveAllAction.label'),
      () => widget.shell.executeAction('file.saveAll'),
    );
    overrideAction(
      'forge.focusNextPanel',
      const ForgeText.id('actions.focusNextPanelAction.label'),
      () => widget.systemState.focusNextPanel(),
    );
    overrideAction(
      'forge.focusPreviousPanel',
      const ForgeText.id('actions.focusPreviousPanelAction.label'),
      () => widget.systemState.focusPreviousPanel(),
    );

    // ── File save actions ──
    // These are the concrete save implementations that menu items
    // and keyboard shortcuts delegate to (file.save, file.saveAll).
    overrideAction(
      'file.save',
      const ForgeText.id('actions.saveAction.label'),
      () => _saveActiveEditor(),
    );
    overrideAction(
      'file.saveAll',
      const ForgeText.id('actions.saveAllAction.label'),
      () => _saveAllDirtyEditors(),
    );
    overrideAction(
      'file.close',
      const ForgeText.id('actions.closeEditorAction.label'),
      () {
        final editor = widget.systemState.activeEditor;
        if (editor != null && mounted) {
          // ignore: discarded_futures
          _handleCloseEditor(editor);
        }
      },
      isEnabled: () => widget.systemState.activeEditor != null,
    );
    overrideAction(
      'file.openFolder',
      const ForgeText.id('actions.openFolderAction.label'),
      () {
        // ignore: discarded_futures
        _handleOpenFolder();
      },
    );
  }

  Future<void> _handleOpenFolder() async {
    final result = await widget.shell.components.pickers.pickFolder(
      title: _shellTextScope.text('files.openFolderDialog.title'),
    );
    if (result == null || !mounted) return;
    widget.onOpenFolder?.call(result);
  }

  /// Subscribes to the active editor's [onStateChanged] stream so the
  /// action bar re-evaluates enablement when selection or undo state changes.
  /// Cancels any previous subscription first.
  void _subscribeToEditorStateChanges() {
    _selectionChangeSubscription?.cancel();
    _selectionChangeSubscription = null;
    final editor = widget.systemState.activeEditor;
    if (editor != null) {
      _selectionChangeSubscription = editor.onStateChanged.listen((_) {
        if (mounted) setState(() {});
      });
    }
  }

  void _onActiveEditorChanged() {
    // Re-subscribe to the new active editor's state-change stream so the
    // action bar refreshes enablement when selection/undo state changes.
    _subscribeToEditorStateChanges();

    if (!_showFindReplaceBar) {
      _clearFindDecorations();
      _setFindTarget(null);
      return;
    }

    final target = _activeFindTarget;
    if (target != null) {
      _clearFindDecorations();
      _searchFindTarget(target);
      if (mounted) setState(() {});
      return;
    }
    _setFindTarget(null);

    final editor = _activeTextEditor;
    if (editor == null) {
      _clearFindDecorations();
      if (mounted) {
        setState(() {
          _findMatches = const [];
          _activeFindMatchIndex = -1;
        });
      }
      return;
    }

    _recomputeFindMatches(editor, moveToFirst: true);
  }

  void _onFindQueryChanged() {
    if (!_showFindReplaceBar) return;
    final target = _activeFindTarget;
    if (target != null) {
      _searchFindTarget(target);
      return;
    }
    final editor = _activeTextEditor;
    if (editor == null) return;
    _recomputeFindMatches(editor, moveToFirst: true);
  }

  void _openFindReplaceBar({required bool showReplaceFields}) {
    final target = _activeFindTarget;
    if (target != null) {
      // A non-text editor: it searches itself; nothing to replace.
      setState(() {
        _showFindReplaceBar = true;
        _showReplaceFields = false;
      });
      _searchFindTarget(target);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _findFieldFocusNode.requestFocus();
      });
      return;
    }
    final editor = _activeTextEditor;
    if (editor == null) {
      unawaited(
        widget.shell.notifications.showWarningText(
          _shellTextScope,
          const ForgeText.id('find.textEditorsOnlyMessage.text'),
        ),
      );
      return;
    }

    if (_findQueryController.text.isEmpty && editor.hasSelection) {
      final selected = editor.selectedText.trim();
      if (selected.isNotEmpty) {
        _findQueryController.text = selected;
      }
    }

    setState(() {
      _showFindReplaceBar = true;
      _showReplaceFields = _showReplaceFields || showReplaceFields;
    });

    _recomputeFindMatches(editor, moveToFirst: true);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (showReplaceFields) {
        _replaceFieldFocusNode.requestFocus();
      } else {
        _findFieldFocusNode.requestFocus();
      }
    });
  }

  void _closeFindReplaceBar() {
    _clearFindDecorations();
    _setFindTarget(null);
    if (!mounted) return;
    setState(() {
      _showFindReplaceBar = false;
      _showReplaceFields = false;
      _findMatches = const [];
      _activeFindMatchIndex = -1;
    });
  }

  void _clearFindDecorations([ForgeTextEditor? editor]) {
    final target = editor ?? _decoratedFindEditor;
    if (target == null) return;
    try {
      target.clearDecorations(_findMatchesDecoration);
      target.clearDecorations(_findCurrentMatchDecoration);
    } catch (_) {
      // Ignore teardown races when editors are disposed while closing UI.
    }
    if (target == _decoratedFindEditor) {
      _decoratedFindEditor = null;
    }
  }

  Pattern _buildFindPattern(String query) {
    return RegExp(RegExp.escape(query), caseSensitive: false);
  }

  void _recomputeFindMatches(
    ForgeTextEditor editor, {
    required bool moveToFirst,
  }) {
    final query = _findQueryController.text;

    if (_decoratedFindEditor != null && _decoratedFindEditor != editor) {
      _clearFindDecorations(_decoratedFindEditor);
    }

    if (query.isEmpty) {
      _clearFindDecorations(editor);
      if (!mounted) return;
      setState(() {
        _findMatches = const [];
        _activeFindMatchIndex = -1;
      });
      return;
    }

    final matches = editor.findAll(_buildFindPattern(query));
    var nextIndex = _activeFindMatchIndex;
    if (matches.isEmpty) {
      nextIndex = -1;
    } else if (moveToFirst || nextIndex < 0 || nextIndex >= matches.length) {
      nextIndex = 0;
    }

    if (!mounted) return;
    setState(() {
      _findMatches = matches;
      _activeFindMatchIndex = nextIndex;
    });

    editor.setDecorations(
      _findMatchesDecoration,
      matches.map((range) => ForgeDecorationRange(range: range)).toList(),
    );

    if (nextIndex >= 0 && nextIndex < matches.length) {
      final activeRange = matches[nextIndex];
      editor.setDecorations(_findCurrentMatchDecoration, [
        ForgeDecorationRange(range: activeRange),
      ]);
      editor.setSelection(activeRange);
      editor.revealRange(activeRange);
    } else {
      editor.clearDecorations(_findCurrentMatchDecoration);
    }

    _decoratedFindEditor = editor;
  }

  void _selectFindMatch({required bool next}) {
    final target = _activeFindTarget;
    if (target != null) {
      next ? target.findNext() : target.findPrevious();
      return;
    }
    final editor = _activeTextEditor;
    if (editor == null || _findMatches.isEmpty) return;

    final lastIndex = _findMatches.length - 1;
    final targetIndex = next
        ? (_activeFindMatchIndex >= lastIndex ? 0 : _activeFindMatchIndex + 1)
        : (_activeFindMatchIndex <= 0 ? lastIndex : _activeFindMatchIndex - 1);

    setState(() {
      _activeFindMatchIndex = targetIndex;
    });

    final activeRange = _findMatches[targetIndex];
    editor.setDecorations(_findCurrentMatchDecoration, [
      ForgeDecorationRange(range: activeRange),
    ]);
    editor.setSelection(activeRange);
    editor.revealRange(activeRange);
  }

  void _replaceCurrentMatch() {
    final editor = _activeTextEditor;
    if (editor == null ||
        _findMatches.isEmpty ||
        _activeFindMatchIndex < 0 ||
        _activeFindMatchIndex >= _findMatches.length) {
      return;
    }

    final replacement = _replaceValueController.text;
    final range = _findMatches[_activeFindMatchIndex];
    editor.replaceRange(range, replacement);
    _recomputeFindMatches(editor, moveToFirst: false);
  }

  void _replaceAllMatches() {
    final editor = _activeTextEditor;
    final query = _findQueryController.text;
    if (editor == null || query.isEmpty) return;

    final replacement = _replaceValueController.text;
    final replacedCount = editor.replaceAll(
      _buildFindPattern(query),
      replacement,
    );
    _recomputeFindMatches(editor, moveToFirst: true);
    widget.shell.notifications.showInformation(
      'Replaced $replacedCount match${replacedCount == 1 ? '' : 'es'}.',
    );
  }

  bool _executeActionWithFallback(List<String> actionIds) {
    for (final id in actionIds) {
      if (widget.shell.executeAction(id)) {
        return true;
      }
    }
    return false;
  }

  List<PopupMenuEntry<String>> _buildEditorContextMenuItems(
    ForgeEditor editor,
  ) {
    final activeTextEditor = editor is ForgeTextEditor ? editor : null;
    final contextActions = widget.shell
        .getContextActionsFor(editor.uri.toString())
        .where(
          (action) =>
              action.id != _actionEditorFind &&
              action.id != _actionEditReplace &&
              action.id != _actionEditFormatDocument,
        )
        .toList(growable: false);

    final entries = <PopupMenuEntry<String>>[
      TomPopupMenuItem<String>(
        tomId: 'editorMenu.cutMenuItem',
        scope: _scope,
        value: 'cmd.cut',
        enabled: activeTextEditor != null,
        child: TomText(tomId: 'editorMenu.cutMenuItem', scope: _scope),
      ),
      TomPopupMenuItem<String>(
        tomId: 'editorMenu.copyMenuItem',
        scope: _scope,
        value: 'cmd.copy',
        enabled: activeTextEditor != null,
        child: TomText(tomId: 'editorMenu.copyMenuItem', scope: _scope),
      ),
      TomPopupMenuItem<String>(
        tomId: 'editorMenu.pasteMenuItem',
        scope: _scope,
        value: 'cmd.paste',
        enabled: activeTextEditor != null,
        child: TomText(tomId: 'editorMenu.pasteMenuItem', scope: _scope),
      ),
      const PopupMenuDivider(),
      TomPopupMenuItem<String>(
        tomId: 'editorMenu.findMenuItem',
        scope: _scope,
        value: 'cmd.find',
        enabled: activeTextEditor != null,
        child: TomText(tomId: 'editorMenu.findMenuItem', scope: _scope),
      ),
      TomPopupMenuItem<String>(
        tomId: 'editorMenu.replaceMenuItem',
        scope: _scope,
        value: 'cmd.replace',
        enabled: activeTextEditor != null,
        child: TomText(tomId: 'editorMenu.replaceMenuItem', scope: _scope),
      ),
      TomPopupMenuItem<String>(
        tomId: 'editorMenu.formatDocumentMenuItem',
        scope: _scope,
        value: 'cmd.format',
        enabled: widget.shell.isActionEnabled(_actionEditFormatDocument),
        child: TomText(
          tomId: 'editorMenu.formatDocumentMenuItem',
          scope: _scope,
        ),
      ),
      const PopupMenuDivider(),
      TomPopupMenuItem<String>(
        tomId: 'editorMenu.editActionBarMenuItem',
        scope: _scope,
        value: 'cmd.editActionBar',
        child: TomText(
          tomId: 'editorMenu.editActionBarMenuItem',
          scope: _scope,
        ),
      ),
    ];

    if (contextActions.isNotEmpty) {
      entries.add(const PopupMenuDivider());
      for (final action in contextActions) {
        entries.add(
          PopupMenuItem<String>(
            value: 'action.${action.id}',
            enabled: forgeActionPermitted(action) && action.isEnabled(),
            child: ForgeNotPermitted.grade(
              grade: forgeActionAuth(action),
              child: Text(action.label),
            ),
          ),
        );
      }
    }

    return entries;
  }

  /// Draws the module contributions keyed by [target]'s kind, and the
  /// target's own items, at [globalPosition] — the shell's one context menu
  /// for every target a view or editor reports (`shell.contextMenus.show`).
  Future<void> _presentContextMenu(
    ForgeContextTarget target,
    Offset globalPosition,
  ) async {
    if (!mounted) return;
    await showForgeContextMenu(
      context,
      controller: widget.shell.contextMenus,
      target: target,
      globalPosition: globalPosition,
    );
  }

  /// A secondary tap in the editor area: the editor's own target under the
  /// pointer, when it is a [ForgeContextTargetProvider] and names one that
  /// has entries, otherwise the generic editor menu.
  Future<void> _showEditorAreaContextMenu(
    Offset globalPosition,
    ForgeEditor editor,
  ) async {
    if (editor is ForgeContextTargetProvider) {
      final target = (editor as ForgeContextTargetProvider).contextTargetAt(
        globalPosition,
      );
      if (target != null &&
          widget.shell.contextMenus.entriesFor(target).isNotEmpty) {
        widget.systemState.setActiveEditor(editor);
        await _presentContextMenu(target, globalPosition);
        return;
      }
    }
    await _showEditorContextMenu(globalPosition, editor);
  }

  Future<void> _showEditorContextMenu(
    Offset globalPosition,
    ForgeEditor editor,
  ) async {
    widget.systemState.setActiveEditor(editor);

    final overlay =
        Overlay.of(context).context.findRenderObject() as RenderBox?;
    if (overlay == null) return;

    final selected = await showMenu<String>(
      context: context,
      position: RelativeRect.fromRect(
        Rect.fromLTWH(globalPosition.dx, globalPosition.dy, 1, 1),
        Offset.zero & overlay.size,
      ),
      items: _buildEditorContextMenuItems(editor),
    );

    if (!mounted || selected == null) return;

    switch (selected) {
      case 'cmd.cut':
        _executeActionWithFallback([_actionForgeCut, 'edit.cut']);
        break;
      case 'cmd.copy':
        _executeActionWithFallback([_actionForgeCopy, 'edit.copy']);
        break;
      case 'cmd.paste':
        _executeActionWithFallback([_actionForgePaste, 'edit.paste']);
        break;
      case 'cmd.find':
        _openFindReplaceBar(showReplaceFields: false);
        break;
      case 'cmd.replace':
        _openFindReplaceBar(showReplaceFields: true);
        break;
      case 'cmd.format':
        _executeActionWithFallback([_actionEditFormatDocument]);
        break;
      case 'cmd.editActionBar':
        _showEditActionBarDialog(editor);
        break;
      default:
        if (selected.startsWith('action.')) {
          final actionId = selected.substring('action.'.length);
          widget.shell.executeAction(actionId);
        }
        break;
    }
  }

  /// Shows a dialog to edit the action bar for the current editor type.
  Future<void> _showEditActionBarDialog(ForgeEditor editor) async {
    final editorTypeId = _editorTypeId(editor);
    if (editorTypeId == null) {
      unawaited(
        widget.shell.notifications.showWarningText(
          _shellTextScope,
          const ForgeText.id('toolbar.cannotEditMessage.text'),
        ),
      );
      return;
    }

    // Get current action bar configuration.
    final currentActions = _preferences.getActionBarActions(editorTypeId);
    final effectiveActions = currentActions.isNotEmpty
        ? currentActions
        : List<String>.from(_defaultActionBarActions);

    // Get all available actions with icons from the action registry.
    // This includes actions without shortcuts (like Open Reference).
    final allActions = widget.shell.actionRegistry.allActions;
    final availableActions = <(String, String, IconData?)>[];
    final seenIds = <String>{};
    for (final action in allActions) {
      if (!seenIds.add(action.id)) continue;
      if (action.icon == null) continue; // Only show actions with icons.
      availableActions.add((action.id, action.label, action.icon));
    }

    // Sort available actions: current editor first, then by label.
    final editorPrefix = _actionPrefixForEditorType(editorTypeId);
    availableActions.sort((a, b) {
      final aIsEditor = a.$1.startsWith(editorPrefix);
      final bIsEditor = b.$1.startsWith(editorPrefix);
      if (aIsEditor && !bIsEditor) return -1;
      if (bIsEditor && !aIsEditor) return 1;
      return a.$2.compareTo(b.$2);
    });

    final result = await showDialog<List<String>>(
      context: context,
      builder: (ctx) => _EditActionBarDialog(
        textScope: _shellTextScope,
        editorTypeId: editorTypeId,
        currentActions: effectiveActions,
        availableActions: availableActions,
      ),
    );

    if (result != null && mounted) {
      _preferences.setActionBarActions(editorTypeId, result);
      await _preferences.save();
      setState(() {}); // Rebuild to show new action bar.
    }
  }

  /// Returns the action ID prefix for an editor type.
  String _actionPrefixForEditorType(String editorTypeId) {
    switch (editorTypeId) {
      case 'dart':
        return 'dart.';
      case 'md':
        return 'md.';
      case 'yaml':
        return 'yaml.';
      default:
        return 'forge.edit.';
    }
  }

  /// Listens for chord completions to execute the bound action.
  ///
  /// When a chord is entered, opens the quick-open dropdown in chord mode.
  /// When a chord completes or is cancelled, closes the quick-open.
  void _listenForChordCompletions() {
    _chordSubscription = widget.shell.shortcuts.onChordStateChanged.listen((
      event,
    ) {
      switch (event.state) {
        case ForgeChordState.entered:
          // Open quick-open in chord mode with the completions.
          _openQuickOpenChord(event.firstKey!, event.completions);
        case ForgeChordState.completed:
          if (event.executedBinding != null) {
            widget.shell.executeAction(event.executedBinding!.action.id);
          }
          _closeQuickOpen();
        case ForgeChordState.cancelled:
          _closeQuickOpen();
      }
    });
  }

  /// Listens for shortcut menu selections to execute the chosen action.
  void _listenForMenuSelections() {
    _menuSubscription = widget.shell.shortcuts.onMenuStateChanged.listen((
      event,
    ) {
      if (event.state == ForgeShortcutMenuState.selected &&
          event.selectedEntry != null) {
        widget.shell.executeAction(event.selectedEntry!.action.id);
      }
    });
  }

  /// Converts a [KeyEvent] to a [ForgeShortcutKey] for chord matching.
  ForgeShortcutKey? _keyEventToShortcutKey(KeyEvent event) {
    if (event is! KeyDownEvent) return null;
    return ForgeShortcutKey.fromPressed(
      event.logicalKey,
      HardwareKeyboard.instance.logicalKeysPressed,
    );
  }

  /// Key event handler that intercepts chord shortcut sequences and
  /// shortcut menu triggers.
  ///
  /// Returns [KeyEventResult.handled] when a chord is in progress or
  /// completed, or when a shortcut menu is opened or a follow-up key
  /// is matched, preventing the normal [Shortcuts] widget from processing
  /// the event.
  KeyEventResult _handleChordKeyEvent(FocusNode node, KeyEvent event) {
    // Cancel chord or close menu on Escape.
    if (event is KeyDownEvent &&
        event.logicalKey == LogicalKeyboardKey.escape) {
      if (widget.shell.shortcuts.activeMenu != null) {
        widget.shell.shortcuts.closeMenu();
        return KeyEventResult.handled;
      }
      if (widget.shell.shortcuts.isChordPending) {
        widget.shell.shortcuts.cancelChord();
        return KeyEventResult.handled;
      }
      return KeyEventResult.ignored;
    }

    final shortcutKey = _keyEventToShortcutKey(event);
    if (shortcutKey == null) return KeyEventResult.ignored;

    // If a shortcut menu is open, route follow-up keys to it.
    // However, if the user presses the menu trigger combo again
    // (Shift+PrimaryModifier+key), close the current menu first and
    // attempt to open a new one instead of routing into handleMenuKey.
    if (widget.shell.shortcuts.activeMenu != null) {
      if (shortcutKey.shift &&
          shortcutKey.primaryModifier &&
          !shortcutKey.alt) {
        widget.shell.shortcuts.closeMenu();
        // Fall through to the openMenu check below.
      } else {
        // The user may still hold Shift+Cmd/Ctrl — strip modifiers and
        // match on the bare key.
        widget.shell.shortcuts.handleMenuKey(shortcutKey.key);
        return KeyEventResult.handled;
      }
    }

    final boundActionId = forgeActionIdForKey(
      widget.shell.shortcuts,
      shortcutKey,
    );

    // Detect Shift+PrimaryModifier+<key> to open a shortcut menu — unless the
    // key is bound to an action: Shift+Primary+Z redoes, Shift+Primary+K
    // deletes a line, and one key has one meaning.
    if (boundActionId == null &&
        shortcutKey.shift &&
        shortcutKey.primaryModifier &&
        !shortcutKey.alt) {
      if (widget.shell.shortcuts.openMenu(shortcutKey.key)) {
        return KeyEventResult.handled;
      }
    }

    final result = widget.shell.shortcuts.handleKeyForChord(shortcutKey);
    if (result != null) {
      // Chord completed — event consumed (action executed via listener).
      return KeyEventResult.handled;
    }
    if (widget.shell.shortcuts.isChordPending) {
      // First key of chord matched — consume event to prevent normal dispatch.
      return KeyEventResult.handled;
    }

    final actionId = boundActionId;
    if (actionId == null) return KeyEventResult.ignored;
    // A text-editing key typed into a text field outside the editors — find,
    // quick open, chat, settings — belongs to that field: its own undo, its
    // own select-all. The shell neither runs the action nor takes the key.
    if (actionId.startsWith('forge.edit.') && _focusInNonEditorTextField()) {
      return KeyEventResult.ignored;
    }
    // A key whose action did nothing is not consumed, so whatever is below
    // the shell in the chain — the platform's menu, a text field — gets it.
    return widget.shell.executeAction(actionId)
        ? KeyEventResult.handled
        : KeyEventResult.ignored;
  }

  /// Whether the primary focus is a text field outside the editor area.
  bool _focusInNonEditorTextField() {
    final context = FocusManager.instance.primaryFocus?.context;
    if (context == null) return false;
    if (context.findAncestorWidgetOfExactType<EditableText>() == null) {
      return false;
    }
    return context.getInheritedWidgetOfExactType<_ForgeEditorRegion>() == null;
  }

  // ── The platform menu and the keystroke it may echo ──

  /// The last key-down Flutter saw: the key and its modifiers, and when.
  ({LogicalKeyboardKey key, bool meta, bool control, bool shift, bool alt})?
  _lastKeyDown;
  DateTime? _lastKeyDownAt;

  /// Records every key-down Flutter receives, before focus dispatch, so a
  /// platform menu selection can tell its own keystroke apart from a click.
  bool _recordKeyDown(KeyEvent event) {
    if (event is KeyDownEvent) {
      final keyboard = HardwareKeyboard.instance;
      _lastKeyDown = (
        key: event.logicalKey,
        meta: keyboard.isMetaPressed,
        control: keyboard.isControlPressed,
        shift: keyboard.isShiftPressed,
        alt: keyboard.isAltPressed,
      );
      _lastKeyDownAt = DateTime.now();
    }
    return false;
  }

  /// Runs [run] for a platform menu selection — unless the selection is the
  /// echo of a keystroke Flutter already received and routed: its
  /// [accelerator]'s key-down arrived within half a second. A click, or a
  /// keystroke the platform menu took before Flutter saw it, runs.
  void _fromPlatformMenu(SingleActivator? accelerator, VoidCallback run) {
    final seen = _lastKeyDown;
    final at = _lastKeyDownAt;
    if (accelerator != null &&
        seen != null &&
        at != null &&
        DateTime.now().difference(at) < const Duration(milliseconds: 500) &&
        seen.key == accelerator.trigger &&
        seen.meta == accelerator.meta &&
        seen.control == accelerator.control &&
        seen.shift == accelerator.shift &&
        seen.alt == accelerator.alt) {
      if (debugEnabled) {
        debugPrint(
          '[ForgeShellScaffold] menu selection for '
          '${accelerator.trigger.keyLabel} is the echo of a keystroke '
          'already handled; not run again',
        );
      }
      return;
    }
    run();
  }

  /// A platform menu item with an accelerator, guarded against running a
  /// second time for a keystroke Flutter already handled.
  PlatformMenuItem _guardedPlatformMenuItem({
    required String label,
    required SingleActivator? shortcut,
    required VoidCallback run,
    String? actionId,
  }) {
    final item = PlatformMenuItem(
      label: label,
      shortcut: shortcut,
      onSelected: () => _fromPlatformMenu(shortcut, run),
    );
    if (actionId != null) _platformItemAction[item] = actionId;
    return item;
  }

  /// The action a platform menu item runs, for [_gradedPlatformMenus].
  final Expando<String> _platformItemAction = Expando<String>();

  /// A platform menu item that runs the action [actionId].
  PlatformMenuItem _actionPlatformMenuItem(String label, String actionId) {
    final item = PlatformMenuItem(
      label: label,
      onSelected: () => widget.shell.executeAction(actionId),
    );
    _platformItemAction[item] = actionId;
    return item;
  }

  /// The authorization grade of the registered action [actionId]
  /// ([forgeActionAuth]); full for an id nothing is registered under.
  TomAuthState _actionAuth(String actionId) {
    final action = widget.shell.actionRegistry.getAction(actionId);
    return action == null ? TomAuthState.full : forgeActionAuth(action);
  }

  /// [menus] as the user may use them: an item whose action he may not see
  /// is left out, one he may see but not run is disabled (a native menu has
  /// no tooltip to say why), a group or menu left empty is left out.
  List<PlatformMenuItem> _gradedPlatformMenus(List<PlatformMenuItem> menus) {
    final out = <PlatformMenuItem>[];
    for (final item in menus) {
      if (item is PlatformMenu) {
        final inner = _gradedPlatformMenus(item.menus);
        if (inner.isNotEmpty) {
          out.add(PlatformMenu(label: item.label, menus: inner));
        }
      } else if (item is PlatformMenuItemGroup) {
        final inner = _gradedPlatformMenus(item.members);
        if (inner.isNotEmpty) out.add(PlatformMenuItemGroup(members: inner));
      } else {
        final actionId = _platformItemAction[item];
        final grade = actionId == null
            ? TomAuthState.full
            : _actionAuth(actionId);
        if (!grade.isVisible) continue;
        out.add(
          grade.isInteractive
              ? item
              : PlatformMenuItem(label: item.label, shortcut: item.shortcut),
        );
      }
    }
    return out;
  }

  /// The menu accelerator of [actionId]: its binding in the shell's table.
  SingleActivator? _acceleratorFor(String actionId) {
    final binding = widget.shell.shortcuts.getBinding(actionId);
    if (binding == null || binding.isChord) return null;
    return binding.key.toActivator();
  }

  PlatformMenuItem _platformMenuItem(
    String label,
    String actionId, {
    String? bindingId,
  }) {
    return _guardedPlatformMenuItem(
      label: label,
      shortcut: _acceleratorFor(bindingId ?? actionId),
      actionId: actionId,
      run: () => widget.shell.executeAction(actionId),
    );
  }

  /// Whether to use the native platform menu bar (macOS desktop).
  bool get _usePlatformMenu =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.macOS;

  @override
  Widget build(BuildContext context) {
    // The shell's own widgets read their texts and are graded under the
    // scope the shell's module was mounted with.
    Widget body = ForgeShellScope(
      textScope: _shellTextScope,
      child: Shortcuts(
        shortcuts: _buildShortcuts(),
        child: Actions(
          actions: _buildActions(),
          child: Focus(
            onKeyEvent: _handleChordKeyEvent,
            child: Focus(
              autofocus: true,
              child: Material(
                child: Stack(
                  children: [
                    // The kit's notifications over the shell: the toasts, and
                    // the history above the status bar while it is open.
                    ForgeNotificationLayer(
                      manager: widget.notificationManager,
                      child: Column(
                        children: [
                          _buildTitleBar(context),
                          // On macOS desktop, the menu is in the native menu bar;
                          // a full-screen application shows none in the window.
                          if (!_usePlatformMenu &&
                              !(_application?.isFullScreen ?? false))
                            // The shell's own optional parts are elements of
                            // the shell's package, graded like any other.
                            ForgeGraded(
                              grade: _shellTextScope.auth(
                                'chrome.menuBarPanel',
                              ),
                              child: ForgeMenuBar(
                                shellApi: widget.shell,
                                onCommandPalette: _toggleCommandPalette,
                                onSettings: _openSettings,
                                currentThemeMode: _preferences.themeMode,
                                onThemeModeChanged: (mode) {
                                  _preferences.themeMode = mode;
                                },
                                highContrast: _preferences.highContrast,
                                onHighContrastChanged: (value) {
                                  _preferences.highContrast = value;
                                },
                              ),
                            ),
                          Expanded(child: _buildContentArea(context)),
                          ForgeGraded(
                            grade: _shellTextScope.auth(
                              'chrome.statusBarPanel',
                            ),
                            child: ForgeStatusBarWidget(
                              controller: widget.statusBarController,
                              systemState: widget.systemState,
                              progressManager: widget.shell.progress,
                            ),
                          ),
                        ],
                      ),
                    ),
                    // Shortcut menu overlay (concept §11.4).
                    ForgeShortcutMenuPopup(
                      shortcutManager: widget.shell.shortcuts,
                    ),
                    // Chord completions are shown via the quick-open dropdown
                    // in chord mode (_openQuickOpenChord). The standalone
                    // ForgeChordOverlay was removed to avoid duplicate display.
                    // Open With dialog when multiple editors can handle a file.
                    ValueListenableBuilder<(Uri, List<ForgeEditorChoice>)?>(
                      valueListenable: _layout.pendingEditorChoice,
                      builder: (context, pending, _) {
                        if (pending == null) return const SizedBox.shrink();
                        final (uri, choices) = pending;
                        return FocusScope(
                          autofocus: true,
                          child: ForgeOpenWithDialog(
                            uri: uri,
                            choices: choices,
                            onChoiceSelected: (choice) {
                              _layout.resolveEditorChoice(choice, uri);
                            },
                            onCancel: () {
                              _layout.pendingEditorChoice.value = null;
                            },
                          ),
                        );
                      },
                    ),
                    if (_showCommandPalette && _quickOpenMode != null)
                      _buildQuickOpenOverlay(),
                    if (_dialogOverlay != null) ...[_dialogOverlay!],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );

    // Wrap with native platform menu bar on macOS desktop.
    if (_usePlatformMenu) {
      body = PlatformMenuBar(
        menus: _gradedPlatformMenus(_buildPlatformMenus()),
        child: body,
      );
    }

    return body;
  }

  /// Build native platform menu items for macOS.
  ///
  /// Only concept §11.3 standard shortcuts are shown as accelerators.
  /// Menu items for non-concept actions remain for discoverability but
  /// without keyboard accelerators — those actions are accessible via
  /// the command palette or custom shortcut menus (concept §11.4).
  List<PlatformMenuItem> _buildPlatformMenus() {
    return [
      PlatformMenu(
        label:
            _application?.title ??
            _shellTextScope.text('menu.applicationMenuItem.label'),
        menus: [
          PlatformMenuItemGroup(
            members: [
              const PlatformProvidedMenuItem(
                type: PlatformProvidedMenuItemType.about,
              ),
            ],
          ),
          PlatformMenuItemGroup(
            members: [
              const PlatformProvidedMenuItem(
                type: PlatformProvidedMenuItemType.quit,
              ),
            ],
          ),
        ],
      ),
      PlatformMenu(
        label: _shellTextScope.text('menu.fileMenuItem.label'),
        menus: [
          PlatformMenuItemGroup(
            members: [
              _actionPlatformMenuItem(
                _shellTextScope.text('menu.file.newFileMenuItem.label'),
                'file.new',
              ),
              _actionPlatformMenuItem(
                _shellTextScope.text('menu.file.openFolderMenuItem.label'),
                'file.openFolder',
              ),
            ],
          ),
          // Concept §11.3: Cmd+S = "Save all dirty editors".
          PlatformMenuItemGroup(
            members: [
              _guardedPlatformMenuItem(
                label: _shellTextScope.text('menu.file.saveAllMenuItem.label'),
                shortcut: const SingleActivator(
                  LogicalKeyboardKey.keyS,
                  meta: true,
                ),
                actionId: 'file.saveAll',
                run: () => widget.shell.executeAction('file.saveAll'),
              ),
              _actionPlatformMenuItem(
                _shellTextScope.text('menu.file.closeEditorMenuItem.label'),
                'file.close',
              ),
            ],
          ),
          PlatformMenuItemGroup(
            members: [
              PlatformMenuItem(
                label: _shellTextScope.text('menu.file.settingsMenuItem.label'),
                onSelected: _openSettings,
              ),
            ],
          ),
        ],
      ),
      PlatformMenu(
        label: _shellTextScope.text('menu.editMenuItem.label'),
        menus: [
          // The accelerators are the binding table's (concept §11.3), so a
          // rebound key shows here too.
          PlatformMenuItemGroup(
            members: [
              _platformMenuItem(
                _shellTextScope.text('menu.edit.undoMenuItem.label'),
                'edit.undo',
                bindingId: StandardEditingActions.undoActionId,
              ),
              _platformMenuItem(
                _shellTextScope.text('menu.edit.redoMenuItem.label'),
                'edit.redo',
                bindingId: StandardEditingActions.redoActionId,
              ),
            ],
          ),
          PlatformMenuItemGroup(
            members: [
              _guardedPlatformMenuItem(
                label: _shellTextScope.text('menu.edit.cutMenuItem.label'),
                shortcut: const SingleActivator(
                  LogicalKeyboardKey.keyX,
                  meta: true,
                ),
                actionId: 'edit.cut',
                run: () => widget.shell.executeAction('edit.cut'),
              ),
              _guardedPlatformMenuItem(
                label: _shellTextScope.text('menu.edit.copyMenuItem.label'),
                shortcut: const SingleActivator(
                  LogicalKeyboardKey.keyC,
                  meta: true,
                ),
                actionId: 'edit.copy',
                run: () => widget.shell.executeAction('edit.copy'),
              ),
              _guardedPlatformMenuItem(
                label: _shellTextScope.text('menu.edit.pasteMenuItem.label'),
                shortcut: const SingleActivator(
                  LogicalKeyboardKey.keyV,
                  meta: true,
                ),
                actionId: 'edit.paste',
                run: () => widget.shell.executeAction('edit.paste'),
              ),
            ],
          ),
          // Concept §11.3: Cmd+F = Find in focused component.
          PlatformMenuItemGroup(
            members: [
              _guardedPlatformMenuItem(
                label: _shellTextScope.text('menu.edit.findMenuItem.label'),
                shortcut: const SingleActivator(
                  LogicalKeyboardKey.keyF,
                  meta: true,
                ),
                actionId: 'editor.find',
                run: () => widget.shell.executeAction('editor.find'),
              ),
              _actionPlatformMenuItem(
                _shellTextScope.text('menu.edit.replaceMenuItem.label'),
                'edit.replace',
              ),
            ],
          ),
        ],
      ),
      PlatformMenu(
        label: _shellTextScope.text('menu.viewMenuItem.label'),
        menus: [
          PlatformMenuItemGroup(
            members: [
              _guardedPlatformMenuItem(
                label: _shellTextScope.text(
                  'menu.view.commandPaletteMenuItem.label',
                ),
                shortcut: const SingleActivator(
                  LogicalKeyboardKey.keyP,
                  meta: true,
                  shift: true,
                ),
                run: _toggleCommandPalette,
              ),
            ],
          ),
          PlatformMenuItemGroup(
            members: [
              _guardedPlatformMenuItem(
                label: _shellTextScope.text(
                  'menu.view.toggleLeftPanelMenuItem.label',
                ),
                shortcut: const SingleActivator(
                  LogicalKeyboardKey.keyL,
                  meta: true,
                ),
                run: () =>
                    widget.shell.layout.togglePanel(ForgePanelLocation.left),
              ),
              _guardedPlatformMenuItem(
                label: _shellTextScope.text(
                  'menu.view.toggleRightPanelMenuItem.label',
                ),
                shortcut: const SingleActivator(
                  LogicalKeyboardKey.keyR,
                  meta: true,
                ),
                run: () =>
                    widget.shell.layout.togglePanel(ForgePanelLocation.right),
              ),
            ],
          ),
        ],
      ),
      PlatformMenu(
        label: _shellTextScope.text('menu.goMenuItem.label'),
        menus: [
          PlatformMenuItemGroup(
            members: [
              _platformMenuItem(
                _shellTextScope.text('menu.go.backMenuItem.label'),
                TomForgeShellModule.navigateBackActionId,
              ),
              _platformMenuItem(
                _shellTextScope.text('menu.go.forwardMenuItem.label'),
                TomForgeShellModule.navigateForwardActionId,
              ),
            ],
          ),
          PlatformMenuItemGroup(
            members: [
              _guardedPlatformMenuItem(
                label: _shellTextScope.text('menu.go.goToFileMenuItem.label'),
                shortcut: const SingleActivator(
                  LogicalKeyboardKey.keyP,
                  meta: true,
                  shift: true,
                ),
                run: _toggleCommandPalette,
              ),
            ],
          ),
        ],
      ),
      PlatformMenu(
        label: _shellTextScope.text('menu.toolsMenuItem.label'),
        menus: _buildToolsPlatformMenuItems(),
      ),
      PlatformMenu(
        label: _shellTextScope.text('menu.helpMenuItem.label'),
        menus: [
          PlatformMenuItem(
            label: _shellTextScope.text(
              'menu.help.aboutApplicationMenuItem.label',
            ),
            onSelected: () {},
          ),
        ],
      ),
    ];
  }

  Map<String, List<ForgeAction>> _toolActionsByModule() {
    final result = <String, List<ForgeAction>>{};

    for (final module in widget.shell.modules.allKitModules) {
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
        result[module.displayName] = actions;
      }
    }

    return result;
  }

  List<PlatformMenuItem> _buildToolsPlatformMenuItems() {
    final grouped = _toolActionsByModule();
    if (grouped.isEmpty) {
      return [
        PlatformMenuItem(
          label: _shellTextScope.text('menu.tools.noToolsMenuItem.label'),
          onSelected: () {},
        ),
      ];
    }

    final hasMultipleModules = grouped.length > 1;
    final items = <PlatformMenuItem>[];
    for (final entry in grouped.entries) {
      final moduleItems = entry.value
          .map((action) => _actionPlatformMenuItem(action.label, action.id))
          .toList(growable: false);

      if (hasMultipleModules) {
        items.add(PlatformMenu(label: entry.key, menus: moduleItems));
      } else {
        items.addAll(moduleItems);
      }
    }

    return items;
  }

  Map<ShortcutActivator, Intent> _buildShortcuts() {
    try {
      final useMetaPrimary = defaultTargetPlatform == TargetPlatform.macOS;

      SingleActivator primaryActivator(
        LogicalKeyboardKey key, {
        bool shift = false,
      }) {
        return SingleActivator(
          key,
          meta: useMetaPrimary,
          control: !useMetaPrimary,
          shift: shift,
        );
      }

      final shortcuts = <ShortcutActivator, Intent>{
        primaryActivator(LogicalKeyboardKey.keyP): const _ActionPaletteIntent(),
        primaryActivator(LogicalKeyboardKey.keyP, shift: true):
            const _CommandPaletteIntent(),
        const SingleActivator(LogicalKeyboardKey.f1):
            const _CommandPaletteIntent(),
        primaryActivator(LogicalKeyboardKey.keyL):
            const _ToggleLeftPanelIntent(),
        primaryActivator(LogicalKeyboardKey.keyR):
            const _ToggleRightPanelIntent(),
        primaryActivator(LogicalKeyboardKey.keyB):
            const _ToggleBottomPanelIntent(),
        primaryActivator(LogicalKeyboardKey.keyF): const _FocusSearchIntent(),
        primaryActivator(LogicalKeyboardKey.digit1):
            const _FocusMiddlePanelIntent(0),
        primaryActivator(LogicalKeyboardKey.digit2):
            const _FocusMiddlePanelIntent(1),
        primaryActivator(LogicalKeyboardKey.digit3):
            const _FocusMiddlePanelIntent(2),
        primaryActivator(LogicalKeyboardKey.digit4):
            const _FocusMiddlePanelIntent(3),
        primaryActivator(LogicalKeyboardKey.bracketRight):
            const _FocusNextPanelIntent(),
        primaryActivator(LogicalKeyboardKey.bracketLeft):
            const _FocusPreviousPanelIntent(),
        primaryActivator(LogicalKeyboardKey.keyS): const _SaveIntent(),
      };

      // Module direct (non-chord) bindings are dispatched by
      // _handleChordKeyEvent via the allBindings lookup.  They are NOT
      // duplicated here to avoid showing duplicate entries in the
      // shortcut configuration UI.

      if (debugEnabled) {
        debugPrint('[ForgeShellScaffold] shortcut count: ${shortcuts.length}');
      }

      return shortcuts;
    } catch (error, stackTrace) {
      debugPrint('[ForgeShellScaffold] build shortcuts failed: $error');
      debugPrint('$stackTrace');
      rethrow;
    }
  }

  Map<Type, Action<Intent>> _buildActions() {
    return {
      _ActionPaletteIntent: CallbackAction<_ActionPaletteIntent>(
        onInvoke: (_) {
          if (_quickOpenMode == ForgeQuickOpenMode.actions) {
            _closeQuickOpen();
          } else {
            _openQuickOpen(ForgeQuickOpenMode.actions);
          }
          return null;
        },
      ),
      _CommandPaletteIntent: CallbackAction<_CommandPaletteIntent>(
        onInvoke: (_) {
          _toggleCommandPalette();
          return null;
        },
      ),
      _ToggleLeftPanelIntent: CallbackAction<_ToggleLeftPanelIntent>(
        onInvoke: (_) {
          widget.shell.layout.togglePanel(ForgePanelLocation.left);
          return null;
        },
      ),
      _ToggleRightPanelIntent: CallbackAction<_ToggleRightPanelIntent>(
        onInvoke: (_) {
          widget.shell.layout.togglePanel(ForgePanelLocation.right);
          return null;
        },
      ),
      _ToggleBottomPanelIntent: CallbackAction<_ToggleBottomPanelIntent>(
        onInvoke: (_) {
          widget.shell.layout.togglePanel(ForgePanelLocation.bottom);
          return null;
        },
      ),
      _FocusSearchIntent: CallbackAction<_FocusSearchIntent>(
        onInvoke: (_) {
          _openFindReplaceBar(showReplaceFields: false);
          return null;
        },
      ),
      _FocusMiddlePanelIntent: CallbackAction<_FocusMiddlePanelIntent>(
        onInvoke: (intent) {
          final panelIndex = intent.panelIndex;
          final panelCount = (_layout.middlePanels.value).length;
          if (panelIndex < panelCount) {
            _layout.setActiveMiddlePanelIndex(panelIndex);
          }
          widget.systemState.setFocusedPanelLocation(ForgePanelLocation.middle);
          ForgeAccessibility.announcePolite(
            _shellTextScope.text(
              'accessibility.middlePanelFocusedMessage.text',
              params: {'number': panelIndex + 1},
            ),
          );
          return null;
        },
      ),
      _FocusNextPanelIntent: CallbackAction<_FocusNextPanelIntent>(
        onInvoke: (_) {
          widget.systemState.focusNextPanel();
          ForgeAccessibility.announcePolite(
            _shellTextScope.text('accessibility.nextPanelFocusedMessage.text'),
          );
          return null;
        },
      ),
      _FocusPreviousPanelIntent: CallbackAction<_FocusPreviousPanelIntent>(
        onInvoke: (_) {
          widget.systemState.focusPreviousPanel();
          ForgeAccessibility.announcePolite(
            _shellTextScope.text(
              'accessibility.previousPanelFocusedMessage.text',
            ),
          );
          return null;
        },
      ),
      _SaveIntent: CallbackAction<_SaveIntent>(
        onInvoke: (_) {
          widget.shell.executeAction('file.saveAll');
          return null;
        },
      ),
      _ModuleActionIntent: CallbackAction<_ModuleActionIntent>(
        onInvoke: (intent) {
          widget.shell.executeAction(intent.actionId);
          return null;
        },
      ),
    };
  }

  /// The quick-open overlay a registered module contributes for [mode]
  /// (`ForgeQuickOpenExtra`), or null: the shell has none of its own, and
  /// without one quick open and the command palette do not open.
  ForgeQuickOpenBuilder? _quickOpenBuilderFor(ForgeQuickOpenMode mode) =>
      forgeQuickOpenBuilderFor(widget.shell.modules, mode);

  void _toggleCommandPalette() {
    if (_quickOpenMode != null) {
      _closeQuickOpen();
    } else {
      _openQuickOpen(ForgeQuickOpenMode.all);
    }
  }

  /// Opens the quick-open palette when the user starts typing in the search
  /// field while the palette is not already visible.
  void _onSearchFieldChanged() {
    if (_quickOpenMode != null) return;
    if (_quickOpenBuilderFor(ForgeQuickOpenMode.all) == null) return;
    if (_quickOpenSearchController.text.isNotEmpty) {
      setState(() {
        _showCommandPalette = true;
        _quickOpenMode = ForgeQuickOpenMode.all;
      });
    }
  }

  void _openQuickOpen(ForgeQuickOpenMode mode) {
    if (_quickOpenBuilderFor(mode) == null) return;
    setState(() {
      _showCommandPalette = true;
      _quickOpenMode = mode;
      _quickOpenSearchController.clear();
    });
    _quickOpenFocusNode.requestFocus();
    ForgeAccessibility.announceAssertive(
      mode == ForgeQuickOpenMode.actions
          ? _shellTextScope.text(
              'accessibility.actionPaletteOpenedMessage.text',
            )
          : _shellTextScope.text('accessibility.quickOpenOpenedMessage.text'),
    );
  }

  void _openQuickOpenChord(
    ForgeShortcutKey firstKey,
    List<ForgeShortcutBinding> completions,
  ) {
    if (_quickOpenBuilderFor(ForgeQuickOpenMode.chord) == null) return;
    // Cancel the auto-close timer — the UI now owns the chord lifecycle.
    final shortcuts = widget.shell.shortcuts;
    if (shortcuts is DefaultShortcutManager) {
      shortcuts.cancelChordTimer();
    }
    setState(() {
      _showCommandPalette = true;
      _quickOpenMode = ForgeQuickOpenMode.chord;
      _chordFirstKeyForQuickOpen = firstKey;
      _chordCompletionsForQuickOpen = completions;
      _quickOpenSearchController.clear();
    });
    _quickOpenFocusNode.requestFocus();
    ForgeAccessibility.announceAssertive(
      _shellTextScope.text('accessibility.chordPendingMessage.text'),
    );
  }

  void _closeQuickOpen() {
    // Cancel any pending chord state so subsequent key presses work normally.
    if (widget.shell.shortcuts.isChordPending) {
      widget.shell.shortcuts.cancelChord();
    }
    setState(() {
      _showCommandPalette = false;
      _quickOpenMode = null;
      _chordFirstKeyForQuickOpen = null;
      _chordCompletionsForQuickOpen = const [];
      _quickOpenSearchController.clear();
    });
    // Return focus to the scaffold so keyboard shortcuts work again.
    // The search field TextField steals focus; unfocusing it lets the
    // scaffold's Focus(autofocus: true) reclaim events.
    _quickOpenFocusNode.unfocus();
  }

  Future<void> _openHelpDocument() async {
    // The help markdown, written to the workspace's .forge/ through its file
    // system once, then opened.
    final fs = widget.shell.fileSystem;
    final help = fs.uriOf('.forge/help/keyboard_shortcuts.md');
    if (!await fs.exists(help)) {
      await fs.writeTextMakingFolder(
        help,
        _shellTextScope.text('help.keyboardShortcutsMessage.text'),
      );
    }
    if (mounted) _layout.openFile(help);
  }

  Widget _buildQuickOpenOverlay() {
    final mode = _quickOpenMode!;
    final builder = _quickOpenBuilderFor(mode);
    if (builder == null) return const SizedBox.shrink();
    // Position the dropdown below the search bar.
    return GestureDetector(
      onTap: _closeQuickOpen,
      behavior: HitTestBehavior.opaque,
      child: Container(
        color: Colors.transparent,
        child: Stack(
          children: [
            Positioned(
              top: ForgeDimensions.titleBarHeight,
              left: 0,
              right: 0,
              child: Center(
                child: GestureDetector(
                  onTap: () {}, // Prevent dismiss when tapping dropdown.
                  child: SizedBox(
                    width: 400,
                    child: builder(
                      _quickOpenWidgetKey,
                      ForgeQuickOpenRequest(
                        api: widget.shell,
                        mode: mode,
                        onDismiss: _closeQuickOpen,
                        initialQuery: _quickOpenSearchController.text,
                        chordFirstKey: _chordFirstKeyForQuickOpen,
                        chordCompletions: _chordCompletionsForQuickOpen,
                        searchController: _quickOpenSearchController,
                        searchFocusNode: _quickOpenFocusNode,
                        searchConfig: _preferences.searchConfig,
                        onOpenFile: (uri) => _layout.openFile(uri),
                        onOpenHelp: _openHelpDocument,
                        onOpenSettings: _openSettings,
                        configSectionTarget: _configSectionTarget,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTitleBar(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      height: ForgeDimensions.titleBarHeight,
      color: theme.colorScheme.surface,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Row(
        children: [
          // Left cluster: action bar, an optional part of the shell.
          ForgeGraded(
            grade: _shellTextScope.auth('chrome.actionBarPanel'),
            child: _buildActionBar(context),
          ),
          const SizedBox(width: 8),
          // Center cluster: nav buttons + search field + application switcher.
          Expanded(
            child: Align(
              alignment: Alignment.center,
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final availableWidth = constraints.maxWidth;
                  final switcherMaxWidth = availableWidth < 520 ? 120.0 : 180.0;
                  // Fixed-width siblings the search box shares the row with:
                  // the two 48px Back / Forward buttons and the spacing (8
                  // before the search box, 12 after it), reserved so the
                  // min-sized row never overflows.
                  const navButtonsWidth = 96.0;
                  const rowSpacing = 8.0 + 12.0;
                  final searchWidth =
                      (availableWidth -
                              navButtonsWidth -
                              switcherMaxWidth -
                              rowSpacing)
                          .clamp(180.0, 400.0)
                          .toDouble();

                  return Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _buildNavigationButton(
                        icon: Icons.arrow_back,
                        tomId: 'header.goBackIconButton',
                        enabled: widget.shell.navigationHistory.canGoBack,
                        go: widget.shell.navigationHistory.goBack,
                      ),
                      _buildNavigationButton(
                        icon: Icons.arrow_forward,
                        tomId: 'header.goForwardIconButton',
                        enabled: widget.shell.navigationHistory.canGoForward,
                        go: widget.shell.navigationHistory.goForward,
                      ),
                      const SizedBox(width: 8),
                      SizedBox(
                        key: _searchBoxKey,
                        width: searchWidth,
                        height: 32,
                        child: Container(
                          decoration: BoxDecoration(
                            color: theme.colorScheme.surfaceContainerHighest,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Row(
                            children: [
                              // Command Palette icon button.
                              SizedBox(
                                width: 32,
                                height: 32,
                                child: TomIconButton(
                                  tomId: 'header.commandPaletteIconButton',
                                  scope: _scope,
                                  padding: EdgeInsets.zero,
                                  constraints: const BoxConstraints(
                                    minWidth: 32,
                                    minHeight: 32,
                                  ),
                                  icon: Icon(
                                    Icons.terminal,
                                    size: 16,
                                    color: theme.colorScheme.onSurface
                                        .withValues(alpha: 0.5),
                                  ),
                                  onPressed: _toggleCommandPalette,
                                ),
                              ),
                              Expanded(
                                child: Focus(
                                  onKeyEvent: _handleSearchFieldKeyEvent,
                                  // One search box whose element, and so
                                  // its hint, switches with the mode.
                                  child: switch (_quickOpenMode) {
                                    ForgeQuickOpenMode.actions =>
                                      _buildQuickOpenSearchField(
                                        theme,
                                        tomId: 'header.actionsSearchField',
                                      ),
                                    ForgeQuickOpenMode.chord =>
                                      _buildQuickOpenSearchField(
                                        theme,
                                        tomId: 'header.shortcutsSearchField',
                                      ),
                                    _ => _buildQuickOpenSearchField(
                                      theme,
                                      tomId: 'header.quickOpenSearchField',
                                    ),
                                  },
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      TomPopupMenuButton<ForgeApplication>(
                        tomId: 'header.applicationSelect',
                        scope: _scope,
                        onSelected: (app) {
                          widget.shell.applications.activate(app.id);
                        },
                        itemBuilder: (context) {
                          final apps = widget.shell.applications.all;
                          return apps.map((app) {
                            final isActive = identical(app, _application);
                            return PopupMenuItem<ForgeApplication>(
                              value: app,
                              child: Row(
                                children: [
                                  if (app.icon != null)
                                    Padding(
                                      padding: const EdgeInsets.only(right: 8),
                                      child: Icon(app.icon, size: 16),
                                    ),
                                  Expanded(child: Text(app.displayTitle)),
                                  if (app.lifecycle.busy.value case final busy?)
                                    Padding(
                                      padding: const EdgeInsets.only(left: 8),
                                      child: Tooltip(
                                        message: busy,
                                        child: Icon(
                                          Icons.autorenew,
                                          key: ValueKey(
                                            'forge.application.busy.${app.id}',
                                          ),
                                          size: 16,
                                          color: theme.colorScheme.tertiary,
                                        ),
                                      ),
                                    ),
                                  if (isActive)
                                    Icon(
                                      Icons.check,
                                      size: 16,
                                      color: theme.colorScheme.primary,
                                    ),
                                ],
                              ),
                            );
                          }).toList();
                        },
                        child: ConstrainedBox(
                          constraints: BoxConstraints(
                            maxWidth: switcherMaxWidth,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (_application?.icon != null)
                                Padding(
                                  padding: const EdgeInsets.only(right: 4),
                                  child: Icon(_application!.icon, size: 14),
                                ),
                              Flexible(
                                child: Text(
                                  _application?.displayTitle ?? '',
                                  style: theme.textTheme.bodySmall,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              if (_busyElsewhere() case final busy?)
                                Tooltip(
                                  message: busy,
                                  child: Icon(
                                    Icons.autorenew,
                                    key: const ValueKey(
                                      'forge.application.busyElsewhere',
                                    ),
                                    size: 14,
                                    color: theme.colorScheme.tertiary,
                                  ),
                                ),
                              const Icon(Icons.arrow_drop_down, size: 18),
                            ],
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
          // Right cluster: layout reset buttons.
          const SizedBox(width: 8),
          TomIconButton(
            tomId: 'header.resetPanelLocationsIconButton',
            scope: _scope,
            icon: Icon(Icons.flip_to_front, size: ForgeDimensions.iconToolbar),
            onPressed: _resetPanelLocations,
          ),
          TomIconButton(
            tomId: 'header.resetPanelSizesIconButton',
            scope: _scope,
            icon: Icon(
              Icons.fit_screen_outlined,
              size: ForgeDimensions.iconToolbar,
            ),
            onPressed: _resetPanelSizes,
          ),
        ],
      ),
    );
  }

  /// Default action IDs shown in the action bar when no custom config exists.
  static const List<String> _defaultActionBarActions = [
    'forge.edit.cut',
    'forge.edit.copy',
    'forge.edit.paste',
    'forge.edit.undo',
    'forge.edit.redo',
  ];

  /// Builds the action bar with quick-access action buttons.
  ///
  /// Shows actions from the user's preference, or defaults if none configured.
  /// A title-bar Back or Forward button: enabled exactly when the
  /// navigation history has somewhere to go.
  Widget _buildNavigationButton({
    required IconData icon,
    required String tomId,
    required ValueListenable<bool> enabled,
    required bool Function() go,
  }) => ValueListenableBuilder<bool>(
    valueListenable: enabled,
    builder: (context, canGo, _) => TomIconButton(
      tomId: tomId,
      scope: _scope,
      icon: Icon(icon, size: ForgeDimensions.iconToolbar),
      onPressed: canGo ? () => go() : null,
    ),
  );

  Widget _buildActionBar(BuildContext context) {
    final activeEditor = widget.systemState.activeEditor;
    final editorTypeId = activeEditor != null
        ? _editorTypeId(activeEditor)
        : null;

    // Get configured actions for current editor type, or fall back to defaults.
    List<String> actionIds;
    if (editorTypeId != null) {
      final configured = _preferences.getActionBarActions(editorTypeId);
      actionIds = configured.isNotEmpty ? configured : _defaultActionBarActions;
    } else {
      actionIds = _defaultActionBarActions;
    }

    // The shared bar draws the kit's actions: label, icon, key and
    // enablement (a standard editing action by the active editor's state
    // snapshot, any other by its own isEnabled) from the registry.
    return ForgeKitActionBar(
      api: widget.shell,
      model: ForgeActionBarModel.of(actionIds),
    );
  }

  /// The content area between the title bar and the status bar: the panel
  /// area and one view per full-screen application shown so far, only the
  /// active application's on stage. The others stay in the tree with their
  /// state, tickers off and out of focus traversal.
  Widget _buildContentArea(BuildContext context) {
    final active = _application;
    return Stack(
      fit: StackFit.expand,
      children: [
        if (_panelApplication != null)
          _contentSlot(
            key: const ValueKey('forge.content.panels'),
            shown: active != null && !active.isFullScreen,
            child: FocusScope(
              node: _panelScope,
              // One panel area per panel application: its side panels start
              // from the tabs and sections that application left.
              child: KeyedSubtree(
                key: ObjectKey(_panelApplication),
                child: _buildMainArea(context),
              ),
            ),
          ),
        for (final entry in _fullScreenScopes.entries)
          _contentSlot(
            key: ObjectKey(entry.key),
            shown: entry.key == active,
            child: FocusScope(
              node: entry.value,
              autofocus: entry.key == active,
              child: Builder(
                builder: (context) => (entry.key.layout as FullScreenLayout)
                    .view
                    .buildMain(context),
              ),
            ),
          ),
      ],
    );
  }

  Widget _contentSlot({
    required Key key,
    required bool shown,
    required Widget child,
  }) {
    return KeyedSubtree(
      key: key,
      child: Offstage(
        offstage: !shown,
        child: TickerMode(
          enabled: shown,
          child: ExcludeFocus(excluding: !shown, child: child),
        ),
      ),
    );
  }

  Widget _buildMainArea(BuildContext context) {
    return ValueListenableBuilder<LayoutPanelConfig>(
      valueListenable: _layout.leftPanel,
      builder: (context, leftConfig, _) {
        return ValueListenableBuilder<LayoutPanelConfig>(
          valueListenable: _layout.rightPanel,
          builder: (context, rightConfig, _) {
            // The side panels are optional parts of the shell: not shown
            // for a user who may not see them, and their views never wider
            // than they are (UI authorization).
            final leftGrade = _shellTextScope.auth('chrome.leftPanel');
            final rightGrade = _shellTextScope.auth('chrome.rightPanel');
            final showLeft = leftConfig.isVisible && leftGrade.isVisible;
            final showRight = rightConfig.isVisible && rightGrade.isVisible;
            return Row(
              children: [
                // Left Panel — always in tree to preserve state
                Visibility(
                  visible: showLeft,
                  maintainState: true,
                  child: _gradedPanel(
                    leftGrade,
                    context,
                    width: leftConfig.size,
                    tabs: _panels.leftPanel.tabs,
                    iconStripPosition: IconStripPosition.left,
                    panelArea: PanelArea.left,
                    showConfigTab: true,
                    configurationPanelBuilder: _buildConfigurationPanel,
                    configPanelVisible: _configPanelVisible,
                    initialActiveTabIndex: _leftPanelActiveTab,
                    initialShowConfig: _leftPanelShowConfig,
                    onTabChanged: (idx, showConfig) {
                      _leftPanelActiveTab = idx;
                      _leftPanelShowConfig = showConfig;
                      _scheduleLayoutPersistence();
                    },
                  ),
                ),
                if (showLeft)
                  _buildVerticalResizeHandle(
                    onDragDelta: _resizeLeftPanel,
                    onDoubleTap: () => _layout.setPanelSize(
                      ForgePanelLocation.left,
                      _preferences.leftPanelDefaultWidth,
                    ),
                  ),

                // Middle area: editor panels + bottom panel
                Expanded(child: _buildCenterColumn(context)),

                // Right Panel — always in tree to preserve state
                if (showRight)
                  _buildVerticalResizeHandle(
                    onDragDelta: _resizeRightPanel,
                    onDoubleTap: () => _layout.setPanelSize(
                      ForgePanelLocation.right,
                      _preferences.rightPanelDefaultWidth,
                    ),
                  ),
                Visibility(
                  visible: showRight,
                  maintainState: true,
                  child: _gradedPanel(
                    rightGrade,
                    context,
                    width: rightConfig.size,
                    tabs: _panels.rightPanel.tabs,
                    iconStripPosition: IconStripPosition.right,
                    panelArea: PanelArea.right,
                    showConfigTab: false,
                    initialActiveTabIndex: _rightPanelActiveTab,
                    onTabChanged: (idx, _) {
                      _rightPanelActiveTab = idx;
                      _scheduleLayoutPersistence();
                    },
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }

  /// Builds the center column containing middle panels and bottom panel.
  /// Bottom panel is positioned between left/right panels per concept §2.5.
  Widget _buildCenterColumn(BuildContext context) {
    return ValueListenableBuilder<LayoutPanelConfig>(
      valueListenable: _layout.bottomPanel,
      builder: (context, bottomConfig, _) {
        final bottomGrade = _shellTextScope.auth('chrome.bottomPanel');
        final showBottom = bottomConfig.isVisible && bottomGrade.isVisible;
        return Column(
          children: [
            // Middle editor panels
            Expanded(child: _buildMiddleArea(context)),
            // Bottom panel — always in tree to preserve state
            if (showBottom)
              _buildHorizontalResizeHandle(
                onDragDelta: _resizeBottomPanel,
                onDoubleTap: () => _layout.setPanelSize(
                  ForgePanelLocation.bottom,
                  _preferences.bottomPanelDefaultHeight,
                ),
              ),
            Visibility(
              visible: showBottom,
              maintainState: true,
              child: ForgeAuthGrade(
                grade: bottomGrade,
                child: Builder(
                  builder: (context) =>
                      _buildBottomPanel(context, bottomConfig),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  void _resizeLeftPanel(double deltaX) {
    final current = _layout.leftPanel.value;
    final nextSize = (current.size + deltaX).clamp(
      ForgeDimensions.panelMinSize,
      double.infinity,
    );
    _layout.setPanelSize(ForgePanelLocation.left, nextSize);
  }

  void _resizeRightPanel(double deltaX) {
    final current = _layout.rightPanel.value;
    final nextSize = (current.size - deltaX).clamp(
      ForgeDimensions.panelMinSize,
      double.infinity,
    );
    _layout.setPanelSize(ForgePanelLocation.right, nextSize);
  }

  void _resizeBottomPanel(double deltaY) {
    final current = _layout.bottomPanel.value;
    final nextSize = (current.size - deltaY).clamp(
      ForgeDimensions.panelMinSize,
      double.infinity,
    );
    _layout.setPanelSize(ForgePanelLocation.bottom, nextSize);
  }

  /// Resize middle panels by adjusting flex factors of adjacent panels.
  void _resizeMiddlePanelDivider(int leftIdx, int rightIdx, double delta) {
    if (leftIdx < 0 || rightIdx >= _middlePanelFlex.length) return;
    const minFlex = 0.15;
    final totalFlex = _middlePanelFlex[leftIdx] + _middlePanelFlex[rightIdx];
    // Convert pixel delta to flex delta using actual middle-area width.
    final width = _middleAreaWidth;
    if (width <= 0) return;
    final flexDelta = delta * totalFlex / width;
    var newLeft = (_middlePanelFlex[leftIdx] + flexDelta).clamp(
      minFlex,
      totalFlex - minFlex,
    );
    var newRight = totalFlex - newLeft;
    setState(() {
      _middlePanelFlex[leftIdx] = newLeft;
      _middlePanelFlex[rightIdx] = newRight;
    });
    _scheduleLayoutPersistence();
  }

  /// Reset all middle panel flex factors to equal distribution.
  void _resetMiddlePanelFlex() {
    setState(() {
      _middlePanelFlex = List<double>.filled(
        _middlePanelFlex.length,
        1.0,
        growable: true,
      );
    });
    _scheduleLayoutPersistence();
  }

  void _listenForLayoutChanges() {
    _layout.leftPanel.addListener(_onLayoutChanged);
    _layout.rightPanel.addListener(_onLayoutChanged);
    _layout.bottomPanel.addListener(_onLayoutChanged);
    _layout.middlePanels.addListener(_onLayoutChanged);
    _layout.activeMiddlePanelIndexNotifier.addListener(_onLayoutChanged);
  }

  void _detachLayoutListeners() {
    _layout.leftPanel.removeListener(_onLayoutChanged);
    _layout.rightPanel.removeListener(_onLayoutChanged);
    _layout.bottomPanel.removeListener(_onLayoutChanged);
    _layout.middlePanels.removeListener(_onLayoutChanged);
    _layout.activeMiddlePanelIndexNotifier.removeListener(_onLayoutChanged);
  }

  void _onLayoutChanged() {
    _scheduleLayoutPersistence();
  }

  void _scheduleLayoutPersistence() {
    if (_isRestoringLayout) return;
    _layoutPersistTimer?.cancel();
    _layoutPersistTimer = Timer(_layoutPersistDebounce, () {
      _saveLayoutState();
      _saveWorkspaceState();
    });
  }

  bool _isLayoutSnapshot(Map<String, dynamic> data) {
    return data.containsKey('panels') && data.containsKey('middlePanels');
  }

  /// Lays out [snapshot] in full for the panel application on show: the
  /// layout controller's part, then the side panels'.
  Future<void> _applyLayoutSnapshot(Map<String, dynamic> snapshot) async {
    _layout.loadLayoutSnapshot(snapshot);
    final shown = _panelApplication;
    if (shown != null) await _applyPanelSnapshot(snapshot, shown);
  }

  /// Applies the side-panel part of [snapshot] to [application], the panel
  /// application on show: the middle groups' widths, its user-made and
  /// editor tabs, the active tabs and the accordion sections.
  Future<void> _applyPanelSnapshot(
    Map<String, dynamic> snapshot,
    ForgeApplication application,
  ) async {
    final panels = application.panelLayout;
    final middleFlex = snapshot['middlePanelFlex'];
    if (middleFlex is List) {
      final parsed = middleFlex
          .whereType<num>()
          .map((value) => value.toDouble())
          .where((value) => value > 0)
          .toList();
      if (parsed.isNotEmpty) {
        _middlePanelFlex = parsed;
      }
    }

    // Restore user-created tabs that are not part of the application layout.
    final panelTabs = snapshot['panelTabs'];
    if (panelTabs is Map<String, dynamic>) {
      _restoreCustomTabs(panelTabs['left'], panels.leftPanel.tabs);
      _restoreCustomTabs(panelTabs['right'], panels.rightPanel.tabs);
      _restoreCustomTabs(panelTabs['bottom'], panels.bottomPanel.tabs);
    }

    // Restore editors in side/bottom panels.
    final sidePanelEditors = snapshot['sidePanelEditors'];
    if (sidePanelEditors is Map<String, dynamic>) {
      await _restorePanelEditors(
        sidePanelEditors['left'],
        panels.leftPanel.tabs,
      );
      await _restorePanelEditors(
        sidePanelEditors['right'],
        panels.rightPanel.tabs,
      );
      await _restorePanelEditors(
        sidePanelEditors['bottom'],
        panels.bottomPanel.tabs,
      );
    }

    // Restore active tab indices per panel.
    final panelActiveTabs = snapshot['panelActiveTabs'];
    if (panelActiveTabs is Map<String, dynamic>) {
      final leftIdx = panelActiveTabs['left'];
      if (leftIdx is int) _leftPanelActiveTab = leftIdx;
      final leftConfig = panelActiveTabs['leftShowConfig'];
      if (leftConfig is bool) _leftPanelShowConfig = leftConfig;
      final rightIdx = panelActiveTabs['right'];
      if (rightIdx is int) _rightPanelActiveTab = rightIdx;
      final bottomIdx = panelActiveTabs['bottom'];
      if (bottomIdx is int) _bottomPanelActiveTab = bottomIdx;
    }

    // Restore accordion section state per panel area.
    final accordionData = snapshot['panelAccordionState'];
    if (accordionData is Map<String, dynamic>) {
      for (final area in ['left', 'right', 'bottom']) {
        final areaTabs = accordionData[area];
        if (areaTabs is Map<String, dynamic>) {
          final restored = <int, AccordionSectionState>{};
          for (final entry in areaTabs.entries) {
            final tabIdx = int.tryParse(entry.key);
            if (tabIdx != null && entry.value is Map<String, dynamic>) {
              restored[tabIdx] = AccordionSectionState.fromJson(
                entry.value as Map<String, dynamic>,
              );
            }
          }
          _accordionStates[area] = restored;
        }
      }
    }

    if (debugEnabled) {
      debugPrint('[ForgeShellScaffold] restored layout snapshot');
    }
  }

  /// Restores user-created tabs that are not already in the application layout.
  void _restoreCustomTabs(dynamic tabsData, List<PanelTabConfig> targetTabs) {
    if (tabsData is! List) return;
    final existingTitles = targetTabs.map((t) => t.title).toSet();
    for (final tabData in tabsData) {
      if (tabData is! Map<String, dynamic>) continue;
      final title = tabData['title'];
      if (title is! String || existingTitles.contains(title)) continue;
      final codePoint = tabData['iconCodePoint'];
      if (codePoint is! int) continue;
      try {
        targetTabs.add(
          PanelTabConfig(
            title: title,
            icon: forgeUserTabIcon(codePoint),
            sections: [], // mutable list for later editor drops
          ),
        );
      } on UnsupportedError {
        // Tabs list is unmodifiable (const default). Skip restoration.
        return;
      }
      existingTitles.add(title);
    }
  }

  /// Restores editors saved within side/bottom panel tabs.
  ///
  /// If a tab already exists at the corresponding index (app-defined or
  /// restored via [_restoreCustomTabs]), editors are appended to it.
  /// Otherwise a new tab is created (legacy snapshot fallback).
  Future<void> _restorePanelEditors(
    dynamic tabsData,
    List<PanelTabConfig> targetTabs,
  ) async {
    if (tabsData is! List) return;
    for (var i = 0; i < tabsData.length; i++) {
      final tabUris = tabsData[i];
      if (tabUris is! List || tabUris.isEmpty) continue;
      final sections = <ForgeView>[];
      for (final uriStr in tabUris) {
        if (uriStr is! String) continue;
        try {
          final uri = Uri.parse(uriStr);
          final editor = await _layout.createEditorForUri(uri);
          if (editor != null) {
            sections.add(_EditorViewAdapter(editor));
          }
        } catch (_) {}
      }
      if (sections.isEmpty) continue;
      if (i < targetTabs.length) {
        // Add sections to the existing tab (app-defined or restored custom).
        try {
          targetTabs[i].sections.addAll(sections);
        } on UnsupportedError {
          // Sections list is unmodifiable (const default). Skip.
          continue;
        }
      } else {
        // Legacy fallback: create a new tab from the first editor's metadata.
        final firstEditor = sections.first;
        try {
          targetTabs.add(
            PanelTabConfig(
              title: firstEditor.title.value,
              icon: firstEditor.icon,
              sections: sections,
            ),
          );
        } on UnsupportedError {
          // Tabs list is unmodifiable (const default). Skip restoration.
          return;
        }
      }
    }
  }

  /// The layout of the panel application [application] as its file keeps
  /// it: the layout controller's part (panels, middle groups and their
  /// editors, the active group) and the side panels' (their editor tabs and
  /// user-made tabs, the active tabs, the accordion sections), from the
  /// panel area for the application on show and from what it left for one
  /// kept while another is shown. Null for an application not shown in this
  /// session.
  Map<String, dynamic>? _captureApplicationSnapshot(
    ForgeApplication application,
  ) {
    final snapshot = _layout.layoutSnapshotOf(application.id);
    if (snapshot == null) return null;
    final shown = identical(application, _panelApplication);
    final kept = _sidePanelStates[application.id];
    if (shown) {
      snapshot['middlePanelFlex'] = List<double>.from(_middlePanelFlex);
    }

    // Serialize side/bottom panel editor tabs.
    List<List<String>> extractEditorUris(List<PanelTabConfig> tabs) {
      return tabs.map((tab) {
        return tab.sections
            .whereType<_EditorViewAdapter>()
            .map((adapter) => adapter.editor.uri.toString())
            .toList();
      }).toList();
    }

    // Serialize tab metadata (title + icon) so user-created tabs survive
    // restart.
    List<Map<String, dynamic>> serializeTabs(List<PanelTabConfig> tabs) {
      return tabs.map((tab) {
        return <String, dynamic>{
          'title': tab.title,
          'iconCodePoint': tab.icon.codePoint,
        };
      }).toList();
    }

    final layout = application.panelLayout;
    snapshot['sidePanelEditors'] = {
      'left': extractEditorUris(layout.leftPanel.tabs),
      'right': extractEditorUris(layout.rightPanel.tabs),
      'bottom': extractEditorUris(layout.bottomPanel.tabs),
    };
    snapshot['panelTabs'] = {
      'left': serializeTabs(layout.leftPanel.tabs),
      'right': serializeTabs(layout.rightPanel.tabs),
      'bottom': serializeTabs(layout.bottomPanel.tabs),
    };
    snapshot['panelActiveTabs'] = {
      'left': shown ? _leftPanelActiveTab : kept?.leftTab ?? 0,
      'leftShowConfig': shown
          ? _leftPanelShowConfig
          : kept?.leftShowsConfig ?? false,
      'right': shown ? _rightPanelActiveTab : kept?.rightTab ?? 0,
      'bottom': shown ? _bottomPanelActiveTab : kept?.bottomTab ?? 0,
    };
    // Serialize accordion section state per panel area.
    final accordions = shown ? _accordionStates : kept?.accordions ?? const {};
    snapshot['panelAccordionState'] = accordions.map(
      (area, tabs) => MapEntry(
        area,
        tabs.map((k, v) => MapEntry(k.toString(), v.toJson())),
      ),
    );
    return snapshot;
  }

  Widget _buildVerticalResizeHandle({
    required ValueChanged<double> onDragDelta,
    VoidCallback? onDoubleTap,
  }) {
    return _ResizeHandle(
      axis: Axis.horizontal,
      onDragDelta: onDragDelta,
      onDoubleTap: onDoubleTap,
      hitTarget: _preferences.dividerHitTarget,
    );
  }

  Widget _buildHorizontalResizeHandle({
    required ValueChanged<double> onDragDelta,
    VoidCallback? onDoubleTap,
  }) {
    return _ResizeHandle(
      axis: Axis.vertical,
      onDragDelta: onDragDelta,
      onDoubleTap: onDoubleTap,
      hitTarget: _preferences.dividerHitTarget,
    );
  }

  /// A side panel below its authorization [grade], which its views narrow
  /// their own by (`forgeViewBody`).
  Widget _gradedPanel(
    TomAuthState grade,
    BuildContext context, {
    required double width,
    required List<PanelTabConfig> tabs,
    required IconStripPosition iconStripPosition,
    required PanelArea panelArea,
    required bool showConfigTab,
    WidgetBuilder? configurationPanelBuilder,
    ValueNotifier<bool>? configPanelVisible,
    int initialActiveTabIndex = 0,
    bool initialShowConfig = false,
    void Function(int tabIndex, bool showConfig)? onTabChanged,
  }) => ForgeAuthGrade(
    grade: grade,
    child: Builder(
      builder: (context) => _buildSidePanel(
        context,
        width: width,
        tabs: tabs,
        iconStripPosition: iconStripPosition,
        panelArea: panelArea,
        showConfigTab: showConfigTab,
        configurationPanelBuilder: configurationPanelBuilder,
        configPanelVisible: configPanelVisible,
        initialActiveTabIndex: initialActiveTabIndex,
        initialShowConfig: initialShowConfig,
        onTabChanged: onTabChanged,
      ),
    ),
  );

  Widget _buildSidePanel(
    BuildContext context, {
    required double width,
    required List<PanelTabConfig> tabs,
    required IconStripPosition iconStripPosition,
    required PanelArea panelArea,
    bool showConfigTab = false,
    VoidCallback? onConfigTap,
    WidgetBuilder? configurationPanelBuilder,
    ValueNotifier<bool>? configPanelVisible,
    int initialActiveTabIndex = 0,
    bool initialShowConfig = false,
    void Function(int tabIndex, bool showConfig)? onTabChanged,
  }) {
    if (tabs.isEmpty && !showConfigTab) {
      return SizedBox(width: width);
    }
    final contentWidth = width < _preferences.panelContentMinWidth
        ? _preferences.panelContentMinWidth
        : width;
    // The part of the content beside the icon strip that is on screen.
    const strip = ForgeDimensions.sideTabBarCollapsed;
    final visibleWidth = iconStripPosition == IconStripPosition.left
        ? width - strip
        : (contentWidth - strip < width ? contentWidth - strip : width);
    return SizedBox(
      width: width,
      child: ClipRect(
        child: OverflowBox(
          alignment: Alignment.topLeft,
          minWidth: _preferences.panelContentMinWidth,
          maxWidth: double.infinity,
          child: SizedBox(
            width: contentWidth,
            child: ForgePanelVisibleWidth(
              width: visibleWidth < 0 ? 0 : visibleWidth,
              child: ForgeSidePanelWidget(
                tabs: tabs,
                iconStripPosition: iconStripPosition,
                showConfigTab: showConfigTab,
                onConfigTap: onConfigTap,
                configurationPanelBuilder: configurationPanelBuilder,
                configPanelVisible: configPanelVisible,
                panelArea: panelArea,
                initialActiveTabIndex: initialActiveTabIndex,
                initialShowConfig: initialShowConfig,
                onTabChanged: onTabChanged,
                onTabDropped: (data) => _handlePanelTabDrop(data, panelArea),
                onEditorDropped: (data) =>
                    _handleEditorDropOnPanel(data, panelArea),
                onEditorDroppedAsSection: (data, tabIndex) =>
                    _handleEditorDropAsSection(data, panelArea, tabIndex),
                onSectionDroppedFromPanel: (data, tabIndex) =>
                    _handleSectionDropOnPanel(data, panelArea, tabIndex),
                onReorder: (tabIndex, from, to) =>
                    _handleSectionReorder(panelArea, tabIndex, from, to),
                onTabDelete: (tabIndex) =>
                    _handleTabDelete(panelArea, tabIndex),
                onSectionDroppedOnTabBar: (data) =>
                    _handleSectionDropOnTabBar(data, panelArea),
                initialAccordionState: _accordionStates[panelArea.name],
                onAccordionStateChanged: (tabIndex, state) {
                  _accordionStates[panelArea.name]![tabIndex] = state;
                  _scheduleLayoutPersistence();
                },
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildConfigurationPanel(BuildContext context) {
    final modulePanels =
        widget.shell.modules.allKitModules
            .expand(forgeModuleSettingsSections)
            .toList()
          ..sort((a, b) => a.priority.compareTo(b.priority));
    return ForgeConfigurationPanel(
      preferencesService: _preferences,
      shellApi: widget.shell,
      modulePanels: modulePanels,
      configurationValues: _currentConfigurationValues(),
      // The tools the configuration values were made for (evaluated after
      // them, so the same list).
      externalTools: _toolsOfDescription,
      onSettingsChanged: _onPreferencesChanged,
      expandSection: _configSectionTarget,
    );
  }

  /// The values service of the descriptions the modules contribute now
  /// (null when none), with the hooks they contribute and the storage
  /// bindings ([_configurationBindings]): the shell's — its preferences and
  /// its auto-save configuration, which the shell's own description stores
  /// through — and the modules'.
  ForgeConfigurationValues? _currentConfigurationValues() {
    final descriptions = _collectConfigurationDescriptions();
    if (!listEquals(descriptions, _configurationDescriptions)) {
      _configurationValues?.dispose();
      _configurationValues = null;
      _configurationDescriptions = descriptions;
      if (descriptions.isNotEmpty) {
        final values = _configurationValues = ForgeConfigurationValues(
          widget.shell.stateStore,
          descriptions: descriptions,
          bindings: _configurationBindings(),
          // Each description's texts under its module's text scope, an
          // editor type's under the type's; the shell's own under the
          // shell's.
          textScopes: {
            ...forgeConfigurationTextScopesOf(widget.shell),
            ...forgeEditorTypeTextScopes(
              ForgeShellComponents.of(widget.shell).editorTypes,
            ),
            ...forgeShellDescriptionTextScopes(_shellTextScope),
          },
          hooks: ForgeSettingHooks.merged([
            forgeConfigurationHooksOf(widget.shell),
            ForgeExternalToolsConfiguration.hooks(_toolsOfDescription),
          ]),
        );
        unawaited(values.load());
      }
    }
    return _configurationValues;
  }

  /// The shell's storage bindings ([forgeShellSettingBindings]), then those
  /// the modules contribute ([forgeConfigurationBindingsOf]); a module's
  /// binding with an id the shell uses is left out.
  List<ForgeSettingBinding> _configurationBindings() {
    final own = forgeShellSettingBindings(
      _preferences,
      config: widget.shell.config,
      shell: widget.shell,
    );
    final ids = {for (final binding in own) binding.id};
    return [
      ...own,
      for (final binding in forgeConfigurationBindingsOf(widget.shell))
        if (ids.add(binding.id)) binding,
    ];
  }

  /// The descriptions the modules contribute, then those of the editor
  /// types the shell takes ([ForgeKitEditorType.configuration]); a
  /// description whose id came earlier is left out.
  List<ForgeConfigurationDescription> _collectConfigurationDescriptions() {
    final ids = <String>{};
    final tools = _externalToolsDescription();
    return [
      for (final description in [
        ...forgeConfigurationDescriptionsOf(widget.shell),
        for (final type in ForgeShellComponents.of(widget.shell).editorTypes)
          ?type.configuration,
        ?tools,
      ])
        if (ids.add(description.id)) description,
    ];
  }

  /// The external tools the modules registered now.
  List<ForgeExternalTool> get _externalTools => widget
      .shell
      .modules
      .allKitModules
      .expand(forgeModuleExternalTools)
      .toList();

  List<ForgeExternalTool> _toolsOfDescription = const [];
  ForgeConfigurationDescription? _toolsDescription;

  /// The *External Tools* description of [_externalTools], made again only
  /// when the tools change; null without tools.
  ForgeConfigurationDescription? _externalToolsDescription() {
    final tools = _externalTools;
    if (!listEquals(tools, _toolsOfDescription)) {
      _toolsOfDescription = tools;
      _toolsDescription = tools.isEmpty
          ? null
          : ForgeExternalToolsConfiguration.description(tools);
    }
    return _toolsDescription;
  }

  bool _isPrimaryEditorRender(int panelIndex, ForgeEditor editor) {
    final panels = _layout.middlePanels.value;
    for (var idx = 0; idx < panels.length; idx++) {
      if (panels[idx].contains(editor)) {
        return idx == panelIndex;
      }
    }
    return true;
  }

  Widget _buildMiddleArea(BuildContext context) {
    return ValueListenableBuilder<List<List<ForgeEditor>>>(
      valueListenable: _layout.middlePanels,
      builder: (context, panels, _) {
        return ValueListenableBuilder<int>(
          valueListenable: _layout.activeMiddlePanelIndexNotifier,
          builder: (context, activeIdx, _) {
            if (panels.isEmpty || panels.every((p) => p.isEmpty)) {
              return EmptyPanelDropTarget(
                panelIndex: 0,
                onDrop: (data, position, {bool isCopy = false}) {
                  _handleDropZone(data, position, 0, isCopy: isCopy);
                },
              );
            }
            // Ensure flex list matches panel count.
            while (_middlePanelFlex.length < panels.length) {
              _middlePanelFlex.add(1.0);
            }
            if (_middlePanelFlex.length > panels.length) {
              _middlePanelFlex = _middlePanelFlex.sublist(0, panels.length);
            }
            return LayoutBuilder(
              builder: (context, outerConstraints) {
                _middleAreaWidth = outerConstraints.maxWidth;
                return Row(
                  children: [
                    for (var i = 0; i < panels.length; i++) ...[
                      if (i > 0)
                        _ResizeHandle(
                          axis: Axis.horizontal,
                          onDragDelta: (delta) =>
                              _resizeMiddlePanelDivider(i - 1, i, delta),
                          onDoubleTap: () => _resetMiddlePanelFlex(),
                          hitTarget: _preferences.dividerHitTarget,
                        ),
                      Flexible(
                        flex: (_middlePanelFlex[i] * 1000).round(),
                        child: LayoutBuilder(
                          builder: (context, constraints) {
                            final minW = _preferences.panelContentMinWidth;
                            final actualW = constraints.maxWidth;
                            final child = _buildEditorPanel(
                              context,
                              editors: panels[i],
                              isActive: i == activeIdx,
                              panelIndex: i,
                            );
                            if (actualW >= minW) return child;
                            return ClipRect(
                              child: OverflowBox(
                                alignment: Alignment.topLeft,
                                minWidth: minW,
                                maxWidth: minW,
                                child: child,
                              ),
                            );
                          },
                        ),
                      ),
                    ],
                  ],
                );
              },
            );
          },
        );
      },
    );
  }

  Widget _buildEditorPanel(
    BuildContext context, {
    required List<ForgeEditor> editors,
    required bool isActive,
    required int panelIndex,
  }) {
    final panelCount = _layout.middlePanels.value.length;

    if (editors.isEmpty) {
      return EmptyPanelDropTarget(
        panelIndex: panelIndex,
        onDrop: (data, position, {bool isCopy = false}) {
          _handleDropZone(data, position, panelIndex, isCopy: isCopy);
        },
      );
    }
    return ValueListenableBuilder<ForgeEditor?>(
      valueListenable: widget.systemState.activeEditorListenable,
      builder: (context, activeEditor, _) {
        final currentEditor =
            (activeEditor != null && editors.contains(activeEditor))
            ? activeEditor
            : editors.last;
        final useMainRender = _isPrimaryEditorRender(panelIndex, currentEditor);
        final showFindBar =
            _showFindReplaceBar &&
            (currentEditor is ForgeTextEditor ||
                currentEditor is ForgeFindTarget);

        return EditorDropZoneOverlay(
          panelIndex: panelIndex,
          canSplit: panelCount < 4,
          onDrop: (data, position, {bool isCopy = false}) {
            _handleDropZone(data, position, panelIndex, isCopy: isCopy);
          },
          child: Column(
            children: [
              ForgeEditorTabBar(
                editors: editors,
                activeEditor: currentEditor,
                panelIndex: panelIndex,
                editorPicker: widget.shell.editorPicker,
                onSelect: (editor) {
                  setState(() {
                    _layout.setActiveMiddlePanelIndex(panelIndex);
                    widget.systemState.setActiveEditor(editor);
                  });
                },
                onClose: (editor) =>
                    _handleCloseEditor(editor, panelIndex: panelIndex),
                onEditorDropped: (editor, {bool isCopy = false}) {
                  if (isCopy) {
                    _layout.copyComponent(editor, panelIndex);
                  } else {
                    _layout.moveComponent(editor, panelIndex);
                  }
                  widget.systemState.setActiveEditor(editor);
                },
                onViewDropped: (data) =>
                    _handleViewDropOnMiddle(data, panelIndex),
                onPanelTabDropped: (data) {
                  _handleDropZone(data, DropPosition.center, panelIndex);
                },
                onEditActionBar: _showEditActionBarDialog,
              ),
              if (showFindBar) _buildFindReplaceBar(),
              Expanded(
                child: GestureDetector(
                  key: ValueKey('editor-area-context-target-$panelIndex'),
                  behavior: HitTestBehavior.translucent,
                  onSecondaryTapDown: (details) {
                    _showEditorAreaContextMenu(
                      details.globalPosition,
                      currentEditor,
                    );
                  },
                  child: SizedBox.expand(
                    child: _ForgeEditorRegion(
                      child: KeyedSubtree(
                        key: ValueKey(
                          'editor-${currentEditor.uri}-$panelIndex-'
                          '${useMainRender ? 'main' : 'copy'}',
                        ),
                        child: useMainRender
                            ? currentEditor.buildMain(context)
                            : currentEditor.buildCopy(context),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  void _toggleReplaceFields() {
    setState(() {
      _showReplaceFields = !_showReplaceFields;
    });
  }

  Widget _buildFindReplaceBar() {
    final theme = Theme.of(context);
    final target = _findTarget;
    final status = target?.findStatus.value;
    final hasMatches = status != null
        ? status.total > 0
        : _findMatches.isNotEmpty;
    final counterText = status != null
        ? '${status.current}/${status.total}${status.searching ? '…' : ''}'
        : hasMatches
        ? '${_activeFindMatchIndex + 1}/${_findMatches.length}'
        : '0/0';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest.withValues(
          alpha: 0.65,
        ),
        border: Border(
          bottom: BorderSide(color: theme.colorScheme.outlineVariant),
        ),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            SizedBox(
              width: 220,
              child: TomTextField(
                key: const Key('find-bar-query-field'),
                tomId: 'find.querySearchField',
                scope: _scope,
                controller: _findQueryController,
                focusNode: _findFieldFocusNode,
                decoration: const InputDecoration(
                  isDense: true,
                  prefixIcon: Icon(Icons.search, size: 18),
                ),
                onSubmitted: (_) => _selectFindMatch(next: true),
              ),
            ),
            const SizedBox(width: 8),
            TomIconButton(
              key: const Key('find-prev-button'),
              tomId: 'find.previousMatchIconButton',
              scope: _scope,
              onPressed: hasMatches
                  ? () => _selectFindMatch(next: false)
                  : null,
              icon: const Icon(Icons.keyboard_arrow_up),
            ),
            TomIconButton(
              key: const Key('find-next-button'),
              tomId: 'find.nextMatchIconButton',
              scope: _scope,
              onPressed: hasMatches ? () => _selectFindMatch(next: true) : null,
              icon: const Icon(Icons.keyboard_arrow_down),
            ),
            Text(
              counterText,
              key: const Key('find-match-counter'),
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(width: 8),
            if (target == null)
              if (_showReplaceFields)
                TomTextButton(
                  key: const Key('find-toggle-replace-button'),
                  tomId: 'find.hideReplaceButton',
                  scope: _scope,
                  onPressed: _toggleReplaceFields,
                )
              else
                TomTextButton(
                  key: const Key('find-toggle-replace-button'),
                  tomId: 'find.showReplaceButton',
                  scope: _scope,
                  onPressed: _toggleReplaceFields,
                ),
            if (_showReplaceFields && target == null) ...[
              const SizedBox(width: 8),
              SizedBox(
                width: 220,
                child: TomTextField(
                  key: const Key('find-bar-replace-field'),
                  tomId: 'find.replaceSearchField',
                  scope: _scope,
                  controller: _replaceValueController,
                  focusNode: _replaceFieldFocusNode,
                  decoration: const InputDecoration(
                    isDense: true,
                    prefixIcon: Icon(Icons.find_replace, size: 18),
                  ),
                  onSubmitted: (_) => _replaceCurrentMatch(),
                ),
              ),
              const SizedBox(width: 8),
              TomFilledButton(
                key: const Key('find-replace-button'),
                tomId: 'find.replaceButton',
                scope: _scope,
                tonal: true,
                onPressed: hasMatches ? _replaceCurrentMatch : null,
              ),
              const SizedBox(width: 6),
              TomFilledButton(
                key: const Key('find-replace-all-button'),
                tomId: 'find.replaceAllButton',
                scope: _scope,
                tonal: true,
                onPressed: _findQueryController.text.isEmpty
                    ? null
                    : _replaceAllMatches,
              ),
            ],
            const SizedBox(width: 8),
            TomIconButton(
              key: const Key('find-close-button'),
              tomId: 'find.closeIconButton',
              scope: _scope,
              onPressed: _closeFindReplaceBar,
              icon: const Icon(Icons.close),
            ),
          ],
        ),
      ),
    );
  }

  /// Handles drop zone actions for editor panels (center/left/right split).
  ///
  /// Accepts both [TabDragData] (editor from another middle panel) and
  /// [SectionDragData] (view from a side/bottom panel), adapting views
  /// into editor wrappers when needed.
  void _handleDropZone(
    ForgeDragData data,
    DropPosition position,
    int panelIndex, {
    bool isCopy = false,
  }) {
    switch (data) {
      case TabDragData tabData:
        switch (position) {
          case DropPosition.center:
            if (isCopy) {
              _layout.copyComponent(tabData.editor, panelIndex);
            } else {
              _layout.moveComponent(tabData.editor, panelIndex);
            }
          case DropPosition.left:
            _layout.splitAndInsertPanel(panelIndex, tabData.editor);
          case DropPosition.right:
            _layout.splitAndInsertPanel(panelIndex + 1, tabData.editor);
        }
        widget.systemState.setActiveEditor(tabData.editor);

      case SectionDragData sectionData:
        // Wrap the view as an editor for the middle panel.
        final adapter = _ViewEditorAdapter(sectionData.section);
        switch (position) {
          case DropPosition.center:
            _layout.moveComponent(adapter, panelIndex);
          case DropPosition.left:
            _layout.splitAndInsertPanel(panelIndex, adapter);
          case DropPosition.right:
            _layout.splitAndInsertPanel(panelIndex + 1, adapter);
        }
        // Remove from source side/bottom panel section list.
        _removeSectionFromPanel(sectionData);
        widget.systemState.setActiveEditor(adapter);

      case PanelTabDragData panelTabData:
        // Wrap each section as an editor adapter for the middle panel.
        for (final section in panelTabData.sections) {
          final adapter = _ViewEditorAdapter(section);
          switch (position) {
            case DropPosition.center:
              _layout.moveComponent(adapter, panelIndex);
            case DropPosition.left:
              _layout.splitAndInsertPanel(panelIndex, adapter);
            case DropPosition.right:
              _layout.splitAndInsertPanel(panelIndex + 1, adapter);
          }
          widget.systemState.setActiveEditor(adapter);
        }
        // Remove the tab from its source panel.
        _removePanelTab(panelTabData);
    }
  }

  /// Removes a section from its source side/bottom panel after a cross-panel
  /// move (view dragged to middle panel).
  void _removeSectionFromPanel(SectionDragData data) {
    // If the section provides its own removal callback (e.g. terminals
    // managed by ForgeTerminalManager), invoke it instead of manipulating
    // the panel sections list directly.
    if (data.onRemoved != null) {
      data.onRemoved!();
      setState(() {});
      return;
    }
    // Terminal sections need to detach from the manager so that
    // _syncTerminalSections keeps the sections list consistent.
    final terminal = _terminalSectionViews.entries
        .where((e) => identical(e.value, data.section))
        .firstOrNull
        ?.key;
    if (terminal != null) {
      widget.shell.terminals.detach(terminal);
      // onDidClose listener will call _syncTerminalSections + setState.
      return;
    }
    if (data.sourceArea == null || data.sourceTabIndex == null) return;
    final layout = _panels;
    final tabs = switch (data.sourceArea!) {
      PanelArea.left => layout.leftPanel.tabs,
      PanelArea.right => layout.rightPanel.tabs,
      PanelArea.bottom => layout.bottomPanel.tabs,
    };
    final tabIdx = data.sourceTabIndex!;
    if (tabIdx >= 0 && tabIdx < tabs.length) {
      final sections = tabs[tabIdx].sections;
      if (data.sourceIndex >= 0 && data.sourceIndex < sections.length) {
        sections.removeAt(data.sourceIndex);
        setState(() {});
      }
    }
  }

  /// Removes an entire tab from its source panel after a cross-panel move
  /// (panel tab dragged to middle panel).
  void _removePanelTab(PanelTabDragData data) {
    final layout = _panels;
    final tabs = switch (data.sourceArea) {
      PanelArea.left => layout.leftPanel.tabs,
      PanelArea.right => layout.rightPanel.tabs,
      PanelArea.bottom => layout.bottomPanel.tabs,
    };
    if (data.tabIndex >= 0 && data.tabIndex < tabs.length) {
      tabs.removeAt(data.tabIndex);
      setState(() {});
    }
  }

  /// Handles an editor tab being dropped onto a side or bottom panel.
  ///
  /// Wraps the editor as a [ForgeView] via [_EditorViewAdapter] and
  /// adds it as a section in the target panel's active tab.
  void _handleEditorDropOnPanel(TabDragData data, PanelArea targetArea) {
    final layout = _panels;

    // Target panel tabs.
    final targetTabs = switch (targetArea) {
      PanelArea.left => layout.leftPanel.tabs,
      PanelArea.right => layout.rightPanel.tabs,
      PanelArea.bottom => layout.bottomPanel.tabs,
    };

    // Always create a new tab with the editor as its content.
    targetTabs.add(
      PanelTabConfig(
        title: data.editor.title.value,
        icon: data.editor.icon,
        sections: [_EditorViewAdapter(data.editor)],
      ),
    );

    // Remove from middle panel.
    _layout.closeEditor(data.editor);
    setState(() {});
  }

  /// Handles an editor tab being dropped on the accordion content area
  /// of a panel tab. Instead of creating a new tab, adds the editor as
  /// a new accordion section in the target tab.
  void _handleEditorDropAsSection(
    TabDragData data,
    PanelArea targetArea,
    int tabIndex,
  ) {
    final layout = _panels;

    final targetTabs = switch (targetArea) {
      PanelArea.left => layout.leftPanel.tabs,
      PanelArea.right => layout.rightPanel.tabs,
      PanelArea.bottom => layout.bottomPanel.tabs,
    };

    if (tabIndex < 0 || tabIndex >= targetTabs.length) return;

    // Convert the editor to a ForgeView for the accordion section.
    // If it's a _ViewEditorAdapter wrapping a ForgeView, unwrap it.
    final ForgeView section;
    if (data.editor is _ViewEditorAdapter) {
      section = (data.editor as _ViewEditorAdapter).view;
    } else {
      section = _EditorViewAdapter(data.editor);
    }

    targetTabs[tabIndex].sections.add(section);

    // Remove from middle panel.
    _layout.closeEditor(data.editor);
    setState(() {});
  }

  /// Handles a section being dropped from one side/bottom panel into another.
  void _handleSectionDropOnPanel(
    SectionDragData data,
    PanelArea targetArea,
    int tabIndex,
  ) {
    final layout = _panels;

    final targetTabs = switch (targetArea) {
      PanelArea.left => layout.leftPanel.tabs,
      PanelArea.right => layout.rightPanel.tabs,
      PanelArea.bottom => layout.bottomPanel.tabs,
    };

    if (tabIndex < 0 || tabIndex >= targetTabs.length) return;

    // Add the section to the target panel tab.
    targetTabs[tabIndex].sections.add(data.section);

    // Remove from the source panel.
    _removeSectionFromPanel(data);
  }

  /// Handles a section being dropped on the tab bar to create a new tab.
  void _handleSectionDropOnTabBar(SectionDragData data, PanelArea targetArea) {
    final layout = _panels;

    final targetTabs = switch (targetArea) {
      PanelArea.left => layout.leftPanel.tabs,
      PanelArea.right => layout.rightPanel.tabs,
      PanelArea.bottom => layout.bottomPanel.tabs,
    };

    // Create a new tab with the section.
    targetTabs.add(
      PanelTabConfig(
        title: data.section.title.value,
        icon: data.section.icon,
        sections: [data.section],
      ),
    );

    // Remove from the source panel.
    _removeSectionFromPanel(data);
    setState(() {});
    _scheduleLayoutPersistence();
  }

  /// Reorders sections within a panel tab's accordion.
  void _handleSectionReorder(
    PanelArea area,
    int tabIndex,
    int fromIndex,
    int toIndex,
  ) {
    final layout = _panels;

    final tabs = switch (area) {
      PanelArea.left => layout.leftPanel.tabs,
      PanelArea.right => layout.rightPanel.tabs,
      PanelArea.bottom => layout.bottomPanel.tabs,
    };

    if (tabIndex < 0 || tabIndex >= tabs.length) return;
    final sections = tabs[tabIndex].sections;
    if (fromIndex < 0 || fromIndex >= sections.length) return;
    if (toIndex < 0 || toIndex > sections.length) return;

    final section = sections.removeAt(fromIndex);
    sections.insert(toIndex, section);
    setState(() {});
  }

  /// Deletes a tab from a panel. Only allowed when the tab has no sections.
  void _handleTabDelete(PanelArea area, int tabIndex) {
    final layout = _panels;

    final tabs = switch (area) {
      PanelArea.left => layout.leftPanel.tabs,
      PanelArea.right => layout.rightPanel.tabs,
      PanelArea.bottom => layout.bottomPanel.tabs,
    };

    if (tabIndex < 0 || tabIndex >= tabs.length) return;
    if (tabs[tabIndex].sections.isNotEmpty) return;

    setState(() {
      tabs.removeAt(tabIndex);
    });
    _scheduleLayoutPersistence();
  }

  /// Handles a view section being dropped onto the editor tab bar from
  /// a side/bottom panel.
  void _handleViewDropOnMiddle(SectionDragData data, int panelIndex) {
    final section = data.section;
    // If the section is an _EditorViewAdapter, unwrap to recover the original
    // editor instead of double-wrapping.
    final ForgeEditor editor;
    if (section is _EditorViewAdapter) {
      editor = section.editor;
    } else {
      editor = _ViewEditorAdapter(section);
    }
    _layout.moveComponent(editor, panelIndex);
    // Remove the section from its source side/bottom panel.
    _removeSectionFromPanel(data);
    widget.systemState.setActiveEditor(editor);
  }

  /// Handles a tab being dropped from one panel area to another.
  ///
  /// This enables moving tabs between left, right, and bottom panels
  /// (Section 9, Row 7: side/bottom tabs moved between panels).
  void _handlePanelTabDrop(PanelTabDragData data, PanelArea targetArea) {
    if (data.sourceArea == targetArea) return;

    final layout = _panels;

    // Resolve source panel tabs.
    final sourceTabs = switch (data.sourceArea) {
      PanelArea.left => layout.leftPanel.tabs,
      PanelArea.right => layout.rightPanel.tabs,
      PanelArea.bottom => layout.bottomPanel.tabs,
    };

    // Resolve target panel tabs.
    final targetTabs = switch (targetArea) {
      PanelArea.left => layout.leftPanel.tabs,
      PanelArea.right => layout.rightPanel.tabs,
      PanelArea.bottom => layout.bottomPanel.tabs,
    };

    // Validate index.
    if (data.tabIndex < 0 || data.tabIndex >= sourceTabs.length) return;

    // Move the tab config from source to target.
    final tab = sourceTabs.removeAt(data.tabIndex);
    targetTabs.add(tab);

    // Trigger rebuild.
    setState(() {});
  }

  /// Handles editor close with dirty-state check.
  ///
  /// If the editor has unsaved changes, prompts the user to save, discard,
  /// or cancel before closing.
  Future<void> _handleCloseEditor(ForgeEditor editor, {int? panelIndex}) async {
    void closeRequestedEditor() {
      if (panelIndex != null) {
        _layout.closeEditorInPanel(editor, panelIndex);
      } else {
        _layout.closeEditor(editor);
      }
    }

    if (editor.isDirty.value) {
      final result = await showDialog<_DirtyCloseAction>(
        context: context,
        barrierDismissible: false,
        builder: (context) => TomAlertDialog(
          tomId: 'unsaved.unsavedDialog',
          scope: _scope,
          content: TomText(
            tomId: 'unsaved.questionText',
            scope: _scope,
            text: _shellTextScope.text(
              'unsaved.questionText.label',
              params: {'name': editor.title.value},
            ),
          ),
          actions: [
            TomTextButton(
              tomId: 'common.cancelButton',
              scope: _scope,
              onPressed: () => Navigator.pop(context, _DirtyCloseAction.cancel),
            ),
            TomTextButton(
              tomId: 'unsaved.dontSaveButton',
              scope: _scope,
              onPressed: () =>
                  Navigator.pop(context, _DirtyCloseAction.discard),
            ),
            TomFilledButton(
              tomId: 'unsaved.saveButton',
              scope: _scope,
              onPressed: () => Navigator.pop(context, _DirtyCloseAction.save),
            ),
          ],
        ),
      );
      switch (result) {
        case _DirtyCloseAction.save:
          try {
            widget.shell.executeAction('file.save');
            closeRequestedEditor();
          } catch (e) {
            if (!mounted) return;
            final recovery = await ForgeErrorRecoveryDialog.show(
              context,
              title: _shellTextScope.text('unsaved.saveFailedMessage.title'),
              message: _shellTextScope.text(
                'unsaved.saveFailedMessage.text',
                params: {'name': editor.title.value, 'reason': '$e'},
              ),
              showOverwrite: true,
            );
            switch (recovery) {
              case ErrorRecoveryAction.retry:
                _handleCloseEditor(
                  editor,
                  panelIndex: panelIndex,
                ); // retry the whole flow
              case ErrorRecoveryAction.overwrite:
                closeRequestedEditor(); // discard and close
              case ErrorRecoveryAction.cancel:
              case null:
                break; // stay open
            }
          }
        case _DirtyCloseAction.discard:
          closeRequestedEditor();
        case _DirtyCloseAction.cancel:
        case null:
          // Do nothing — user cancelled.
          break;
      }
    } else {
      closeRequestedEditor();
    }
  }

  /// Shows a context menu for a bottom-panel tab.
  void _showBottomTabContextMenu(
    int tabIndex,
    Offset position,
    List<PanelTabConfig> tabs,
  ) {
    if (tabIndex < 0 || tabIndex >= tabs.length) return;
    final tab = tabs[tabIndex];

    final items = <PopupMenuEntry<String>>[];

    // Terminal tabs have create action.
    if (tab.terminalSections) {
      items.add(
        TomPopupMenuItem(
          tomId: 'panels.newTerminalMenuItem',
          scope: _scope,
          value: 'new_terminal',
          child: Row(
            children: [
              const Icon(Icons.add, size: 16),
              const SizedBox(width: 8),
              TomText(tomId: 'panels.newTerminalMenuItem', scope: _scope),
            ],
          ),
        ),
      );
    }

    // Empty tabs can be deleted.
    if (tab.sections.isEmpty) {
      items.add(
        TomPopupMenuItem(
          tomId: 'panels.deleteTabMenuItem',
          scope: _scope,
          value: 'delete_tab',
          child: Row(
            children: [
              const Icon(Icons.delete_outline, size: 16),
              const SizedBox(width: 8),
              TomText(tomId: 'panels.deleteTabMenuItem', scope: _scope),
            ],
          ),
        ),
      );
    }

    if (items.isEmpty) return;

    showMenu<String>(
      context: context,
      position: RelativeRect.fromLTRB(
        position.dx,
        position.dy,
        position.dx,
        position.dy,
      ),
      items: items,
    ).then((value) {
      if (value == 'new_terminal') {
        widget.shell.terminals.create();
      } else if (value == 'delete_tab') {
        _handleTabDelete(PanelArea.bottom, tabIndex);
      }
    });
  }

  Widget _buildBottomPanel(BuildContext context, LayoutPanelConfig config) {
    final tabs = _panels.bottomPanel.tabs;
    if (tabs.isEmpty) return const SizedBox.shrink();

    return SizedBox(
      height: config.size,
      // Bottom panel is docked below the editor region; top resize handle
      // is rendered by _buildCenterColumn to keep panel boundaries explicit.
      child: ForgePanelWidget(
        tabs: tabs,
        panelArea: PanelArea.bottom,
        initialActiveTabIndex: _bottomPanelActiveTab,
        onTabChanged: (idx) {
          _bottomPanelActiveTab = idx;
          _scheduleLayoutPersistence();
        },
        onTabDropped: (data) => _handlePanelTabDrop(data, PanelArea.bottom),
        onEditorDropped: (data) =>
            _handleEditorDropOnPanel(data, PanelArea.bottom),
        onEditorDroppedAsSection: (data, tabIndex) =>
            _handleEditorDropAsSection(data, PanelArea.bottom, tabIndex),
        onSectionDroppedFromPanel: (data, tabIndex) =>
            _handleSectionDropOnPanel(data, PanelArea.bottom, tabIndex),
        onReorder: (tabIndex, from, to) =>
            _handleSectionReorder(PanelArea.bottom, tabIndex, from, to),
        onTabContextMenu: (tabIndex, position) =>
            _showBottomTabContextMenu(tabIndex, position, tabs),
        onTabDelete: (tabIndex) => _handleTabDelete(PanelArea.bottom, tabIndex),
        onSectionDroppedOnTabBar: (data) =>
            _handleSectionDropOnTabBar(data, PanelArea.bottom),
        initialAccordionState: _accordionStates['bottom'],
        onAccordionStateChanged: (tabIndex, state) {
          _accordionStates['bottom']![tabIndex] = state;
          _scheduleLayoutPersistence();
        },
      ),
    );
  }
}

// ── Intents for keyboard shortcuts ──

/// Result of the dirty-close confirmation dialog.
enum _DirtyCloseAction { save, discard, cancel }

// ── Cross-panel drag adapters ──

/// Wraps a [ForgeEditor] as a [ForgeView] so it can appear as a section
/// in a side or bottom panel. The editor's main widget is displayed
/// directly; editor-specific capabilities (save, dirty) are not surfaced.
class _EditorViewAdapter extends ForgeView {
  final ForgeEditor editor;
  _EditorViewAdapter(this.editor);

  @override
  ValueListenable<String> get title => editor.title;
  @override
  ValueListenable<String?> get titleExtension => editor.titleExtension;
  @override
  IconData get icon => editor.icon;
  @override
  ForgeComponentSizeHints get sizeHints => editor.sizeHints;
  @override
  Widget buildMain(BuildContext context) => editor.buildMain(context);
  @override
  Widget buildCopy(BuildContext context) => editor.buildCopy(context);
  @override
  List<ForgeAction> get actions => editor.actions;
  @override
  List<ForgeAction> get headerActions => editor.headerActions;
}

/// Wraps a [ForgeView] as a surface so it can appear as a tab in the middle
/// (editor) panel: it holds no document.
class _ViewEditorAdapter extends ForgeSurfaceEditor {
  final ForgeView view;
  final Uri _syntheticUri;

  _ViewEditorAdapter(this.view)
    : _syntheticUri = Uri.parse(
        'forge-view://${view.title.value.replaceAll(' ', '-').toLowerCase()}',
      );

  @override
  ValueListenable<String> get title => view.title;
  @override
  ValueListenable<String?> get titleExtension => view.titleExtension;
  @override
  IconData get icon => view.icon;
  @override
  ForgeComponentSizeHints get sizeHints => view.sizeHints;
  @override
  Widget buildMain(BuildContext context) => view.buildMain(context);
  @override
  Widget buildCopy(BuildContext context) => view.buildCopy(context);
  @override
  List<ForgeAction> get actions => view.actions;
  @override
  List<ForgeAction> get headerActions => view.headerActions;
  @override
  Uri get uri => _syntheticUri;
}

class _CommandPaletteIntent extends Intent {
  const _CommandPaletteIntent();
}

class _ActionPaletteIntent extends Intent {
  const _ActionPaletteIntent();
}

class _ToggleLeftPanelIntent extends Intent {
  const _ToggleLeftPanelIntent();
}

class _ToggleRightPanelIntent extends Intent {
  const _ToggleRightPanelIntent();
}

class _ToggleBottomPanelIntent extends Intent {
  const _ToggleBottomPanelIntent();
}

class _FocusSearchIntent extends Intent {
  const _FocusSearchIntent();
}

class _FocusMiddlePanelIntent extends Intent {
  final int panelIndex;
  const _FocusMiddlePanelIntent(this.panelIndex);
}

class _FocusNextPanelIntent extends Intent {
  const _FocusNextPanelIntent();
}

class _FocusPreviousPanelIntent extends Intent {
  const _FocusPreviousPanelIntent();
}

class _SaveIntent extends Intent {
  const _SaveIntent();
}

/// Intent that dynamically dispatches a module action by its ID.
class _ModuleActionIntent extends Intent {
  final String actionId;
  const _ModuleActionIntent(this.actionId);
}

class _ResizeHandle extends StatefulWidget {
  const _ResizeHandle({
    required this.axis,
    required this.onDragDelta,
    this.onDoubleTap,
    this.hitTarget = ForgeDimensions.dividerHitTarget,
  });

  final Axis axis;
  final ValueChanged<double> onDragDelta;
  final VoidCallback? onDoubleTap;
  final double hitTarget;

  @override
  State<_ResizeHandle> createState() => _ResizeHandleState();
}

class _ResizeHandleState extends State<_ResizeHandle> {
  bool _isHovering = false;
  bool _isDragging = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isVerticalDivider = widget.axis == Axis.horizontal;

    final activeColor = theme.colorScheme.primary.withValues(alpha: 0.9);
    final hoverColor = theme.colorScheme.primary.withValues(alpha: 0.45);
    final idleColor = theme.colorScheme.outlineVariant.withValues(alpha: 0.9);

    final gripColor = _isDragging
        ? activeColor
        : (_isHovering ? hoverColor : idleColor);

    final gripThickness = _isDragging ? 5.0 : (_isHovering ? 3.0 : 1.0);

    final grip = isVerticalDivider
        ? AnimatedContainer(
            duration: ForgeAnimations.panelTransition,
            curve: ForgeAnimations.panelCurve,
            margin: EdgeInsets.symmetric(
              horizontal: (widget.hitTarget - gripThickness) / 2,
            ),
            decoration: BoxDecoration(
              color: gripColor,
              borderRadius: BorderRadius.circular(2),
            ),
          )
        : AnimatedContainer(
            duration: ForgeAnimations.panelTransition,
            curve: ForgeAnimations.panelCurve,
            margin: EdgeInsets.symmetric(
              vertical: (widget.hitTarget - gripThickness) / 2,
            ),
            decoration: BoxDecoration(
              color: gripColor,
              borderRadius: BorderRadius.circular(2),
            ),
          );

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onDoubleTap: widget.onDoubleTap,
      onHorizontalDragStart: isVerticalDivider
          ? (_) => setState(() => _isDragging = true)
          : null,
      onHorizontalDragUpdate: isVerticalDivider
          ? (details) => widget.onDragDelta(details.delta.dx)
          : null,
      onHorizontalDragEnd: isVerticalDivider
          ? (_) => setState(() => _isDragging = false)
          : null,
      onHorizontalDragCancel: isVerticalDivider
          ? () => setState(() => _isDragging = false)
          : null,
      onVerticalDragStart: !isVerticalDivider
          ? (_) => setState(() => _isDragging = true)
          : null,
      onVerticalDragUpdate: !isVerticalDivider
          ? (details) => widget.onDragDelta(details.delta.dy)
          : null,
      onVerticalDragEnd: !isVerticalDivider
          ? (_) => setState(() => _isDragging = false)
          : null,
      onVerticalDragCancel: !isVerticalDivider
          ? () => setState(() => _isDragging = false)
          : null,
      child: MouseRegion(
        cursor: isVerticalDivider
            ? SystemMouseCursors.resizeColumn
            : SystemMouseCursors.resizeRow,
        onEnter: (_) => setState(() => _isHovering = true),
        onExit: (_) => setState(() {
          _isHovering = false;
          _isDragging = false;
        }),
        child: SizedBox(
          width: isVerticalDivider ? widget.hitTarget : null,
          height: isVerticalDivider ? null : widget.hitTarget,
          child: grip,
        ),
      ),
    );
  }
}

/// Dialog for editing the action bar configuration.
class _EditActionBarDialog extends StatefulWidget {
  const _EditActionBarDialog({
    required this.textScope,
    required this.editorTypeId,
    required this.currentActions,
    required this.availableActions,
  });

  /// The shell's text scope: the dialog's route is not below the scaffold.
  final ForgeTextScope textScope;
  final String editorTypeId;
  final List<String> currentActions;
  final List<(String, String, IconData?)> availableActions;

  @override
  State<_EditActionBarDialog> createState() => _EditActionBarDialogState();
}

class _EditActionBarDialogState extends State<_EditActionBarDialog> {
  late List<String> _selectedActions;

  @override
  void initState() {
    super.initState();
    _selectedActions = List<String>.from(widget.currentActions);
  }

  TomScope get _scope => widget.textScope.scope;

  /// The name of the editor type the action bar belongs to.
  ForgeText get _editorTitle => switch (widget.editorTypeId) {
    'dart' => const ForgeText.id('toolbar.editors.dartEditorText.label'),
    'md' => const ForgeText.id('toolbar.editors.markdownEditorText.label'),
    'yaml' => const ForgeText.id('toolbar.editors.yamlEditorText.label'),
    'plaintext' => const ForgeText.id(
      'toolbar.editors.plainTextEditorText.label',
    ),
    _ => const ForgeText.id('toolbar.editors.otherEditorText.label'),
  };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return TomAlertDialog(
      tomId: 'toolbar.editDialog',
      scope: _scope,
      titleText: widget.textScope.text(
        'toolbar.editDialog.title',
        params: {'editor': _editorTitle},
      ),
      content: SizedBox(
        width: 400,
        height: 500,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TomText(
              tomId: 'toolbar.currentText',
              scope: _scope,
              style: theme.textTheme.titleSmall,
            ),
            const SizedBox(height: 8),
            _buildCurrentActions(theme),
            const SizedBox(height: 16),
            TomText(
              tomId: 'toolbar.availableText',
              scope: _scope,
              style: theme.textTheme.titleSmall,
            ),
            const SizedBox(height: 8),
            Expanded(child: _buildAvailableActions(theme)),
          ],
        ),
      ),
      actions: [
        TomTextButton(
          tomId: 'toolbar.resetButton',
          scope: _scope,
          onPressed: () {
            setState(() {
              _selectedActions.clear();
              _selectedActions.addAll(
                _ForgeShellScaffoldState._defaultActionBarActions,
              );
            });
          },
        ),
        TomTextButton(
          tomId: 'common.cancelButton',
          scope: _scope,
          onPressed: () => Navigator.of(context).pop(),
        ),
        TomElevatedButton(
          tomId: 'toolbar.saveButton',
          scope: _scope,
          onPressed: () => Navigator.of(context).pop(_selectedActions),
        ),
      ],
    );
  }

  Widget _buildCurrentActions(ThemeData theme) {
    if (_selectedActions.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: theme.colorScheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(4),
        ),
        child: TomText(
          tomId: 'toolbar.noActionsText',
          scope: _scope,
          style: TextStyle(
            color: theme.colorScheme.onSurface.withValues(alpha: 0.5),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(4),
      ),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: _selectedActions.map((actionId) {
          final actionInfo = widget.availableActions
              .cast<(String, String, IconData?)?>()
              .firstWhere((a) => a?.$1 == actionId, orElse: () => null);
          final label = actionInfo?.$2 ?? actionId;
          final icon = actionInfo?.$3;

          return Chip(
            avatar: icon != null ? Icon(icon, size: 16) : null,
            label: Text(label, style: const TextStyle(fontSize: 12)),
            deleteIcon: const Icon(Icons.close, size: 16),
            onDeleted: () {
              setState(() => _selectedActions.remove(actionId));
            },
            visualDensity: VisualDensity.compact,
          );
        }).toList(),
      ),
    );
  }

  Widget _buildAvailableActions(ThemeData theme) {
    return ListView.builder(
      itemCount: widget.availableActions.length,
      itemBuilder: (context, index) {
        final (actionId, label, icon) = widget.availableActions[index];
        final isSelected = _selectedActions.contains(actionId);

        return ListTile(
          dense: true,
          visualDensity: VisualDensity.compact,
          leading: icon != null
              ? Icon(icon, size: 20)
              : const Icon(Icons.extension, size: 20),
          title: Text(label, style: const TextStyle(fontSize: 13)),
          subtitle: Text(
            actionId,
            style: TextStyle(
              fontSize: 10,
              color: theme.colorScheme.onSurface.withValues(alpha: 0.5),
            ),
          ),
          trailing: isSelected
              ? Icon(Icons.check, size: 18, color: theme.colorScheme.primary)
              : null,
          onTap: () {
            setState(() {
              if (isSelected) {
                _selectedActions.remove(actionId);
              } else {
                _selectedActions.add(actionId);
              }
            });
          },
        );
      },
    );
  }
}

/// Marks the editor area: a text field inside it is an editor's, and the
/// shell routes the text-editing keys to the editor; one outside it (find,
/// quick open, chat, settings) keeps them.
class _ForgeEditorRegion extends InheritedWidget {
  const _ForgeEditorRegion({required super.child});

  @override
  bool updateShouldNotify(_ForgeEditorRegion oldWidget) => false;
}

/// A terminal shown by its name, for a shell without a terminal view
/// ([ForgeShellComponents.terminalView]).
class _TerminalNameView extends ForgeView {
  _TerminalNameView(this.terminal) : _title = ValueNotifier(terminal.name);

  final ForgeTerminal terminal;
  final ValueNotifier<String> _title;

  @override
  ValueListenable<String> get title => _title;

  @override
  ValueListenable<String?> get titleExtension => ValueNotifier(null);

  @override
  IconData get icon => Icons.terminal;

  @override
  ForgeComponentSizeHints get sizeHints => const ForgeComponentSizeHints();

  @override
  Widget buildMain(BuildContext context) => Center(child: Text(terminal.name));

  @override
  Widget buildCopy(BuildContext context) => buildMain(context);
}
