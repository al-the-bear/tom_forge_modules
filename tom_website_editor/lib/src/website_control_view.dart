// Section references: tom_website_editor_specification.md

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:tom_flutter_ui/tom_flutter_ui.dart'
    show TomElevatedButton, TomFilterChip, TomIconButton;
import 'package:tom_forge_kit/tom_forge_kit.dart';

import 'website_control_controller.dart';
import 'website_control_log.dart';
import 'website_select_dropdown.dart';
import 'website_texts.dart';

/// Forge view for the control panel (§5): one action button per configured
/// command, a levelled + filterable message log, and a status line.
///
/// All state lives in the [WebsiteControlController]; this view only renders it
/// and drives it on tap. The controller is owned by the module (created in
/// `activate`, disposed in `deactivate`) — the view does not dispose it.
///
/// Its texts and grades are read under [textScope], the module's.
class WebsiteControlView extends ForgeView {
  WebsiteControlView({required this.controller, ForgeTextScope? textScope})
      : textScope = textScope ?? ForgeTextScope();

  /// Drives command dispatch, the message log, and the status line.
  final WebsiteControlController controller;

  /// The scope the view's texts are read under.
  final ForgeTextScope textScope;

  late final _title =
      ValueNotifier<String>(textScope.text('views.controlView.title'));
  final _titleExtension = ValueNotifier<String?>(null);

  @override
  ValueListenable<String> get title => _title;

  @override
  ValueListenable<String?> get titleExtension => _titleExtension;

  @override
  IconData get icon => Icons.play_circle_outline;

  @override
  ForgeComponentSizeHints get sizeHints => const ForgeComponentSizeHints(
        minSize: Size(420, 320),
        preferredSize: Size(560, 640),
      );

  @override
  Widget buildMain(BuildContext context) => websiteViewBody(
        context,
        _ControlContent(
          controller: controller,
          title: _title,
          textScope: textScope,
        ),
      );

  @override
  Widget buildCopy(BuildContext context) => buildMain(context);
}

/// Stateful body that rebuilds on controller changes, keeps the [title] in sync,
/// and owns the (view-local) log level filter.
class _ControlContent extends StatefulWidget {
  const _ControlContent({
    required this.controller,
    required this.title,
    required this.textScope,
  });

  final WebsiteControlController controller;
  final ValueNotifier<String> title;
  final ForgeTextScope textScope;

  @override
  State<_ControlContent> createState() => _ControlContentState();
}

/// A log level's filter chip: its element of the resource file.
class _LevelChip {
  const _LevelChip(this.level, {required this.tomId});

  final WebsiteLogLevel level;
  final String tomId;
}

const _levelChips = [
  _LevelChip(WebsiteLogLevel.info, tomId: 'control.infoChip'),
  _LevelChip(WebsiteLogLevel.warning, tomId: 'control.warningChip'),
  _LevelChip(WebsiteLogLevel.error, tomId: 'control.errorChip'),
];

class _ControlContentState extends State<_ControlContent> {
  final Set<WebsiteLogLevel> _visibleLevels = {...WebsiteLogLevel.values};

  ForgeTextScope get textScope => widget.textScope;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onControllerChanged);
    _syncTitle();
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onControllerChanged);
    super.dispose();
  }

  void _onControllerChanged() {
    if (!mounted) return;
    _syncTitle();
    setState(() {});
  }

  void _syncTitle() {
    final id = widget.controller.activeWebsiteId;
    widget.title.value = id == null
        ? textScope.text('views.controlView.title')
        : textScope.text('control.titleText.label', params: {'website': id});
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildToolbar(context),
        _buildButtons(context),
        const Divider(height: 1),
        _buildFilters(context),
        Expanded(child: _buildLog(context)),
        const Divider(height: 1),
        _buildStatusLine(context),
      ],
    );
  }

  Widget _buildToolbar(BuildContext context) {
    final theme = Theme.of(context);
    final controller = widget.controller;
    return Container(
      height: 44,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      color: theme.colorScheme.surface,
      child: Row(
        children: [
          if (controller.websites.isNotEmpty)
            WebsiteSelectDropdown(
              textScope: textScope,
              authId: 'control.websiteSelect',
              label: textScope.text('control.websiteSelect.label'),
              websites: controller.websites,
              activeWebsiteId: controller.activeWebsiteId,
              onSelected: controller.selectWebsite,
            ),
          const Spacer(),
          TomIconButton(
            tomId: 'control.copyLogIconButton',
            scope: textScope.scope,
            icon: const Icon(Icons.copy_all_outlined, size: 18),
            onPressed: _visibleEntries().isEmpty ? null : _copyLog,
          ),
          TomIconButton(
            tomId: 'control.clearLogIconButton',
            scope: textScope.scope,
            icon: const Icon(Icons.delete_sweep_outlined, size: 18),
            onPressed: controller.log.isEmpty ? null : controller.clearLog,
          ),
        ],
      ),
    );
  }

  /// Copies the currently visible log entries (one per line) to the clipboard.
  /// Drag-selection across lines is also possible via the [SelectionArea] around
  /// the log; this button is the quick "copy everything shown" affordance.
  Future<void> _copyLog() async {
    final text = _visibleEntries()
        .map(widget.controller.messageOf)
        .join('\n');
    if (text.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: text));
  }

  Widget _buildButtons(BuildContext context) {
    final controller = widget.controller;
    return Padding(
      padding: const EdgeInsets.all(8),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          for (final button in controller.buttons)
            if (button.name == WebsiteControlController.serveCommand)
              ..._buildServerControls(button)
            else
              _buildCommandButton(button),
        ],
      ),
    );
  }

  Widget _buildCommandButton(WebsiteCommandButton button) {
    final controller = widget.controller;
    return TomElevatedButton(
      tomId: button.tomId,
      scope: textScope.scope,
      // A configured command that is none of the §7 ones is labelled with its
      // name, a runtime text.
      label: button.tomId == WebsiteCommand.customTomId
          ? WebsiteControlController.commandLabel(button.name)
          : null,
      icon: button.isRunning
          ? const SizedBox(
              width: 14,
              height: 14,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : const Icon(Icons.play_arrow, size: 16),
      onPressed: button.isAvailable && !button.isRunning
          ? () => controller.runCommand(button.name)
          : null,
    );
  }

  /// The dev-server (`serveStart`) controls: a start/stop toggle and, while
  /// running, a restart button. Unlike one-shot commands the server is a
  /// long-lived child, so it is driven by [WebsiteControlController.startServer]
  /// / `stopServer` / `restartServer` rather than `runCommand`.
  List<Widget> _buildServerControls(WebsiteCommandButton button) {
    final controller = widget.controller;
    final running = controller.isServerRunning;
    return [
      if (running)
        TomElevatedButton(
          tomId: 'control.stopDevServerButton',
          scope: textScope.scope,
          icon: const Icon(Icons.stop, size: 16),
          onPressed: button.isAvailable ? controller.stopServer : null,
        )
      else
        TomElevatedButton(
          tomId: button.tomId,
          scope: textScope.scope,
          icon: const Icon(Icons.play_arrow, size: 16),
          onPressed: button.isAvailable ? controller.startServer : null,
        ),
      if (running)
        TomIconButton(
          tomId: 'control.restartDevServerIconButton',
          scope: textScope.scope,
          icon: const Icon(Icons.restart_alt, size: 18),
          onPressed: controller.restartServer,
        ),
    ];
  }

  Widget _buildFilters(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      child: Row(
        children: [
          for (final chip in _levelChips)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: TomFilterChip(
                tomId: chip.tomId,
                scope: textScope.scope,
                selected: _visibleLevels.contains(chip.level),
                onSelected: (selected) => setState(() {
                  if (selected) {
                    _visibleLevels.add(chip.level);
                  } else {
                    _visibleLevels.remove(chip.level);
                  }
                }),
              ),
            ),
        ],
      ),
    );
  }

  /// The log entries currently shown, after the level filter (pinned errors
  /// always survive). Shared by the log view and the "Copy log" action.
  List<WebsiteLogEntry> _visibleEntries() => widget.controller.log
      // Pinned errors stay visible even when their level is filtered out.
      .where((e) => e.pinned || _visibleLevels.contains(e.level))
      .toList();

  Widget _buildLog(BuildContext context) {
    final entries = _visibleEntries();
    if (entries.isEmpty) {
      return Center(child: Text(textScope.text('views.controlView.empty')));
    }
    // SelectionArea lets the user drag-select across multiple log lines (and
    // copy with the platform shortcut); each line renders plain Text so the
    // selection spans them instead of being trapped per-line.
    return SelectionArea(
      child: ListView.builder(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        itemCount: entries.length,
        itemBuilder: (context, index) => _LogLine(
          entry: entries[index],
          message: widget.controller.messageOf(entries[index]),
        ),
      ),
    );
  }

  Widget _buildStatusLine(BuildContext context) {
    final theme = Theme.of(context);
    final controller = widget.controller;
    final status = textScope.text(
      'control.statusMessage.text',
      params: {
        'website': controller.activeWebsiteId ?? '—',
        'server': controller.isServerRunning
            ? const ForgeText.id('control.serverRunningText.label')
            : const ForgeText.id('control.serverStoppedText.label'),
        'errors': controller.errorCount,
        'warnings': controller.warningCount,
        'lastRun': controller.lastRunAt,
      },
    );
    return Container(
      height: 28,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      alignment: Alignment.centerLeft,
      color: theme.colorScheme.surfaceContainerHighest,
      child: Text(
        status,
        style: theme.textTheme.bodySmall,
        overflow: TextOverflow.ellipsis,
      ),
    );
  }

}

/// Renders a single log entry, coloured by level and marked when pinned.
class _LogLine extends StatelessWidget {
  const _LogLine({required this.entry, required this.message});

  final WebsiteLogEntry entry;

  /// The entry's words, resolved by the controller.
  final String message;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = switch (entry.level) {
      WebsiteLogLevel.info => theme.colorScheme.onSurface,
      WebsiteLogLevel.warning => theme.colorScheme.tertiary,
      WebsiteLogLevel.error => theme.colorScheme.error,
    };
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 1),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (entry.pinned)
            Padding(
              padding: const EdgeInsets.only(right: 4, top: 2),
              child: Icon(Icons.push_pin, size: 12, color: color),
            ),
          Expanded(
            child: Text(
              message,
              style: theme.textTheme.bodySmall?.copyWith(
                color: color,
                fontFamily: 'monospace',
              ),
            ),
          ),
        ],
      ),
    );
  }
}
