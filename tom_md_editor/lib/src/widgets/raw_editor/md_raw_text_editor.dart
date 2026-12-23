import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart'
    show TomAuthState, TomTexts;
import 'package:tom_editors_shared/tom_editors_shared.dart';

import '../../constants/md_constants.dart';
import '../../controller/md_editor_controller.dart';
import '../../debug/md_editor_debug.dart';
import '../../models/md_section.dart';
import '../../plugins/md_content_plugin.dart';
import '../../settings/md_editor_settings.dart';
import '../../text/md_editor_texts.dart';
import '../../theme/md_editor_theme.dart';
import 'md_syntax_highlight_controller.dart';

/// Raw text editor panel for editing markdown source.
///
/// Provides line numbers, syntax highlighting, headline marker detection
/// warnings, and live preview updates.
class MdRawTextEditor extends StatefulWidget {
  const MdRawTextEditor({
    super.key,
    required this.controller,
    required this.theme,
    required this.settings,
    this.rawPosition = RawEditorPosition.below,
    this.onTogglePosition,
    this.onShowFullDocument,
    this.pluginRegistry,
    this.integration,
    this.readOnlyTooltip,
  });

  final MdEditorController controller;
  final MdEditorTheme theme;
  final MdEditorSettings settings;
  final RawEditorPosition rawPosition;
  final VoidCallback? onTogglePosition;
  final VoidCallback? onShowFullDocument;

  /// Plugin registry for the insert context menu. If null, no context menu.
  final MdPluginRegistry? pluginRegistry;

  /// Optional Forge editor integration for context menu actions.
  ///
  /// When provided, actions with [ForgeAction.showInContextMenu] are
  /// appended to the text field context menu.
  final ForgeEditorIntegration? integration;

  /// The tooltip of the header's undo and redo buttons while the editor is
  /// read-only: they are then shown greyed out with it instead of hidden.
  final String? readOnlyTooltip;

  @override
  State<MdRawTextEditor> createState() => _MdRawTextEditorState();
}

class _MdRawTextEditorState extends State<MdRawTextEditor> {
  /// Standard markdown indentation for nested lists (2 spaces).
  static const _indent = '  ';

  late MdSyntaxHighlightController _textController;
  late final FocusNode _focusNode;
  final ScrollController _scrollController = ScrollController();
  Timer? _debounce;
  bool _isUpdating = false;
  bool _headlineWarningDismissed = false;
  bool _isSyncingCursor = false;

  /// When true the raw editor shows the section's heading line (including
  /// HTML comment metadata) instead of the body text.
  bool _editingHeadline = false;

  /// Track the selected section to reset [_editingHeadline] on change.
  MdSection? _lastSelectedSection;

  /// The editor's words and grades ([MdEditorTexts]).
  late TomTexts _texts;

  @override
  void initState() {
    super.initState();
    _focusNode = FocusNode(onKeyEvent: _handleKeyEvent);
    final basic = widget.theme.basic;
    _textController = MdSyntaxHighlightController(
      text: _getEditableText(),
      headingColor: basic.accent,
      boldColor: basic.text,
      italicColor: basic.textSecondary,
      codeColor: basic.success,
      linkColor: basic.linkColor,
      listMarkerColor: basic.textMuted,
      defaultColor: basic.text,
      fontFamily: basic.monoFontFamily,
      fontSize: basic.baseFontSize,
      lineHeight: basic.lineHeight,
    );
    _textController.addListener(_onCursorChanged);
    widget.controller.addListener(_onControllerChanged);
    _registerLineEditingActions();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _texts = MdEditorTexts.of(context);
  }

  @override
  void didUpdateWidget(MdRawTextEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      _releasePending(oldWidget.controller);
      oldWidget.controller.removeListener(_onControllerChanged);
      widget.controller.addListener(_onControllerChanged);
      _syncText();
    }
    // Recreate syntax controller when the theme changes so that
    // highlight colors match the new dark/light palette.
    if (oldWidget.theme != widget.theme) {
      _rebuildSyntaxController();
    }
  }

  void _rebuildSyntaxController() {
    final basic = widget.theme.basic;
    final oldSelection = _textController.selection;
    final oldText = _textController.text;
    _textController.removeListener(_onCursorChanged);
    _textController.dispose();
    _textController = MdSyntaxHighlightController(
      text: oldText,
      headingColor: basic.accent,
      boldColor: basic.text,
      italicColor: basic.textSecondary,
      codeColor: basic.success,
      linkColor: basic.linkColor,
      listMarkerColor: basic.textMuted,
      defaultColor: basic.text,
      fontFamily: basic.monoFontFamily,
      fontSize: basic.baseFontSize,
      lineHeight: basic.lineHeight,
    );
    // Restore cursor position.
    if (oldSelection.isValid && oldSelection.end <= oldText.length) {
      _textController.selection = oldSelection;
    }
    _textController.addListener(_onCursorChanged);
  }

  @override
  void dispose() {
    _releasePending(widget.controller);
    widget.controller.removeListener(_onControllerChanged);
    _textController.removeListener(_onCursorChanged);
    _textController.dispose();
    _focusNode.dispose();
    _scrollController.dispose();
    _debounce?.cancel();
    super.dispose();
  }

  // ── Tab / Shift-Tab indentation handling ──

  KeyEventResult _handleKeyEvent(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    if (event.logicalKey != LogicalKeyboardKey.tab) {
      return KeyEventResult.ignored;
    }
    if (widget.settings.readOnly) return KeyEventResult.ignored;

    final isShift = HardwareKeyboard.instance.isShiftPressed;
    if (isShift) {
      _handleUnindent();
    } else {
      _handleIndent();
    }
    return KeyEventResult.handled;
  }

  void _handleIndent() {
    final selection = _textController.selection;
    final text = _textController.text;
    if (!selection.isValid) return;

    if (selection.isCollapsed) {
      // No selection — insert indent at cursor.
      final offset = selection.baseOffset;
      final newText =
          text.substring(0, offset) + _indent + text.substring(offset);
      _textController.value = TextEditingValue(
        text: newText,
        selection: TextSelection.collapsed(offset: offset + _indent.length),
      );
    } else {
      // Selection — indent every selected line.
      final start = selection.start;
      final end = selection.end;
      final lineStart = start > 0 ? text.lastIndexOf('\n', start - 1) : -1;
      final effectiveStart = lineStart == -1 ? 0 : lineStart + 1;

      final before = text.substring(0, effectiveStart);
      final selectedBlock = text.substring(effectiveStart, end);
      final after = text.substring(end);
      final lines = selectedBlock.split('\n');
      final indented = lines.map((l) => '$_indent$l').join('\n');
      final added = lines.length * _indent.length;

      _textController.value = TextEditingValue(
        text: '$before$indented$after',
        selection: TextSelection(
          baseOffset: start + _indent.length,
          extentOffset: end + added,
        ),
      );
    }
    _onTextChanged(_textController.text);
  }

  void _handleUnindent() {
    final selection = _textController.selection;
    final text = _textController.text;
    if (!selection.isValid) return;

    if (selection.isCollapsed) {
      // No selection — remove leading spaces from current line.
      final offset = selection.baseOffset;
      final lineStart = offset > 0 ? text.lastIndexOf('\n', offset - 1) : -1;
      final effectiveStart = lineStart == -1 ? 0 : lineStart + 1;

      int remove = 0;
      for (
        var i = 0;
        i < _indent.length && effectiveStart + i < text.length;
        i++
      ) {
        if (text[effectiveStart + i] == ' ') {
          remove++;
        } else {
          break;
        }
      }
      if (remove > 0) {
        final newText =
            text.substring(0, effectiveStart) +
            text.substring(effectiveStart + remove);
        _textController.value = TextEditingValue(
          text: newText,
          selection: TextSelection.collapsed(
            offset: (offset - remove).clamp(effectiveStart, newText.length),
          ),
        );
        _onTextChanged(_textController.text);
      }
    } else {
      // Selection — unindent every selected line.
      final start = selection.start;
      final end = selection.end;
      final lineStart = start > 0 ? text.lastIndexOf('\n', start - 1) : -1;
      final effectiveStart = lineStart == -1 ? 0 : lineStart + 1;

      final before = text.substring(0, effectiveStart);
      final selectedBlock = text.substring(effectiveStart, end);
      final after = text.substring(end);
      final lines = selectedBlock.split('\n');
      int totalRemoved = 0;
      int firstRemoved = 0;
      final unindented = <String>[];

      for (var i = 0; i < lines.length; i++) {
        final line = lines[i];
        int remove = 0;
        for (var j = 0; j < _indent.length && j < line.length; j++) {
          if (line[j] == ' ') {
            remove++;
          } else {
            break;
          }
        }
        unindented.add(line.substring(remove));
        totalRemoved += remove;
        if (i == 0) firstRemoved = remove;
      }

      final newText = '$before${unindented.join('\n')}$after';
      _textController.value = TextEditingValue(
        text: newText,
        selection: TextSelection(
          baseOffset: (start - firstRemoved).clamp(
            effectiveStart,
            newText.length,
          ),
          extentOffset: (end - totalRemoved).clamp(0, newText.length),
        ),
      );
      _onTextChanged(_textController.text);
    }
  }

  /// Called when the text controller's cursor position changes.
  void _onCursorChanged() {
    if (_isSyncingCursor || _isUpdating) return;
    // Typing (whatever delivered it — a key, an input method, a platform
    // paste) changes the field's text away from the controller's: it is
    // handed over after the debounce, and the caret that moved with it goes
    // along with the text.
    if (_textController.text != _getEditableText()) {
      _onTextChanged(_textController.text);
      return;
    }
    if (_hasPendingTyping) return;
    final selection = _textController.selection;
    if (!selection.isValid) return;

    // Convert the local cursor offset to a global markdown offset.
    final selected = widget.controller.selectedSection;
    int sectionStart = 0;
    if (selected != null) {
      // The raw editor is showing a single section's text.
      // Find that section's position in the full markdown.
      sectionStart = _findSectionTextStart(selected);
    }
    final globalOffset = sectionStart + selection.baseOffset;
    widget.controller.setCursorOffset(globalOffset, notify: false);

    // Update the selection notifier so forge shell adapters track the
    // current text selection (needed for cut/copy enablement).
    if (selection.isCollapsed) {
      widget.controller.selectionNotifier.value = null;
    } else {
      widget.controller.selectionNotifier.value = (
        start: sectionStart + selection.start,
        end: sectionStart + selection.end,
      );
    }
  }

  /// Find the character offset where [section]'s text starts in the full
  /// markdown.
  int _findSectionTextStart(MdSection section) {
    final markdown = widget.controller.markdown;
    final headingPrefix = '${'#' * section.level} ${section.headline}';
    final headingIdx = markdown.indexOf(headingPrefix);
    if (headingIdx < 0) return 0;
    // The text begins after the heading line.
    final afterHeading = markdown.indexOf('\n', headingIdx);
    return afterHeading >= 0 ? afterHeading + 1 : headingIdx;
  }

  void _onControllerChanged() {
    // Typing not handed over yet goes first, so syncing never overwrites it.
    if (!_isUpdating && _hasPendingTyping) _flushPendingTyping();
    if (!_isUpdating) {
      // Reset headline editing mode when a truly different section is
      // selected.  After _rebuildMarkdown() the controller creates new
      // MdSection objects, so compare by headline + level instead of
      // identity to avoid resetting on every notification.
      final current = widget.controller.selectedSection;
      final sectionChanged = !_isSameSection(current, _lastSelectedSection);
      if (sectionChanged) {
        _editingHeadline = false;
      }
      _lastSelectedSection = current;
      _syncText(resetCursor: sectionChanged);
      if (sectionChanged) {
        // Flutter's EditableText schedules _showCaretOnScreen as a
        // post-frame callback whenever the selection or text changes.
        // That callback reads the current caret rect after layout and
        // calls ensureVisible → animateTo, overriding any jumpTo we
        // do synchronously here.  Schedule our own post-frame reset
        // so it runs AFTER Flutter's internal caret scrolling by
        // nesting a second post-frame callback.
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted) return;
            if (_scrollController.hasClients) {
              _scrollController.jumpTo(0);
            }
          });
        });
      } else {
        _syncCursorFromController();
      }
    }
  }

  /// Compare two sections by content rather than identity.
  static bool _isSameSection(MdSection? a, MdSection? b) {
    if (identical(a, b)) return true;
    if (a == null || b == null) return false;
    return a.headline == b.headline && a.level == b.level;
  }

  /// Sync the raw editor cursor to match the controller's cursorOffset.
  void _syncCursorFromController() {
    // Only sync if this widget doesn't have focus (to avoid fighting
    // with the user's cursor).
    if (_focusNode.hasFocus) return;

    final globalOffset = widget.controller.cursorOffset;
    final selected = widget.controller.selectedSection;
    int localOffset;
    if (selected != null) {
      final sectionStart = _findSectionTextStart(selected);
      localOffset = globalOffset - sectionStart;
    } else {
      localOffset = globalOffset;
    }
    final text = _textController.text;
    localOffset = localOffset.clamp(0, text.length);

    if (_textController.selection.baseOffset != localOffset ||
        _textController.selection.extentOffset != localOffset) {
      _isSyncingCursor = true;
      _textController.selection = TextSelection.collapsed(offset: localOffset);
      _isSyncingCursor = false;
      // Scroll to make cursor visible.
      _scrollToCursorOffset(localOffset);
    }
  }

  /// Scroll the raw editor to make the given local offset visible.
  void _scrollToCursorOffset(int localOffset) {
    if (!_scrollController.hasClients) return;
    final text = _textController.text;
    if (text.isEmpty) return;
    // Estimate position as fraction of text.
    final fraction = localOffset / text.length;
    final maxScroll = _scrollController.position.maxScrollExtent;
    final target = (fraction * maxScroll).clamp(0.0, maxScroll);
    _scrollController.animateTo(
      target,
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeInOut,
    );
  }

  void _syncText({bool resetCursor = false}) {
    final newText = _getEditableText();
    if (_textController.text != newText) {
      // Suppress the debounced _applyChanges that would otherwise fire
      // from the TextField.onChanged callback.  Programmatic text updates
      // should not trigger a round-trip through updateSectionText.
      _isUpdating = true;
      _textController.text = newText;
      // Cancel the debounce AFTER setting text — the setter synchronously
      // fires TextField.onChanged which creates a new debounce timer.
      _debounce?.cancel();
      if (resetCursor) {
        // On section change, place cursor at the start so Flutter's
        // internal _showCaretOnScreen scrolls to the top, not the end.
        _textController.selection = const TextSelection.collapsed(offset: 0);
      } else {
        // Text changed externally (undo, redo, etc.) — position cursor
        // from the controller's offset rather than restoring the stale
        // pre-change selection.
        final globalOffset = widget.controller.cursorOffset;
        final selected = widget.controller.selectedSection;
        int localOffset;
        if (selected != null) {
          final sectionStart = _findSectionTextStart(selected);
          localOffset = globalOffset - sectionStart;
        } else {
          localOffset = globalOffset;
        }
        localOffset = localOffset.clamp(0, newText.length);
        _textController.selection = TextSelection.collapsed(
          offset: localOffset,
        );
      }
      _isUpdating = false;
    }
  }

  String _getEditableText() {
    // If a section is selected, show only that section's text.
    final selected = widget.controller.selectedSection;
    if (selected != null) {
      if (_editingHeadline) {
        return _getRawHeadingLine(selected);
      }
      return selected.text;
    }
    return widget.controller.markdown;
  }

  /// Extract the original heading line from the source markdown using
  /// the section's [sourceLineStart].  Falls back to the reconstructed
  /// heading when line info is unavailable.
  String _getRawHeadingLine(MdSection section) {
    final lineStart = section.sourceLineStart;
    if (lineStart != null) {
      final lines = widget.controller.markdown.split('\n');
      if (lineStart < lines.length) {
        return lines[lineStart];
      }
    }
    return section.toHeadlineMarkdown();
  }

  // ── Line editing actions ──────────────────────────────────────────────

  /// Register standard line-editing actions with the integration so that
  /// shortcut-driven dispatch operates on the raw editor's own controller.
  void _registerLineEditingActions() {
    final integration = widget.integration;
    if (integration == null) return;

    bool isEditable() => !widget.settings.readOnly;
    bool hasNonCollapsedSelection() =>
        _textController.selection.isValid &&
        !_textController.selection.isCollapsed;

    // ── Clipboard actions ──

    integration.registerAction(
      StandardEditingActions.cutActionId,
      _doCut,
      isEnabled: () => isEditable() && hasNonCollapsedSelection(),
    );
    integration.registerAction(
      StandardEditingActions.copyActionId,
      _doCopy,
      isEnabled: hasNonCollapsedSelection,
    );
    integration.registerAction(
      StandardEditingActions.pasteActionId,
      _doPaste,
      isEnabled: isEditable,
    );
    integration.registerAction(
      StandardEditingActions.selectAllActionId,
      _doSelectAll,
      isEnabled: () => _textController.text.isNotEmpty,
    );

    // ── Line editing actions ──

    integration.registerAction(
      StandardEditingActions.deleteLineActionId,
      _doDeleteLine,
      isEnabled: isEditable,
    );
    integration.registerAction(
      StandardEditingActions.duplicateLineActionId,
      _doDuplicateLine,
      isEnabled: isEditable,
    );
    integration.registerAction(
      StandardEditingActions.moveLineUpActionId,
      _doMoveLineUp,
      isEnabled: isEditable,
    );
    integration.registerAction(
      StandardEditingActions.moveLineDownActionId,
      _doMoveLineDown,
      isEnabled: isEditable,
    );
    integration.registerAction(
      StandardEditingActions.toggleCommentActionId,
      _doToggleComment,
      isEnabled: isEditable,
    );
  }

  // ── Clipboard action handlers ──

  void _doCut() {
    final sel = _textController.selection;
    if (!sel.isValid || sel.isCollapsed) return;
    final text = _textController.text;
    final selected = text.substring(sel.start, sel.end);
    Clipboard.setData(ClipboardData(text: selected));
    final newText = text.substring(0, sel.start) + text.substring(sel.end);
    _textController.text = newText;
    _textController.selection = TextSelection.collapsed(offset: sel.start);
    _onTextChanged(newText);
  }

  void _doCopy() {
    final sel = _textController.selection;
    if (!sel.isValid || sel.isCollapsed) return;
    final selected = _textController.text.substring(sel.start, sel.end);
    Clipboard.setData(ClipboardData(text: selected));
  }

  void _doPaste() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    if (data?.text == null) return;
    final sel = _textController.selection;
    if (!sel.isValid) return;
    final text = _textController.text;
    final newText =
        text.substring(0, sel.start) + data!.text! + text.substring(sel.end);
    _textController.text = newText;
    final newOffset = sel.start + data.text!.length;
    _textController.selection = TextSelection.collapsed(offset: newOffset);
    _onTextChanged(newText);
  }

  void _doSelectAll() {
    _textController.selection = TextSelection(
      baseOffset: 0,
      extentOffset: _textController.text.length,
    );
  }

  // ── Line editing action handlers ──

  ({int start, int end}) _getLineRange(String text, int offset) {
    final clamped = offset.clamp(0, text.length);
    int start = clamped;
    while (start > 0 && text[start - 1] != '\n') {
      start--;
    }
    int end = clamped;
    while (end < text.length && text[end] != '\n') {
      end++;
    }
    return (start: start, end: end);
  }

  void _doDeleteLine() {
    final text = _textController.text;
    final cursor = _textController.selection.baseOffset;
    if (cursor < 0 || cursor > text.length) return;

    final lineRange = _getLineRange(text, cursor);
    int deleteStart = lineRange.start;
    int deleteEnd = lineRange.end;
    if (deleteEnd < text.length && text[deleteEnd] == '\n') {
      deleteEnd++;
    } else if (deleteStart > 0 && text[deleteStart - 1] == '\n') {
      deleteStart--;
    }

    final newText = text.substring(0, deleteStart) + text.substring(deleteEnd);
    _textController.text = newText;
    _textController.selection = TextSelection.collapsed(
      offset: deleteStart.clamp(0, newText.length),
    );
    _onTextChanged(newText);
  }

  void _doDuplicateLine() {
    final text = _textController.text;
    final cursor = _textController.selection.baseOffset;
    if (cursor < 0 || cursor > text.length) return;

    final lineRange = _getLineRange(text, cursor);
    final line = text.substring(lineRange.start, lineRange.end);
    final columnOffset = cursor - lineRange.start;

    final newText =
        '${text.substring(0, lineRange.end)}\n$line${text.substring(lineRange.end)}';
    _textController.text = newText;
    _textController.selection = TextSelection.collapsed(
      offset: (lineRange.end + 1 + columnOffset).clamp(0, newText.length),
    );
    _onTextChanged(newText);
  }

  void _doMoveLineUp() {
    final text = _textController.text;
    final cursor = _textController.selection.baseOffset;
    if (cursor < 0 || cursor > text.length) return;

    final currentRange = _getLineRange(text, cursor);
    if (currentRange.start == 0) return;

    final prevRange = _getLineRange(text, currentRange.start - 1);
    final currentLine = text.substring(currentRange.start, currentRange.end);
    final prevLine = text.substring(prevRange.start, prevRange.end);
    final columnOffset = cursor - currentRange.start;

    final newText =
        '${text.substring(0, prevRange.start)}$currentLine\n$prevLine${text.substring(currentRange.end)}';
    _textController.text = newText;
    _textController.selection = TextSelection.collapsed(
      offset: (prevRange.start + columnOffset).clamp(0, newText.length),
    );
    _onTextChanged(newText);
  }

  void _doMoveLineDown() {
    final text = _textController.text;
    final cursor = _textController.selection.baseOffset;
    if (cursor < 0 || cursor > text.length) return;

    final currentRange = _getLineRange(text, cursor);
    if (currentRange.end >= text.length) return;

    final nextRange = _getLineRange(text, currentRange.end + 1);
    final currentLine = text.substring(currentRange.start, currentRange.end);
    final nextLine = text.substring(nextRange.start, nextRange.end);
    final columnOffset = cursor - currentRange.start;

    final newText =
        '${text.substring(0, currentRange.start)}$nextLine\n$currentLine${text.substring(nextRange.end)}';
    _textController.text = newText;
    _textController.selection = TextSelection.collapsed(
      offset: (currentRange.start + nextLine.length + 1 + columnOffset).clamp(
        0,
        newText.length,
      ),
    );
    _onTextChanged(newText);
  }

  void _doToggleComment() {
    final text = _textController.text;
    final cursor = _textController.selection.baseOffset;
    if (cursor < 0 || cursor > text.length) return;

    // Use HTML comment style for markdown
    const prefix = '<!-- ';
    const suffix = ' -->';
    final lineRange = _getLineRange(text, cursor);
    final line = text.substring(lineRange.start, lineRange.end);
    final trimmed = line.trimLeft();
    final indent = line.length - trimmed.length;

    String newLine;
    if (trimmed.startsWith(prefix) && trimmed.endsWith(suffix)) {
      // Remove comment
      newLine =
          line.substring(0, indent) +
          trimmed.substring(prefix.length, trimmed.length - suffix.length);
    } else {
      // Add comment
      newLine = '${line.substring(0, indent)}$prefix$trimmed$suffix';
    }

    final newText =
        text.substring(0, lineRange.start) +
        newLine +
        text.substring(lineRange.end);
    final cursorDelta = newLine.length - line.length;

    _textController.text = newText;
    _textController.selection = TextSelection.collapsed(
      offset: (cursor + cursorDelta).clamp(0, newText.length),
    );
    _onTextChanged(newText);
  }

  /// Typing is handed to the controller after a pause of
  /// `livePreviewDebounceMs` (the preview re-renders once per pause, not per
  /// key). Meanwhile the controller can ask for it
  /// ([MdEditorController.pendingEditFlusher]):
  /// before an undo, a redo, a save, a section switch.
  void _onTextChanged(String value) {
    try {
      _debounce?.cancel();
      final ms = widget.settings.livePreviewDebounceMs;
      _debounce = Timer(Duration(milliseconds: ms), _flushPendingTyping);
      widget.controller
        ..pendingEditFlusher = _flushPendingTyping
        ..hasPendingEdit = () => _hasPendingTyping;
    } catch (e, st) {
      MdEditorDebug.logger.error('Error in text change handler', e, st);
    }
  }

  bool get _hasPendingTyping => _debounce?.isActive ?? false;

  /// Hands the typing not handed over yet to the controller, now.
  void _flushPendingTyping() {
    _debounce?.cancel();
    _debounce = null;
    _releasePending(widget.controller);
    if (!mounted) return;
    _applyChanges(_textController.text);
  }

  /// Stops offering this editor's pending typing to [controller].
  void _releasePending(MdEditorController controller) {
    if (controller.pendingEditFlusher == _flushPendingTyping) {
      controller
        ..pendingEditFlusher = null
        ..hasPendingEdit = null;
    }
  }

  /// The view's cursor, in the whole markdown.
  int _globalCursor(MdSection? section) {
    final local = _textController.selection.baseOffset;
    if (local < 0) return widget.controller.cursorOffset;
    return section == null ? local : _findSectionTextStart(section) + local;
  }

  void _applyChanges(String value) {
    try {
      _isUpdating = true;
      final selected = widget.controller.selectedSection;
      if (selected != null) {
        if (_editingHeadline) {
          _applyHeadlineChanges(selected, value);
        } else {
          // An event handler may make this asynchronous: the guard holds
          // until it completes, so its notification does not reset the
          // field the user is still typing in.
          final done = widget.controller.updateSectionText(
            selected,
            value,
            cursor: _globalCursor(selected),
            typing: true,
          );
          done.whenComplete(() => _isUpdating = false);
          return;
        }
      } else {
        widget.controller.edit(value, cursor: _globalCursor(null));
      }
      _isUpdating = false;
    } catch (e, st) {
      _isUpdating = false;
      MdEditorDebug.logger.error('Error applying changes', e, st);
    }
  }

  /// Replace the heading line in the source markdown with the edited text.
  void _applyHeadlineChanges(MdSection section, String editedLine) {
    final lineStart = section.sourceLineStart;
    if (lineStart == null) return;
    final md = widget.controller.markdown;
    final lines = md.split('\n');
    if (lineStart >= lines.length) return;
    lines[lineStart] = editedLine;
    widget.controller.edit(lines.join('\n'));
  }

  @override
  Widget build(BuildContext context) {
    final basic = widget.theme.basic;
    final selected = widget.controller.selectedSection;

    return Container(
      color: basic.surface,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Title bar
          _buildTitleBar(basic, selected),
          // Headline marker warning
          if (_hasHeadlineMarker && !_headlineWarningDismissed)
            _buildHeadlineWarning(basic),
          // Editor area
          Expanded(child: _buildEditor(basic)),
        ],
      ),
    );
  }

  /// Whether the current section text contains headline markers.
  bool get _hasHeadlineMarker {
    final selected = widget.controller.selectedSection;
    if (selected == null) return false;
    return MdConstants.headlineMarkerPattern.hasMatch(selected.text);
  }

  /// What the schema shows for the selected section in the title bar (a
  /// character counter, [MdSchemaSupport.buildRawEditorStatus]).
  Widget _buildCharCounter(MdSection section) {
    final schema = widget.controller.schemaSupport;
    if (schema == null) return const SizedBox.shrink();
    return schema.buildRawEditorStatus(
          context,
          widget.controller,
          section,
          widget.theme,
          widget.settings,
        ) ??
        const SizedBox.shrink();
  }

  Widget _buildTitleBar(MdBasicTheme basic, MdSection? selected) {
    final texts = _texts;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: basic.surfaceVariant,
        border: Border(bottom: BorderSide(color: basic.border, width: 0.5)),
      ),
      child: Row(
        children: [
          Icon(Icons.code, size: 14, color: basic.textSecondary),
          const SizedBox(width: 8),
          Expanded(
            child: selected != null
                ? GestureDetector(
                    onTap: () {
                      setState(() {
                        _editingHeadline = !_editingHeadline;
                        _syncText();
                      });
                    },
                    child: Tooltip(
                      message: _editingHeadline
                          ? texts.text('raw.editSectionTextTooltip.tooltip')
                          : texts.text('raw.editHeadingTooltip.tooltip'),
                      child: Text(
                        _editingHeadline
                            ? texts.text(
                                'raw.headingText.label',
                                params: {'headline': selected.headline},
                              )
                            : texts.text(
                                'raw.editingText.label',
                                params: {'headline': selected.headline},
                              ),
                        style: TextStyle(
                          color: _editingHeadline
                              ? basic.accent
                              : basic.textSecondary,
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          decoration: TextDecoration.underline,
                          decorationStyle: TextDecorationStyle.dotted,
                          decorationColor: basic.textMuted,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  )
                : Text(
                    texts.text('raw.titleText.label'),
                    style: TextStyle(
                      color: basic.textSecondary,
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
          ),
          if (selected != null) _buildCharCounter(selected),
          if (selected != null)
            ..._headerButton(
              basic,
              texts.auth('raw.showFullDocumentIconButton'),
              Icons.fullscreen_exit,
              texts.text('raw.showFullDocumentIconButton.tooltip'),
              () => widget.controller.selectSection(null),
              gap: false,
            ),
          if (selected == null && widget.onShowFullDocument != null)
            ..._headerButton(
              basic,
              texts.auth('raw.fullDocumentIconButton'),
              Icons.article_outlined,
              texts.text('raw.fullDocumentIconButton.tooltip'),
              widget.onShowFullDocument!,
              gap: false,
            ),
          if (widget.onTogglePosition != null)
            if (widget.rawPosition == RawEditorPosition.below)
              ..._headerButton(
                basic,
                texts.auth('raw.moveRightIconButton'),
                Icons.vertical_split,
                texts.text('raw.moveRightIconButton.tooltip'),
                widget.onTogglePosition!,
              )
            else
              ..._headerButton(
                basic,
                texts.auth('raw.moveBottomIconButton'),
                Icons.horizontal_split,
                texts.text('raw.moveBottomIconButton.tooltip'),
                widget.onTogglePosition!,
              ),
          if (widget.controller.canUndo)
            ..._historyButton(
              basic,
              texts.auth('raw.undoIconButton'),
              Icons.undo,
              texts.text('raw.undoIconButton.tooltip'),
              widget.controller.undo,
            ),
          if (widget.controller.canRedo)
            ..._historyButton(
              basic,
              texts.auth('raw.redoIconButton'),
              Icons.redo,
              texts.text('raw.redoIconButton.tooltip'),
              widget.controller.redo,
            ),
        ],
      ),
    );
  }

  /// A button of the header, graded [grade]: hidden when its grade hides
  /// it, greyed out with the not-permitted tooltip when it may not be used.
  List<Widget> _headerButton(
    MdBasicTheme basic,
    TomAuthState grade,
    IconData icon,
    String tooltip,
    VoidCallback onTap, {
    bool gap = true,
  }) {
    if (!grade.isVisible) return const [];
    final usable = grade.isInteractive;
    return [
      if (gap) const SizedBox(width: 8),
      InkWell(
        onTap: usable ? onTap : null,
        child: Tooltip(
          message: usable ? tooltip : _texts.notPermitted,
          child: Icon(
            icon,
            size: 16,
            color: usable
                ? basic.textMuted
                : basic.textMuted.withValues(alpha: 0.5),
          ),
        ),
      ),
    ];
  }

  /// The header's undo or redo button: while the editor is read-only it is
  /// hidden, or, with a [MdRawTextEditor.readOnlyTooltip], shown greyed out
  /// with that tooltip; its [grade] hides it or greys it out with the
  /// not-permitted tooltip.
  List<Widget> _historyButton(
    MdBasicTheme basic,
    TomAuthState grade,
    IconData icon,
    String tooltip,
    VoidCallback onTap,
  ) {
    if (!grade.isVisible) return const [];
    final readOnly = widget.settings.readOnly;
    if (readOnly && widget.readOnlyTooltip == null) return const [];
    final usable = grade.usable(readOnly: readOnly);
    return [
      const SizedBox(width: 8),
      InkWell(
        onTap: usable ? onTap : null,
        child: Tooltip(
          message: readOnly
              ? widget.readOnlyTooltip!
              : usable
              ? tooltip
              : _texts.notPermitted,
          child: Icon(
            icon,
            size: 16,
            color: usable
                ? basic.textMuted
                : basic.textMuted.withValues(alpha: 0.5),
          ),
        ),
      ),
    ];
  }

  Widget _buildEditor(MdBasicTheme basic) {
    try {
      return Scrollbar(
        controller: _scrollController,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Line numbers
            if (widget.settings.showLineNumbers) _buildLineNumbers(basic),
            // Text field with syntax highlighting
            Expanded(
              child: SingleChildScrollView(
                controller: _scrollController,
                // The controller keeps the history; Flutter's own text
                // undo is off.
                child: ForgeEditorOwnsUndo(
                  child: TextField(
                    controller: _textController,
                    focusNode: _focusNode,
                    readOnly: widget.settings.readOnly,
                    maxLines: null,
                    minLines: 10,
                    contextMenuBuilder: _contextMenuBuilder,
                    decoration: InputDecoration(
                      border: InputBorder.none,
                      contentPadding: EdgeInsets.all(basic.blockPadding),
                    ),
                    style: TextStyle(
                      fontFamily: basic.monoFontFamily,
                      fontSize: basic.baseFontSize,
                      color: basic.text,
                      height: basic.lineHeight,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    } catch (e, st) {
      MdEditorDebug.logger.error('Error building editor', e, st);
      return Center(
        child: Text(
          _texts.text('raw.editorErrorMessage.text'),
          style: TextStyle(color: basic.error),
        ),
      );
    }
  }

  /// Build the context menu for the text field, appending insert actions
  /// from registered plugins, section operations, and integration context
  /// menu actions to the default edit actions.
  Widget _contextMenuBuilder(
    BuildContext context,
    EditableTextState editableTextState,
  ) {
    final registry = widget.pluginRegistry;
    final defaultItems = editableTextState.contextMenuButtonItems;

    if (widget.settings.readOnly) {
      return AdaptiveTextSelectionToolbar.buttonItems(
        anchors: editableTextState.contextMenuAnchors,
        buttonItems: defaultItems,
      );
    }

    final basic = widget.theme.basic;
    final texts = _texts;
    final extraItems = <ContextMenuButtonItem>[];

    // Plugin insert items.
    final insertGrade = texts.auth('raw.insertContentMenuItem');
    if (registry != null && insertGrade.isVisible) {
      for (final plugin in registry.insertable) {
        extraItems.add(
          ContextMenuButtonItem(
            label: texts.text(
              'raw.insertContentMenuItem.label',
              params: {
                'name': plugin.displayName(
                  MdEditorTexts.forPackage(context, plugin.textPackage),
                ),
              },
            ),
            onPressed: insertGrade.isInteractive
                ? () {
                    ContextMenuController.removeAny();
                    if (plugin.id == 'code') {
                      _showLanguagePicker(Offset.zero, basic);
                    } else {
                      _insertContent(plugin.insertTemplate);
                    }
                  }
                : null,
          ),
        );
      }
    }

    // Integration context menu actions.
    final integration = widget.integration;
    if (integration != null) {
      final contextActions = integration.supportedActions
          .where((a) => a.showInContextMenu)
          .toList();
      if (contextActions.isNotEmpty) {
        for (final action in contextActions) {
          extraItems.add(
            ContextMenuButtonItem(
              label: action.label,
              onPressed: action.isEnabled()
                  ? () {
                      ContextMenuController.removeAny();
                      integration.executeAction(action.id);
                    }
                  : null,
            ),
          );
        }
      }
    }

    // Section insertion items.
    final selected = widget.controller.selectedSection;
    if (selected != null) {
      void insertItem(
        TomAuthState grade,
        String label,
        _SectionInsertMode mode,
      ) {
        if (!grade.isVisible) return;
        extraItems.add(
          ContextMenuButtonItem(
            label: label,
            onPressed: grade.isInteractive
                ? () {
                    ContextMenuController.removeAny();
                    _showSectionInsertDialog(mode: mode, section: selected);
                  }
                : null,
          ),
        );
      }

      insertItem(
        texts.auth('raw.insertSectionHereMenuItem'),
        texts.text('raw.insertSectionHereMenuItem.label'),
        _SectionInsertMode.sameHere,
      );
      insertItem(
        texts.auth('raw.insertSectionBelowMenuItem'),
        texts.text('raw.insertSectionBelowMenuItem.label'),
        _SectionInsertMode.sameBelow,
      );
      insertItem(
        texts.auth('raw.insertSubsectionHereMenuItem'),
        texts.text('raw.insertSubsectionHereMenuItem.label'),
        _SectionInsertMode.subHere,
      );
      insertItem(
        texts.auth('raw.insertSubsectionBelowMenuItem'),
        texts.text('raw.insertSubsectionBelowMenuItem.label'),
        _SectionInsertMode.subBelow,
      );
    }

    return AdaptiveTextSelectionToolbar.buttonItems(
      anchors: editableTextState.contextMenuAnchors,
      buttonItems: [...defaultItems, ...extraItems],
    );
  }

  /// Show a dialog to create a new section, then insert it based on [mode].
  Future<void> _showSectionInsertDialog({
    required _SectionInsertMode mode,
    required MdSection section,
  }) async {
    final headlineController = TextEditingController();
    final idController = TextEditingController();
    final isSubsection =
        mode == _SectionInsertMode.subHere ||
        mode == _SectionInsertMode.subBelow;
    final texts = _texts;
    final title = isSubsection
        ? texts.text('sectionInsert.newSubsectionDialog.title')
        : texts.text('sectionInsert.newSectionDialog.title');
    final headlineGrade = texts.auth('sectionInsert.headlineField');
    final idGrade = texts.auth('sectionInsert.idField');
    final createGrade = texts.auth('sectionInsert.createButton');
    Widget gated(TomAuthState grade, Widget child) => grade.isInteractive
        ? child
        : Tooltip(message: texts.notPermitted, child: child);

    // Collect prefix suggestions from schema section types.
    final prefixSuggestions = [
      ...?widget.controller.schemaSupport?.idPrefixes().where(
        (prefix) => prefix.isNotEmpty,
      ),
    ];

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (headlineGrade.isVisible) ...[
              gated(
                headlineGrade,
                TextField(
                  controller: headlineController,
                  autofocus: true,
                  enabled: headlineGrade.isInteractive,
                  decoration: InputDecoration(
                    labelText: texts.text('sectionInsert.headlineField.label'),
                  ),
                  onSubmitted: createGrade.isInteractive
                      ? (_) => Navigator.pop(ctx, true)
                      : null,
                ),
              ),
              const SizedBox(height: 12),
            ],
            if (!idGrade.isVisible)
              const SizedBox.shrink()
            else if (prefixSuggestions.isNotEmpty)
              Autocomplete<String>(
                optionsBuilder: (textEditingValue) {
                  final query = textEditingValue.text.toLowerCase();
                  if (query.isEmpty) return prefixSuggestions;
                  return prefixSuggestions.where(
                    (s) => s.toLowerCase().contains(query),
                  );
                },
                fieldViewBuilder: (ctx, controller, focusNode, onSubmit) {
                  controller.text = idController.text;
                  controller.addListener(() {
                    idController.text = controller.text;
                  });
                  return gated(
                    idGrade,
                    TextField(
                      controller: controller,
                      focusNode: focusNode,
                      enabled: idGrade.isInteractive,
                      decoration: InputDecoration(
                        labelText: texts.text('sectionInsert.idField.label'),
                        hintText: texts.text('sectionInsert.idField.hint'),
                        suffixIcon: Icon(
                          Icons.arrow_drop_down,
                          color: Theme.of(
                            ctx,
                          ).colorScheme.onSurface.withValues(alpha: 0.5),
                        ),
                      ),
                    ),
                  );
                },
                onSelected: (value) {
                  idController.text = value;
                },
              )
            else
              gated(
                idGrade,
                TextField(
                  controller: idController,
                  enabled: idGrade.isInteractive,
                  decoration: InputDecoration(
                    labelText: texts.text('sectionInsert.idField.label'),
                    hintText: texts.text('sectionInsert.idField.hint'),
                  ),
                ),
              ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(texts.text('common.cancelButton.label')),
          ),
          if (createGrade.isVisible)
            gated(
              createGrade,
              TextButton(
                onPressed: createGrade.isInteractive
                    ? () => Navigator.pop(ctx, true)
                    : null,
                child: Text(texts.text('common.createButton.label')),
              ),
            ),
        ],
      ),
    );

    final headline = headlineController.text.trim();
    final id = idController.text.trim();
    headlineController.dispose();
    idController.dispose();
    if (confirmed != true || headline.isEmpty) return;

    final effectiveId = id.isEmpty ? null : id;
    final level = isSubsection
        ? (section.level + 1).clamp(1, 6)
        : section.level;

    switch (mode) {
      case _SectionInsertMode.sameHere:
      case _SectionInsertMode.subHere:
        // Split the current section at cursor position and insert the new
        // section between the two halves.
        final cursorPos = _textController.selection.isValid
            ? _textController.selection.baseOffset
            : _textController.text.length;
        final text = _textController.text;
        final before = text.substring(0, cursorPos).trimRight();
        final after = text.substring(cursorPos).trimLeft();

        // Update the current section's text to only contain the "before" part.
        widget.controller.updateSectionText(section, before);
        // Insert new section after current section with the "after" text as
        // body of the new section.
        await widget.controller.addSectionAfter(
          afterSection: section,
          level: level,
          headline: headline,
          id: effectiveId,
          text: after,
        );

      case _SectionInsertMode.sameBelow:
      case _SectionInsertMode.subBelow:
        if (isSubsection) {
          await widget.controller.insertSection(
            parent: section,
            index: section.subsections.length,
            level: level,
            headline: headline,
            id: effectiveId,
          );
        } else {
          await widget.controller.addSectionAfter(
            afterSection: section,
            level: level,
            headline: headline,
            id: effectiveId,
          );
        }
    }
  }

  /// Common languages offered in the code block language picker.
  static const _commonLanguages = [
    '',
    'dart',
    'yaml',
    'json',
    'javascript',
    'typescript',
    'python',
    'c',
    'cpp',
    'java',
    'kotlin',
    'swift',
    'rust',
    'go',
    'ruby',
    'php',
    'html',
    'css',
    'sql',
    'bash',
    'markdown',
    'xml',
  ];

  /// Show a language picker for code block insertion.
  ///
  /// When the current section has a schema type with `format: code lang1|lang2`,
  /// the allowed languages are promoted to the top and others are shown in a
  /// separate "Other" group. The user can always type a custom language.
  void _showLanguagePicker(Offset position, MdBasicTheme basic) {
    // Determine schema-allowed languages for the selected section.
    List<String> schemaLanguages = const [];
    final schema = widget.controller.schemaSupport;
    final selected = widget.controller.selectedSection;
    if (schema != null && selected != null) {
      final typeName = schema.sectionTypeName(
        selected,
        widget.controller.document,
      );
      if (typeName != null) {
        schemaLanguages = schema.codeLanguages(typeName);
      }
    }
    final hasSchemaFilter = schemaLanguages.isNotEmpty;
    final texts = _texts;

    final controller = TextEditingController();
    showDialog<String>(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setDialogState) {
            final filter = controller.text.toLowerCase();

            // Build the primary list: schema languages first if available.
            List<String> primaryLanguages;
            List<String> otherLanguages;
            if (hasSchemaFilter) {
              primaryLanguages = schemaLanguages.where((lang) {
                if (filter.isEmpty) return true;
                return lang.toLowerCase().contains(filter);
              }).toList();
              otherLanguages = _commonLanguages.where((lang) {
                if (schemaLanguages.contains(lang)) return false;
                if (filter.isEmpty) return true;
                return lang.contains(filter);
              }).toList();
            } else {
              primaryLanguages = _commonLanguages.where((lang) {
                if (filter.isEmpty) return true;
                return lang.contains(filter);
              }).toList();
              otherLanguages = const [];
            }

            final hasExactMatch =
                _commonLanguages.contains(filter) ||
                schemaLanguages.contains(filter);

            return AlertDialog(
              backgroundColor: basic.surface,
              title: Text(
                texts.text('language.selectLanguageDialog.title'),
                style: TextStyle(color: basic.text, fontSize: 16),
              ),
              content: SizedBox(
                width: 280,
                height: 360,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextField(
                      controller: controller,
                      autofocus: true,
                      style: TextStyle(color: basic.text),
                      decoration: InputDecoration(
                        hintText: texts.text('language.searchField.hint'),
                        hintStyle: TextStyle(color: basic.textMuted),
                        prefixIcon: Icon(
                          Icons.search,
                          color: basic.textMuted,
                          size: 18,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(
                            basic.borderRadius,
                          ),
                        ),
                        isDense: true,
                      ),
                      onChanged: (_) => setDialogState(() {}),
                      onSubmitted: (value) {
                        Navigator.of(ctx).pop(value.trim());
                      },
                    ),
                    const SizedBox(height: 8),
                    Expanded(
                      child: ListView(
                        children: [
                          if (filter.isNotEmpty && !hasExactMatch)
                            _buildLanguageTile(
                              ctx,
                              basic,
                              filter,
                              isCustom: true,
                            ),
                          for (final lang in primaryLanguages)
                            _buildLanguageTile(ctx, basic, lang),
                          if (hasSchemaFilter && otherLanguages.isNotEmpty) ...[
                            Padding(
                              padding: const EdgeInsets.only(
                                top: 8,
                                bottom: 4,
                                left: 16,
                              ),
                              child: Text(
                                texts.text('language.otherLanguagesText.label'),
                                style: TextStyle(
                                  color: basic.textMuted,
                                  fontSize: 11,
                                  fontStyle: FontStyle.italic,
                                ),
                              ),
                            ),
                            for (final lang in otherLanguages)
                              _buildLanguageTile(
                                ctx,
                                basic,
                                lang,
                                isOther: true,
                              ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    ).then((language) {
      if (language != null) {
        final lang = language.isEmpty ? '' : language;
        _insertContent('```$lang\n\n```');
      }
    });
  }

  Widget _buildLanguageTile(
    BuildContext ctx,
    MdBasicTheme basic,
    String language, {
    bool isCustom = false,
    bool isOther = false,
  }) {
    final label = language.isEmpty
        ? _texts.text('language.noLanguageText.label')
        : language;
    return ListTile(
      dense: true,
      title: Text(
        isCustom
            ? _texts.text(
                'language.customLanguageText.label',
                params: {'language': language},
              )
            : label,
        style: TextStyle(
          color: isOther ? basic.textMuted : basic.text,
          fontStyle: language.isEmpty ? FontStyle.italic : FontStyle.normal,
        ),
      ),
      leading: Icon(
        isCustom ? Icons.add : Icons.code,
        size: 16,
        color: isOther ? basic.textMuted : basic.textSecondary,
      ),
      onTap: () => Navigator.of(ctx).pop(language),
    );
  }

  /// Insert markdown content at the current cursor position in the raw editor.
  void _insertContent(String template) {
    final text = _textController.text;
    final selection = _textController.selection;
    final offset = selection.isValid ? selection.baseOffset : text.length;

    // Build the inserted text with surrounding newlines.
    final before = text.substring(0, offset);
    final after = text.substring(offset);
    final separator = before.isEmpty || before.endsWith('\n') ? '' : '\n';
    final trailing = after.isEmpty || after.startsWith('\n') ? '' : '\n';
    final newText = '$before$separator$template$trailing$after';

    _isUpdating = true;
    _textController.text = newText;
    // Place cursor at end of inserted template.
    final newOffset = before.length + separator.length + template.length;
    _textController.selection = TextSelection.collapsed(offset: newOffset);
    _isUpdating = false;

    _applyChanges(newText);
  }

  /// Warning banner shown when section text contains headline markers.
  Widget _buildHeadlineWarning(MdBasicTheme basic) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      color: basic.warning.withAlpha(30),
      child: Row(
        children: [
          Icon(Icons.warning_amber_rounded, size: 16, color: basic.warning),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              _texts.text('raw.headlineMarkersMessage.text'),
              style: TextStyle(color: basic.warning, fontSize: 12),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const SizedBox(width: 8),
          ..._buildWarningAction(
            basic,
            _texts.auth('raw.insertSectionButton'),
            _texts.text('raw.insertSectionButton.label'),
            Icons.add,
            _insertSectionFromMarker,
          ),
          ..._buildWarningAction(
            basic,
            _texts.auth('raw.escapeButton'),
            _texts.text('raw.escapeButton.label'),
            Icons.code,
            _escapeHeadlineMarker,
          ),
          InkWell(
            onTap: () => setState(() => _headlineWarningDismissed = true),
            borderRadius: BorderRadius.circular(4),
            child: Padding(
              padding: const EdgeInsets.all(4),
              child: Icon(Icons.close, size: 14, color: basic.textMuted),
            ),
          ),
        ],
      ),
    );
  }

  /// An action of the headline-marker warning, graded [grade], followed by
  /// its gap; nothing when its grade hides it.
  List<Widget> _buildWarningAction(
    MdBasicTheme basic,
    TomAuthState grade,
    String label,
    IconData icon,
    VoidCallback onTap,
  ) {
    if (!grade.isVisible) return const [];
    final usable = grade.usable(readOnly: widget.settings.readOnly);
    final action = InkWell(
      onTap: usable ? onTap : null,
      borderRadius: BorderRadius.circular(4),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        decoration: BoxDecoration(
          border: Border.all(color: basic.border, width: 0.5),
          borderRadius: BorderRadius.circular(4),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 12, color: basic.textSecondary),
            const SizedBox(width: 4),
            Text(
              label,
              style: TextStyle(color: basic.textSecondary, fontSize: 11),
            ),
          ],
        ),
      ),
    );
    return [
      if (usable)
        action
      else
        Tooltip(
          message: widget.settings.readOnly
              ? (widget.readOnlyTooltip ?? _texts.notPermitted)
              : _texts.notPermitted,
          child: Opacity(opacity: 0.5, child: action),
        ),
      const SizedBox(width: 4),
    ];
  }

  /// Insert a new section below the current one from the detected marker.
  void _insertSectionFromMarker() {
    try {
      final selected = widget.controller.selectedSection;
      if (selected == null) return;

      final match = MdConstants.headlineMarkerPattern.firstMatch(selected.text);
      if (match == null) return;

      // Extract the headline text after the marker
      final markerLine = selected.text.substring(match.start, match.end);
      final level = markerLine.indexOf(' ');
      final lineEnd = selected.text.indexOf('\n', match.start);
      final headlineText = lineEnd > 0
          ? selected.text.substring(match.end, lineEnd).trim()
          : selected.text.substring(match.end).trim();

      // Remove the marker line from original section text
      final beforeMarker = selected.text.substring(0, match.start);
      final afterLine = lineEnd > 0 ? selected.text.substring(lineEnd + 1) : '';
      widget.controller.updateSectionText(selected, beforeMarker.trimRight());

      // Add new section after current
      widget.controller.addSectionAfter(
        afterSection: selected,
        level: level.clamp(1, 6),
        headline: headlineText.isNotEmpty
            ? headlineText
            : _texts.text('raw.newSectionHeadlineText.label'),
        text: afterLine,
      );

      setState(() => _headlineWarningDismissed = false);
    } catch (e, st) {
      MdEditorDebug.logger.error('Error inserting section from marker', e, st);
    }
  }

  /// Escape headline markers by prefixing with backslash.
  void _escapeHeadlineMarker() {
    try {
      final selected = widget.controller.selectedSection;
      if (selected == null) return;

      final escaped = selected.text.replaceAllMapped(
        MdConstants.headlineMarkerPattern,
        (m) => '\\${m.group(0)}',
      );
      widget.controller.updateSectionText(selected, escaped);
      setState(() => _headlineWarningDismissed = false);
    } catch (e, st) {
      MdEditorDebug.logger.error('Error escaping headline marker', e, st);
    }
  }

  Widget _buildLineNumbers(MdBasicTheme basic) {
    final lineCount = _textController.text.split('\n').length;
    return Container(
      width: 48,
      color: basic.surfaceVariant,
      padding: EdgeInsets.only(top: basic.blockPadding, right: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: List.generate(
          lineCount,
          (i) => SizedBox(
            height: basic.baseFontSize * basic.lineHeight,
            child: Text(
              '${i + 1}',
              style: TextStyle(
                fontFamily: basic.monoFontFamily,
                fontSize: basic.baseFontSize,
                color: basic.textMuted,
                height: basic.lineHeight,
              ),
              textAlign: TextAlign.right,
            ),
          ),
        ),
      ),
    );
  }
}

enum _SectionInsertMode { sameHere, sameBelow, subHere, subBelow }
