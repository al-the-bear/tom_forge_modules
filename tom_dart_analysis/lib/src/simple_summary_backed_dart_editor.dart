import 'package:tom_core_kernel_base/tom_core_kernel_base.dart' show TomScope;
import 'package:flutter/widgets.dart';
import 'package:tom_editors_shared/tom_editors_shared.dart'
    show forgeCaretAtChange;

import 'package:tom_dart_editor/tom_dart_editor.dart';

import 'summary_backed_dart_editor.dart';

/// Easy-to-embed Dart editor with built-in summary-backed analysis.
///
/// This widget manages its own [DartCodeController], so host code can stay
/// minimal when controller-level access is not required. With a
/// [historyHost] the code is a field of a larger document whose history the
/// host keeps (the external history mode): the field's edits, undo and redo
/// go to the host, and a new [initialCode] — the document undone or changed
/// elsewhere — is shown, not taken as a fresh load.
class SimpleSummaryBackedDartCodeEditor extends StatefulWidget {
  final String initialCode;
  final List<String> implicitImports;

  /// Registry scope (bundle) name. When set, analysis/completion resolve the
  /// shared parsed store from the registry instead of loading the
  /// [sdkSummaryAsset] / [packageSummaryAsset] bytes. [implicitImports] still
  /// drives this editor's display offset and is forwarded as the analysis
  /// override; the scope supplies the bridged surface + completion config.
  final String? scope;

  final String sdkSummaryAsset;
  final String packageSummaryAsset;
  final bool includeAllPackageCompletions;
  final List<String>? allowedPackagePrefixes;

  final bool readOnly;
  final String? placeholder;
  final ValueChanged<String>? onChanged;
  final Function(CodeError)? onErrorTap;
  final DartEditorTheme? theme;
  final DartEditorSettings settings;
  final ValueChanged<DartEditorSettings>? onSettingsChanged;

  final Duration analysisDebounce;
  final ValueChanged<List<CodeError>>? onErrorsChanged;

  /// The document's history, when the code is a field of a larger document.
  final DartCodeHistoryHost? historyHost;

  /// The highlighter; null: the analyzer-based [DartSyntaxHighlighter]
  /// (see [SummaryBackedDartCodeEditor.highlighter]).
  final SyntaxHighlighter? highlighter;

  SimpleSummaryBackedDartCodeEditor({
    super.key,
    this.initialCode = '',
    this.implicitImports = const [
      'dart:async',
      'dart:collection',
      'dart:math',
    ],
    this.scope,
    this.sdkSummaryAsset = 'assets/sdk_summary.sum',
    this.packageSummaryAsset = 'assets/packages.sum',
    this.includeAllPackageCompletions = false,
    this.allowedPackagePrefixes,
    this.readOnly = false,
    this.placeholder,
    this.onChanged,
    this.onErrorTap,
    this.theme,
    this.settings = const DartEditorSettings(),
    this.onSettingsChanged,
    this.analysisDebounce = const Duration(milliseconds: 500),
    this.onErrorsChanged,
    this.historyHost,
    this.highlighter,
  }) : constructionScope = TomScope.current;

  /// The scope the editor was constructed in: the Dart editor inside it is
  /// made there, so it reads `tom_dart_editor`'s words and grades where the
  /// host mounted them.
  final TomScope constructionScope;

  @override
  State<SimpleSummaryBackedDartCodeEditor> createState() =>
      _SimpleSummaryBackedDartCodeEditorState();
}

class _SimpleSummaryBackedDartCodeEditorState
    extends State<SimpleSummaryBackedDartCodeEditor> {
  late DartCodeController _controller;

  @override
  void initState() {
    super.initState();
    _controller = DartCodeController(
      initialCode: widget.initialCode,
      implicitImports: widget.implicitImports,
      historyHost: widget.historyHost,
    );
  }

  @override
  void didUpdateWidget(SimpleSummaryBackedDartCodeEditor oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (oldWidget.initialCode != widget.initialCode &&
        widget.initialCode != _controller.userCode) {
      if (_controller.historyHost != null) {
        _controller.showCode(
          widget.initialCode,
          selection:
              forgeCaretAtChange(_controller.userCode, widget.initialCode),
        );
      } else {
        _controller.replaceCode(widget.initialCode);
      }
    }

    final importsChanged =
        !_listEquals(oldWidget.implicitImports, widget.implicitImports);
    if (importsChanged) {
      _controller.implicitImports = widget.implicitImports;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return widget.constructionScope.runInScope(
      () => SummaryBackedDartCodeEditor(
        controller: _controller,
        scope: widget.scope,
        sdkSummaryAsset: widget.sdkSummaryAsset,
        packageSummaryAsset: widget.packageSummaryAsset,
        implicitImports: widget.implicitImports,
        includeAllPackageCompletions: widget.includeAllPackageCompletions,
        allowedPackagePrefixes: widget.allowedPackagePrefixes,
        readOnly: widget.readOnly,
        placeholder: widget.placeholder,
        onErrorTap: widget.onErrorTap,
        theme: widget.theme,
        settings: widget.settings,
        onSettingsChanged: widget.onSettingsChanged,
        analysisDebounce: widget.analysisDebounce,
        onErrorsChanged: widget.onErrorsChanged,
        onChanged: widget.onChanged,
        highlighter: widget.highlighter,
      ),
    );
  }

  bool _listEquals(List<String> a, List<String> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}
