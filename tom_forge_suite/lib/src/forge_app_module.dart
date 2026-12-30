import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:dart_style/dart_style.dart';
import 'package:tom_forge_core/tom_forge_core.dart'
    show DefaultNotificationManager, ForgePanelLocation, ForgeSeverity;
import 'package:tom_editors_shared/tom_editors_shared.dart'
    show StandardEditingActions;
import 'package:tom_forge_kit/tom_forge_kit.dart';
import 'package:tom_forge_shell/tom_forge_shell.dart'
    show DefaultLayoutController, ForgeModule, ForgeShellApi, StatusBarItem;
import 'package:tom_forge_plain_text_editor/tom_forge_plain_text_editor.dart'
    show ForgePlainTextEditor;
import 'package:tom_forge_dart_editor/tom_forge_dart_editor.dart';
import 'package:tom_forge_md_editor/tom_forge_md_editor.dart';
import 'package:tom_forge_yaml_editor/tom_forge_yaml_editor.dart';

/// Production IDE module providing actions, shortcut menus and status bar
/// items.
///
/// Promoted from TestAppModule in tom_forge_ui_test with identical behavior.
/// It has no views of its own: Tom Forge's views are packages of their own
/// (Explorer, Search, Problems, Outline, Output, Revisions), which
/// `composeForgeSuite` registers as modules placed by their hints; the
/// actions that show them (`view.toggleExplorer`, `view.toggleProblems`,
/// `edit.findInFiles`) are this module's, since they toggle the shell's
/// panels.
///
/// Its texts are the package's (`lib/resources/tom_forge_suite_en.json`),
/// read under the scope it is constructed in: `composeForgeSuite` constructs
/// it in [forgeAppScope], where the application mounts them.
class ForgeAppModule extends ForgeModule {
  ForgeAppModule({required this.workspaceRootUri});

  /// The module's texts, under the scope it was constructed in.
  final ForgeTextScope _texts = ForgeTextScope();

  String _text(String id, [Map<String, Object?> params = const {}]) =>
      _texts.text(id, params: params);

  /// The workspace folder Tom Forge edits; `composeForgeSuite` shows it in
  /// the file explorer and the Search view.
  final Uri workspaceRootUri;
  late ForgeShellApi _shell;
  final List<ForgeAction> _actions = [];
  final List<ForgeShortcutBinding> _shortcuts = [];
  final List<StatusBarItem> _statusBarItems = [];

  late final _cursorText = ValueNotifier<String>(_cursorPosition(1, 1));
  // An encoding's name, never translated.
  final _encodingText = ValueNotifier<String>(_utf8Encoding);
  late final _languageText = ValueNotifier<String>(
    _text('status.plainTextLanguageText.label'),
  );
  late final _diagnosticText = ValueNotifier<String>(_diagnostics(0, 0));
  late final _notificationText = ValueNotifier<String>(_messageCount(0));

  static const _utf8Encoding = 'UTF-8';

  String _cursorPosition(int line, int column) => _text(
    'status.cursorPositionMessage.text',
    {'line': line, 'column': column},
  );

  String _diagnostics(int errors, int warnings) => _text(
    'status.diagnosticsMessage.text',
    {'errors': errors, 'warnings': warnings},
  );

  String _messageCount(int count) =>
      _text('status.notificationsMessage.text', {'count': count});

  /// Guards [deactivate] against running twice — a module may be deactivated
  /// explicitly and then again when the shell disposes its registry, and the
  /// second run would dispose already-disposed notifiers.
  bool _deactivated = false;
  final List<StreamSubscription<dynamic>> _subscriptions = [];
  VoidCallback? _cursorPositionListener;
  VoidCallback? _notificationHistoryListener;
  DartOutlineProvider? _outlineProvider;
  ModifiedFileDecorationProvider? _decorationProvider;
  ForgeDisposable? _outlineRegistration;
  ForgeDisposable? _decorationRegistration;
  ForgeOutputChannel? _shellOutputChannel;
  ForgeOutputChannel? _moduleOutputChannel;
  final Map<String, ForgeOutputChannel> _editorChannels =
      <String, ForgeOutputChannel>{};

  @override
  String get displayName => 'Tom Forge';

  @override
  void activate(ForgeShellApi shell) {
    _shell = shell;
    _setupOutputChannels();
    _buildActions();
    _buildShortcuts();
    _buildStatusBarItems();
    _listenToStateChanges();
    _registerProviders();
    _createDefaultTerminal();
    _restoreModuleState();
  }

  @override
  void deactivate() {
    if (_deactivated) return;
    _deactivated = true;
    _saveModuleState();
    if (_cursorPositionListener != null) {
      _cursorPositionListener!();
      _cursorPositionListener = null;
    }
    _outlineRegistration?.dispose();
    _outlineRegistration = null;
    _outlineProvider?.dispose();
    _outlineProvider = null;
    _decorationRegistration?.dispose();
    _decorationRegistration = null;
    _decorationProvider?.dispose();
    _decorationProvider = null;
    if (_notificationHistoryListener != null) {
      final nm = _shell.notifications;
      if (nm is DefaultNotificationManager) {
        nm.history.removeListener(_notificationHistoryListener!);
      }
      _notificationHistoryListener = null;
    }
    _notificationText.dispose();
    _moduleOutputChannel?.appendLine('[Tom Forge] Module deactivated');
    for (final sub in _subscriptions) {
      sub.cancel();
    }
    _subscriptions.clear();
    _actions.clear();
    _shortcuts.clear();
    _statusBarItems.clear();
  }

  @override
  List<ForgeEditor> get editors => const [];

  @override
  List<ForgeView> get views => const [];

  @override
  List<ForgeAction> get actions => List.unmodifiable(_actions);

  @override
  List<ForgeShortcutBinding> get shortcuts => List.unmodifiable(_shortcuts);

  @override
  List<StatusBarItem> get statusBarItems => List.unmodifiable(_statusBarItems);

  @override
  List<ForgeShortcutMenu> get shortcutMenus {
    final byId = {for (final a in _actions) a.id: a};
    return [
      // Explorer shortcut menu (`forge_panel_shell_concept.md` §11.4).
      // Activated via Shift+Cmd+E (macOS) or Shift+Ctrl+E.
      ForgeShortcutMenu(
        triggerKey: LogicalKeyboardKey.keyE,
        label: _text('shortcutMenus.explorerMenuText.label'),
        entries: [
          ForgeShortcutMenuEntry(
            key: LogicalKeyboardKey.keyR,
            action: byId['view.toggleExplorer']!,
          ),
          ForgeShortcutMenuEntry(
            key: LogicalKeyboardKey.keyN,
            action: byId['file.save']!,
          ),
          ForgeShortcutMenuEntry(
            key: LogicalKeyboardKey.keyD,
            action: byId['file.saveAll']!,
          ),
          ForgeShortcutMenuEntry(
            key: LogicalKeyboardKey.keyC,
            action: byId['file.closeAll']!,
          ),
        ],
      ),
    ];
  }

  // ── Actions ──

  /// The Edit menu's undo and redo, dispatched the way the keystroke is.
  ///
  /// With an editor active, the menu item runs that editor's own
  /// `forge.edit.undo` / `forge.edit.redo` through the shell's standard-action
  /// route — the one the keystroke and the action bar take. Not the shell's
  /// undo manager: it reaches only editors that push shadow entries into it,
  /// so with any other editor focused (a tree-mode YAML editor, a
  /// model-owning editor such as Webwork's) Edit > Undo would reverse
  /// whatever another editor had last pushed, and the document on screen
  /// would not change. An active editor that does not offer the action leaves the
  /// menu item unavailable; only with no editor active does it fall back to
  /// the shell manager.
  void _buildActions() {
    final fileSave = ForgeAction(
      id: 'file.save',
      title: ForgeText.id('actions.saveAction.label'),
      textResolver: _texts,
      icon: Icons.save,
      menu: ForgeMenuLocation.file,
      execute: (_) async {
        final editor = _shell.systemState.activeEditor;
        if (editor != null && saveOwnedEditor(editor) == null) {
          final content = editor.getContent();
          if (content != null) {
            await _shell.fileSystem.writeText(editor.uri, content);
          }
          await _shell.fileSystem.save(editor.uri);
          editor.markClean();
        }
        return null;
      },
      isEnabled: () => _shell.systemState.activeEditor != null,
      isVisible: () => true,
    );

    final fileSaveAll = ForgeAction(
      id: 'file.saveAll',
      title: ForgeText.id('actions.saveAllAction.label'),
      textResolver: _texts,
      icon: Icons.save_alt,
      menu: ForgeMenuLocation.file,
      execute: (_) async {
        for (final editor in _shell.systemState.dirtyEditors.toList()) {
          if (saveOwnedEditor(editor) != null) continue;
          final content = editor.getContent();
          if (content != null) {
            await _shell.fileSystem.writeText(editor.uri, content);
          }
          await _shell.fileSystem.save(editor.uri);
          editor.markClean();
        }
        return null;
      },
      isEnabled: () => _shell.systemState.hasUnsavedChanges,
      isVisible: () => true,
    );

    final fileClose = ForgeAction(
      id: 'file.close',
      title: ForgeText.id('actions.closeTabAction.label'),
      textResolver: _texts,
      icon: Icons.close,
      menu: ForgeMenuLocation.file,
      execute: (_) async {
        final editor = _shell.systemState.activeEditor;
        if (editor != null) {
          final layout = _shell.layout;
          if (layout is DefaultLayoutController) {
            layout.closeEditor(editor);
          }
        }
        return null;
      },
      isEnabled: () => _shell.systemState.activeEditor != null,
      isVisible: () => true,
    );

    final fileCloseAll = ForgeAction(
      id: 'file.closeAll',
      title: ForgeText.id('actions.closeAllTabsAction.label'),
      textResolver: _texts,
      menu: ForgeMenuLocation.file,
      execute: (_) async {
        final layout = _shell.layout;
        if (layout is DefaultLayoutController) {
          layout.closeAllEditors();
        }
        return null;
      },
      isEnabled: () => _shell.systemState.openEditors.isNotEmpty,
      isVisible: () => true,
    );

    // Edit > Undo is the active editor's undo: the shell's
    // manager holds no text edits, and with no editor active it is disabled.
    final editUndo = ForgeAction(
      id: 'edit.undo',
      title: ForgeText.id('actions.undoAction.label'),
      textResolver: _texts,
      icon: Icons.undo,
      menu: ForgeMenuLocation.edit,
      execute: (_) async {
        _shell.executeAction(StandardEditingActions.undoActionId);
        return null;
      },
      isEnabled: () =>
          _shell.isActionEnabled(StandardEditingActions.undoActionId),
      isVisible: () => true,
    );

    // Edit > Redo is the active editor's redo: the shell's
    // manager holds no text edits, and with no editor active it is disabled.
    final editRedo = ForgeAction(
      id: 'edit.redo',
      title: ForgeText.id('actions.redoAction.label'),
      textResolver: _texts,
      icon: Icons.redo,
      menu: ForgeMenuLocation.edit,
      execute: (_) async {
        _shell.executeAction(StandardEditingActions.redoActionId);
        return null;
      },
      isEnabled: () =>
          _shell.isActionEnabled(StandardEditingActions.redoActionId),
      isVisible: () => true,
    );

    final editFindInFiles = ForgeAction(
      id: 'edit.findInFiles',
      title: ForgeText.id('actions.findInFilesAction.label'),
      textResolver: _texts,
      icon: Icons.search,
      menu: ForgeMenuLocation.edit,
      execute: (_) async {
        _shell.layout.togglePanel(ForgePanelLocation.left);
        return null;
      },
      isEnabled: () => true,
      isVisible: () => true,
    );

    final viewToggleExplorer = ForgeAction(
      id: 'view.toggleExplorer',
      title: ForgeText.id('actions.toggleExplorerAction.label'),
      textResolver: _texts,
      icon: Icons.folder_outlined,
      menu: ForgeMenuLocation.view,
      execute: (_) async {
        _shell.layout.togglePanel(ForgePanelLocation.left);
        return null;
      },
      isEnabled: () => true,
      isVisible: () => true,
    );

    final viewToggleOutline = ForgeAction(
      id: 'view.toggleOutline',
      title: ForgeText.id('actions.toggleOutlineAction.label'),
      textResolver: _texts,
      icon: Icons.account_tree,
      menu: ForgeMenuLocation.view,
      execute: (_) async {
        _shell.layout.togglePanel(ForgePanelLocation.right);
        return null;
      },
      isEnabled: () => true,
      isVisible: () => true,
    );

    final viewToggleProblems = ForgeAction(
      id: 'view.toggleProblems',
      title: ForgeText.id('actions.toggleProblemsAction.label'),
      textResolver: _texts,
      icon: Icons.error_outline,
      menu: ForgeMenuLocation.view,
      execute: (_) async {
        _shell.layout.togglePanel(ForgePanelLocation.bottom);
        return null;
      },
      isEnabled: () => true,
      isVisible: () => true,
    );

    final viewToggleOutput = ForgeAction(
      id: 'view.toggleOutput',
      title: ForgeText.id('actions.toggleOutputAction.label'),
      textResolver: _texts,
      icon: Icons.terminal,
      menu: ForgeMenuLocation.view,
      execute: (_) async {
        _shell.layout.togglePanel(ForgePanelLocation.bottom);
        return null;
      },
      isEnabled: () => true,
      isVisible: () => true,
    );

    final viewSplitEditor = ForgeAction(
      id: 'view.splitEditor',
      title: ForgeText.id('actions.splitEditorAction.label'),
      textResolver: _texts,
      icon: Icons.vertical_split,
      menu: ForgeMenuLocation.view,
      execute: (_) async {
        _shell.layout.splitMiddlePanel();
        return null;
      },
      isEnabled: () => _shell.systemState.openEditors.isNotEmpty,
      isVisible: () => true,
    );

    final helpAbout = ForgeAction(
      id: 'help.about',
      title: ForgeText.id('actions.aboutAction.label'),
      textResolver: _texts,
      icon: Icons.info_outline,
      menu: ForgeMenuLocation.help,
      execute: (_) async {
        _shell.notifications.showInformation(
          _text('actions.aboutMessage.text'),
        );
        return null;
      },
      isEnabled: () => true,
      isVisible: () => true,
    );

    final editToggleComment = ForgeAction(
      id: 'edit.toggleComment',
      title: ForgeText.id('actions.toggleLineCommentAction.label'),
      textResolver: _texts,
      icon: Icons.comment,
      menu: ForgeMenuLocation.edit,
      execute: (_) async {
        _shell.notifications.showInformation(
          _text('actions.lineCommentToggledMessage.text'),
        );
        return null;
      },
      isEnabled: () => _shell.systemState.activeEditor != null,
      isVisible: () => true,
    );

    final editToggleBlockComment = ForgeAction(
      id: 'edit.toggleBlockComment',
      title: ForgeText.id('actions.toggleBlockCommentAction.label'),
      textResolver: _texts,
      icon: Icons.code,
      menu: ForgeMenuLocation.edit,
      execute: (_) async {
        _shell.notifications.showInformation(
          _text('actions.blockCommentToggledMessage.text'),
        );
        return null;
      },
      isEnabled: () => _shell.systemState.activeEditor != null,
      isVisible: () => true,
    );

    final editFormatDocument = ForgeAction(
      id: 'edit.formatDocument',
      title: ForgeText.id('actions.formatDocumentAction.label'),
      textResolver: _texts,
      icon: Icons.format_align_left,
      menu: ForgeMenuLocation.edit,
      execute: (_) async {
        await _formatActiveDocument();
        return null;
      },
      isEnabled: () => _shell.systemState.activeEditor != null,
      isVisible: () => true,
    );

    final toolsFormatDocument = ForgeAction(
      id: 'tools.formatDocument',
      title: ForgeText.id('actions.formatActiveDocumentAction.label'),
      textResolver: _texts,
      icon: Icons.auto_fix_high,
      menu: ForgeMenuLocation.tools,
      execute: (_) async {
        await _formatActiveDocument();
        return null;
      },
      isEnabled: () => _shell.systemState.activeEditor != null,
      isVisible: () => true,
    );

    final editorFind = ForgeAction(
      id: 'editor.find',
      title: ForgeText.id('actions.findAction.label'),
      textResolver: _texts,
      icon: Icons.find_in_page,
      menu: ForgeMenuLocation.edit,
      execute: (_) async {
        final editor = _shell.systemState.activeEditor;
        if (editor != null) {
          // The title's value: the notifier itself printed as its class.
          _shell.notifications.showInformation(
            _text('actions.findInMessage.text', {'title': editor.title.value}),
          );
        }
        return null;
      },
      isEnabled: () => _shell.systemState.activeEditor != null,
      isVisible: () => true,
    );

    final editorDeleteLine = ForgeAction(
      id: 'editor.deleteLine',
      title: ForgeText.id('actions.deleteLineAction.label'),
      textResolver: _texts,
      icon: Icons.remove_circle_outline,
      menu: ForgeMenuLocation.edit,
      execute: (_) async {
        // Delegate to the active editor's delete-line implementation.
        // Editor-level actions (e.g. dart.deleteLine) register themselves
        // in the shell action registry when the editor opens.
        if (!_shell.executeAction('dart.deleteLine')) {
          final editor = _shell.systemState.activeEditor;
          if (editor != null) {
            _shell.notifications.showInformation(
              _text('actions.deleteLineUnavailableMessage.text', {
                'title': editor.title.value,
              }),
            );
          }
        }
        return null;
      },
      isEnabled: () => _shell.systemState.activeEditor != null,
      isVisible: () => true,
    );

    _actions.addAll([
      fileSave,
      fileSaveAll,
      fileClose,
      fileCloseAll,
      editUndo,
      editRedo,
      editFindInFiles,
      editorFind,
      editorDeleteLine,
      editToggleComment,
      editToggleBlockComment,
      editFormatDocument,
      toolsFormatDocument,
      viewToggleExplorer,
      viewToggleOutline,
      viewToggleProblems,
      viewToggleOutput,
      viewSplitEditor,
      helpAbout,
    ]);
  }

  // ── Shortcuts ──

  void _buildShortcuts() {
    // Shell-level shortcuts (forge.commandPalette, forge.toggleLeftPanel, etc.)
    // and standard editing shortcuts (forge.edit.undo, forge.edit.redo, etc.)
    // are provided by TomForgeShellModule.  This module only adds bindings
    // for app-level actions that are NOT already covered by the shell module.
    //
    // Note: Cmd+P, Cmd+L, Cmd+R, Cmd+B, Cmd+S, Cmd+F, Cmd+1-4, Cmd+]/[
    // are all provided by TomForgeShellModule.
    // Cmd+Z (Undo), Shift+Cmd+Z (Redo) and the other editing keys are bound
    // by the shell itself (StandardEditingActions).
    // Cmd+X/C/V are handled by Flutter's built-in text editing.
  }

  // ── Status bar items ──

  void _buildStatusBarItems() {
    _statusBarItems.addAll([
      StatusBarItem(
        text: _cursorText,
        alignment: StatusBarAlignment.left,
        priority: 100,
        tooltip: _text('status.cursorPositionTooltip.tooltip'),
        isActive: (_) => _shell.systemState.activeEditor != null,
        onTap: () {
          _shell.executeAction('go.line');
        },
      ),
      StatusBarItem(
        text: _encodingText,
        alignment: StatusBarAlignment.left,
        priority: 50,
        tooltip: _text('status.encodingTooltip.tooltip'),
        isActive: (_) => true,
        onTap: () {
          _shell.notifications.showInformation(
            _text('status.encodingMessage.text', {
              'encoding': _encodingText.value,
            }),
          );
        },
      ),
      StatusBarItem(
        text: _languageText,
        alignment: StatusBarAlignment.center,
        priority: 100,
        tooltip: _text('status.languageTooltip.tooltip'),
        isActive: (_) => _shell.systemState.activeEditor != null,
        onTap: () {
          _shell.notifications.showInformation(
            _text('status.languageMessage.text', {
              'language': _languageText.value,
            }),
          );
        },
      ),
      StatusBarItem(
        text: _diagnosticText,
        icon: Icons.error_outline,
        alignment: StatusBarAlignment.right,
        priority: 100,
        tooltip: _text('status.problemsTooltip.tooltip'),
        isActive: (_) => true,
        onTap: () {
          _shell.layout.openPanel(ForgePanelLocation.bottom);
        },
      ),
      StatusBarItem(
        text: _notificationText,
        icon: Icons.notifications_none,
        alignment: StatusBarAlignment.right,
        priority: 90,
        tooltip: _text('status.notificationsTooltip.tooltip'),
        isActive: (_) => true,
        onTap: () {
          final nm = _shell.notifications;
          if (nm is DefaultNotificationManager) {
            nm.popupVisible.value = !nm.popupVisible.value;
          }
        },
      ),
    ]);
  }

  // ── State listeners ──

  void _listenToStateChanges() {
    _subscriptions.add(
      _shell.systemState.onEditorsChanged.listen((event) {
        _updateLanguageText();
        _updateCursorListener();
        _persistEditorContext();
        _logActiveEditor('Editors changed');
      }),
    );

    _subscriptions.add(
      _shell.systemState.onFocusChanged.listen((_) {
        _updateLanguageText();
        _updateCursorListener();
        _persistEditorContext();
        _logActiveEditor('Focus changed');
      }),
    );

    _subscriptions.add(
      _shell.systemState.onDiagnosticsChanged.listen((_) {
        _updateDiagnosticText();
        _shellOutputChannel?.appendLine(
          '[Diagnostics] ${_diagnosticText.value}',
        );
      }),
    );

    // Listen for notification history changes.
    final nm = _shell.notifications;
    if (nm is DefaultNotificationManager) {
      void onHistoryChanged() {
        _updateNotificationText(nm);
      }

      nm.history.addListener(onHistoryChanged);
      _notificationHistoryListener = onHistoryChanged;
    }
  }

  void _updateNotificationText(DefaultNotificationManager nm) {
    final count = nm.history.value.length;
    _notificationText.value = _messageCount(count);
  }

  void _updateLanguageText() {
    final active = _shell.systemState.activeEditor;
    if (active == null) {
      _languageText.value = _text('status.plainTextLanguageText.label');
      return;
    }

    final ext = active.uri.path.split('.').lastOrNull ?? '';
    _languageText.value = switch (ext.toLowerCase()) {
      'dart' => _text('status.dartLanguageText.label'),
      'md' => _text('status.markdownLanguageText.label'),
      'yaml' || 'yml' => _text('status.yamlLanguageText.label'),
      'json' => _text('status.jsonLanguageText.label'),
      _ => _text('status.plainTextLanguageText.label'),
    };
  }

  void _updateDiagnosticText() {
    final all = _shell.diagnostics.all;
    final errors = all.where((d) => d.severity == ForgeSeverity.error).length;
    final warnings = all
        .where((d) => d.severity == ForgeSeverity.warning)
        .length;
    _diagnosticText.value = _diagnostics(errors, warnings);
  }

  void _updateCursorListener() {
    if (_cursorPositionListener != null) {
      _cursorPositionListener!();
      _cursorPositionListener = null;
    }

    final editor = _shell.systemState.activeEditor;
    if (editor is ForgeTextEditor) {
      void listener() {
        final pos = editor.cursorPosition.value;
        _cursorText.value = _cursorPosition(pos.line + 1, pos.column + 1);
      }

      editor.cursorPosition.addListener(listener);
      _cursorPositionListener = () {
        editor.cursorPosition.removeListener(listener);
      };
      listener();
    } else {
      _cursorText.value = _cursorPosition(1, 1);
    }
  }

  void _persistEditorContext() {
    try {
      final store = _shell.storage.forModule(this);
      final active = _shell.systemState.activeEditor;
      if (active != null) {
        unawaited(store.set('lastActiveEditorUri', active.uri.toString()));
        unawaited(store.set('lastActivePanel', active.uri.toString()));
      }
      unawaited(
        store.set(
          'lastActiveMiddlePanel',
          _shell.systemState.activeMiddlePanelIndex,
        ),
      );
      unawaited(store.set('lastKnownLanguage', _languageText.value));
    } catch (_) {
      // Storage may be unavailable during teardown — ignore.
    }
  }

  // ── Provider registration (Row 8) ──

  void _registerProviders() {
    // Outline provider for Dart files.
    _outlineProvider = DartOutlineProvider();
    final outlineMgr = _shell.outline;
    if (outlineMgr is DefaultOutlineManager) {
      _outlineRegistration = outlineMgr.registerProvider(_outlineProvider!);
    }

    // File decoration provider for modified (dirty) files.
    _decorationProvider = ModifiedFileDecorationProvider(
      systemState: _shell.systemState,
    );
    final decoMgr = _shell.fileDecorations;
    if (decoMgr is DefaultFileDecorationManager) {
      _decorationRegistration = decoMgr.registerProvider(_decorationProvider!);
    }
    _moduleOutputChannel?.appendLine(
      '[Tom Forge] Providers registered: outline + file decorations',
    );
  }

  void _setupOutputChannels() {
    final output = _shell.output;
    _shellOutputChannel = output.create(_text('output.shellChannelText.label'));
    _moduleOutputChannel = output.create(
      _text('output.moduleChannelText.label'),
    );
    _editorChannels
      ..clear()
      ..addAll({
        'dart': output.create(_text('output.dartEditorChannelText.label')),
        'md': output.create(_text('output.markdownEditorChannelText.label')),
        'yaml': output.create(_text('output.yamlEditorChannelText.label')),
        'txt': output.create(_text('output.textEditorChannelText.label')),
      });

    _shellOutputChannel?.appendLine('[Forge Shell] Runtime initialized');
    _moduleOutputChannel?.appendLine('[Tom Forge] Module activated');
  }

  void _createDefaultTerminal() {
    final terminalChannel = _shell.output.create(
      _text('output.terminalLogChannelText.label'),
    );
    terminalChannel.appendLine('[Terminal] Session started');
    final shellPath = _defaultShellPath();
    _shell.terminals.create(
      name: _defaultShellName(shellPath),
      shellPath: shellPath,
      cwd: _shell.systemState.workspaceRootPath,
      outputChannel: terminalChannel,
    );
  }

  String _defaultShellPath() {
    if (Platform.isWindows) {
      return Platform.environment['COMSPEC'] ?? 'cmd.exe';
    }
    final envShell = Platform.environment['SHELL'];
    if (envShell != null && envShell.isNotEmpty) return envShell;
    return Platform.isMacOS ? '/bin/zsh' : '/bin/bash';
  }

  String _defaultShellName(String shellPath) {
    final segment = shellPath.split(Platform.isWindows ? r'\' : '/').last;
    return segment.isEmpty
        ? _text('terminals.defaultShellNameText.label')
        : segment;
  }

  void _logActiveEditor(String reason) {
    final active = _shell.systemState.activeEditor;
    if (active == null) {
      _shellOutputChannel?.appendLine(
        '[Forge Shell] $reason: no active editor',
      );
      return;
    }

    final ext = active.uri.path.split('.').last.toLowerCase();
    _shellOutputChannel?.appendLine(
      '[Forge Shell] $reason: ${active.uri.path}',
    );
    _editorChannels[ext]?.appendLine(
      '[Editor] Active file: ${active.uri.path}',
    );
  }

  // ── Module-scoped persistence (Row 10) ──

  void _restoreModuleState() {
    final store = _shell.storage.forModule(this);
    final activationCount = (store.get('activationCount') as int?) ?? 0;
    unawaited(store.set('activationCount', activationCount + 1));

    final lastLanguage = store.get<String>('lastKnownLanguage');
    if (lastLanguage != null && lastLanguage.isNotEmpty) {
      _languageText.value = lastLanguage;
    }

    final lastCursor = store.get<String>('lastCursorText');
    if (lastCursor != null && lastCursor.isNotEmpty) {
      _cursorText.value = lastCursor;
    }
  }

  void _saveModuleState() {
    try {
      final store = _shell.storage.forModule(this);
      final active = _shell.systemState.activeEditor;
      if (active != null) {
        unawaited(store.set('lastActiveEditorUri', active.uri.toString()));
        unawaited(store.set('lastActivePanel', active.uri.toString()));
      }
      unawaited(store.set('lastCursorText', _cursorText.value));
      unawaited(store.set('lastKnownLanguage', _languageText.value));
      unawaited(
        store.set(
          'lastActiveMiddlePanel',
          _shell.systemState.activeMiddlePanelIndex,
        ),
      );
    } catch (_) {
      // Storage may be unavailable during teardown — ignore.
    }
  }

  Future<void> _formatActiveDocument() async {
    final editor = _shell.systemState.activeEditor;
    if (editor is! ForgeTextEditor) {
      _shell.notifications.showWarning(
        _text('format.textEditorsOnlyMessage.text'),
      );
      return;
    }

    final current = editor.getContent();
    if (current == null) {
      _shell.notifications.showWarning(_text('format.noContentMessage.text'));
      return;
    }

    final formatted = _formatEditorContent(editor, current);
    if (formatted == current) {
      _shell.notifications.showInformation(
        _text('format.alreadyFormattedMessage.text'),
      );
      return;
    }

    final applied = _applyFormattedContent(editor, formatted);
    if (!applied) {
      _shell.notifications.showWarning(
        _text('format.unsupportedEditorMessage.text'),
      );
      return;
    }

    _shell.notifications.showInformation(
      _text('format.formattedMessage.text', {'title': editor.title.value}),
    );
  }

  String _formatEditorContent(ForgeEditor editor, String content) {
    if (editor is ForgeDartEditor) {
      try {
        return DartFormatter(
          languageVersion: DartFormatter.latestLanguageVersion,
        ).format(content);
      } catch (_) {
        // Fall through to whitespace formatting if Dart parsing fails.
      }
    }
    return _normalizeWhitespace(content);
  }

  bool _applyFormattedContent(ForgeEditor editor, String content) {
    if (editor is ForgeDartEditor) {
      editor.controller.applyEdit(content);
      return true;
    }
    if (editor is ForgeMdEditor) {
      editor.controller.applyEdit(content);
      return true;
    }
    if (editor is ForgePlainTextEditor) {
      editor.session
        ..endGesture()
        ..edit(content, _text('format.undoText.label'))
        ..endGesture();
      return true;
    }
    if (editor is ForgeYamlEditor) {
      editor.controller.setYaml(content);
      return true;
    }
    return false;
  }

  String _normalizeWhitespace(String content) {
    final normalized = content.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
    final lines = const LineSplitter()
        .convert(normalized)
        .map((line) => line.replaceFirst(RegExp(r'\s+\n?$'), ''))
        .toList(growable: false);
    var result = lines.join('\n');
    if (normalized.endsWith('\n') && !result.endsWith('\n')) {
      result = '$result\n';
    }
    return result;
  }
}
