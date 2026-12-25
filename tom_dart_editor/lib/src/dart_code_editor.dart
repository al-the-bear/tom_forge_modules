/// Dart code editor widget v4 with syntax highlighting, bracket matching,
/// error tooltips, and code completion.
///
/// Supports [ForgeEditorIntegration] for unified action handling and shell
/// integration. When no integration is provided, a
/// [DartStandaloneIntegration] is created automatically.
library;

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart';
import 'package:tom_editors_shared/tom_editors_shared.dart';
import 'package:tom_text_highlight/tom_text_highlight.dart';

import 'dart_light_highlighter.dart';
import 'dart_editor_actions.dart';
import 'dart_standalone_integration.dart';
import 'dart_text_context.dart';
import 'editor_theme.dart';
import 'editor_trail.dart';
import 'highlight_types.dart';
import 'completion_provider.dart';
import 'editor_diagnostics_utils.dart';
import 'text/dart_editor_texts.dart';

export 'editor_theme.dart';

/// A host that keeps the history of a Dart editor's code — the external
/// history mode.
///
/// A document editor that embeds the Dart editor (Webwork's script section,
/// a spec document's Dart field) keeps one history for the whole document;
/// the editor then keeps none. It reports each edit after it applied
/// ([edited]) and the end of each gesture ([flush]); its undo and redo keys
/// and actions call [undo] and [redo]; and the host shows the text its undo
/// produced with [DartCodeController.showCode].
abstract interface class DartCodeHistoryHost {
  /// The code changed to [code] by an edit that already applied.
  void edited(String code, TextSelection selection);

  /// The gesture in progress ended (a word, a paste, a save, a blur).
  void flush();

  bool get canUndo;
  bool get canRedo;
  void undo();
  void redo();

  /// Notifies when [canUndo] or [canRedo] may have changed.
  Listenable get changed;
}

/// The Dart code of one document: its text, its one history and its saved
/// state, shared by every view of it.
///
/// It keeps the Forge history contract (tom_forge_ui's
/// `editor_history_contract.md`): typing is one entry per gesture — a pause,
/// a caret move or the word separator that ends a word closes it — every
/// programmatic edit ([applyEdit]) is its own entry, undo and redo restore the
/// caret, and dirty is measured against the saved code. With a
/// [historyHost] (the external history mode) the host keeps the history and
/// this controller only reports to it.
class DartCodeController extends ChangeNotifier {
  String _userCode;
  List<String> _implicitImports; // comment
  TextSelection _selection;

  /// The history, or null when [historyHost] keeps it.
  final ForgeTextHistory? _history;

  /// The host keeping the history in the external history mode, or null.
  final DartCodeHistoryHost? historyHost;

  final ForgeSavedMarker<String> _saved;

  DartCodeController({
    String initialCode = '',
    this.uri,
    this._implicitImports = const [
      'dart:async',
      'dart:collection',
      'dart:math',
    ],
    int maxUndoHistory = ForgeTextDefaults.defaultMaxUndoHistory,
    this.historyHost,
  })  : _userCode = initialCode,
        _selection = TextSelection.collapsed(offset: initialCode.length),
        _history = historyHost == null
            ? ForgeTextHistory(
                ForgeTextState(
                  initialCode,
                  TextSelection.collapsed(offset: initialCode.length),
                ),
                maxEntries: maxUndoHistory,
              )
            : null,
        _saved = ForgeSavedMarker(initialCode) {
    _history?.addListener(notifyListeners);
    historyHost?.changed.addListener(notifyListeners);
  }

  /// Optional URI associated with this editor's document.
  Uri? uri;

  /// The code as entered by the user (without implicit imports).
  String get userCode => _userCode;

  /// The selection as the views last reported it, or as undo restored it.
  TextSelection get selection => _selection;

  /// Whether the code differs from the saved code.
  ValueListenable<bool> get isDirty => _saved.isDirty;

  bool get canUndo => historyHost?.canUndo ?? _history!.canUndo;
  bool get canRedo => historyHost?.canRedo ?? _history!.canRedo;

  /// How many entries the history keeps (`ForgeTextSettings.maxUndoHistory`);
  /// in the external history mode the host's own setting applies.
  set maxUndoHistory(int value) => _history?.maxEntries = value;

  /// A view's text changed by typing (the edit applied): one gesture of
  /// typing, ended by a pause, a caret move or a word separator just typed.
  void edit(String code, TextSelection selection) {
    if (code == _userCode) {
      select(selection);
      return;
    }
    final endsWord = _typedSeparator(_userCode, code, selection);
    _set(code, selection);
    _record(code, selection);
    if (endsWord) flush();
    notifyListeners();
  }

  /// A programmatic edit (a paste, a cut, a completion, a toggled comment, a
  /// format): its own history entry.
  void applyEdit(String code, {TextSelection? selection}) {
    if (code == _userCode) return;
    final sel = selection ?? TextSelection.collapsed(offset: code.length);
    flush();
    _set(code, sel);
    _record(code, sel);
    flush();
    notifyListeners();
  }

  /// The caret moved without the text changing: the gesture in progress ends.
  void select(TextSelection selection) {
    if (selection == _selection) return;
    _selection = selection;
    if (historyHost != null) {
      historyHost!.flush();
    } else {
      _history!.selected(selection);
    }
  }

  /// Ends the gesture in progress — a save, a blur, a mode switch.
  void flush() {
    if (historyHost != null) {
      historyHost!.flush();
    } else {
      _history!.flush();
    }
  }

  /// Takes back the newest entry (the host's, in the external history mode).
  void undo() {
    final host = historyHost;
    if (host != null) {
      host.undo();
    } else {
      _history!.undo(_restore);
    }
  }

  /// Puts the newest undone entry back.
  void redo() {
    final host = historyHost;
    if (host != null) {
      host.redo();
    } else {
      _history!.redo(_restore);
    }
  }

  void _restore(ForgeTextState state) {
    _set(state.text, state.selection);
    notifyListeners();
  }

  /// The external history mode: the host shows the code its own undo or redo
  /// produced. The views follow; nothing is reported back as an edit.
  void showCode(String code, {TextSelection? selection}) {
    assert(historyHost != null, 'showCode is the external history mode');
    _set(code, selection ?? TextSelection.collapsed(offset: code.length));
    notifyListeners();
  }

  /// Content arrived from outside the editor's history — a load, a reload,
  /// an external change taken, a revision restore: the code becomes [code],
  /// it is the saved state, and the history is cleared (the host's, in the
  /// external history mode, is the host's to clear).
  void replaceCode(String code) {
    final state = ForgeTextState.atEnd(code);
    _set(code, state.selection);
    _history?.replace(state);
    _saved.markSaved(code);
    notifyListeners();
  }

  /// The code as it is now is saved: the gesture in progress ends and the
  /// saved marker moves. The history stays.
  void markSaved() {
    flush();
    _saved.markSaved(_userCode);
  }

  void _set(String code, TextSelection selection) {
    _userCode = code;
    _selection = selection;
    _saved.compare(code);
  }

  void _record(String code, TextSelection selection) {
    final host = historyHost;
    if (host != null) {
      host.edited(code, selection);
    } else {
      _history!.edited(ForgeTextState(code, selection));
    }
  }

  /// Whether [after] is [before] with one word separator typed at the caret
  /// — the end of a word, which ends the typing gesture after it.
  static bool _typedSeparator(
    String before,
    String after,
    TextSelection selection,
  ) {
    if (after.length != before.length + 1 || !selection.isCollapsed) {
      return false;
    }
    final at = selection.baseOffset;
    if (at <= 0 || at > after.length) return false;
    return _wordSeparators.contains(after[at - 1]);
  }

  static const _wordSeparators = {
    ' ',
    '\n',
    '\t',
    '.',
    ';',
    ',',
    '(',
    ')',
    '{',
    '}',
    '[',
    ']',
  };

  /// Implicit imports that are prepended to the code for analysis.
  List<String> get implicitImports => List.unmodifiable(_implicitImports);

  set implicitImports(List<String> value) {
    _implicitImports = value;
    notifyListeners();
  }

  /// The number of lines added by implicit imports.
  int get lineOffset =>
      _implicitImports.isEmpty ? 0 : _implicitImports.length + 1;

  /// The full code with implicit imports prepended.
  String get fullCode {
    if (_implicitImports.isEmpty) {
      return _userCode;
    }
    final importLines = _implicitImports.map((i) => "import '$i';").join('\n');
    return '$importLines\n\n$_userCode';
  }

  /// Adjusts a line number from analysis to user display.
  /// Returns the raw adjusted value (negative or zero means implicit-import section).
  int adjustLineNumber(int analysisLine) => analysisLine - lineOffset;

  /// Number of lines in the user code.
  int get lineCount => '\n'.allMatches(_userCode).length + 1;

  /// Notifier that triggers a scroll-to-line when set.
  /// Set the value to the 1-based line number to reveal.
  final ValueNotifier<int?> revealLineNotifier = ValueNotifier<int?>(null);

  /// Request the editor to scroll so that [line] (1-based) is visible.
  void revealLine(int line) {
    revealLineNotifier.value = null; // reset first to trigger even if same line
    revealLineNotifier.value = line;
  }

  @override
  void dispose() {
    historyHost?.changed.removeListener(notifyListeners);
    _history?.dispose();
    _saved.dispose();
    revealLineNotifier.dispose();
    super.dispose();
  }
}

/// Represents a code error or warning.
class CodeError {
  final String message;
  final int line;
  final int column;
  final int offset;
  final int length;
  final String severity;
  final String code;

  const CodeError({
    required this.message,
    required this.line,
    required this.column,
    required this.offset,
    required this.length,
    required this.severity,
    required this.code,
  });

  bool get isError => severity.toUpperCase() == 'ERROR';
  bool get isWarning => severity.toUpperCase() == 'WARNING';
  bool get isInfo => severity.toUpperCase() == 'INFO';
}

/// One highlighted run of the text: `[start, end)` in [style], of the token
/// class [type] (null when the highlighter named none).
typedef _HighlightRun = ({int start, int end, String? type, TextStyle style});

/// Custom TextEditingController that applies syntax highlighting.
class _HighlightingTextController extends TextEditingController {
  final _SyntaxTheme _syntaxTheme;
  SyntaxHighlighter _highlighter;
  List<_HighlightRun> _tokens = [];
  List<BracketPair> _bracketPairs = [];
  bool _needsRetokenize = true;
  int? _cursorBracketOffset;
  int? _matchingBracketOffset;

  _HighlightingTextController({
    required DartEditorTheme theme,
    required this._highlighter,
    String? initialText,
  })  : _syntaxTheme = _SyntaxTheme(theme),
        super(text: initialText);

  /// The highlighter; a new one highlights the text again.
  set highlighter(SyntaxHighlighter value) {
    if (identical(value, _highlighter)) return;
    _highlighter = value;
    _needsRetokenize = true;
  }

  List<BracketPair> get bracketPairs {
    _retokenizeIfNeeded();
    return _bracketPairs;
  }

  @override
  set text(String newText) {
    _needsRetokenize = true;
    super.text = newText;
  }

  @override
  set value(TextEditingValue newValue) {
    if (newValue.text != text) {
      _needsRetokenize = true;
    }
    super.value = newValue;
  }

  void invalidate() {
    _needsRetokenize = true;
  }

  void updateCursorPosition(int cursorOffset) {
    _cursorBracketOffset = null;
    _matchingBracketOffset = null;

    for (final pair in bracketPairs) {
      if (cursorOffset == pair.openOffset + 1 ||
          cursorOffset == pair.closeOffset + 1) {
        _cursorBracketOffset = cursorOffset == pair.openOffset + 1
            ? pair.openOffset
            : pair.closeOffset;
        _matchingBracketOffset = cursorOffset == pair.openOffset + 1
            ? pair.closeOffset
            : pair.openOffset;
        break;
      }
      if (cursorOffset == pair.openOffset || cursorOffset == pair.closeOffset) {
        _cursorBracketOffset = cursorOffset;
        _matchingBracketOffset = cursorOffset == pair.openOffset
            ? pair.closeOffset
            : pair.openOffset;
        break;
      }
    }
  }

  void _retokenizeIfNeeded() {
    if (_needsRetokenize) {
      _tokens = _highlight(text);
      _bracketPairs = bracketPairsOf(text, [
        for (final run in _tokens)
          if (run.type case final type?)
            HighlightToken(run.start, run.end, type),
      ]);
      _needsRetokenize = false;
    }
  }

  /// The runs of [source], in order: a [TokenHighlighter]'s tokens styled by
  /// the editor theme's token classes (a class it does not style stays
  /// plain), another highlighter's spans in the theme's style of their class,
  /// else in their own.
  List<_HighlightRun> _highlight(String source) {
    if (source.isEmpty) return const [];
    final List<_HighlightRun> runs;
    try {
      final highlighter = _highlighter;
      if (highlighter is TokenHighlighter) {
        runs = [
          for (final token in highlighter.tokenize(source))
            if (_syntaxTheme.styleForClass(token.type) case final style?)
              (
                start: token.start,
                end: token.end,
                type: token.type,
                style: style,
              ),
        ];
      } else {
        runs = [
          for (final span in highlighter.highlight(source))
            (
              start: span.start,
              end: span.end,
              type: span.type,
              style: (span.type == null
                      ? null
                      : _syntaxTheme.styleForClass(span.type!)) ??
                  span.style,
            ),
        ];
      }
    } catch (e) {
      debugPrint('Highlighting failed: $e');
      return const [];
    }
    // Stable: a highlighter's own order stands among runs that start together.
    mergeSort(runs, compare: (a, b) => a.start.compareTo(b.start));
    return runs;
  }

  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    TextStyle? style,
    required bool withComposing,
  }) {
    _retokenizeIfNeeded();

    if (text.isEmpty) {
      return TextSpan(text: '', style: style ?? _syntaxTheme.plainStyle);
    }

    final spans = _buildHighlightedSpans();

    if (_cursorBracketOffset != null && _matchingBracketOffset != null) {
      return TextSpan(style: style, children: _applyBracketHighlights(spans));
    }

    return TextSpan(style: style, children: spans);
  }

  List<TextSpan> _buildHighlightedSpans() {
    final spans = <TextSpan>[];
    var lastEnd = 0;

    for (final token in _tokens) {
      if (token.start >= text.length) continue;
      final tokenEnd = token.end.clamp(0, text.length);
      // A run overlapping the one before starts where that one ended.
      final tokenStart = math.max(token.start.clamp(0, text.length), lastEnd);

      if (tokenStart > lastEnd) {
        spans.add(
          TextSpan(
            text: text.substring(lastEnd, tokenStart),
            style: _syntaxTheme.plainStyle,
          ),
        );
      }

      if (tokenEnd > tokenStart) {
        var tokenStyle = token.style;

        if (_matchingBracketOffset != null &&
            token.start == _matchingBracketOffset) {
          tokenStyle = tokenStyle.copyWith(
            backgroundColor: _syntaxTheme.matchingBracketBackground,
          );
        }

        spans.add(
          TextSpan(
            text: text.substring(tokenStart, tokenEnd),
            style: tokenStyle,
          ),
        );
      }

      lastEnd = math.max(lastEnd, tokenEnd);
    }

    if (lastEnd < text.length) {
      spans.add(
        TextSpan(text: text.substring(lastEnd), style: _syntaxTheme.plainStyle),
      );
    }

    return spans;
  }

  List<TextSpan> _applyBracketHighlights(List<TextSpan> spans) {
    if (_cursorBracketOffset == null && _matchingBracketOffset == null) {
      return spans;
    }

    final result = <TextSpan>[];
    var currentOffset = 0;

    for (final span in spans) {
      final spanText = span.text ?? '';
      final spanLength = spanText.length;
      final spanEnd = currentOffset + spanLength;

      final isMatchingBracket = _matchingBracketOffset != null &&
          currentOffset <= _matchingBracketOffset! &&
          _matchingBracketOffset! < spanEnd;

      if (isMatchingBracket && spanLength == 1) {
        result.add(
          TextSpan(
            text: spanText,
            style: span.style?.copyWith(
              backgroundColor: _syntaxTheme.matchingBracketBackground,
            ),
          ),
        );
      } else {
        result.add(span);
      }

      currentOffset = spanEnd;
    }

    return result;
  }
}

/// Internal syntax theme adapter that builds TextStyles from DartEditorTheme.
class _SyntaxTheme {
  final DartEditorTheme theme;
  late final TextStyle _baseStyle;

  _SyntaxTheme(this.theme) {
    _baseStyle = theme.font.baseStyle;
    _classes = HighlightTheme({
      for (final type in HighlightType.values)
        if (dartHighlightClass(type) case final cls?) cls: styleFor(type),
      // highlight.js classes other highlighters yield.
      'built_in': styleFor(HighlightType.builtInKeyword),
      'literal': styleFor(HighlightType.boolLiteral),
      'subst': styleFor(HighlightType.variable),
    });
  }

  /// The editor theme's styles of the token classes.
  late final HighlightTheme _classes;

  /// The style of the token class [type] (or its nearest dotted prefix);
  /// null when the theme styles neither.
  TextStyle? styleForClass(String type) => _classes.styleFor(type);

  TextStyle get plainStyle => _baseStyle.copyWith(color: theme.syntax.plain);

  Color get matchingBracketBackground => theme.editor.matchingBracketBackground;

  TextStyle styleFor(HighlightType type) {
    return switch (type) {
      HighlightType.keyword => _baseStyle.copyWith(
          color: theme.syntax.keyword,
          fontWeight: theme.font.keywordWeight,
        ),
      HighlightType.builtInKeyword => _baseStyle.copyWith(
          color: theme.syntax.builtInKeyword,
        ),
      HighlightType.controlKeyword => _baseStyle.copyWith(
          color: theme.syntax.controlKeyword,
          fontWeight: theme.font.keywordWeight,
        ),
      HighlightType.string => _baseStyle.copyWith(color: theme.syntax.string),
      HighlightType.number => _baseStyle.copyWith(color: theme.syntax.number),
      HighlightType.comment => _baseStyle.copyWith(
          color: theme.syntax.comment,
          fontStyle: FontStyle.italic,
        ),
      HighlightType.operator => _baseStyle.copyWith(
          color: theme.syntax.operator,
        ),
      HighlightType.punctuation => _baseStyle.copyWith(
          color: theme.syntax.punctuation,
        ),
      HighlightType.type => _baseStyle.copyWith(color: theme.syntax.type),
      HighlightType.className => _baseStyle.copyWith(
          color: theme.syntax.className,
          fontWeight: theme.font.keywordWeight,
        ),
      HighlightType.function => _baseStyle.copyWith(
          color: theme.syntax.function,
        ),
      HighlightType.methodCall => _baseStyle.copyWith(
          color: theme.syntax.methodCall,
        ),
      HighlightType.variable => _baseStyle.copyWith(
          color: theme.syntax.variable,
        ),
      HighlightType.parameter => _baseStyle.copyWith(
          color: theme.syntax.parameter,
        ),
      HighlightType.property => _baseStyle.copyWith(
          color: theme.syntax.property,
        ),
      HighlightType.constant => _baseStyle.copyWith(
          color: theme.syntax.constant,
        ),
      HighlightType.annotation => _baseStyle.copyWith(
          color: theme.syntax.annotation,
        ),
      HighlightType.thisKeyword => _baseStyle.copyWith(
          color: theme.syntax.thisKeyword,
          fontWeight: theme.font.keywordWeight,
        ),
      HighlightType.boolLiteral => _baseStyle.copyWith(
          color: theme.syntax.boolLiteral,
          fontWeight: theme.font.keywordWeight,
        ),
      HighlightType.nullLiteral => _baseStyle.copyWith(
          color: theme.syntax.nullLiteral,
          fontWeight: theme.font.keywordWeight,
        ),
      HighlightType.plain => plainStyle,
      // Bracket types with rainbow colors
      HighlightType.bracket0 => _baseStyle.copyWith(
          color: theme.brackets.colorForDepth(0),
        ),
      HighlightType.bracket1 => _baseStyle.copyWith(
          color: theme.brackets.colorForDepth(1),
        ),
      HighlightType.bracket2 => _baseStyle.copyWith(
          color: theme.brackets.colorForDepth(2),
        ),
      HighlightType.bracket3 => _baseStyle.copyWith(
          color: theme.brackets.colorForDepth(3),
        ),
      HighlightType.bracket4 => _baseStyle.copyWith(
          color: theme.brackets.colorForDepth(4),
        ),
      HighlightType.bracket5 => _baseStyle.copyWith(
          color: theme.brackets.colorForDepth(5),
        ),
    };
  }
}

/// Settings for controlling which features of [DartCodeEditor] are active.
///
/// Pass as [DartCodeEditor.settings] to configure the editor from the outside.
/// The editor shows a built-in toolbar (when [showToolbar] is true) where the
/// user can toggle feature settings interactively. Each toolbar section can be
/// shown or hidden individually.
class DartEditorSettings {
  // ── Editor chrome ──────────────────────────────────────────────────────────

  /// Whether the settings toolbar is visible at the top of the editor.
  final bool showToolbar;

  /// Whether the line-number gutter is shown on the left side.
  final bool showLineNumbers;

  // ── Completion ─────────────────────────────────────────────────────────────

  /// Whether auto-completion is triggered while typing.
  final bool autoCompleteEnabled;

  /// Maximum number of items visible in the completion popup at once.
  final int maxCompletionItems;

  // ── Diagnostics ────────────────────────────────────────────────────────────

  /// Whether hovering over an error squiggle shows a tooltip.
  final bool showErrorTooltips;

  /// Whether error squiggles and gutter icons are drawn for errors.
  final bool showErrorMarkers;

  /// Whether hovering over a warning squiggle shows a tooltip.
  final bool showWarningTooltips;

  /// Whether warning squiggles and gutter icons are drawn for warnings.
  final bool showWarningMarkers;

  /// Whether hovering over an info squiggle shows a tooltip.
  final bool showInfoTooltips;

  /// Whether info squiggles and gutter icons are drawn for info diagnostics.
  final bool showInfoMarkers;

  // ── Popup position ─────────────────────────────────────────────────────────

  /// Whether completion and parameter-help popups prefer to appear below
  /// the cursor. When `false` they prefer to appear above. Either way, the
  /// popup flips to the other side automatically when there is not enough
  /// screen space.
  final bool popupPreferBelow;

  // ── Toolbar section visibility ─────────────────────────────────────────────

  /// Whether the auto-complete toggle button is shown in the toolbar.
  final bool showAutoCompleteToggle;

  /// Whether the error marker/tooltip toggle buttons are shown in the toolbar.
  final bool showErrorToggles;

  /// Whether the warning marker/tooltip toggle buttons are shown in the toolbar.
  final bool showWarningToggles;

  /// Whether the info marker/tooltip toggle buttons are shown in the toolbar.
  final bool showInfoToggles;

  /// Whether the popup-position-preference toggle is shown in the toolbar.
  final bool showPopupPositionToggle;

  /// Whether the "Open Reference" button is shown in the toolbar.
  final bool showOpenReferenceButton;

  const DartEditorSettings({
    this.showToolbar = true,
    this.showLineNumbers = true,
    this.autoCompleteEnabled = true,
    this.maxCompletionItems = 8,
    this.showErrorTooltips = true,
    this.showErrorMarkers = true,
    this.showWarningTooltips = true,
    this.showWarningMarkers = true,
    this.showInfoTooltips = false,
    this.showInfoMarkers = false,
    this.popupPreferBelow = true,
    this.showAutoCompleteToggle = true,
    this.showErrorToggles = true,
    this.showWarningToggles = true,
    this.showInfoToggles = true,
    this.showPopupPositionToggle = true,
    this.showOpenReferenceButton = true,
  });

  /// Returns a copy with the given fields overridden.
  DartEditorSettings copyWith({
    bool? showToolbar,
    bool? showLineNumbers,
    bool? autoCompleteEnabled,
    int? maxCompletionItems,
    bool? showErrorTooltips,
    bool? showErrorMarkers,
    bool? showWarningTooltips,
    bool? showWarningMarkers,
    bool? showInfoTooltips,
    bool? showInfoMarkers,
    bool? popupPreferBelow,
    bool? showAutoCompleteToggle,
    bool? showErrorToggles,
    bool? showWarningToggles,
    bool? showInfoToggles,
    bool? showPopupPositionToggle,
    bool? showOpenReferenceButton,
  }) =>
      DartEditorSettings(
        showToolbar: showToolbar ?? this.showToolbar,
        showLineNumbers: showLineNumbers ?? this.showLineNumbers,
        autoCompleteEnabled: autoCompleteEnabled ?? this.autoCompleteEnabled,
        maxCompletionItems: maxCompletionItems ?? this.maxCompletionItems,
        showErrorTooltips: showErrorTooltips ?? this.showErrorTooltips,
        showErrorMarkers: showErrorMarkers ?? this.showErrorMarkers,
        showWarningTooltips: showWarningTooltips ?? this.showWarningTooltips,
        showWarningMarkers: showWarningMarkers ?? this.showWarningMarkers,
        showInfoTooltips: showInfoTooltips ?? this.showInfoTooltips,
        showInfoMarkers: showInfoMarkers ?? this.showInfoMarkers,
        popupPreferBelow: popupPreferBelow ?? this.popupPreferBelow,
        showAutoCompleteToggle:
            showAutoCompleteToggle ?? this.showAutoCompleteToggle,
        showErrorToggles: showErrorToggles ?? this.showErrorToggles,
        showWarningToggles: showWarningToggles ?? this.showWarningToggles,
        showInfoToggles: showInfoToggles ?? this.showInfoToggles,
        showPopupPositionToggle:
            showPopupPositionToggle ?? this.showPopupPositionToggle,
        showOpenReferenceButton:
            showOpenReferenceButton ?? this.showOpenReferenceButton,
      );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is DartEditorSettings &&
          showToolbar == other.showToolbar &&
          showLineNumbers == other.showLineNumbers &&
          autoCompleteEnabled == other.autoCompleteEnabled &&
          maxCompletionItems == other.maxCompletionItems &&
          showErrorTooltips == other.showErrorTooltips &&
          showErrorMarkers == other.showErrorMarkers &&
          showWarningTooltips == other.showWarningTooltips &&
          showWarningMarkers == other.showWarningMarkers &&
          showInfoTooltips == other.showInfoTooltips &&
          showInfoMarkers == other.showInfoMarkers &&
          popupPreferBelow == other.popupPreferBelow &&
          showAutoCompleteToggle == other.showAutoCompleteToggle &&
          showErrorToggles == other.showErrorToggles &&
          showWarningToggles == other.showWarningToggles &&
          showInfoToggles == other.showInfoToggles &&
          showPopupPositionToggle == other.showPopupPositionToggle &&
          showOpenReferenceButton == other.showOpenReferenceButton;

  @override
  int get hashCode => Object.hashAll([
        showToolbar,
        showLineNumbers,
        autoCompleteEnabled,
        maxCompletionItems,
        showErrorTooltips,
        showErrorMarkers,
        showWarningTooltips,
        showWarningMarkers,
        showInfoTooltips,
        showInfoMarkers,
        popupPreferBelow,
        showAutoCompleteToggle,
        showErrorToggles,
        showWarningToggles,
        showInfoToggles,
        showPopupPositionToggle,
        showOpenReferenceButton,
      ]);
}

/// A customizable Dart code editor with syntax highlighting, bracket matching,
/// error display, and code completion.
///
/// Supports integration with the Forge editor framework via
/// [ForgeEditorIntegration]. When [integration] is not provided, a default
/// [DartStandaloneIntegration] is created internally.
class DartCodeEditor extends StatefulWidget {
  final DartCodeController controller;
  final List<CodeError> errors;
  final bool readOnly;
  final String? placeholder;
  final ValueChanged<String>? onChanged;
  final Function(CodeError)? onErrorTap;
  final DartEditorTheme theme;

  /// Initial (and externally-controlled) feature settings.
  /// Controls toolbar visibility, line numbers, completion, and more.
  final DartEditorSettings settings;

  /// Called whenever the user toggles a setting via the built-in toolbar.
  final ValueChanged<DartEditorSettings>? onSettingsChanged;

  /// Callback for getting additional completions from the analyzer.
  /// Called with (code, cursorOffset, prefix) and should return completions.
  final Future<List<CompletionItem>> Function(
    String code,
    int cursorOffset,
    String prefix,
  )? onCompletionRequest;

  /// Called when the cursor position changes (character offset).
  final ValueChanged<int>? onCursorChanged;

  /// Called when the text selection range changes.
  final ValueChanged<({int start, int end})>? onSelectionChanged;

  /// Called when the visible line range changes due to scrolling.
  final ValueChanged<({int startLine, int endLine})>? onVisibleRangeChanged;

  /// Optional Forge editor integration for unified action handling.
  ///
  /// When provided (e.g. [ShellEditorIntegration] from the shell), the editor
  /// delegates action registration, shortcut resolution, and context reporting
  /// to this integration.
  ///
  /// When `null`, a [DartStandaloneIntegration] is created automatically in
  /// [initState] with sensible defaults.
  final ForgeEditorIntegration? integration;

  /// Whether this editor should handle keyboard shortcuts internally.
  ///
  /// When `true` (default, standalone mode), the editor wraps its content
  /// in `Shortcuts`/`Actions` widgets.
  /// When `false` (shell-integrated mode), all shortcut-to-action routing
  /// comes from the host — the editor only registers action handlers for
  /// execution.
  final bool handleShortcuts;

  /// The highlighter of the code, styled by [theme]: a
  /// `tom_text_highlight` [SyntaxHighlighter] (a [TokenHighlighter]'s token
  /// classes, or another's span types, are looked up in the theme; see
  /// [dartHighlightClass]). Null: the light, lexical [DartLightHighlighter].
  /// `tom_dart_analysis`'s `DartSyntaxHighlighter` adds the analyzer's
  /// semantic pass. Pass the same instance on every build: a new one
  /// highlights the code again.
  final SyntaxHighlighter? highlighter;

  DartCodeEditor({
    super.key,
    required this.controller,
    this.errors = const [],
    this.readOnly = false,
    this.placeholder,
    this.onChanged,
    this.onErrorTap,
    this.onCompletionRequest,
    this.onCursorChanged,
    this.onSelectionChanged,
    this.onVisibleRangeChanged,
    this.settings = const DartEditorSettings(),
    this.onSettingsChanged,
    this.integration,
    this.handleShortcuts = true,
    this.highlighter,
    DartEditorTheme? theme,
  })  : theme = theme ?? DartEditorTheme.dark(),
        constructionScope = TomScope.current;

  /// The scope the editor was constructed in: its words and grades are read
  /// there (`tom_dart_editor`'s resource files, mounted by the host under
  /// that scope).
  final TomScope constructionScope;

  @override
  State<DartCodeEditor> createState() => _DartCodeEditorState();
}

class _DartCodeEditorState extends State<DartCodeEditor> {
  /// The words and grades of the scope the editor was constructed in.
  late final TomTexts _texts = TomTexts(widget.constructionScope);

  /// The editor's own grade (`editor.dartEditor`), read again on every
  /// build: none draws nothing, below full the editor is read-only.
  late TomAuthState _grade = _texts.auth('editor.dartEditor');

  /// Read-only by the widget or by the editor's grade: navigating,
  /// searching, selecting and copying keep working.
  bool get _readOnly => widget.readOnly || !_grade.isInteractive;

  /// The text of an element shown instead of its own while its grade is
  /// below full.
  String get _notPermitted => _texts.text('editor.notPermittedText.label');

  late _HighlightingTextController _textController;

  /// The highlighter when the widget names none.
  late final SyntaxHighlighter _lightHighlighter = DartLightHighlighter();

  SyntaxHighlighter get _highlighter => widget.highlighter ?? _lightHighlighter;
  late final ScrollController _scrollController;
  late final ScrollController _gutterScrollController;
  late final FocusNode _focusNode;
  OverlayEntry? _tooltipOverlay;

  // Forge integration
  late final ForgeEditorIntegration _integration;

  /// Stops following the host's undo depth setting.
  VoidCallback? _stopFollowingDepth;
  late final DartTextContext _textContext;
  late final bool _ownsIntegration;
  Map<ShortcutActivator, Intent> _shortcuts = {};

  // Completion state
  OverlayEntry? _completionOverlay;
  List<CompletionItem> _completionItems = [];
  int _selectedCompletionIndex = 0;
  Offset _completionPosition = Offset.zero;
  String _completionPrefix = '';

  // Auto-close brackets state
  String _previousText = '';
  bool _skipAutoClose = false;

  /// True while this view shows text the controller already has (an undo,
  /// another view's edit), so the change is not reported back as an edit.
  bool _syncing = false;

  // Auto-completion debounce
  Timer? _completionDebounceTimer;
  static const _completionDebounceDuration = Duration(milliseconds: 250);

  // Parameter help state
  OverlayEntry? _parameterHelpOverlay;

  // Debug heartbeat timer
  Timer? _heartbeatTimer;

  // Key for the editor text-area widget (Expanded below toolbar, right of gutter).
  // Used to convert local text coordinates to correct global screen coordinates.
  final _editorKey = GlobalKey();

  // Editor feature settings (mutable copy of widget.settings)
  late DartEditorSettings _settings;

  @override
  void initState() {
    super.initState();
    trailEvent('initState start');

    _settings = widget.settings;
    _textController = _HighlightingTextController(
      theme: widget.theme,
      highlighter: _highlighter,
      initialText: widget.controller.userCode,
    );
    _scrollController = ScrollController();
    _gutterScrollController = ScrollController();
    _focusNode = FocusNode(onKeyEvent: _handleKeyEvent);

    _scrollController.addListener(_syncScroll);
    _textController.addListener(_onSelectionChanged);
    // Dismiss popups when the editor loses focus (e.g. click outside)
    _focusNode.addListener(_onFocusChanged);
    widget.controller.revealLineNotifier.addListener(_onRevealLine);
    // The controller holds the document and its history; every view follows
    // it (an undo, another view's edit, replaced content).
    widget.controller.addListener(_onCodeChanged);
    _previousText = widget.controller.userCode;

    // Set up Forge integration
    _setupIntegration();

    // Debug heartbeat
    if (kDartEditorDebug) {
      dartEditorPrevFlutterErrorHandler = FlutterError.onError;
      FlutterError.onError = (details) {
        trailEvent('FlutterError: ${details.exceptionAsString()}');
        dartEditorPrevFlutterErrorHandler?.call(details);
      };
      _heartbeatTimer = Timer.periodic(
        const Duration(seconds: 1),
        (_) => trailEvent('heartbeat'),
      );
    }

    trailEvent('initState complete');
  }

  /// Set up the Forge editor integration and register all actions.
  void _setupIntegration() {
    trailEvent('_setupIntegration start');
    try {
      if (widget.integration != null) {
        _integration = widget.integration!;
        _ownsIntegration = false;
      } else {
        _integration = DartStandaloneIntegration(
          controller: _textController,
          focusNode: _focusNode,
          texts: _texts,
        );
        _ownsIntegration = true;
      }

      // Create text context for state discovery
      _textContext = DartTextContext(
        codeController: widget.controller,
        textController: _textController,
        isDirtyFn: () => widget.controller.isDirty.value,
        canUndoFn: () => widget.controller.canUndo,
        canRedoFn: () => widget.controller.canRedo,
      );

      // Register editor actions with the integration
      _registerActions();

      // Build the keyboard shortcut map, and again whenever the user
      // rebinds a key.
      _buildShortcutMap();
      _integration.shortcutBindings.addListener(_onBindingsChanged);
      _stopFollowingDepth = forgeFollowUndoDepth(
        _integration,
        (depth) => widget.controller.maxUndoHistory = depth,
      );

      trailEvent('_setupIntegration complete: '
          '${_integration.supportedActions.length} actions, '
          '${_shortcuts.length} shortcuts');
    } catch (e) {
      trailEvent('_setupIntegration error: $e');
      rethrow;
    }
  }

  /// Register standard editing and Dart-specific actions with the integration.
  void _registerActions() {
    // Override standard undo/redo to use the editor's debounced mechanism
    _integration.registerAction(
      StandardEditingActions.undoActionId,
      _undo,
      isEnabled: () => !_readOnly && widget.controller.canUndo,
    );
    _integration.registerAction(
      StandardEditingActions.redoActionId,
      _redo,
      isEnabled: () => !_readOnly && widget.controller.canRedo,
    );

    // Dart-specific actions
    _integration.registerAction(
      DartEditorActions.triggerCompletionActionId,
      _triggerCompletion,
      isEnabled: () => _settings.autoCompleteEnabled && !_readOnly,
    );
    _integration.registerAction(
      DartEditorActions.openReferenceActionId,
      _showApiReference,
      isEnabled: () => widget.onCompletionRequest != null,
    );

    // Override standard line-editing actions with Dart editor implementations
    _integration.registerAction(
      StandardEditingActions.cutActionId,
      _cutSelection,
      isEnabled: () =>
          !_readOnly &&
          _textController.selection.isValid &&
          !_textController.selection.isCollapsed,
    );
    _integration.registerAction(
      StandardEditingActions.copyActionId,
      _copySelection,
      isEnabled: () =>
          _textController.selection.isValid &&
          !_textController.selection.isCollapsed,
    );
    _integration.registerAction(
      StandardEditingActions.pasteActionId,
      _pasteClipboard,
      isEnabled: () => !_readOnly,
    );
    _integration.registerAction(
      StandardEditingActions.selectAllActionId,
      _selectAll,
      isEnabled: () => _textController.text.isNotEmpty,
    );

    // Override standard line-editing actions with Dart editor implementations
    _integration.registerAction(
      StandardEditingActions.toggleCommentActionId,
      _toggleComment,
      isEnabled: () => !_readOnly,
    );
    _integration.registerAction(
      StandardEditingActions.deleteLineActionId,
      _deleteLine,
      isEnabled: () => !_readOnly,
    );
    _integration.registerAction(
      StandardEditingActions.duplicateLineActionId,
      _duplicateLine,
      isEnabled: () => !_readOnly,
    );
    _integration.registerAction(
      StandardEditingActions.moveLineUpActionId,
      _moveLineUp,
      isEnabled: () => !_readOnly,
    );
    _integration.registerAction(
      StandardEditingActions.moveLineDownActionId,
      _moveLineDown,
      isEnabled: () => !_readOnly,
    );
  }

  // Why: the integration runs a handler without asking its enablement (the
  // editor's own keys reach it that way), so every changing handler checks
  // [DartCodeEditor.readOnly] itself.
  void _undo() {
    if (!_readOnly) widget.controller.undo();
  }

  void _redo() {
    if (!_readOnly) widget.controller.redo();
  }

  void _onBindingsChanged() {
    if (mounted) setState(_buildShortcutMap);
  }

  /// Build the keyboard shortcut map from the integration's bindings —
  /// the shell's binding table when hosted — through
  /// [buildEditorShortcutMap], with the Dart editor's alternate keys. Being
  /// above EditableText, these take the undo and redo keys before its
  /// built-in text-editing shortcuts would.
  void _buildShortcutMap() {
    if (!widget.handleShortcuts) {
      _shortcuts = {};
      return;
    }
    _shortcuts = <ShortcutActivator, Intent>{
      for (final entry in buildEditorShortcutMap(
        _integration,
        alternates: DartEditorActions.alternativeShortcuts,
      ).entries)
        entry.key: _DartEditorActionIntent(entry.value),
    };
  }

  @override
  void dispose() {
    trailEvent('dispose start');
    _heartbeatTimer?.cancel();
    _scrollController.removeListener(_syncScroll);
    _textController.removeListener(_onSelectionChanged);
    _focusNode.removeListener(_onFocusChanged);
    widget.controller.revealLineNotifier.removeListener(_onRevealLine);
    widget.controller.removeListener(_onCodeChanged);
    _textContext.dispose();
    _integration.shortcutBindings.removeListener(_onBindingsChanged);
    _stopFollowingDepth?.call();
    if (_ownsIntegration) {
      _integration.dispose();
    }
    _textController.dispose();
    _scrollController.dispose();
    _gutterScrollController.dispose();
    _focusNode.dispose();
    _completionDebounceTimer?.cancel();
    _hideTooltip();
    _hideCompletion();
    _hideParameterHelp();
    _hideApiReference();
    if (kDartEditorDebug) {
      FlutterError.onError = dartEditorPrevFlutterErrorHandler;
    }
    trailEvent('dispose complete');
    super.dispose();
  }

  @override
  void didUpdateWidget(DartCodeEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Made read-only: an open completion would still insert.
    if (widget.readOnly && !oldWidget.readOnly) {
      _completionDebounceTimer?.cancel();
      _hideCompletion();
      _hideParameterHelp();
    }
    // Sync settings when the external settings object changes.
    if (widget.settings != oldWidget.settings) {
      setState(() {
        _settings = widget.settings;
      });
    }
    // Theme change: recreate the highlighting controller and rebuild instantly.
    if (widget.theme != oldWidget.theme) {
      setState(() {
        final currentSelection = _textController.selection;
        final currentText = _textController.text;
        _textController.removeListener(_onSelectionChanged);
        _textController.dispose();
        _textController = _HighlightingTextController(
          theme: widget.theme,
          highlighter: _highlighter,
          initialText: currentText,
        );
        _textController.selection = currentSelection;
        _textController.addListener(_onSelectionChanged);
      });
    } else if (!identical(widget.highlighter, oldWidget.highlighter)) {
      // Another highlighter: the code is highlighted again on the next build.
      _textController.highlighter = _highlighter;
    }
  }

  /// Errors filtered by the current settings (markers on/off).
  List<CodeError> get _filteredErrors => widget.errors.where((e) {
        if (e.isError) return _settings.showErrorMarkers;
        if (e.isWarning) return _settings.showWarningMarkers;
        if (e.isInfo) return _settings.showInfoMarkers;
        return true;
      }).toList();

  /// Update settings locally and notify the host widget.
  void _updateSettings(DartEditorSettings newSettings) {
    setState(() => _settings = newSettings);
    widget.onSettingsChanged?.call(newSettings);
  }

  void _syncScroll() {
    if (_gutterScrollController.hasClients &&
        _scrollController.hasClients &&
        _gutterScrollController.offset != _scrollController.offset) {
      _gutterScrollController.jumpTo(_scrollController.offset);
    }
    // Rebuild to update error underlines position
    setState(() {});
    _notifyVisibleRangeChanged();
  }

  /// Every change of the field's value: typing (whatever delivered it — a
  /// key, an input method, a platform paste) or a caret move. Text this view
  /// set itself ([_syncing]) is neither.
  void _onSelectionChanged() {
    if (!_syncing) {
      final text = _textController.text;
      if (text != _previousText) {
        _handleTextChange(text);
      } else if (text == widget.controller.userCode) {
        // A caret move ends the typing gesture.
        widget.controller.select(_textController.selection);
      }
    }
    final pos = _textController.selection.baseOffset;
    _textController.updateCursorPosition(pos);
    setState(() {});
    _notifyCursorAndSelection();
  }

  void _onFocusChanged() {
    if (!_focusNode.hasFocus) {
      // Leaving the editor ends the typing gesture.
      widget.controller.flush();
      _hideCompletion();
      _hideParameterHelp();
    }
  }

  /// Notify forge callbacks about cursor position and selection changes.
  void _notifyCursorAndSelection() {
    final selection = _textController.selection;
    if (!selection.isValid) return;
    widget.onCursorChanged?.call(selection.baseOffset);
    widget.onSelectionChanged?.call((
      start: selection.start,
      end: selection.end,
    ));
  }

  /// Notify forge callback about visible line range based on scroll position.
  void _notifyVisibleRangeChanged() {
    if (widget.onVisibleRangeChanged == null) return;
    if (!_scrollController.hasClients) return;
    final lineHeight = widget.theme.font.fontSize * 1.5;
    if (lineHeight <= 0) return;
    final offset = _scrollController.offset;
    final viewportHeight = _scrollController.position.viewportDimension;
    final startLine = (offset / lineHeight).floor();
    final endLine = ((offset + viewportHeight) / lineHeight).ceil();
    widget.onVisibleRangeChanged?.call((
      startLine: startLine,
      endLine: endLine,
    ));
  }

  /// Scroll so that the requested line is visible (roughly centered).
  void _onRevealLine() {
    final line = widget.controller.revealLineNotifier.value;
    if (line == null || !_scrollController.hasClients) return;
    final lh = _lineHeight;
    if (lh <= 0) return;
    final viewportHeight = _scrollController.position.viewportDimension;
    // Center the target line in the viewport.
    final target = ((line - 1) * lh - viewportHeight / 2 + lh / 2)
        .clamp(0.0, _scrollController.position.maxScrollExtent);
    _scrollController.animateTo(
      target,
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOut,
    );
  }

  void _handleTextChange(String newText) {
    _textController.invalidate();

    // Capture previous length before any updates (for insertion detection)
    final prevLength = _previousText.length;

    // Auto-close brackets: detect single character insertion
    if (!_skipAutoClose && newText.length == _previousText.length + 1) {
      final cursorPos = _textController.selection.baseOffset;
      if (cursorPos > 0 && cursorPos <= newText.length) {
        final insertedChar = newText[cursorPos - 1];
        final closingBracket = switch (insertedChar) {
          '(' => ')',
          '{' => '}',
          '[' => ']',
          _ => null,
        };

        if (closingBracket != null) {
          // Insert closing bracket and position cursor between brackets
          final textWithClosing = newText.substring(0, cursorPos) +
              closingBracket +
              newText.substring(cursorPos);

          // Shown by this view as part of the same edit, not a new one.
          _skipAutoClose = true;
          _syncing = true;
          _textController.value = TextEditingValue(
            text: textWithClosing,
            selection: TextSelection.collapsed(offset: cursorPos),
          );
          _syncing = false;
          _skipAutoClose = false;

          newText = textWithClosing;
        }
      }
    }
    _previousText = newText;

    // Typing: the controller groups it into entries by gesture.
    widget.controller.edit(newText, _textController.selection);
    widget.onChanged?.call(newText);

    // Auto-trigger completion based on what was typed (insertion only)
    final cursorPos = _textController.selection.baseOffset;
    if (_settings.autoCompleteEnabled &&
        !_skipAutoClose &&
        newText.length > prevLength &&
        cursorPos > 0 &&
        cursorPos <= newText.length) {
      final insertedChar = newText[cursorPos - 1];
      if (insertedChar == '.') {
        // Dot: immediately trigger member completion
        _completionDebounceTimer?.cancel();
        _hideCompletion();
        _hideParameterHelp();
        _triggerCompletion();
        return;
      } else if (insertedChar == '(') {
        // Open paren: show parameter help
        _completionDebounceTimer?.cancel();
        _hideCompletion();
        _hideParameterHelp();
        _triggerCompletion();
        return;
      } else if (_isIdentifierChar(insertedChar)) {
        // Identifier char: debounced trigger (prefix builds up)
        _completionDebounceTimer?.cancel();
        _hideCompletion();
        _hideParameterHelp();
        _completionDebounceTimer = Timer(_completionDebounceDuration, () {
          if (mounted) _triggerCompletion();
        });
        return;
      }
    }

    // Hide completion on deletion or other changes
    _completionDebounceTimer?.cancel();
    if (_completionOverlay != null) {
      _hideCompletion();
    }

    // Hide parameter help if text changed
    if (_parameterHelpOverlay != null) {
      _hideParameterHelp();
    }
  }

  /// The controller's code changed — an undo or redo, another view's edit,
  /// replaced content: show it with the controller's selection. Typing in
  /// this view reaches here too, with the text already shown.
  void _onCodeChanged() {
    final code = widget.controller.userCode;
    if (code == _textController.text) return;
    _syncing = true;
    _textController.value = TextEditingValue(
      text: code,
      selection: _clampSelection(widget.controller.selection, code),
    );
    _syncing = false;
    _previousText = code;
    _textController.invalidate();
    widget.onChanged?.call(code);
    if (mounted) setState(() {});
  }

  static TextSelection _clampSelection(TextSelection selection, String text) {
    if (selection.isValid && selection.end <= text.length) return selection;
    return TextSelection.collapsed(offset: text.length);
  }

  /// A programmatic edit made by this view (a paste, a cut, a completion, a
  /// line action): shown at once and recorded as its own history entry.
  void _commit(String code, TextSelection selection) {
    if (_readOnly) return;
    _syncing = true;
    _textController.value = TextEditingValue(text: code, selection: selection);
    _syncing = false;
    _previousText = code;
    _textController.invalidate();
    widget.controller.applyEdit(code, selection: selection);
    widget.onChanged?.call(code);
  }

  void _onHover(PointerHoverEvent event) {
    final error = _findErrorAtPosition(event.localPosition);
    if (error != null) {
      final tooltipEnabled = (error.isError && _settings.showErrorTooltips) ||
          (error.isWarning && _settings.showWarningTooltips) ||
          (error.isInfo && _settings.showInfoTooltips);
      if (tooltipEnabled) {
        _showTooltip(error, event.position);
      } else {
        _hideTooltip();
      }
    } else {
      _hideTooltip();
    }
  }

  void _onExit(PointerExitEvent event) {
    _hideTooltip();
  }

  CodeError? _findErrorAtPosition(Offset localPosition) {
    final fontSize = widget.theme.font.fontSize;
    final lineHeight = _lineHeight;
    final charWidth = fontSize * widget.theme.font.charWidthRatio;
    final padding = widget.theme.editor.contentPadding;
    final scrollOffset = _scrollOffset;

    final adjustedY = localPosition.dy + scrollOffset - padding;
    final adjustedX = localPosition.dx - padding;

    final line = (adjustedY / lineHeight).floor() + 1;

    // First pass: try to find error matching by column position
    for (final error in widget.errors) {
      if (error.line != line) continue;

      final startX = (error.column - 1) * charWidth;
      final endX = startX + math.max(error.length, 1) * charWidth;

      if (adjustedX >= startX - 8 && adjustedX <= endX + 8) {
        return error;
      }
    }

    // Second pass: fall back to line-level match (more forgiving)
    // Show the first error on the hovered line regardless of column
    for (final error in widget.errors) {
      if (error.line == line) return error;
    }

    return null;
  }

  /// Where [error] is, in the package's words (`tooltip.lineText`).
  String _lineText(CodeError error) => _texts.text(
        'tooltip.lineText.label',
        params: {'line': error.line, 'column': error.column},
      );

  void _showTooltip(CodeError error, Offset globalPosition) {
    _hideTooltip();

    _tooltipOverlay = OverlayEntry(
      builder: (context) => _ErrorTooltip(
        error: error,
        position: globalPosition,
        theme: widget.theme,
        lineText: _lineText(error),
      ),
    );

    Overlay.of(context).insert(_tooltipOverlay!);
  }

  void _showLineTooltip(
      List<CodeError> lineDiagnostics, Offset globalPosition) {
    _hideTooltip();
    if (lineDiagnostics.isEmpty) return;

    final first = lineDiagnostics.first;
    final merged = CodeError(
      message: lineDiagnostics
          .map((d) => '[${d.severity.toUpperCase()}] ${d.code}: ${d.message}')
          .join('\n'),
      line: first.line,
      column: first.column,
      offset: first.offset,
      length: first.length,
      severity: first.severity,
      code: first.code,
    );

    _tooltipOverlay = OverlayEntry(
      builder: (context) => _ErrorTooltip(
        error: merged,
        position: globalPosition,
        theme: widget.theme,
        lineText: _lineText(merged),
      ),
    );

    Overlay.of(context).insert(_tooltipOverlay!);
  }

  void _hideTooltip() {
    _tooltipOverlay?.remove();
    _tooltipOverlay = null;
  }

  // --- Completion handling ---

  /// Check if cursor is right after opening bracket in function call.
  /// Returns function name if in parameter context, null otherwise.
  String? _getParameterContextFunctionName(String code, int cursorOffset) {
    if (cursorOffset <= 0) return null;

    // Look backwards from cursor to find opening bracket
    final textBeforeCursor = code.substring(0, cursorOffset);

    // Check if we're right after '(' with optional spaces
    final match = RegExp(
      r'([a-zA-Z_][a-zA-Z0-9_]*)\s*\(\s*$',
    ).firstMatch(textBeforeCursor);
    if (match != null) {
      return match.group(1);
    }

    return null;
  }

  void _triggerCompletion() async {
    if (_readOnly) return;
    final code = _textController.text;
    final cursorOffset = _textController.selection.baseOffset;

    if (cursorOffset < 0 || cursorOffset > code.length) {
      return;
    }

    // Check if we're in parameter context (cursor after opening bracket)
    final functionName = _getParameterContextFunctionName(code, cursorOffset);
    if (functionName != null) {
      _showParameterHelp(functionName, cursorOffset);
      return;
    }

    // Get the word prefix being typed
    _completionPrefix = _getWordAtCursor(code, cursorOffset);

    // Get completions solely from the analyzer
    _completionItems = [];
    if (widget.onCompletionRequest != null) {
      try {
        // A copy: the items are sorted here, and the callback may answer
        // an unmodifiable list.
        _completionItems = [
          ...await widget.onCompletionRequest!(
            code,
            cursorOffset,
            _completionPrefix,
          ),
        ];
        // Guard: widget may have been disposed, or made read-only, during
        // the async gap.
        if (!mounted || _readOnly) return;
        _completionItems.sort((a, b) {
          final orderCompare = (a.sortOrder ?? 99).compareTo(b.sortOrder ?? 99);
          if (orderCompare != 0) return orderCompare;
          return a.label.compareTo(b.label);
        });
      } catch (e) {
        debugPrint('Analyzer completion error: $e');
        if (!mounted || _readOnly) return;
      }
    }

    if (_completionItems.isEmpty) {
      _hideCompletion();
      return;
    }

    _selectedCompletionIndex = 0;

    // Calculate popup position
    _completionPosition = _calculateCompletionPosition(cursorOffset);

    _showCompletion();
  }

  String _getWordAtCursor(String code, int cursorOffset) {
    if (cursorOffset <= 0 || cursorOffset > code.length) return '';

    int start = cursorOffset - 1;
    while (start >= 0 && _isIdentifierChar(code[start])) {
      start--;
    }
    start++;

    if (start >= cursorOffset) return '';
    return code.substring(start, cursorOffset);
  }

  bool _isIdentifierChar(String char) {
    final c = char.codeUnitAt(0);
    return (c >= 65 && c <= 90) || // A-Z
        (c >= 97 && c <= 122) || // a-z
        (c >= 48 && c <= 57) || // 0-9
        c == 95; // _
  }

  double get _lineHeight {
    final fontSize = widget.theme.font.fontSize;
    return fontSize * widget.theme.font.lineHeight;
  }

  double get _scrollOffset =>
      _scrollController.hasClients ? _scrollController.offset : 0.0;

  Offset _calculateCompletionPosition(int cursorOffset) {
    final lineHeight = _lineHeight;
    final fontSize = widget.theme.font.fontSize;
    final charWidth = fontSize * widget.theme.font.charWidthRatio;
    final padding = widget.theme.editor.contentPadding;

    final code = _textController.text;
    final textBeforeCursor = code.substring(0, cursorOffset);
    final lines = textBeforeCursor.split('\n');
    final currentLine = lines.length - 1;
    final currentColumn = lines.last.length;

    // Adjust for the word being typed
    final adjustedColumn = currentColumn - _completionPrefix.length;

    final x = padding + adjustedColumn * charWidth;
    final scrollOffset = _scrollOffset;
    final y = padding + currentLine * lineHeight - scrollOffset + lineHeight;

    return Offset(x, y);
  }

  void _showParameterHelp(String functionName, int cursorOffset) async {
    _hideParameterHelp();
    _hideCompletion();

    // Try to find the function signature from completions
    String signature = '$functionName(...)';

    // Get completions to look up the function signature
    if (widget.onCompletionRequest != null) {
      try {
        // Detect whether this is a dot-access call: something.method(
        // e.g. "name.startsWith(" — we need to query member completions of "name"
        final fullCode = _textController.text;
        final textBeforeCursor =
            fullCode.substring(0, cursorOffset).trimRight();
        final dotMethodMatch = RegExp(
          r'(.*\.)[a-zA-Z_][a-zA-Z0-9_]*\s*\(\s*$',
          dotAll: true,
        ).firstMatch(textBeforeCursor);

        List<CompletionItem> completions;
        if (dotMethodMatch != null) {
          // Cursor right after the dot so that isDotCompletion is true in
          // the analyzer callback, triggering _getMemberCompletions.
          final dotCode = dotMethodMatch.group(
            1,
          )!; // full code up to + incl. dot
          final dotOffset = dotCode.length;
          completions = await widget.onCompletionRequest!(
            fullCode, // full code for type-inference context
            dotOffset, // cursor right after the dot
            functionName, // method name prefix for filtering
          );
        } else {
          completions = await widget.onCompletionRequest!(
            fullCode,
            cursorOffset,
            functionName,
          );
        }

        // Find matching function/method
        for (final item in completions) {
          if (item.label == functionName && item.signature != null) {
            signature = item.signature!;
            break;
          }
        }
      } catch (e) {
        debugPrint('Error looking up function signature: $e');
      }
    }

    // Calculate position for the tooltip (convert to global for overlay).
    // Use _editorKey to get the render box of the text area only.
    final editorRenderBox =
        _editorKey.currentContext?.findRenderObject() as RenderBox?;
    final localPos = _calculateCompletionPosition(cursorOffset);
    final anchorBelow = editorRenderBox != null
        ? editorRenderBox.localToGlobal(localPos)
        : localPos;
    final lineH = _lineHeight;
    final preferBelow = _settings.popupPreferBelow;

    _parameterHelpOverlay = OverlayEntry(
      builder: (ctx) {
        const estHeight = 90.0;
        final screenH = MediaQuery.of(ctx).size.height;
        final spaceBelow = screenH - anchorBelow.dy;
        final spaceAbove = anchorBelow.dy - lineH;
        final placeBelow = preferBelow
            ? (spaceBelow >= estHeight || spaceAbove < estHeight)
            : (spaceAbove < estHeight);
        final top =
            placeBelow ? anchorBelow.dy : anchorBelow.dy - lineH - estHeight;
        return Positioned(
          left: anchorBelow.dx,
          top: top,
          child: Material(
            elevation: 8,
            borderRadius: BorderRadius.circular(
              widget.theme.editor.borderRadius,
            ),
            color: widget.theme.tooltip.background,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              constraints: const BoxConstraints(maxWidth: 600),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.functions,
                        size: 16,
                        color: widget.theme.syntax.function,
                      ),
                      const SizedBox(width: 8),
                      Flexible(
                        child: SelectableText(
                          signature,
                          style: TextStyle(
                            fontFamily: widget.theme.font.fontFamily,
                            fontSize: 14,
                            fontWeight: FontWeight.bold,
                            color: widget.theme.syntax.function,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _texts.text('parameterHelp.closeHintText.label'),
                    style: TextStyle(
                      fontSize: 11,
                      color: widget.theme.tooltip.text.withValues(alpha: 0.5),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );

    if (!mounted) return;
    Overlay.of(context).insert(_parameterHelpOverlay!);
  }

  void _hideParameterHelp() {
    _parameterHelpOverlay?.remove();
    _parameterHelpOverlay = null;
  }

  void _showApiReference() async {
    _hideApiReference();
    _hideCompletion();
    _hideParameterHelp();

    // Get all completions for searching
    final allCompletions = <CompletionItem>[];

    // Add analyzer completions (they have richer data like members)
    if (widget.onCompletionRequest != null) {
      try {
        final analyzerCompletions = await widget.onCompletionRequest!(
          '',
          0,
          '',
        );
        allCompletions.addAll(analyzerCompletions);
      } catch (e) {
        debugPrint('API reference completion error: $e');
      }
    }

    // Sort by label
    allCompletions.sort((a, b) => a.label.compareTo(b.label));

    // Guard context use after async gap
    if (!mounted) return;
    showDialog(
      context: context,
      barrierColor: Colors.black54,
      barrierDismissible: true,
      useRootNavigator: true,
      builder: (dialogContext) => _ApiReferencePopup(
        texts: _texts,
        items: allCompletions,
        theme: widget.theme,
        onClose: () => Navigator.of(dialogContext).pop(),
      ),
    );
  }

  void _hideApiReference() {
    // No longer needed for overlay cleanup, but keep for compatibility
  }

  // ── Clipboard actions ───────────────────────────────────────────────

  void _cutSelection() {
    if (_readOnly) return;
    final sel = _textController.selection;
    if (!sel.isValid || sel.isCollapsed) return;
    final selected = sel.textInside(_textController.text);
    Clipboard.setData(ClipboardData(text: selected));
    final text = _textController.text;
    final newText = text.replaceRange(sel.start, sel.end, '');
    _commit(newText, TextSelection.collapsed(offset: sel.start));
  }

  void _copySelection() {
    final sel = _textController.selection;
    if (!sel.isValid || sel.isCollapsed) return;
    final selected = sel.textInside(_textController.text);
    Clipboard.setData(ClipboardData(text: selected));
  }

  void _pasteClipboard() {
    // A paste is its own history entry.
    Clipboard.getData(Clipboard.kTextPlain).then((data) {
      if (data?.text == null || !mounted) return;
      final sel = _textController.selection;
      if (!sel.isValid) return; // No valid cursor position
      final text = _textController.text;
      final pasteText = data!.text!;
      final newText = text.replaceRange(sel.start, sel.end, pasteText);
      final newSelection = TextSelection.collapsed(
        offset: sel.start + pasteText.length,
      );
      _commit(newText, newSelection);
    });
  }

  void _selectAll() {
    _textController.selection = TextSelection(
      baseOffset: 0,
      extentOffset: _textController.text.length,
    );
  }

  // ── Line manipulation actions ──────────────────────────────────────────

  /// Toggle line comment (add/remove `// ` prefix) on the current line.
  void _toggleComment() {
    trailEvent('toggleComment');
    try {
      final code = _textController.text;
      final cursor = _textController.selection.baseOffset;
      if (cursor < 0 || cursor > code.length) return;

      final lineRange = _getLineRange(code, cursor);
      final line = code.substring(lineRange.start, lineRange.end);
      final trimmed = line.trimLeft();
      final indent = line.length - trimmed.length;

      String newLine;
      if (trimmed.startsWith('// ')) {
        // Remove comment
        newLine = line.substring(0, indent) + trimmed.substring(3);
      } else if (trimmed.startsWith('//')) {
        // Remove comment without trailing space
        newLine = line.substring(0, indent) + trimmed.substring(2);
      } else {
        // Add comment
        newLine = '${line.substring(0, indent)}// $trimmed';
      }

      final newCode = code.substring(0, lineRange.start) +
          newLine +
          code.substring(lineRange.end);
      final cursorDelta = newLine.length - line.length;

      _commit(
          newCode,
          TextSelection.collapsed(
            offset: (cursor + cursorDelta).clamp(0, newCode.length),
          ));
    } catch (e) {
      trailEvent('toggleComment error: $e');
    }
  }

  /// Delete the current line.
  void _deleteLine() {
    trailEvent('deleteLine');
    try {
      final code = _textController.text;
      final cursor = _textController.selection.baseOffset;
      if (cursor < 0 || cursor > code.length) return;

      final lineRange = _getLineRange(code, cursor);
      // Include the newline after the line, or before if it's the last line
      int deleteStart = lineRange.start;
      int deleteEnd = lineRange.end;
      if (deleteEnd < code.length && code[deleteEnd] == '\n') {
        deleteEnd++; // Include trailing newline
      } else if (deleteStart > 0 && code[deleteStart - 1] == '\n') {
        deleteStart--; // Include leading newline for last line
      }

      final newCode =
          code.substring(0, deleteStart) + code.substring(deleteEnd);
      final newCursor = deleteStart.clamp(0, newCode.length);

      _commit(newCode, TextSelection.collapsed(offset: newCursor));
    } catch (e) {
      trailEvent('deleteLine error: $e');
    }
  }

  /// Duplicate the current line below.
  void _duplicateLine() {
    trailEvent('duplicateLine');
    try {
      final code = _textController.text;
      final cursor = _textController.selection.baseOffset;
      if (cursor < 0 || cursor > code.length) return;

      final lineRange = _getLineRange(code, cursor);
      final line = code.substring(lineRange.start, lineRange.end);
      final columnOffset = cursor - lineRange.start;

      final newCode =
          '${code.substring(0, lineRange.end)}\n$line${code.substring(lineRange.end)}';
      // Place cursor on the duplicated line at the same column
      final newCursor =
          (lineRange.end + 1 + columnOffset).clamp(0, newCode.length);

      _commit(newCode, TextSelection.collapsed(offset: newCursor));
    } catch (e) {
      trailEvent('duplicateLine error: $e');
    }
  }

  /// Move the current line up.
  void _moveLineUp() {
    trailEvent('moveLineUp');
    try {
      final code = _textController.text;
      final cursor = _textController.selection.baseOffset;
      if (cursor < 0 || cursor > code.length) return;

      final currentRange = _getLineRange(code, cursor);
      if (currentRange.start == 0) return; // Already at top

      final prevRange = _getLineRange(code, currentRange.start - 1);
      final currentLine = code.substring(currentRange.start, currentRange.end);
      final prevLine = code.substring(prevRange.start, prevRange.end);
      final columnOffset = cursor - currentRange.start;

      final newCode =
          '${code.substring(0, prevRange.start)}$currentLine\n$prevLine${code.substring(currentRange.end)}';
      final newCursor =
          (prevRange.start + columnOffset).clamp(0, newCode.length);

      _commit(newCode, TextSelection.collapsed(offset: newCursor));
    } catch (e) {
      trailEvent('moveLineUp error: $e');
    }
  }

  /// Move the current line down.
  void _moveLineDown() {
    trailEvent('moveLineDown');
    try {
      final code = _textController.text;
      final cursor = _textController.selection.baseOffset;
      if (cursor < 0 || cursor > code.length) return;

      final currentRange = _getLineRange(code, cursor);
      if (currentRange.end >= code.length) return; // Already at bottom

      final nextRange = _getLineRange(code, currentRange.end + 1);
      final currentLine = code.substring(currentRange.start, currentRange.end);
      final nextLine = code.substring(nextRange.start, nextRange.end);
      final columnOffset = cursor - currentRange.start;

      final newCode =
          '${code.substring(0, currentRange.start)}$nextLine\n$currentLine${code.substring(nextRange.end)}';
      final newCursor =
          (currentRange.start + nextLine.length + 1 + columnOffset)
              .clamp(0, newCode.length);

      _commit(newCode, TextSelection.collapsed(offset: newCursor));
    } catch (e) {
      trailEvent('moveLineDown error: $e');
    }
  }

  /// Get the start and end offsets of the line containing [offset].
  /// Returns a record with `start` at the first character and `end` at the
  /// last character (before the newline, or end of text).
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

  void _showCompletion() {
    // Remove old overlay without clearing items
    _completionOverlay?.remove();
    _completionOverlay = null;

    // Convert local editor-area position to global screen position for overlay.
    // Use _editorKey (on the Expanded text area, below toolbar and right of gutter)
    // so local (0,0) matches the top-left of the text content area.
    final editorRenderBox =
        _editorKey.currentContext?.findRenderObject() as RenderBox?;
    final globalPos = editorRenderBox != null
        ? editorRenderBox.localToGlobal(_completionPosition)
        : _completionPosition;

    // Make a copy of items for the overlay builder
    final items = List<CompletionItem>.from(_completionItems);
    final lineH = _lineHeight;
    final preferBelow = _settings.popupPreferBelow;

    _completionOverlay = OverlayEntry(
      builder: (context) => _CompletionPopup(
        items: items,
        selectedIndex: _selectedCompletionIndex, // Read directly for reactivity
        anchorBelow: globalPos,
        lineHeight: lineH,
        preferBelow: preferBelow,
        theme: widget.theme,
        maxItems: _settings.maxCompletionItems,
        onSelect: _insertCompletion,
      ),
    );

    Overlay.of(context).insert(_completionOverlay!);
  }

  void _updateCompletionOverlay() {
    if (_completionOverlay == null || _completionItems.isEmpty) return;

    // Mark overlay for rebuild with updated selection index
    _completionOverlay!.markNeedsBuild();
  }

  void _hideCompletion() {
    _completionOverlay?.remove();
    _completionOverlay = null;
    _completionItems = [];
  }

  void _insertCompletion(CompletionItem item) {
    if (_readOnly) {
      _hideCompletion();
      _hideParameterHelp();
      return;
    }
    final code = _textController.text;
    final cursorOffset = _textController.selection.baseOffset;

    // Find the start of the word being replaced
    int start = cursorOffset - _completionPrefix.length;
    if (start < 0) start = 0;

    // Build the new text
    String insertText = item.insertText;

    // Handle snippets with $0, $1, etc. - just remove the markers for now
    insertText = insertText.replaceAll(RegExp(r'\$\d'), '');

    // Smart overwrite: handle identifier followed by delimiters with space handling
    // - ')' - single space if there was one or more, no space if there wasn't
    // - '(' - no space
    // - '.' - no space
    // - '=' - single space if there was any space, no space if there wasn't
    int endOffset = cursorOffset;
    final textAfterCursor = code.substring(cursorOffset);

    // Match identifier, optional spaces, then delimiter
    final overwriteMatch = RegExp(
      r'^([a-zA-Z_][a-zA-Z0-9_]*)( *)([()=.])',
    ).firstMatch(textAfterCursor);
    if (overwriteMatch != null) {
      final identifier = overwriteMatch.group(1)!;
      final spaces = overwriteMatch.group(2)!;
      final delimiter = overwriteMatch.group(3)!;

      if (delimiter == ')') {
        // Single space before ) if there was any space, no space if there wasn't
        endOffset = cursorOffset + identifier.length + spaces.length;
        if (spaces.isNotEmpty) {
          insertText = '$insertText ';
        }
      } else if (delimiter == '(' || delimiter == '.') {
        // No space before ( or .
        endOffset = cursorOffset + identifier.length + spaces.length;
      } else if (delimiter == '=') {
        // Single space if there was any space, no space if there wasn't
        endOffset = cursorOffset + identifier.length + spaces.length;
        if (spaces.isNotEmpty) {
          insertText = '$insertText ';
        }
      }
    }

    final newText =
        code.substring(0, start) + insertText + code.substring(endOffset);

    // Calculate new cursor position
    final newCursorOffset = start + insertText.length;

    _commit(newText, TextSelection.collapsed(offset: newCursorOffset));

    _hideCompletion();
    _hideParameterHelp();
    _focusNode.requestFocus();
  }

  KeyEventResult _handleKeyEvent(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }

    // Handle completion navigation when popup is open
    if (_completionOverlay != null) {
      if (event.logicalKey == LogicalKeyboardKey.arrowDown) {
        setState(() {
          _selectedCompletionIndex =
              (_selectedCompletionIndex + 1) % _completionItems.length;
        });
        _updateCompletionOverlay();
        return KeyEventResult.handled;
      }

      if (event.logicalKey == LogicalKeyboardKey.arrowUp) {
        setState(() {
          _selectedCompletionIndex =
              (_selectedCompletionIndex - 1 + _completionItems.length) %
                  _completionItems.length;
        });
        _updateCompletionOverlay();
        return KeyEventResult.handled;
      }

      if (event.logicalKey == LogicalKeyboardKey.enter ||
          event.logicalKey == LogicalKeyboardKey.tab) {
        if (_completionItems.isNotEmpty) {
          _insertCompletion(_completionItems[_selectedCompletionIndex]);
          return KeyEventResult.handled;
        }
      }

      // Any cursor-navigation key closes the popup
      if (event.logicalKey == LogicalKeyboardKey.escape ||
          event.logicalKey == LogicalKeyboardKey.arrowLeft ||
          event.logicalKey == LogicalKeyboardKey.arrowRight ||
          event.logicalKey == LogicalKeyboardKey.home ||
          event.logicalKey == LogicalKeyboardKey.end ||
          event.logicalKey == LogicalKeyboardKey.pageUp ||
          event.logicalKey == LogicalKeyboardKey.pageDown) {
        _hideCompletion();
        // let the event fall through so cursor actually moves
      }
    }

    // Handle parameter help overlay
    if (_parameterHelpOverlay != null) {
      if (event.logicalKey == LogicalKeyboardKey.escape ||
          event.logicalKey == LogicalKeyboardKey.arrowLeft ||
          event.logicalKey == LogicalKeyboardKey.arrowRight ||
          event.logicalKey == LogicalKeyboardKey.arrowUp ||
          event.logicalKey == LogicalKeyboardKey.arrowDown ||
          event.logicalKey == LogicalKeyboardKey.home ||
          event.logicalKey == LogicalKeyboardKey.end ||
          event.logicalKey == LogicalKeyboardKey.pageUp ||
          event.logicalKey == LogicalKeyboardKey.pageDown) {
        _hideParameterHelp();
        // let the event fall through so cursor actually moves
      }
    }

    return KeyEventResult.ignored;
  }

  /// Wraps [child] with Shortcuts/Actions widgets when [handleShortcuts]
  /// is true. Otherwise returns [child] directly.
  Widget _wrapWithShortcuts({required Widget child}) {
    if (!widget.handleShortcuts) return child;
    return Shortcuts(
      shortcuts: _shortcuts,
      child: Actions(
        actions: <Type, Action<Intent>>{
          _DartEditorActionIntent: CallbackAction<_DartEditorActionIntent>(
            onInvoke: (intent) {
              _integration.executeAction(intent.actionId);
              return null;
            },
          ),
        },
        child: child,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    _grade = _texts.auth('editor.dartEditor');
    if (!_grade.isVisible) return const SizedBox.shrink();
    final theme = widget.theme;

    return Container(
      decoration: BoxDecoration(
        color: theme.editor.background,
        borderRadius: BorderRadius.circular(theme.editor.borderRadius),
        border: Border.all(
          color: theme.editor.border,
          width: theme.editor.borderWidth,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_settings.showToolbar) _buildToolbar(),
          Expanded(
            child: _wrapWithShortcuts(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (_settings.showLineNumbers) _buildGutter(),
                  Expanded(key: _editorKey, child: _buildEditor()),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Compact settings toolbar rendered at the top of the editor.
  Widget _buildToolbar() {
    final theme = widget.theme;
    final bg = theme.editor.background;
    final border = theme.editor.border;

    // Use theme-based colors for labels
    final labelColor = theme.editor.text.withValues(alpha: 0.7);
    final activeColor = theme.isDark ? Colors.lightBlueAccent : Colors.blue;
    // The way completion popups open, as a glyph in the toggle's caption.
    final popupArrow = _settings.popupPreferBelow ? '↓' : '↑';

    Widget toggle(
      String label,
      bool value,
      ValueChanged<bool> onChanged, {
      required String tooltip,
      required TomAuthState grade,
    }) {
      if (!grade.isVisible) return const SizedBox.shrink();
      return Tooltip(
        message: grade.isInteractive ? tooltip : _notPermitted,
        child: InkWell(
          borderRadius: BorderRadius.circular(4),
          onTap: grade.isInteractive ? () => onChanged(!value) : null,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  value ? Icons.toggle_on : Icons.toggle_off,
                  size: 18,
                  color: value ? activeColor : labelColor,
                ),
                const SizedBox(width: 3),
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 11,
                    color: value ? activeColor : labelColor,
                    fontFamily: theme.font.fontFamily,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Container(
      decoration: BoxDecoration(
        color: bg,
        border: Border(bottom: BorderSide(color: border)),
        borderRadius: BorderRadius.only(
          topLeft: Radius.circular(theme.editor.borderRadius - 1),
          topRight: Radius.circular(theme.editor.borderRadius - 1),
        ),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      child: Row(
        children: [
          // Toggles scroll horizontally so the toolbar never overflows on a
          // narrow editor; the Open Reference button stays pinned at the right.
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  // Auto-complete
                  if (_settings.showAutoCompleteToggle) ...[
                    toggle(
                      _texts.text('toolbar.autoCompleteButton.label'),
                      _settings.autoCompleteEnabled,
                      (v) => _updateSettings(
                          _settings.copyWith(autoCompleteEnabled: v)),
                      tooltip:
                          _texts.text('toolbar.autoCompleteButton.tooltip'),
                      grade: _texts.auth('toolbar.autoCompleteButton'),
                    ),
                    const SizedBox(width: 4),
                  ],
                  // Error group
                  if (_settings.showErrorToggles) ...[
                    toggle(
                      _texts.text('toolbar.errorMarkersButton.label'),
                      _settings.showErrorMarkers,
                      (v) => _updateSettings(
                          _settings.copyWith(showErrorMarkers: v)),
                      tooltip:
                          _texts.text('toolbar.errorMarkersButton.tooltip'),
                      grade: _texts.auth('toolbar.errorMarkersButton'),
                    ),
                    toggle(
                      _texts.text('toolbar.errorTooltipsButton.label'),
                      _settings.showErrorTooltips,
                      (v) => _updateSettings(
                          _settings.copyWith(showErrorTooltips: v)),
                      tooltip:
                          _texts.text('toolbar.errorTooltipsButton.tooltip'),
                      grade: _texts.auth('toolbar.errorTooltipsButton'),
                    ),
                    const SizedBox(width: 4),
                  ],
                  // Warning group
                  if (_settings.showWarningToggles) ...[
                    toggle(
                      _texts.text('toolbar.warningMarkersButton.label'),
                      _settings.showWarningMarkers,
                      (v) => _updateSettings(
                          _settings.copyWith(showWarningMarkers: v)),
                      tooltip:
                          _texts.text('toolbar.warningMarkersButton.tooltip'),
                      grade: _texts.auth('toolbar.warningMarkersButton'),
                    ),
                    toggle(
                      _texts.text('toolbar.warningTooltipsButton.label'),
                      _settings.showWarningTooltips,
                      (v) => _updateSettings(
                          _settings.copyWith(showWarningTooltips: v)),
                      tooltip:
                          _texts.text('toolbar.warningTooltipsButton.tooltip'),
                      grade: _texts.auth('toolbar.warningTooltipsButton'),
                    ),
                    const SizedBox(width: 4),
                  ],
                  // Info group
                  if (_settings.showInfoToggles) ...[
                    toggle(
                      _texts.text('toolbar.infoMarkersButton.label'),
                      _settings.showInfoMarkers,
                      (v) => _updateSettings(
                          _settings.copyWith(showInfoMarkers: v)),
                      tooltip: _texts.text('toolbar.infoMarkersButton.tooltip'),
                      grade: _texts.auth('toolbar.infoMarkersButton'),
                    ),
                    toggle(
                      _texts.text('toolbar.infoTooltipsButton.label'),
                      _settings.showInfoTooltips,
                      (v) => _updateSettings(
                          _settings.copyWith(showInfoTooltips: v)),
                      tooltip:
                          _texts.text('toolbar.infoTooltipsButton.tooltip'),
                      grade: _texts.auth('toolbar.infoTooltipsButton'),
                    ),
                    const SizedBox(width: 4),
                  ],
                  // Popup position preference
                  if (_settings.showPopupPositionToggle)
                    toggle(
                      _texts.text(
                        'toolbar.popupPositionButton.label',
                        params: {'arrow': popupArrow},
                      ),
                      _settings.popupPreferBelow,
                      (v) => _updateSettings(
                          _settings.copyWith(popupPreferBelow: v)),
                      tooltip:
                          _texts.text('toolbar.popupPositionButton.tooltip'),
                      grade: _texts.auth('toolbar.popupPositionButton'),
                    ),
                ],
              ),
            ),
          ),
          // Open Reference button
          if (_settings.showOpenReferenceButton &&
              widget.onCompletionRequest != null &&
              _texts.auth('toolbar.openReferenceButton').isVisible)
            Tooltip(
              message: _texts.auth('toolbar.openReferenceButton').isInteractive
                  ? _texts.text('toolbar.openReferenceButton.tooltip')
                  : _notPermitted,
              child: InkWell(
                borderRadius: BorderRadius.circular(4),
                onTap: _texts.auth('toolbar.openReferenceButton').isInteractive
                    ? _showApiReference
                    : null,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.menu_book_outlined,
                        size: 15,
                        color: labelColor,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        _texts.text('toolbar.openReferenceButton.label'),
                        style: TextStyle(
                          fontSize: 11,
                          color: labelColor,
                          fontFamily: theme.font.fontFamily,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildGutter() {
    final theme = widget.theme;
    final lineCount = widget.controller.lineCount;
    final filtered = _filteredErrors;
    final errorLines =
        filtered.where((e) => e.isError).map((e) => e.line).toSet();
    final warningLines =
        filtered.where((e) => e.isWarning).map((e) => e.line).toSet();
    final fontSize = theme.font.fontSize;
    final lineHeight = _lineHeight;

    // DEBUG: measure actual first-line offset in both gutter and editor
    final editorTP = TextPainter(
      text: TextSpan(
        text: 'X',
        style: TextStyle(
          fontFamily: theme.font.fontFamily,
          fontSize: fontSize,
          height: theme.font.lineHeight,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final gutterTP = TextPainter(
      text: TextSpan(
        text: '1',
        style: TextStyle(
          fontFamily: theme.font.fontFamily,
          fontSize: fontSize - 2,
          height: lineHeight / (fontSize - 2),
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    debugPrint('[Gutter] editorTP: height=${editorTP.height}, '
        'baseline=${editorTP.computeDistanceToActualBaseline(TextBaseline.alphabetic)}, '
        'preferredLineHeight=${editorTP.preferredLineHeight}');
    debugPrint('[Gutter] gutterTP: height=${gutterTP.height}, '
        'baseline=${gutterTP.computeDistanceToActualBaseline(TextBaseline.alphabetic)}, '
        'preferredLineHeight=${gutterTP.preferredLineHeight}');
    debugPrint(
        '[Gutter] lineHeight=$lineHeight, contentPadding=${theme.editor.contentPadding}');
    editorTP.dispose();
    gutterTP.dispose();

    return Container(
      width: theme.editor.gutterWidth,
      decoration: BoxDecoration(
        color: theme.editor.gutter,
        borderRadius: BorderRadius.only(
          topLeft: Radius.circular(theme.editor.borderRadius - 1),
          bottomLeft: Radius.circular(theme.editor.borderRadius - 1),
        ),
      ),
      child: ScrollConfiguration(
        behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
        child: ListView.builder(
          controller: _gutterScrollController,
          itemCount: lineCount,
          itemExtent: lineHeight,
          padding: EdgeInsets.only(
            top: theme.editor.contentPadding - 5, // DEBUG: trying -5
          ),
          itemBuilder: (context, index) {
            final lineNum = index + 1;
            final hasError = errorLines.contains(lineNum);
            final hasWarning = warningLines.contains(lineNum) && !hasError;

            return Material(
              color: hasError
                  ? theme.diagnostics.errorBackground
                  : hasWarning
                      ? theme.diagnostics.warningBackground
                      : theme.editor.gutter,
              child: InkWell(
                onTap: () {
                  final lineErrors = EditorDiagnosticsUtils.diagnosticsForLine(
                      _filteredErrors, lineNum);
                  if (lineErrors.isNotEmpty) {
                    widget.onErrorTap?.call(lineErrors.first);
                  }
                },
                child: MouseRegion(
                  onEnter: (event) {
                    final lineErrors =
                        EditorDiagnosticsUtils.diagnosticsForLine(
                      _filteredErrors,
                      lineNum,
                    );
                    if (lineErrors.isEmpty) return;

                    final tooltipEnabled = lineErrors.any(
                      (d) =>
                          (d.isError && _settings.showErrorTooltips) ||
                          (d.isWarning && _settings.showWarningTooltips) ||
                          (d.isInfo && _settings.showInfoTooltips),
                    );
                    if (!tooltipEnabled) return;
                    _showLineTooltip(lineErrors, event.position);
                  },
                  onExit: (_) => _hideTooltip(),
                  child: Container(
                    height: lineHeight,
                    padding: const EdgeInsets.only(right: 8),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      crossAxisAlignment: CrossAxisAlignment.baseline,
                      textBaseline: TextBaseline.alphabetic,
                      children: [
                        if (hasError)
                          Icon(
                            Icons.error,
                            size: 12,
                            color: theme.diagnostics.error,
                          )
                        else if (hasWarning)
                          Icon(
                            Icons.warning,
                            size: 12,
                            color: theme.diagnostics.warning,
                          ),
                        const SizedBox(width: 4),
                        Text(
                          '$lineNum',
                          style: TextStyle(
                            fontFamily: theme.font.fontFamily,
                            fontSize: fontSize - 2,
                            height: lineHeight / (fontSize - 2),
                            color: hasError
                                ? theme.diagnostics.error
                                : hasWarning
                                    ? theme.diagnostics.warning
                                    : theme.editor.lineNumber,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildEditor() {
    final theme = widget.theme;
    final fontSize = theme.font.fontSize;
    final lineHeight = _lineHeight;

    return Scrollbar(
      controller: _scrollController,
      thumbVisibility: true,
      child: MouseRegion(
        onHover: _onHover,
        onExit: _onExit,
        child: Stack(
          children: [
            // Main text field
            // The controller keeps the history; Flutter's own text undo is off.
            ForgeEditorOwnsUndo(
              child: TextField(
                controller: _textController,
                focusNode: _focusNode,
                scrollController: _scrollController,
                maxLines: null,
                expands: true,
                readOnly: _readOnly,
                style: TextStyle(
                  fontFamily: theme.font.fontFamily,
                  fontSize: fontSize,
                  color: theme.editor.text,
                  height: theme.font.lineHeight,
                ),
                cursorColor: theme.editor.cursor,
                decoration: InputDecoration(
                  hintText: widget.placeholder ??
                      _texts.text('editor.codeField.hint'),
                  hintStyle: TextStyle(color: theme.editor.placeholder),
                  contentPadding: EdgeInsets.all(theme.editor.contentPadding),
                  border: InputBorder.none,
                  isDense: true,
                ),
                contextMenuBuilder: (context, editableTextState) =>
                    const SizedBox.shrink(),
                inputFormatters: [_SmartIndentFormatter()],
              ),
            ),

            // Error underlines overlay
            if (_filteredErrors.isNotEmpty)
              Positioned.fill(
                child: IgnorePointer(
                  child: CustomPaint(
                    painter: _ErrorUnderlinePainter(
                      errors: _filteredErrors,
                      code: widget.controller.userCode,
                      fontSize: fontSize,
                      fontFamily: theme.font.fontFamily,
                      lineHeight: lineHeight,
                      errorColor: theme.diagnostics.error,
                      warningColor: theme.diagnostics.warning,
                      infoColor: theme.diagnostics.info,
                      padding: EdgeInsets.all(theme.editor.contentPadding),
                      charWidthRatio: theme.font.charWidthRatio,
                      scrollOffset: _scrollOffset,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Code completion popup widget.
class _CompletionPopup extends StatefulWidget {
  final List<CompletionItem> items;
  final int selectedIndex;

  /// Global screen coordinates of the bottom of the cursor line.
  final Offset anchorBelow;

  /// Height of one editor line (used to flip popup above when needed).
  final double lineHeight;

  /// Whether the popup prefers to appear below the cursor.
  final bool preferBelow;
  final DartEditorTheme theme;
  final int maxItems;
  final Function(CompletionItem) onSelect;

  const _CompletionPopup({
    required this.items,
    required this.selectedIndex,
    required this.anchorBelow,
    required this.lineHeight,
    required this.preferBelow,
    required this.theme,
    required this.maxItems,
    required this.onSelect,
  });

  @override
  State<_CompletionPopup> createState() => _CompletionPopupState();
}

class _CompletionPopupState extends State<_CompletionPopup> {
  final ScrollController _scrollController = ScrollController();

  double get _itemHeight => widget.theme.tooltip.completionItemHeight;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scrollToSelected();
    });
  }

  @override
  void didUpdateWidget(_CompletionPopup oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selectedIndex != widget.selectedIndex) {
      _scrollToSelected();
    }
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _scrollToSelected() {
    if (!_scrollController.hasClients) return;

    final visibleCount = math.min(widget.items.length, widget.maxItems);
    final viewportHeight = visibleCount * _itemHeight;
    final selectedTop = widget.selectedIndex * _itemHeight;
    final selectedBottom = selectedTop + _itemHeight;

    final currentScroll = _scrollController.offset;
    final currentBottom = currentScroll + viewportHeight;

    if (selectedTop < currentScroll) {
      _scrollController.animateTo(
        selectedTop,
        duration: const Duration(milliseconds: 100),
        curve: Curves.easeOut,
      );
    } else if (selectedBottom > currentBottom) {
      _scrollController.animateTo(
        selectedBottom - viewportHeight,
        duration: const Duration(milliseconds: 100),
        curve: Curves.easeOut,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final tooltipStyle = widget.theme.tooltip;
    final visibleCount = math.min(widget.items.length, widget.maxItems);
    final popupHeight = visibleCount * _itemHeight + 8.0;

    // Smart adaptive positioning: prefer one side, flip if not enough room.
    final screenHeight = MediaQuery.of(context).size.height;
    final spaceBelow = screenHeight - widget.anchorBelow.dy;
    final spaceAbove = widget.anchorBelow.dy - widget.lineHeight;
    final placeBelow = widget.preferBelow
        ? (spaceBelow >= popupHeight || spaceAbove < popupHeight)
        : (spaceAbove < popupHeight);
    final popupTop = placeBelow
        ? widget.anchorBelow.dy
        : widget.anchorBelow.dy - widget.lineHeight - popupHeight;

    return Positioned(
      left: widget.anchorBelow.dx,
      top: popupTop,
      child: Material(
        color: Colors.transparent,
        child: Container(
          width: tooltipStyle.completionWidth,
          height: popupHeight,
          decoration: BoxDecoration(
            color: tooltipStyle.background,
            border: Border.all(color: tooltipStyle.border),
            borderRadius: BorderRadius.circular(tooltipStyle.borderRadius),
            boxShadow: tooltipStyle.shadow != null
                ? [tooltipStyle.shadow!]
                : [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.3),
                      blurRadius: 8,
                      offset: const Offset(0, 4),
                    ),
                  ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(tooltipStyle.borderRadius),
            child: ListView.builder(
              controller: _scrollController,
              padding: const EdgeInsets.symmetric(vertical: 4),
              itemCount: widget.items.length,
              itemExtent: _itemHeight,
              itemBuilder: (context, index) {
                final item = widget.items[index];
                final isSelected = index == widget.selectedIndex;

                return _CompletionItemWidget(
                  item: item,
                  isSelected: isSelected,
                  theme: widget.theme,
                  onTap: () => widget.onSelect(item),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

/// Individual completion item widget.
class _CompletionItemWidget extends StatelessWidget {
  final CompletionItem item;
  final bool isSelected;
  final DartEditorTheme theme;
  final VoidCallback onTap;

  const _CompletionItemWidget({
    required this.item,
    required this.isSelected,
    required this.theme,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = theme.isDark;
    // Use theme selection color directly; it already differs per dark/light theme.
    final backgroundColor =
        isSelected ? theme.editor.selection : Colors.transparent;

    return InkWell(
      onTap: onTap,
      child: Container(
        height: theme.tooltip.completionItemHeight,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        color: backgroundColor,
        child: Row(
          children: [
            Icon(item.icon, size: 16, color: item.colorFor(isDark)),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                item.label,
                style: TextStyle(
                  fontSize: 13,
                  color: theme.editor.text,
                  fontFamily: theme.font.fontFamily,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (item.detail != null)
              Text(
                item.detail!,
                style: TextStyle(
                  fontSize: 11,
                  color: theme.editor.text.withValues(alpha: 0.5),
                ),
                overflow: TextOverflow.ellipsis,
              ),
          ],
        ),
      ),
    );
  }
}

/// Error tooltip widget shown on hover.
class _ErrorTooltip extends StatelessWidget {
  final CodeError error;
  final Offset position;
  final DartEditorTheme theme;

  /// Where the error is, worded by the editor from its texts.
  final String lineText;

  const _ErrorTooltip({
    required this.error,
    required this.position,
    required this.theme,
    required this.lineText,
  });

  @override
  Widget build(BuildContext context) {
    final tooltipStyle = theme.tooltip;
    final diagColors = theme.diagnostics;

    final severityColor = error.isError
        ? diagColors.error
        : error.isWarning
            ? diagColors.warning
            : diagColors.info;

    final severityIcon = error.isError
        ? Icons.error
        : error.isWarning
            ? Icons.warning
            : Icons.info;

    return Positioned(
      left: position.dx,
      top: position.dy + 20,
      child: Material(
        color: Colors.transparent,
        child: Container(
          constraints: BoxConstraints(maxWidth: tooltipStyle.maxWidth),
          decoration: BoxDecoration(
            color: tooltipStyle.background,
            border: Border.all(color: tooltipStyle.border),
            borderRadius: BorderRadius.circular(tooltipStyle.borderRadius),
            boxShadow:
                tooltipStyle.shadow != null ? [tooltipStyle.shadow!] : [],
          ),
          padding: tooltipStyle.padding,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(severityIcon, size: 16, color: severityColor),
                  const SizedBox(width: 6),
                  // A long diagnostic code, or a long wording of the place,
                  // shortens instead of overflowing the tooltip's width.
                  Flexible(
                    child: Text(
                      error.code,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: severityColor,
                        fontWeight: FontWeight.bold,
                        fontSize: 12,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      lineText,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: tooltipStyle.text.withValues(alpha: 0.6),
                        fontSize: 11,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                error.message,
                style: TextStyle(color: tooltipStyle.text, fontSize: 13),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Custom formatter for smart indentation.
class _SmartIndentFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    if (newValue.text.length == oldValue.text.length + 1) {
      final insertedChar = newValue.text[newValue.selection.start - 1];
      if (insertedChar == '\n') {
        return _handleNewline(oldValue, newValue);
      }
    }
    return newValue;
  }

  TextEditingValue _handleNewline(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final cursorPos = newValue.selection.start;
    final textBefore = newValue.text.substring(0, cursorPos);

    final lastNewline = textBefore.lastIndexOf('\n', cursorPos - 2);
    final previousLineStart = lastNewline + 1;
    final previousLine = textBefore.substring(previousLineStart, cursorPos - 1);

    final indent = _getIndent(previousLine);
    final extraIndent = previousLine.trimRight().endsWith('{') ? '  ' : '';

    final newText = newValue.text.substring(0, cursorPos) +
        indent +
        extraIndent +
        newValue.text.substring(cursorPos);

    return TextEditingValue(
      text: newText,
      selection: TextSelection.collapsed(
        offset: cursorPos + indent.length + extraIndent.length,
      ),
    );
  }

  String _getIndent(String line) {
    final match = RegExp(r'^(\s*)').firstMatch(line);
    return match?.group(1) ?? '';
  }
}

/// Painter for error underlines (squiggly lines).
class _ErrorUnderlinePainter extends CustomPainter {
  final List<CodeError> errors;
  final String code;
  final double fontSize;
  final String fontFamily;
  final double lineHeight;
  final Color errorColor;
  final Color warningColor;
  final Color infoColor;
  final EdgeInsets padding;
  final double charWidthRatio;
  final double scrollOffset;

  _ErrorUnderlinePainter({
    required this.errors,
    required this.code,
    required this.fontSize,
    required this.fontFamily,
    required this.lineHeight,
    required this.errorColor,
    required this.warningColor,
    required this.infoColor,
    required this.padding,
    this.charWidthRatio = 0.6,
    required this.scrollOffset,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (errors.isEmpty || code.isEmpty) return;

    final lines = code.split('\n');
    final lineStartOffsets = <int>[];
    var runningOffset = 0;
    for (final line in lines) {
      lineStartOffsets.add(runningOffset);
      runningOffset += line.length + 1;
    }

    for (final error in errors) {
      if (error.line < 1) continue;

      final color = error.isError
          ? errorColor
          : error.isWarning
              ? warningColor
              : infoColor;

      final y = padding.top +
          (error.line - 1) * lineHeight +
          lineHeight -
          4 -
          scrollOffset;

      if (y < -10 || y > size.height + 10) continue;

      final lineIndex = error.line - 1;
      final lineText = lineIndex < lines.length ? lines[lineIndex] : '';
      final lineStartOffset =
          lineIndex >= 0 && lineIndex < lineStartOffsets.length
              ? lineStartOffsets[lineIndex]
              : 0;
      final offsetInLine = error.offset - lineStartOffset;
      final baseOffset = offsetInLine >= 0 ? offsetInLine : error.column;
      final targetOffset =
          math.max(0, baseOffset + _diagnosticColumnBias(error));

      final clampedPrefixOffset = math.min(targetOffset, lineText.length);
      final startPrefix = lineText.substring(0, clampedPrefixOffset);
      final trailingOffsetColumns = math.max(0, targetOffset - lineText.length);

      final startX = padding.left +
          _measureTextWidth(startPrefix) +
          trailingOffsetColumns * _characterAdvance;

      final availableLength = math.max(
          0, math.min(error.length, lineText.length - clampedPrefixOffset));
      final endX = availableLength > 0
          ? startX +
              math.max(
                _measureTextWidth(
                  lineText.substring(
                    clampedPrefixOffset,
                    clampedPrefixOffset + availableLength,
                  ),
                ),
                4.0,
              )
          : startX + math.max(_characterAdvance, 4.0);

      _drawSquigglyLine(canvas, startX, endX, y, color);
    }
  }

  int _diagnosticColumnBias(CodeError error) {
    final code = error.code.toLowerCase();
    if (code.contains('expected') || code.contains('missing')) {
      return 1;
    }
    return 0;
  }

  double _measureTextWidth(String text) {
    if (text.isEmpty) return 0;
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          fontSize: fontSize,
          fontFamily: fontFamily,
          height: 1.0,
        ),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();
    return painter.width;
  }

  double get _characterAdvance {
    final measured = _measureTextWidth('m');
    if (measured > 0) return measured;
    return fontSize * charWidthRatio;
  }

  void _drawSquigglyLine(
    Canvas canvas,
    double startX,
    double endX,
    double y,
    Color color,
  ) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.5
      ..style = PaintingStyle.stroke;

    final path = Path();
    path.moveTo(startX, y);

    const wavelength = 4.0;
    const amplitude = 2.0;
    var x = startX;
    var up = true;

    while (x < endX) {
      x += wavelength / 2;
      final nextY = y + (up ? -amplitude : amplitude);
      path.lineTo(math.min(x, endX), nextY);
      up = !up;
    }

    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(_ErrorUnderlinePainter oldDelegate) {
    return errors != oldDelegate.errors ||
        code != oldDelegate.code ||
        scrollOffset != oldDelegate.scrollOffset;
  }
}

/// Represents a state in the undo/redo history.

/// API Reference popup widget that covers 90% of the editor.
class _ApiReferencePopup extends StatefulWidget {
  /// The editor's words: a dialog is a new route, not below the editor.
  final TomTexts texts;
  final List<CompletionItem> items;
  final DartEditorTheme theme;
  final VoidCallback onClose;

  const _ApiReferencePopup({
    required this.texts,
    required this.items,
    required this.theme,
    required this.onClose,
  });

  @override
  State<_ApiReferencePopup> createState() => _ApiReferencePopupState();
}

class _ApiReferencePopupState extends State<_ApiReferencePopup> {
  TomTexts get _texts => widget.texts;

  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocusNode = FocusNode();
  List<CompletionItem> _filteredItems = [];
  CompletionItem? _selectedItem;
  MemberInfo? _selectedMember;
  List<String> _packages = [];
  String? _selectedPackage;

  @override
  void initState() {
    super.initState();
    _filteredItems = widget.items;
    _searchController.addListener(_onSearchChanged);
    // Extract unique packages from items - only real packages (dart: or package:), excluding private (with _)
    final packageSet = <String>{};
    for (final item in widget.items) {
      final detail = item.detail;
      if (detail != null &&
          detail.isNotEmpty &&
          (detail.startsWith('dart:') || detail.startsWith('package:')) &&
          !detail.contains(':_')) {
        packageSet.add(detail);
      }
    }
    _packages = packageSet.toList()..sort();
    // Focus search field after build
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _searchFocusNode.requestFocus();
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    _searchFocusNode.dispose();
    super.dispose();
  }

  void _onSearchChanged() {
    final query = _searchController.text;
    final queryLower = query.toLowerCase();
    setState(() {
      if (query.isEmpty) {
        _filteredItems = widget.items;
        // Don't change _selectedPackage from dropdown interaction
      } else if (query.startsWith('package:') || query.startsWith('dart:')) {
        // Filter by package/dart: prefix in detail field
        // Support "dart:core map" to filter "map" within dart:core
        final parts = query.split(RegExp(r'\s+'));
        final packageFilter = parts[0].toLowerCase();
        final nameFilter =
            parts.length > 1 ? parts.sublist(1).join(' ').toLowerCase() : '';

        // Update selectedPackage only if it's an exact match in our packages list
        final exactMatch = _packages.firstWhere(
          (p) => p.toLowerCase() == packageFilter,
          orElse: () => '',
        );
        _selectedPackage = exactMatch.isNotEmpty ? exactMatch : null;

        var filtered = widget.items
            .where(
              (item) =>
                  item.detail != null &&
                  item.detail!.toLowerCase().startsWith(packageFilter),
            )
            .toList();

        // If there's a second word, filter by name within the package
        if (nameFilter.isNotEmpty) {
          final startsWithItems = <CompletionItem>[];
          final containsItems = <CompletionItem>[];

          for (final item in filtered) {
            final labelLower = item.label.toLowerCase();
            if (labelLower.startsWith(nameFilter)) {
              startsWithItems.add(item);
            } else if (labelLower.contains(nameFilter)) {
              containsItems.add(item);
            }
          }

          filtered = [...startsWithItems, ...containsItems];
        }

        _filteredItems = filtered;
      } else {
        // Normal search: prioritize startsWith, then contains
        _selectedPackage = null;
        final startsWithItems = <CompletionItem>[];
        final containsItems = <CompletionItem>[];

        for (final item in widget.items) {
          final labelLower = item.label.toLowerCase();
          if (labelLower.startsWith(queryLower)) {
            startsWithItems.add(item);
          } else if (labelLower.contains(queryLower)) {
            containsItems.add(item);
          }
        }

        _filteredItems = [...startsWithItems, ...containsItems];
      }
      // Clear selection if selected item is filtered out
      if (_selectedItem != null && !_filteredItems.contains(_selectedItem)) {
        _selectedItem = null;
        _selectedMember = null;
      }
    });
  }

  void _selectItem(CompletionItem item) {
    debugPrint(
      '[API REF] Selecting: ${item.label}, kind: ${item.kind}, isComposite: ${item.isCompositeType}, members: ${item.members?.length ?? 0}',
    );
    setState(() {
      _selectedItem = item;
      _selectedMember = null;
    });
  }

  void _selectMember(MemberInfo member) {
    setState(() {
      _selectedMember = member;
    });
  }

  void _selectPackage(String? package) {
    setState(() {
      _selectedPackage = package;
      if (package != null) {
        _searchController.text = '$package ';
        _searchController.selection = TextSelection.collapsed(
          offset: _searchController.text.length,
        );
      } else {
        _searchController.text = '';
      }
      _searchFocusNode.requestFocus();
    });
  }

  Future<void> _showPackageDialog(BuildContext context) async {
    // Capture theme before entering the async dialog builder.
    final theme = widget.theme;
    final selected = await showDialog<String?>(
      context: context,
      useRootNavigator: true, // Ensures dialog appears above all overlays
      barrierColor: Colors.black54,
      builder: (dialogContext) => Dialog(
        backgroundColor: theme.editor.gutter,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(theme.editor.borderRadius),
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 350, maxHeight: 500),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  border: Border(
                    bottom: BorderSide(color: theme.editor.border),
                  ),
                ),
                child: Text(
                  _texts.text('reference.packageDialog.title'),
                  style: TextStyle(
                    color: theme.editor.text,
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    ListTile(
                      dense: true,
                      title: Text(
                        _texts.text('reference.allPackagesText.label'),
                        style: TextStyle(
                          color: theme.editor.text.withValues(alpha: 0.7),
                        ),
                      ),
                      selected: _selectedPackage == null,
                      selectedTileColor: theme.editor.selection,
                      onTap: () => Navigator.of(dialogContext).pop(null),
                    ),
                    ..._packages.map(
                      (pkg) => ListTile(
                        dense: true,
                        title: Text(
                          pkg,
                          style: TextStyle(
                            color: theme.editor.text,
                            fontFamily: theme.font.fontFamily,
                            fontSize: 13,
                          ),
                        ),
                        selected: _selectedPackage == pkg,
                        selectedTileColor: theme.editor.selection,
                        onTap: () => Navigator.of(dialogContext).pop(pkg),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (selected != _selectedPackage) {
      _selectPackage(selected);
    }
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;
    final width = size.width * 0.9;
    final height = size.height * 0.9;

    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: EdgeInsets.zero,
      child: SizedBox(
        width: width,
        height: height,
        child: Material(
          elevation: 16,
          borderRadius: BorderRadius.circular(12),
          color: widget.theme.editor.background,
          child: Focus(
            autofocus: true,
            onKeyEvent: (node, event) {
              if (event is KeyDownEvent &&
                  event.logicalKey == LogicalKeyboardKey.escape) {
                widget.onClose();
                return KeyEventResult.handled;
              }
              return KeyEventResult.ignored;
            },
            child: Column(
              children: [
                // Header with search, package dropdown and close button
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: widget.theme.editor.gutter,
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(12),
                    ),
                  ),
                  child: Row(
                    children: [
                      // Package dropdown using Dialog (proper z-ordering)
                      InkWell(
                        onTap: () => _showPackageDialog(context),
                        borderRadius: BorderRadius.circular(4),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: widget.theme.editor.border,
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                _selectedPackage ??
                                    _texts.text(
                                        'reference.allPackagesText.label'),
                                style: TextStyle(
                                  color: _selectedPackage != null
                                      ? widget.theme.editor.text
                                      : widget.theme.editor.text.withValues(
                                          alpha: 0.7,
                                        ),
                                  fontSize: 13,
                                  fontFamily: _selectedPackage != null
                                      ? widget.theme.font.fontFamily
                                      : null,
                                ),
                              ),
                              const SizedBox(width: 4),
                              Icon(
                                Icons.arrow_drop_down,
                                color: widget.theme.editor.text.withValues(
                                  alpha: 0.7,
                                ),
                                size: 20,
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Icon(
                        Icons.search,
                        color: widget.theme.editor.text.withValues(alpha: 0.7),
                        size: 24,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextField(
                          controller: _searchController,
                          focusNode: _searchFocusNode,
                          style: TextStyle(
                            color: widget.theme.editor.text,
                            fontFamily: widget.theme.font.fontFamily,
                            fontSize: 16,
                          ),
                          decoration: InputDecoration(
                            hintText: _texts.text('reference.searchField.hint'),
                            hintStyle: TextStyle(
                              color: widget.theme.editor.text.withValues(
                                alpha: 0.5,
                              ),
                              fontSize: 16,
                            ),
                            border: InputBorder.none,
                            contentPadding: const EdgeInsets.symmetric(
                              vertical: 8,
                            ),
                            isDense: true,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Text(
                        '${_filteredItems.length} items',
                        style: TextStyle(
                          color: widget.theme.tooltip.text.withValues(
                            alpha: 0.6,
                          ),
                          fontSize: 13,
                        ),
                      ),
                      const SizedBox(width: 12),
                      IconButton(
                        icon: Icon(
                          Icons.close,
                          color: widget.theme.editor.text.withValues(
                            alpha: 0.7,
                          ),
                        ),
                        iconSize: 24,
                        onPressed: widget.onClose,
                        tooltip:
                            _texts.text('reference.closeIconButton.tooltip'),
                      ),
                    ],
                  ),
                ),
                // Results as badges
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  constraints: const BoxConstraints(maxHeight: 150),
                  decoration: BoxDecoration(
                    border: Border(
                      bottom: BorderSide(color: widget.theme.editor.border),
                    ),
                  ),
                  child: SingleChildScrollView(
                    child: Wrap(
                      spacing: 4,
                      runSpacing: 4,
                      children: _filteredItems.take(200).map((item) {
                        final isSelected = item == _selectedItem;
                        return InkWell(
                          onTap: () => _selectItem(item),
                          borderRadius: BorderRadius.circular(3),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: isSelected
                                  ? widget.theme.editor.selection
                                  : widget.theme.editor.border,
                              borderRadius: BorderRadius.circular(3),
                              border: isSelected
                                  ? Border.all(
                                      color: widget.theme.editor.selection
                                          .withValues(alpha: 0.7),
                                    )
                                  : null,
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  item.icon,
                                  size: 10,
                                  color: item.colorFor(true),
                                ),
                                const SizedBox(width: 3),
                                Text(
                                  item.label,
                                  style: TextStyle(
                                    color: item.colorFor(true),
                                    fontSize: 11,
                                    fontFamily: 'monospace',
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                ),
                // Details panel
                Expanded(
                  child: _selectedItem == null
                      ? Center(
                          child: Text(
                            _texts.text('reference.selectItemText.label'),
                            style: TextStyle(
                              color: widget.theme.tooltip.text.withValues(
                                alpha: 0.6,
                              ),
                              fontSize: 14,
                            ),
                          ),
                        )
                      : _buildDetailsPanel(_selectedItem!),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildDetailsPanel(CompletionItem item) {
    // Debug logging
    debugPrint(
      '[API REF] Selected: ${item.label}, kind: ${item.kind}, isComposite: ${item.isCompositeType}, members: ${item.members?.length ?? 0}',
    );
    // For composite types (class, enum, mixin, extension), show members panel + detail panel
    if (item.isCompositeType &&
        item.members != null &&
        item.members!.isNotEmpty) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Left panel: Members list
          Container(
            width: 250,
            decoration: BoxDecoration(
              border: Border(
                right: BorderSide(color: widget.theme.editor.border),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Type header
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(color: widget.theme.editor.gutter),
                  child: Row(
                    children: [
                      Icon(
                        item.icon,
                        size: 16,
                        color: item.colorFor(widget.theme.isDark),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          item.label,
                          style: TextStyle(
                            color: item.colorFor(widget.theme.isDark),
                            fontSize: 14,
                            fontFamily: widget.theme.font.fontFamily,
                            fontWeight: FontWeight.bold,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
                if (item.signature != null)
                  Padding(
                    padding: const EdgeInsets.all(8),
                    child: SelectableText(
                      item.signature!,
                      style: TextStyle(
                        color: widget.theme.editor.text.withValues(alpha: 0.7),
                        fontSize: 11,
                        fontFamily: widget.theme.font.fontFamily,
                      ),
                    ),
                  ),
                if (item.detail != null)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: Text(
                      item.detail!,
                      style: TextStyle(
                        color: widget.theme.tooltip.text.withValues(alpha: 0.6),
                        fontSize: 10,
                      ),
                    ),
                  ),
                Divider(color: widget.theme.editor.border, height: 1),
                // Members list
                Expanded(
                  child: ListView.builder(
                    padding: const EdgeInsets.all(4),
                    itemCount: item.members!.length,
                    itemBuilder: (context, index) {
                      final member = item.members![index];
                      final isSelected = member == _selectedMember;
                      return InkWell(
                        onTap: () => _selectMember(member),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: isSelected
                                ? widget.theme.editor.selection
                                : Colors.transparent,
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                _getMemberIcon(member.kind),
                                size: 14,
                                color: _getMemberColor(member.kind),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  member.name,
                                  style: TextStyle(
                                    color: _getMemberColor(member.kind),
                                    fontSize: 12,
                                    fontFamily: widget.theme.font.fontFamily,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
          // Right panel: Member details
          Expanded(
            child: _selectedMember == null
                ? Center(
                    child: Text(
                      _texts.text('reference.selectMemberText.label'),
                      style: TextStyle(
                        color: widget.theme.tooltip.text.withValues(alpha: 0.6),
                        fontSize: 14,
                      ),
                    ),
                  )
                : _buildMemberDetailsPanel(_selectedMember!),
          ),
        ],
      );
    }

    // For non-composite types, show single detail panel with signature
    return _buildSignaturePanel(item);
  }

  Widget _buildSignaturePanel(CompletionItem item) {
    final isDark = widget.theme.isDark;
    return Container(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Item header
          Row(
            children: [
              Icon(item.icon, size: 24, color: item.colorFor(isDark)),
              const SizedBox(width: 12),
              Expanded(
                child: SelectableText(
                  item.label,
                  style: TextStyle(
                    color: item.colorFor(isDark),
                    fontSize: 20,
                    fontFamily: widget.theme.font.fontFamily,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          // Kind badge
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: widget.theme.editor.border,
              borderRadius: BorderRadius.circular(4),
            ),
            child: Text(
              item.kind.name.toUpperCase(),
              style: TextStyle(
                color: widget.theme.editor.text.withValues(alpha: 0.7),
                fontSize: 11,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          // Signature
          if (item.signature != null) ...[
            const SizedBox(height: 16),
            Text(
              _texts.text('reference.signatureText.label'),
              style: TextStyle(
                color: widget.theme.editor.text.withValues(alpha: 0.7),
                fontSize: 13,
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: widget.theme.editor.background,
                borderRadius: BorderRadius.circular(4),
                border: Border.all(color: widget.theme.editor.border),
              ),
              child: SelectableText(
                item.signature!,
                style: TextStyle(
                  color: widget.theme.syntax.function,
                  fontSize: 14,
                  fontFamily: widget.theme.font.fontFamily,
                ),
              ),
            ),
          ],
          if (item.detail != null) ...[
            const SizedBox(height: 16),
            SelectableText(
              'Source: ${item.detail}',
              style: TextStyle(
                color: widget.theme.tooltip.text.withValues(alpha: 0.7),
                fontSize: 13,
              ),
            ),
          ],
          if (item.documentation != null) ...[
            const SizedBox(height: 16),
            Text(
              _texts.text('reference.documentationText.label'),
              style: TextStyle(
                color: widget.theme.editor.text.withValues(alpha: 0.7),
                fontSize: 13,
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: SingleChildScrollView(
                child: SelectableText(
                  item.documentation!,
                  style: TextStyle(
                    color: widget.theme.editor.text,
                    fontSize: 13,
                    fontFamily: widget.theme.font.fontFamily,
                  ),
                ),
              ),
            ),
          ],
          if (item.signature == null && item.documentation == null)
            Expanded(
              child: Center(
                child: Text(
                  _texts.text('reference.noInformationText.label'),
                  style: TextStyle(
                    color: widget.theme.tooltip.text.withValues(alpha: 0.5),
                    fontSize: 13,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildMemberDetailsPanel(MemberInfo member) {
    return Container(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Member header
          Row(
            children: [
              Icon(
                _getMemberIcon(member.kind),
                size: 24,
                color: _getMemberColor(member.kind),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: SelectableText(
                  member.name,
                  style: TextStyle(
                    color: _getMemberColor(member.kind),
                    fontSize: 20,
                    fontFamily: widget.theme.font.fontFamily,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          // Kind badge
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: widget.theme.editor.border,
              borderRadius: BorderRadius.circular(4),
            ),
            child: Text(
              member.kind.name.toUpperCase(),
              style: TextStyle(
                color: widget.theme.editor.text.withValues(alpha: 0.7),
                fontSize: 11,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          // Signature
          const SizedBox(height: 16),
          Text(
            _texts.text('reference.signatureText.label'),
            style: TextStyle(
              color: widget.theme.editor.text.withValues(alpha: 0.7),
              fontSize: 13,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 8),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: widget.theme.editor.background,
              borderRadius: BorderRadius.circular(4),
              border: Border.all(color: widget.theme.editor.border),
            ),
            child: SelectableText(
              member.signature,
              style: TextStyle(
                color: widget.theme.syntax.function,
                fontSize: 14,
                fontFamily: widget.theme.font.fontFamily,
              ),
            ),
          ),
          if (member.documentation != null) ...[
            const SizedBox(height: 16),
            Text(
              _texts.text('reference.documentationText.label'),
              style: TextStyle(
                color: widget.theme.editor.text.withValues(alpha: 0.7),
                fontSize: 13,
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: SingleChildScrollView(
                child: SelectableText(
                  member.documentation!,
                  style: TextStyle(
                    color: widget.theme.editor.text,
                    fontSize: 13,
                    fontFamily: widget.theme.font.fontFamily,
                  ),
                ),
              ),
            ),
          ],
          if (member.documentation == null) const Expanded(child: SizedBox()),
        ],
      ),
    );
  }

  IconData _getMemberIcon(CompletionKind kind) {
    return switch (kind) {
      CompletionKind.constructor => Icons.add_box,
      CompletionKind.method => Icons.functions_outlined,
      CompletionKind.getter => Icons.output,
      CompletionKind.setter => Icons.input,
      CompletionKind.property => Icons.account_tree,
      CompletionKind.constant => Icons.lock,
      CompletionKind.enumValue => Icons.tag,
      _ => Icons.code,
    };
  }

  Color _getMemberColor(CompletionKind kind) {
    return switch (kind) {
      CompletionKind.constructor ||
      CompletionKind.method =>
        widget.theme.syntax.function,
      CompletionKind.getter ||
      CompletionKind.setter ||
      CompletionKind.property =>
        widget.theme.syntax.variable,
      CompletionKind.constant ||
      CompletionKind.enumValue =>
        widget.theme.syntax.constant,
      _ => widget.theme.editor.text.withValues(alpha: 0.7),
    };
  }
}

/// Intent carrying a [ForgeAction] ID for the [Shortcuts]/[Actions] bridge.
class _DartEditorActionIntent extends Intent {
  final String actionId;
  const _DartEditorActionIntent(this.actionId);
}

// Legacy compatibility
typedef DartCodeTheme = DartEditorTheme;
