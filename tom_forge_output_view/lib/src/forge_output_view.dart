import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tom_flutter_ui/tom_flutter_ui.dart';
import 'package:tom_forge_kit/tom_forge_kit.dart';

import 'forge_output_presentation.dart';

/// Output view with channel dropdown and monospace log display.
///
/// Takes [ForgeOutputChannelManager] and shows the active channel's output.
/// Supports auto-scroll when the user is at the bottom. A channel is shown
/// as it holds its text within its bound, with a line saying from when it
/// holds text (and that older text was dropped, when it was):
///
/// - a `DefaultOutputChannel` in its uniform `[HH:MM:SS] [TYPE] text` form,
///   with *Copy* and *Clear*;
/// - a channel that implements [ForgeOutputPresentation] as its owner
///   formats and filters it, with its own tool-bar controls (filters, *Open
///   log file*), *Copy*, and *Clear* only when it is not read-only.
///
/// An application with channels of its own hands the view a
/// [ForgeOutputChannelManager] that lists them.
///
/// Its words are the entries `views.outputView.*` of its package, read under
/// [textScope]; the channel select and the two tool-bar buttons are elements
/// of their own, graded below the view's grade. The output lines are shown
/// as the channel holds them.
class ForgeOutputView extends ForgeView {
  final ForgeOutputChannelManager channelManager;

  /// The scope the view's texts are read under: its module's.
  final ForgeTextScope textScope;

  late final _title = ValueNotifier<String>(
    textScope.text('views.outputView.title'),
  );
  final _titleExtension = ValueNotifier<String?>(null);

  ForgeOutputView({required this.channelManager, ForgeTextScope? textScope})
    : textScope = textScope ?? ForgeTextScope();

  @override
  ValueListenable<String> get title => _title;

  @override
  ValueListenable<String?> get titleExtension => _titleExtension;

  @override
  IconData get icon => Icons.terminal;

  @override
  ForgeComponentSizeHints get sizeHints =>
      const ForgeComponentSizeHints(preferredSize: Size(400, 200));

  @override
  Widget buildMain(BuildContext context) {
    return _OutputContent(channelManager: channelManager, textScope: textScope);
  }

  @override
  Widget buildCopy(BuildContext context) => buildMain(context);
}

class _OutputContent extends StatefulWidget {
  final ForgeOutputChannelManager channelManager;
  final ForgeTextScope textScope;

  const _OutputContent({required this.channelManager, required this.textScope});

  @override
  State<_OutputContent> createState() => _OutputContentState();
}

/// The time of day a line was written, as the from-when line shows it.
String _clock(DateTime at) {
  String two(int n) => n.toString().padLeft(2, '0');
  final local = at.toLocal();
  return '${two(local.hour)}:${two(local.minute)}:${two(local.second)}';
}

class _OutputContentState extends State<_OutputContent> {
  String? _selectedChannel;
  final ScrollController _scrollController = ScrollController();

  /// The channel the view follows now, and how it follows it.
  ForgeOutputChannel? _bound;
  StreamSubscription<String>? _subscription;
  Listenable? _listened;
  bool _autoScroll = true;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
  }

  @override
  void dispose() {
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    _unbind();
    super.dispose();
  }

  /// Track whether the user has scrolled away from the bottom.
  void _onScroll() {
    if (!_scrollController.hasClients) return;
    final pos = _scrollController.position;
    final atBottom = pos.pixels >= pos.maxScrollExtent - 20;
    if (_autoScroll != atBottom) {
      setState(() => _autoScroll = atBottom);
    }
  }

  /// Follows [channel]'s new text: a presentation's `changes`, a default
  /// channel's appends. Bound once per channel, not on every build.
  void _bind(ForgeOutputChannel? channel) {
    if (identical(channel, _bound)) return;
    _unbind();
    _bound = channel;
    if (channel is ForgeOutputPresentation) {
      final changes = (channel as ForgeOutputPresentation).changes;
      changes.addListener(_onChannelChanged);
      _listened = changes;
    } else if (channel is DefaultOutputChannel) {
      _subscription = channel.onDidAppend.listen((_) => _onChannelChanged());
    }
  }

  void _unbind() {
    _subscription?.cancel();
    _subscription = null;
    _listened?.removeListener(_onChannelChanged);
    _listened = null;
    _bound = null;
  }

  void _onChannelChanged() {
    if (!mounted) return;
    setState(() {});
    if (_autoScroll) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToBottom());
    }
  }

  void _scrollToBottom() {
    if (_scrollController.hasClients) {
      _scrollController.jumpTo(_scrollController.position.maxScrollExtent);
    }
  }

  /// What [channel] shows now.
  static ForgeOutputText _textOf(ForgeOutputChannel? channel) =>
      switch (channel) {
        final ForgeOutputPresentation presented => presented.outputText,
        final DefaultOutputChannel plain => plain.text,
        _ => ForgeOutputText.empty,
      };

  @override
  Widget build(BuildContext context) {
    final channels = widget.channelManager.channels;
    if (channels.isEmpty) {
      _bind(null);
      return Center(
        child: Text(
          widget.textScope.text('views.outputView.empty'),
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
            color: Theme.of(context).colorScheme.onSurface
                .withValues(alpha: 0.4),
          ),
        ),
      );
    }

    if (_selectedChannel == null ||
        widget.channelManager.get(_selectedChannel!) == null) {
      _selectedChannel = channels.first.name;
    }
    final active = widget.channelManager.get(_selectedChannel!);
    _bind(active);
    final text = _textOf(active);

    return Column(
      children: [
        _buildToolbar(context, channels, active, text),
        _buildHoldsFrom(context, text),
        Expanded(child: _buildOutputText(context, text)),
      ],
    );
  }

  Widget _buildToolbar(
    BuildContext context,
    List<ForgeOutputChannel> channels,
    ForgeOutputChannel? active,
    ForgeOutputText text,
  ) {
    final theme = Theme.of(context);
    final textScope = widget.textScope;
    final presentation = active is ForgeOutputPresentation
        ? active as ForgeOutputPresentation
        : null;
    final readOnly = presentation?.readOnly ?? false;
    // The select is an element of the view: hidden for none, closed below
    // full.
    final select = ForgeAuthGrade.narrow(
      context,
      textScope.auth('views.outputView.channelSelect'),
    );
    return Container(
      height: 32,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      color: theme.colorScheme.surface,
      child: Row(
        children: [
          if (select.isVisible)
            Tooltip(
              message: textScope.text('views.outputView.channelSelect.tooltip'),
              child: SizedBox(
                height: 26,
                child: DropdownButtonHideUnderline(
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    decoration: BoxDecoration(
                      border: Border.all(
                        color: theme.colorScheme.outline.withValues(alpha: 0.4),
                      ),
                      borderRadius: BorderRadius.circular(4),
                      color: theme.colorScheme.surfaceContainerLow,
                    ),
                    child: DropdownButton<String>(
                      value: _selectedChannel,
                      onChanged: !select.isInteractive
                          ? null
                          : (value) => setState(() {
                              _selectedChannel = value;
                              _autoScroll = true;
                            }),
                      isDense: true,
                      style: theme.textTheme.bodySmall,
                      icon: Icon(
                        Icons.arrow_drop_down,
                        size: 16,
                        color: theme.colorScheme.onSurface.withValues(
                          alpha: 0.7,
                        ),
                      ),
                      items: [
                        for (final ch in channels)
                          DropdownMenuItem(
                            value: ch.name,
                            child: Text(
                              ch.name,
                              style: theme.textTheme.bodySmall,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          // The channel's own controls: its filters, an Open log file.
          if (presentation != null)
            Expanded(
              child: SingleChildScrollView(
                key: const ValueKey('forge.output.channelToolbar'),
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.only(left: 8),
                child: Row(children: presentation.buildToolbar(context)),
              ),
            )
          else
            const Spacer(),
          // Auto-scroll indicator / toggle: one element per state, so each
          // has its tooltip.
          _autoScroll
              ? TomIconButton(
                  tomId: 'views.outputView.autoScrollOnIconButton',
                  scope: textScope.scope,
                  authorizer: ForgeAuthGrade.authorizer(context),
                  icon: Icon(
                    Icons.vertical_align_bottom,
                    size: 14,
                    color: theme.colorScheme.primary,
                  ),
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                  onPressed: () => setState(() => _autoScroll = false),
                )
              : TomIconButton(
                  tomId: 'views.outputView.autoScrollOffIconButton',
                  scope: textScope.scope,
                  authorizer: ForgeAuthGrade.authorizer(context),
                  icon: Icon(
                    Icons.vertical_align_bottom,
                    size: 14,
                    color: theme.colorScheme.onSurface.withValues(alpha: 0.5),
                  ),
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                  onPressed: () {
                    setState(() => _autoScroll = true);
                    _scrollToBottom();
                  },
                ),
          const SizedBox(width: 8),
          // Copy: the whole channel as it holds it, not only what is on
          // screen.
          TomIconButton(
            tomId: 'views.outputView.copyIconButton',
            scope: textScope.scope,
            authorizer: ForgeAuthGrade.authorizer(context),
            icon: const Icon(Icons.copy, size: 14),
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(),
            onPressed: text.lines.isEmpty
                ? null
                : () => Clipboard.setData(ClipboardData(text: text.joined)),
          ),
          if (!readOnly) ...[
            const SizedBox(width: 8),
            TomIconButton(
              tomId: 'views.outputView.clearIconButton',
              scope: textScope.scope,
              authorizer: ForgeAuthGrade.authorizer(context),
              icon: const Icon(Icons.delete_outline, size: 14),
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(),
              onPressed: () {
                active?.clear();
                setState(() {});
              },
            ),
          ],
        ],
      ),
    );
  }

  /// From when the channel holds text, and that older text was dropped.
  Widget _buildHoldsFrom(BuildContext context, ForgeOutputText text) {
    final holdsFrom = text.holdsFrom;
    if (holdsFrom == null) return const SizedBox.shrink();
    final time = _clock(holdsFrom);
    final textScope = widget.textScope;
    return Container(
      key: const ValueKey('forge.output.holdsFrom'),
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(8, 2, 8, 2),
      color: Theme.of(context).colorScheme.surfaceContainerLowest,
      child: Text(
        text.trimmed
            ? textScope.text(
                'views.outputView.holdsFromTrimmedText.label',
                params: {'time': time},
              )
            : textScope.text(
                'views.outputView.holdsFromText.label',
                params: {'time': time},
              ),
        style: Theme.of(context).textTheme.bodySmall,
      ),
    );
  }

  Widget _buildOutputText(BuildContext context, ForgeOutputText text) {
    return Container(
      width: double.infinity,
      color: Theme.of(context).colorScheme.surfaceContainerLowest,
      padding: const EdgeInsets.all(8),
      child: SingleChildScrollView(
        controller: _scrollController,
        child: SizedBox(
          width: double.infinity,
          child: SelectableText(
            text.joined,
            textAlign: TextAlign.left,
            style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
          ),
        ),
      ),
    );
  }
}
