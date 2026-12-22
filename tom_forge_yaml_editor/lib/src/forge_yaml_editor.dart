import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:tom_forge_core/tom_forge_core.dart';
import 'package:tom_editors_shared/tom_editors_shared.dart'
    show
        EditorCapabilities,
        EditorStateSnapshot,
        TextEditingContextImpl,
        ValidationSeverity,
        StandardEditingActions;
import 'package:tom_yaml_editor/tom_yaml_editor.dart';

import 'package:tom_forge_kit/tom_forge_kit.dart';

/// Adapter that wraps [YamlEditorController] + [YamlSchemaEditor] as a
/// [ForgeSchemaEditor].
///
/// While the user's authorization grades the editor `read`
/// ([authorizationReadOnly]) it takes no edit: the YAML editor runs in its
/// read-only mode (the tree's values and the source take no input, nothing
/// is dragged, undo and redo change nothing), its node actions and context
/// menu items that change the document are greyed out with the
/// not-permitted tooltip ([forgeNotPermittedTooltip]), every action that
/// changes the document is refused, and [capabilities] report it
/// read-only. Expanding, collapsing, selecting, copying, finding and
/// scrolling keep working; editing works again once the grade allows it.
class ForgeYamlEditor extends ForgeSchemaEditor
    implements ForgeTextOptionsReceiver, ForgeEditorOfType {
  @override
  String get editorTypeId => 'yaml';

  final YamlEditorController controller;
  final ForgeKitModule _module;
  final ForgeKitApi? _api;

  /// The scope the editor reads its texts in: its type's, else the one it
  /// was constructed in.
  final ForgeTextScope textScope;

  late final _title = ValueNotifier<String>(
    textScope.text('editors.yamlEditor.untitledText.label'),
  );
  final _titleExtension = ValueNotifier<String?>(null);
  final _stateStreamController = StreamController<void>.broadcast();
  ShellEditorIntegration? _integration;
  ForgeTextEditorOptions _options;
  ForgeDiagnosticCollection? _diagnosticCollection;

  /// The mode is the document's, shared by every view.
  bool get _isTextMode => controller.textMode;

  /// Tracks text-mode selection for action bar enablement.
  TextSelection _textModeSelection = const TextSelection.collapsed(offset: 0);

  /// Optional path to the directory containing JSON Schema files.
  ///
  /// When set, the adapter can resolve schemas from this location.
  /// Falls back to the editor-specific config map key `yamlSchemasPath`
  /// when not set via constructor.
  late final String? yamlSchemasPath;

  ForgeYamlEditor({
    required this.controller,
    required ForgeKitModule module,
    ForgeKitApi? api,
    ForgeTextEditorOptions options = const ForgeTextEditorOptions(),
    String? yamlSchemasPath,
    ForgeTextScope? textScope,
  }) : _module = module,
       _api = api,
       _options = options,
       textScope = textScope ?? ForgeTextScope() {
    // Resolve schemas path: constructor arg > editor config.
    // Guard: the module may not be activated yet (tests).
    String? configPath;
    final configApi = api ?? forgeKitApiOf(module);
    if (configApi != null) {
      configPath =
          configApi.getEditorSpecificConfig('yaml')['yamlSchemasPath']
              as String?;
    }
    this.yamlSchemasPath = yamlSchemasPath ?? configPath;
    controller.addListener(_onControllerChanged);
    authorizationReadOnly.addListener(_onAuthorizationChanged);

    if (controller.uri != null) {
      _title.value = controller.uri!.pathSegments.last;
    }
    if (controller.schema != null) {
      _titleExtension.value = controller.schema!.root.title;
    }

    // Push initial diagnostics.
    _updateDiagnostics();
  }

  // ── ForgeComponent ──

  @override
  ValueListenable<String> get title => _title;

  @override
  ValueListenable<String?> get titleExtension => _titleExtension;

  @override
  IconData get icon => const IconData(0xf037b, fontFamily: 'MaterialIcons'); // data_object

  @override
  ForgeComponentSizeHints get sizeHints => const ForgeComponentSizeHints();

  ForgeKitModule get module => _module;

  /// The API of the application this editor runs in: the one it was given,
  /// else the one its module was activated with ([forgeKitApiOf]); null
  /// while there is none, and the editor then works on its own (no
  /// application actions, settings or diagnostics).
  ForgeKitApi? get kitApi => _api ?? forgeKitApiOf(_module);

  @override
  Widget buildMain(BuildContext context) {
    if (kitApi case final api?) {
      _integration ??=
          ShellEditorIntegration(
              shellApi: api,
              editorId: 'yaml-editor-${uri.hashCode}',
              editorTypeId: 'yaml',
            )
            ..descriptors = [
              ...forgeYamlEditorScoped(
                textScope,
                () => YamlEditorActions.descriptors,
              ),
              ...StandardEditingActions.descriptors,
            ];
      _integration!.onContextChanged(
        TextEditingContextImpl.withValues(
          text: controller.yamlText,
          selections: const [TextSelection.collapsed(offset: 0)],
          isDirty: controller.isDirty.value,
          canUndo: _mayEdit && controller.canUndo,
          canRedo: _mayEdit && controller.canRedo,
        ),
      );
    }

    final theme = _buildThemeFromOptions();
    return ValueListenableBuilder<bool>(
      valueListenable: authorizationReadOnly,
      // The editor reads its words and grades below this adapter's scope.
      builder: (context, readOnly, _) => forgeYamlEditorScoped(
        textScope,
        () => YamlSchemaEditor(
          controller: controller,
          integration: _integration,
          theme: theme,
          readOnly: readOnly,
          readOnlyTooltip: readOnly ? forgeNotPermittedTooltip() : null,
          onTextModeSelectionChanged: _onTextModeSelectionChanged,
          onTextModeChanged: _onTextModeChanged,
        ),
      ),
    );
  }

  /// The grade changed: the action bar asks again what is enabled.
  void _onAuthorizationChanged() {
    _integration?.onContextChanged(
      TextEditingContextImpl.withValues(
        text: controller.yamlText,
        selections: [_textModeSelection],
        isDirty: controller.isDirty.value,
        canUndo: _mayEdit && controller.canUndo,
        canRedo: _mayEdit && controller.canRedo,
      ),
    );
    _stateStreamController.add(null);
  }

  /// Whether the user's grade lets them change the document.
  bool get _mayEdit => !authorizationReadOnly.value;

  void _onTextModeChanged(bool isTextMode) {
    _stateStreamController.add(null);
  }

  void _onTextModeSelectionChanged(TextSelection selection) {
    _textModeSelection = selection;
    // Push updated context so the shell fires onTextSelectionChanged.
    final integration = _integration;
    if (integration != null) {
      integration.onContextChanged(
        TextEditingContextImpl.withValues(
          text: controller.yamlText,
          selections: [selection],
          isDirty: controller.isDirty.value,
          canUndo: _mayEdit && controller.canUndo,
          canRedo: _mayEdit && controller.canRedo,
        ),
      );
    }
    _stateStreamController.add(null);
    // Note: The scaffold now listens to onStateChanged (above) instead of
    // onTextSelectionChanged, so manual notification is no longer needed.
  }

  ForgeTextEditorOptions get options => _options;

  @override
  void updateOptions(ForgeTextEditorOptions options) => _options = options;

  YamlEditorTheme _buildThemeFromOptions() {
    const base = YamlEditorTheme();
    final config =
        kitApi?.getEditorSpecificConfig('yaml') ?? const <String, dynamic>{};
    return YamlEditorTheme(
      colors: base.colors,
      structureColors: base.structureColors,
      fonts: YamlEditorFontSettings(
        keyFontFamily: _options.fontFamily ?? base.fonts.keyFontFamily,
        valueFontFamily: _options.fontFamily ?? base.fonts.valueFontFamily,
        keyFontSize: _options.fontSize ?? base.fonts.keyFontSize,
        valueFontSize: _options.fontSize ?? base.fonts.valueFontSize,
        lineHeight: _options.lineHeight ?? base.fonts.lineHeight,
      ),
      embeddedEditorStyle: base.embeddedEditorStyle,
      editorPadding: base.editorPadding,
      indentWidth:
          (config['indentWidth'] as num?)?.toDouble() ?? base.indentWidth,
      showTreeLines: (config['showTreeLines'] as bool?) ?? base.showTreeLines,
      showCollapseToggles:
          (config['showCollapseToggles'] as bool?) ?? base.showCollapseToggles,
      showAddButtons:
          (config['showAddButtons'] as bool?) ?? base.showAddButtons,
      showRemoveButtons:
          (config['showRemoveButtons'] as bool?) ?? base.showRemoveButtons,
      showInlineValidation:
          (config['showInlineValidation'] as bool?) ??
          base.showInlineValidation,
      collapsedPreviewLines:
          (config['collapsedPreviewLines'] as num?)?.toInt() ??
          base.collapsedPreviewLines,
    );
  }

  @override
  Widget buildCopy(BuildContext context) => buildMain(context);

  // ── ForgeEditor ──

  @override
  Uri get uri => controller.uri ?? Uri.parse('untitled:yaml');

  @override
  ValueListenable<bool> get isDirty => controller.isDirty;

  @override
  void markClean() {
    controller.markClean();
  }

  @override
  bool replaceContent(String content) {
    controller.replaceContent(content);
    return true;
  }

  @override
  String? getContent() => controller.sourceText;

  @override
  Map<String, dynamic>? saveState() {
    return {'schemaLabel': schemaLabel};
  }

  // ── EditorActionProvider ──

  /// Undo/redo are always available. Clipboard and line-editing actions
  /// are only supported when the editor is in text mode.
  @override
  Set<String> get supportedActionIds => _isTextMode
      ? StandardEditingActions.standardActionIds
      : const {
          StandardEditingActions.undoActionId,
          StandardEditingActions.redoActionId,
        };

  /// Adding and removing keys change the document.
  @override
  Set<String> get ownEditingActionIds => const {
    YamlEditorActions.addKeyActionId,
    YamlEditorActions.removeKeyActionId,
  };

  @override
  EditorCapabilities get capabilities => EditorCapabilities(
    hasTextBuffer: _isTextMode,
    supportsUndoRedo: true,
    supportsClipboard: _isTextMode,
    supportsLineEditing: _isTextMode,
    supportsSelection: _isTextMode,
    isReadOnly: authorizationReadOnly.value,
  );

  @override
  EditorStateSnapshot get stateSnapshot => EditorStateSnapshot(
    hasSelection:
        _isTextMode &&
        _textModeSelection.isValid &&
        !_textModeSelection.isCollapsed,
    hasContent: controller.yamlText.isNotEmpty,
    isEditable: _mayEdit,
    canUndo: _mayEdit && controller.canUndo,
    canRedo: _mayEdit && controller.canRedo,
    isTextMode: _isTextMode,
  );

  /// Whether [actionId] is refused because the user may only read the
  /// document: every action that changes or saves it.
  bool _refusedByGrade(String actionId) =>
      authorizationReadOnly.value && forgeEditorRefuses(this, actionId);

  @override
  bool isActionEnabled(String actionId) =>
      !_refusedByGrade(actionId) && super.isActionEnabled(actionId);

  @override
  bool executeAction(String actionId) {
    if (_refusedByGrade(actionId)) return false;
    final integration = _integration;
    if (integration == null) return false;
    return integration.executeAction(actionId);
  }

  @override
  Stream<void> get onStateChanged => _stateStreamController.stream;

  // ── ForgeSchemaEditor ──

  @override
  FileHandlingResult canHandleContent(Uri uri, List<int> bytes) {
    // Check if the content looks like YAML and optionally has a schema
    // that this editor can handle.
    try {
      final content = utf8.decode(bytes);
      // Accept any .yaml/.yml file.
      final ext = uri.path.split('.').last.toLowerCase();
      if (ext == 'yaml' || ext == 'yml') {
        // If we have a schema, check if the content is compatible.
        if (controller.schema != null) {
          return content.isNotEmpty
              ? FileHandlingResult.accept
              : FileHandlingResult.reject;
        }
        return FileHandlingResult.accept;
      }
      return FileHandlingResult.reject;
    } catch (_) {
      return FileHandlingResult.reject;
    }
  }

  @override
  String get schemaLabel =>
      controller.schema?.root.title ??
      textScope.text('editors.yamlEditor.schemaText.label');

  // ── Internal ──

  void _onControllerChanged() {
    final integration = _integration;
    if (integration != null) {
      integration.onContextChanged(
        TextEditingContextImpl.withValues(
          text: controller.yamlText,
          selections: const [TextSelection.collapsed(offset: 0)],
          isDirty: controller.isDirty.value,
          canUndo: _mayEdit && controller.canUndo,
          canRedo: _mayEdit && controller.canRedo,
        ),
      );
    }
    _stateStreamController.add(null);

    if (controller.uri != null) {
      _title.value = controller.uri!.pathSegments.last;
    }
    if (controller.schema != null) {
      _titleExtension.value = controller.schema!.root.title;
    }

    _updateDiagnostics();
  }

  /// Converts current validation/parse errors to [ForgeDiagnostic] and
  /// pushes them to the diagnostic manager via a named collection.
  void _updateDiagnostics() {
    final shell = kitApi;
    if (shell == null) return;

    final fileUri = controller.uri;
    if (fileUri == null) return;

    _diagnosticCollection ??= shell.diagnostics.createCollection('yaml-editor');

    final yamlText = controller.yamlText;
    final diagnostics = <ForgeDiagnostic>[];

    // Parse errors — extract line/column from YamlException span.
    try {
      loadYamlNode(yamlText);
    } catch (error) {
      var line = 0;
      var column = 0;
      if (error is YamlException && error.span != null) {
        line = error.span!.start.line; // 0-based
        column = error.span!.start.column; // 0-based
      }
      diagnostics.add(
        ForgeDiagnostic(
          uri: fileUri,
          range: ForgeTextRange(
            start: ForgeTextPosition(line: line, column: column),
            end: ForgeTextPosition(line: line, column: column + 1),
          ),
          message: error.toString(),
          severity: ForgeSeverity.error,
          source: 'yaml',
        ),
      );
      _diagnosticCollection!.set(fileUri, diagnostics);
      return;
    }

    // Schema validation errors — convert paths to line/column positions.
    final errors = controller.errors;
    if (errors.isNotEmpty) {
      final markers = SchemaMarkerGenerator.generate(
        yamlText: yamlText,
        errors: errors,
      );
      // Match markers back to errors by index (generated in same order).
      for (var i = 0; i < errors.length; i++) {
        final error = errors[i];
        final marker = i < markers.length ? markers[i] : null;
        final line = marker != null ? (marker.line ?? 1) - 1 : 0;
        final col = marker != null ? (marker.column ?? 1) - 1 : 0;
        diagnostics.add(
          ForgeDiagnostic(
            uri: fileUri,
            range: ForgeTextRange(
              start: ForgeTextPosition(line: line, column: col),
              end: ForgeTextPosition(line: line, column: col + 1),
            ),
            message: error.message,
            severity: _mapValidationSeverity(error.severity),
            source: 'yaml-schema',
            code: error.code,
          ),
        );
      }
    }

    _diagnosticCollection!.set(fileUri, diagnostics);
  }

  static ForgeSeverity _mapValidationSeverity(ValidationSeverity s) {
    return switch (s) {
      ValidationSeverity.error => ForgeSeverity.error,
      ValidationSeverity.warning => ForgeSeverity.warning,
      ValidationSeverity.info => ForgeSeverity.info,
    };
  }

  /// Release listeners.
  void dispose() {
    _stateStreamController.close();
    _integration?.dispose();
    controller.removeListener(_onControllerChanged);
    authorizationReadOnly.removeListener(_onAuthorizationChanged);
    // Clear diagnostics for this editor's file.
    final fileUri = controller.uri;
    if (fileUri != null) {
      _diagnosticCollection?.set(fileUri, const []);
    }
    _title.dispose();
    _titleExtension.dispose();
  }
}

/// Runs [body] in the scope `tom_yaml_editor` is mounted under below
/// [textScope]'s: `<adapter scope>.tom_yaml_editor`, where Tom Forge's hosts
/// mount the editor's texts and declarations, so every copy of the adapter
/// carries the editor's words with it.
T forgeYamlEditorScoped<T>(ForgeTextScope textScope, T Function() body) =>
    textScope.scope.runInScope(() => YamlEditorTexts.inPackageScope(body));
