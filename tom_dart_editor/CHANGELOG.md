# Changelog

<!-- Keep a Changelog repeats the section headings (Added, Changed, Fixed) under every version: duplicate headings are checked among siblings only. -->
<!-- markdownlint-configure-file { "MD024": { "siblings_only": true } } -->

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [0.2.1] - 2026-12-24

### Changed

- The error tooltip's place (`Line 2:3`) is the entry `tooltip.lineText`, read through the editor's texts like its other labels, instead of a label built in code (webwork darteditorline1).

## [0.2.0] - 2026-12-23

### Added

- **Texts and authorization** through Tom Core's text resources (`tom_dart_editor_en.json`, `tom_dart_editor_auth.json`): `DartCodeEditor` captures the scope it is constructed in (`constructionScope`) and reads its words there — the tool bar's toggles and Open Reference button, the code field's hint, the parameter help and the API reference dialog. A host constructs the editor in the scope it mounts the package under (Tom Forge's adapter below its own scope, Webwork at the root; `DartEditorTexts.inPackageScope`). Analyzer messages are shown as they come.
- **Elements and grades:** the tool bar's toggles and the Open Reference button are elements with their own grades (left out for none, inactive under the not-permitted text below full). The editor's own element `editor.dartEditor` (tagged `edit`) honours the read grade: none draws nothing, below full the editor is read-only; navigating, searching, selecting, copying and the view toggles keep working.
- `DartEditorActions`' factories and `descriptors` read their words under the scope they are called in (`descriptorsFor(texts)` takes them explicitly); `DartStandaloneIntegration` takes the editor's texts.

### Changed

- `DartCodeEditor` is no longer `const`.

- `DartCodeEditor.readOnly` holds for every change: the undo and redo
  actions and keys, cut, paste, the line actions and completion change
  nothing while it is set (cut copies nothing either), and an open completion
  closes when the editor is made read-only and inserts nothing.
- The Dart editor's own actions are this package's: `DartEditorActions`,
  `DartStandaloneIntegration` and `DartEditorDefaults` moved here from
  `tom_editors_shared` and are exported by `tom_dart_editor.dart`.
- The editor has no analyzer: `tom_dart_editor` no longer depends on
  `analyzer`. The summary-backed analysis (`SummaryBackedDartAnalysisAdapter`,
  `AnalysisDriverWithPackages`, `createAnalysisDriverWithPackages`,
  `ParsedSummaryModel`, `buildAnalysisDriver`), the summary scopes
  (`SummaryScopeRegistry`, `SummaryScope`, `SummaryScopeAsset`,
  `SummaryAssetBytesLoader`), the summary-backed editors
  (`SummaryBackedDartCodeEditor`, `SimpleSummaryBackedDartCodeEditor`) and the
  analyzer-based `DartSyntaxHighlighter` moved to the new plugin package
  `tom_dart_analysis`, with their tests and the
  summary documents.
- The highlighter is pluggable: `DartCodeEditor.highlighter` takes a
  `tom_text_highlight` `SyntaxHighlighter` (re-exported with
  `TokenHighlighter`, `HighlightToken`, `HighlightSpan`, `HighlightTheme`) and
  styles its token classes with the editor theme; without one it highlights
  with the new light, lexical `DartLightHighlighter`.
- `HighlightToken` (a kind with offset and length) is `DartHighlightToken`;
  `HighlightToken` is now `tom_text_highlight`'s (a token class with
  `[start, end)`).

### Added

- `DartLightHighlighter`: keywords, strings with interpolation, numbers,
  comments, annotations, rainbow brackets, without the analyzer;
  `registerDartCodeBlockHighlighting()` makes
  `highlighterForLanguage('dart')` answer it.
- `dartHighlightClass` (a kind's token class), `bracketPairsOf`,
  `dartBracketClassPrefix`, `dartBracketDepthOfClass`.

### Fixed

- Completion copies the items `onCompletionRequest` answers before sorting
  them, so an unmodifiable list no longer fails the completion.
- The diagnostic tooltip shortens a long diagnostic code instead of
  overflowing its width.
- `SummaryBackedDartCodeEditor` no longer re-analyses on every rebuild of its
  host. Without explicit `implicitImports` it compared the old widget's null
  with the new widget's fallback to the controller's imports, so each rebuild
  was a change; a host that rebuilds when the findings arrive analysed for
  ever and never settled.

## [0.1.0] - 2026-02-28

### Added

- Initial release of `tom_dart_editor`
- `DartCodeEditor` widget with full editing capabilities
- `DartCodeController` for managing code state and implicit imports
- `DartEditorTheme` with dark and light presets
- Syntax highlighting with rainbow brackets
- Code completion support with `CompletionItem`
- Error display with tooltips and gutter markers
- Settings toolbar with per-section visibility
- Undo/redo with debounced history
- Auto-indentation and bracket auto-close
- Summary-based analyzer integration for mobile/web
