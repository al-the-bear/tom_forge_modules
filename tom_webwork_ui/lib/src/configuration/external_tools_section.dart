/// Configuration's device group **External tools** (07_woneb11, the office
/// route's install help): every tool a module of the kit contributes
/// (`ForgeExternalToolsExtra` — LibreOffice from the office editor's
/// module), with what detection found, the path setting of this device
/// (`forge.tools.<id>.path` in the kit's state store; a path names one
/// machine, so it is never synced), *Check again*, and while the tool is not
/// usable the tool's own install help (`tom_tool_installer_ui`'s, through
/// `ForgeExternalTool.buildHelp`). The shell names no tool: a build without
/// the office editor shows none.
library;

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:tom_forge_kit/tom_forge_kit.dart'
    show
        ForgeExternalTool,
        ForgeExternalToolsExtra,
        ForgeKitApi,
        ForgeKitModuleExtras,
        ForgeKitPreferences,
        ForgeTextScope,
        ForgeToolCopy,
        ForgeToolState,
        forgeKitModulesOf;

import '../content/attachment.dart' show webworkUiScope;
import '../shell/app_state.dart';

/// The external tools [api]'s modules contribute, by their order.
List<ForgeExternalTool> webworkExternalTools(ForgeKitApi api) {
  final modules = forgeKitModulesOf(api)?.allKitModules ?? const [];
  return [
    for (final module in modules)
      for (final extra in module.extras)
        if (extra.kind == ForgeExternalToolsExtra.kindId)
          ...(extra.value as List<ForgeExternalTool>),
  ]..sort((a, b) => a.order.compareTo(b.order));
}

/// The External tools group.
class WebworkExternalToolsSettingsSection extends StatelessWidget {
  const WebworkExternalToolsSettingsSection({super.key});

  static const emptyKey = Key('webwork-external-tools-empty');
  static ValueKey<String> _toolKey(String id) =>
      ValueKey('webwork-external-tool-$id');

  @override
  Widget build(BuildContext context) {
    final app = WebworkAppState.of(context);
    final textScope = ForgeTextScope(webworkUiScope());
    final tools = webworkExternalTools(app.kitApi);
    if (tools.isEmpty) {
      return Text(
        textScope.text('externalTools.noToolsText.label'),
        key: emptyKey,
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final tool in tools)
          _ToolRow(key: _toolKey(tool.id), app: app, tool: tool),
      ],
    );
  }
}

class _ToolRow extends StatefulWidget {
  const _ToolRow({super.key, required this.app, required this.tool});

  final WebworkAppState app;
  final ForgeExternalTool tool;

  @override
  State<_ToolRow> createState() => _ToolRowState();
}

class _ToolRowState extends State<_ToolRow> {
  final _path = TextEditingController();
  ForgeToolCopy? _copy;
  bool _checking = false;

  String get _key => ForgeKitPreferences.externalToolPathKey(widget.tool.id);

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  void dispose() {
    _path.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final stored = await widget.app.kitApi.stateStore.read(_key);
    if (!mounted) return;
    _path.text = stored is String ? stored : '';
    await _check();
  }

  Future<void> _check() async {
    setState(() => _checking = true);
    final path = _path.text.trim();
    ForgeToolCopy copy;
    try {
      copy = await widget.tool.check(path.isEmpty ? null : path);
    } on Object catch (error) {
      copy = ForgeToolCopy.missing(reason: '$error');
    }
    if (!mounted) return;
    setState(() {
      _copy = copy;
      _checking = false;
    });
  }

  Future<void> _savePath() async {
    final textScope = ForgeTextScope(webworkUiScope());
    if (!textScope.auth('externalTools.pathField').isInteractive) return;
    final path = _path.text.trim();
    await widget.app.kitApi.stateStore.write(_key, path.isEmpty ? null : path);
    if (!mounted) return;
    await _check();
  }

  String _stateText(
    ForgeTextScope textScope,
    ForgeToolCopy copy,
  ) => switch (copy.state) {
    ForgeToolState.found => textScope.text(
      'externalTools.foundText.label',
      params: {'version': copy.version ?? '', 'path': copy.path},
    ),
    ForgeToolState.missing => textScope.text('externalTools.missingText.label'),
    ForgeToolState.tooOld => textScope.text(
      'externalTools.tooOldText.label',
      params: {'version': copy.version ?? ''},
    ),
    ForgeToolState.damaged => textScope.text('externalTools.damagedText.label'),
    ForgeToolState.quarantined => textScope.text(
      'externalTools.quarantinedText.label',
    ),
  };

  @override
  Widget build(BuildContext context) {
    final textScope = ForgeTextScope(webworkUiScope());
    final theme = Theme.of(context);
    final copy = _copy;
    final pathGrade = textScope.auth('externalTools.pathField');
    final checkGrade = textScope.auth('externalTools.checkAgainButton');
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(widget.tool.name, style: theme.textTheme.titleSmall),
          const SizedBox(height: 4),
          if (_checking || copy == null)
            Text(textScope.text('externalTools.checkingText.label'))
          else
            Text(
              _stateText(textScope, copy),
              key: ValueKey('webwork-external-tool-state-${widget.tool.id}'),
            ),
          if (pathGrade.isVisible)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: TextField(
                key: ValueKey('webwork-external-tool-path-${widget.tool.id}'),
                controller: _path,
                enabled: pathGrade.isInteractive,
                decoration: InputDecoration(
                  isDense: true,
                  labelText: textScope.text('externalTools.pathField.label'),
                  hintText: widget.tool.pathHint,
                ),
                onSubmitted: (_) => unawaited(_savePath()),
              ),
            ),
          Wrap(
            spacing: 8,
            children: [
              if (pathGrade.isVisible)
                TextButton(
                  key: ValueKey('webwork-external-tool-save-${widget.tool.id}'),
                  onPressed: pathGrade.isInteractive
                      ? () => unawaited(_savePath())
                      : null,
                  child: Text(
                    textScope.text('externalTools.savePathButton.label'),
                  ),
                ),
              if (checkGrade.isVisible)
                TextButton(
                  key: ValueKey(
                    'webwork-external-tool-check-${widget.tool.id}',
                  ),
                  onPressed: checkGrade.isInteractive && !_checking
                      ? () => unawaited(_check())
                      : null,
                  child: Text(
                    textScope.text('externalTools.checkAgainButton.label'),
                  ),
                ),
            ],
          ),
          if (copy != null && !copy.usable)
            widget.tool.buildHelp(context, copy, checkAgain: _check) ??
                const SizedBox.shrink(),
        ],
      ),
    );
  }
}
