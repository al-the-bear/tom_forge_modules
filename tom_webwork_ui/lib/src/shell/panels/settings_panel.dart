/// The settings groups drawn by their own panels (D4 §5, C17): sync,
/// collaboration, AI and the diagnostics log. Each is the editor of its
/// group's tile in the Configuration area (`configuration/`), shown where
/// `tom_configuration_ui` has no editor for its controls; the heading of a
/// section steps aside there, the tile naming the group.
///
/// A section whose group has nothing to configure on this build is absent
/// rather than empty.
library;

import 'package:tom_annotations_ui/tom_annotations_ui.dart';
import 'package:tom_core_sync/tom_core_sync.dart';
import 'package:tom_tool_installer_ui/tom_tool_installer_ui.dart'
    show agentSdkNodeFindingsText;
import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:tom_basics/diagnostics.dart';
import 'package:tom_core_storage/tom_core_storage.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';

import '../../collaboration/section_annotation_panel.dart';
import '../../ai/ai_controller.dart';
import '../../ai/ai_words.dart';
import '../app_state.dart';
import '../shell_actions.dart';
import 'settings_scope.dart';

/// What the sync settings say about a plaintext bundle before it is synced
/// (D28 §10): sync encrypts nothing, so a bundle on a remote is exactly as
/// private as the remote.
///
/// Said per target, and only for the bundle forms. A `.webwork.kdbx`
/// container is ciphertext wherever it is stored, so the sentence would be
/// false there — and a warning shown about every document is one nobody reads.
const webworkPlaintextSyncStatement =
    'Plaintext bundle: anyone who can read the repository can read it. '
    'A .webwork.kdbx container is stored encrypted.';

/// Whether [locator] names a plaintext bundle — a folder bundle or a ZIP
/// bundle, the forms D28 §10 says a reader of the remote can read.
///
/// False for a KDBX container, and false for a locator that names no
/// document format at all: a target is a locator **prefix**, and a prefix
/// such as `github:acme/docs/` covers documents of every form, so nothing
/// true can be said about it until a document is named.
bool webworkIsPlaintextSyncTarget(String locator) {
  try {
    return !WebworkDocumentFormat.fromLocator(locator).isEncrypted;
  } on FormatException {
    return false;
  }
}

/// The D3 §1.2 `sync` group (D28 §11).
class WebworkSyncSettingsSection extends StatelessWidget {
  const WebworkSyncSettingsSection({super.key});

  @override
  Widget build(BuildContext context) {
    final app = WebworkAppState.of(context);
    final sync = app.sync;
    final settings = sync.settings;
    final theme = Theme.of(context);

    if (!sync.isSyncing) {
      return const Column(
        key: Key('webwork-settings-sync-unavailable'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          WebworkSettingsHeading('Sync'),
          ListTile(
            dense: true,
            subtitle: Text('This workspace has no sync target.'),
          ),
        ],
      );
    }

    void apply(WebworkSyncSettings next) => sync.applySettings(next);

    return Column(
      key: const Key('webwork-settings-sync'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Divider(height: 16),
        const WebworkSettingsHeading('Sync'),
        SwitchListTile(
          key: const Key('webwork-settings-sync-enabled'),
          dense: true,
          title: const Text('Sync in the background'),
          subtitle: Text(
            settings.enabled
                ? 'Polling every ${settings.pollInterval.inSeconds}s'
                : 'Manual "Sync now" only',
          ),
          value: settings.enabled,
          onChanged: (value) => apply(settings.copyWith(enabled: value)),
        ),
        _PollIntervalField(settings: settings, onChanged: apply),
        _TargetsField(settings: settings, onChanged: apply),
        _DirectionList(settings: settings, onChanged: apply),
        _BackoffFields(settings: settings, onChanged: apply),
        // Shown only after a write was actually refused. D3 §1.2 keeps settings
        // in an encrypted container and §1.3 permits no plaintext copy, so
        // before any P8 key exists there is nowhere to put them — the edit is
        // live and will not survive a restart, which the user is entitled to
        // know rather than discover next launch.
        if (sync.settingsPersisted == false)
          ListTile(
            key: const Key('webwork-settings-sync-unsaved'),
            dense: true,
            leading: Icon(
              Icons.warning_amber_outlined,
              color: theme.colorScheme.tertiary,
            ),
            title: const Text('Applied, but not saved'),
            subtitle: const Text(
              'The settings file needs a key. These values are in effect now '
              'and will reset when the app restarts.',
            ),
          ),
        if (settings.relayAccount != null)
          ListTile(
            dense: true,
            title: const Text('Relay account'),
            // Read-only on purpose: the content-blind relay is D28 §7, a wave-3
            // feature. The value is round-tripped rather than stripped so a
            // file configured by a later build is not quietly downgraded by
            // this one, but this build has nothing to point it at.
            subtitle: Text('${settings.relayAccount} (configured elsewhere)'),
          ),
      ],
    );
  }
}

class _PollIntervalField extends StatefulWidget {
  final WebworkSyncSettings settings;
  final ValueChanged<WebworkSyncSettings> onChanged;

  const _PollIntervalField({required this.settings, required this.onChanged});

  @override
  State<_PollIntervalField> createState() => _PollIntervalFieldState();
}

class _PollIntervalFieldState extends State<_PollIntervalField> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.settings.requestedPollInterval.inSeconds.toString(),
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit(String raw) {
    final seconds = int.tryParse(raw.trim());
    if (seconds == null) return;
    widget.onChanged(
      widget.settings.copyWith(pollInterval: Duration(seconds: seconds)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final clamped = widget.settings.pollIntervalWasClamped;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      child: TextField(
        key: const Key('webwork-settings-sync-poll'),
        controller: _controller,
        keyboardType: TextInputType.number,
        decoration: InputDecoration(
          isDense: true,
          labelText: 'Poll interval (seconds)',
          // The floor is applied silently by the model, so the only place a
          // user can find out it happened is here.
          helperText: clamped
              ? 'Below the ${WebworkSyncSettings.minPollInterval.inSeconds}s '
                    'floor — polling every '
                    '${widget.settings.pollInterval.inSeconds}s'
              : null,
          helperMaxLines: webworkSettingsHelpLines,
        ),
        onSubmitted: _submit,
      ),
    );
  }
}

class _TargetsField extends StatefulWidget {
  final WebworkSyncSettings settings;
  final ValueChanged<WebworkSyncSettings> onChanged;

  const _TargetsField({required this.settings, required this.onChanged});

  @override
  State<_TargetsField> createState() => _TargetsFieldState();
}

class _TargetsFieldState extends State<_TargetsField> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.settings.targets.join(', '),
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit(String raw) {
    final targets = raw
        .split(',')
        .map((part) => part.trim())
        .where((part) => part.isNotEmpty)
        .toSet();
    widget.onChanged(widget.settings.copyWith(targets: targets));
  }

  /// The typed targets that name a plaintext bundle — read from the field as
  /// it stands, so the statement is on screen **before** the target is
  /// submitted and enabled (D28 §10), not after.
  List<String> get _plaintextTargets => [
    for (final part in _controller.text.split(','))
      if (webworkIsPlaintextSyncTarget(part.trim())) part.trim(),
  ];

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.bodySmall;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            key: const Key('webwork-settings-sync-targets'),
            controller: _controller,
            decoration: const InputDecoration(
              isDense: true,
              labelText: 'Enabled targets (locator prefixes)',
              helperText: 'Empty means every location',
              helperMaxLines: webworkSettingsHelpLines,
            ),
            onChanged: (_) => setState(() {}),
            onSubmitted: _submit,
          ),
          for (final target in _plaintextTargets)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                '$target — $webworkPlaintextSyncStatement',
                key: Key('webwork-settings-sync-plaintext-target-$target'),
                style: style,
              ),
            ),
        ],
      ),
    );
  }
}

/// The rate-limit backoff (D3 §1.2 `sync.backoff`), collapsed by default.
///
/// **Exposed rather than left file-only, and the reason is where the file
/// is.** The `sync` group lives in `settings.webwork.kdbx`, an encrypted
/// container whose key is minted per device and held in the platform secret
/// store (D3 §1.4). Nobody hand-edits that file, so "settings-file-only" would
/// mean "unreachable" — and the person who needs these numbers is by
/// definition already in trouble, on an account the defaults were not
/// measured on.
///
/// The case against exposing them is real and is answered in the control
/// rather than by hiding it: lowering a fallback mostly earns a *longer* block,
/// so the block says so, validation refuses an inverted pair, and the measured
/// defaults are one button away.
class _BackoffFields extends StatefulWidget {
  final WebworkSyncSettings settings;
  final ValueChanged<WebworkSyncSettings> onChanged;

  const _BackoffFields({required this.settings, required this.onChanged});

  @override
  State<_BackoffFields> createState() => _BackoffFieldsState();
}

class _BackoffFieldsState extends State<_BackoffFields> {
  late final _throttle = TextEditingController();
  late final _block = TextEditingController();
  late final _jitter = TextEditingController();
  String? _problem;

  TomBackoffPolicy get _policy => widget.settings.backoff;

  @override
  void initState() {
    super.initState();
    _show(_policy);
  }

  @override
  void didUpdateWidget(_BackoffFields old) {
    super.didUpdateWidget(old);
    // A change from elsewhere — restoring the defaults, a settings reload —
    // must be what the fields show, not the last thing typed.
    if (old.settings.backoff != _policy) _show(_policy);
  }

  void _show(TomBackoffPolicy policy) {
    _throttle.text = policy.throttleFallback.inSeconds.toString();
    _block.text = policy.blockFallback.inMinutes.toString();
    _jitter.text = policy.jitterPercent.toString();
  }

  @override
  void dispose() {
    _throttle.dispose();
    _block.dispose();
    _jitter.dispose();
    super.dispose();
  }

  void _submit([String? _]) {
    final throttle = int.tryParse(_throttle.text.trim());
    final block = int.tryParse(_block.text.trim());
    final jitter = int.tryParse(_jitter.text.trim());
    if (throttle == null || block == null || jitter == null) {
      setState(() => _problem = 'Each value must be a whole number');
      return;
    }
    final next = TomBackoffPolicy(
      throttleFallback: Duration(seconds: throttle),
      blockFallback: Duration(minutes: block),
      jitterPercent: jitter,
    );
    final problem = next.problem;
    setState(
      () => _problem = problem == null
          ? null
          : '${problem[0].toUpperCase()}${problem.substring(1)}',
    );
    if (problem != null) return;
    widget.onChanged(widget.settings.copyWith(backoff: next));
  }

  Widget _field(Key key, TextEditingController controller, String label) =>
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
        child: TextField(
          key: key,
          controller: controller,
          keyboardType: TextInputType.number,
          decoration: InputDecoration(isDense: true, labelText: label),
          onSubmitted: _submit,
        ),
      );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ExpansionTile(
      key: const Key('webwork-settings-sync-backoff'),
      dense: true,
      title: const Text('Rate-limit backoff (advanced)'),
      subtitle: Text(
        _policy.isDefault
            ? 'Measured defaults'
            : 'Custom: ${_policy.throttleFallback.inSeconds}s / '
                  '${_policy.blockFallback.inMinutes} min / '
                  '${_policy.jitterPercent}%',
      ),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
          child: Text(
            'How long to pause a GitHub backend when it rate-limits without '
            'saying for how long. Shorter waits usually earn a longer block: '
            'change these only if the defaults are measurably wrong for this '
            'account.',
            style: theme.textTheme.bodySmall,
          ),
        ),
        _field(
          const Key('webwork-settings-sync-backoff-throttle'),
          _throttle,
          'Throttle wait (seconds)',
        ),
        _field(
          const Key('webwork-settings-sync-backoff-block'),
          _block,
          'Block wait (minutes)',
        ),
        _field(
          const Key('webwork-settings-sync-backoff-jitter'),
          _jitter,
          'Spread (percent, added)',
        ),
        if (_problem != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
            child: Text(
              _problem!,
              key: const Key('webwork-settings-sync-backoff-problem'),
              style: TextStyle(color: theme.colorScheme.error),
            ),
          ),
        OverflowBar(
          alignment: MainAxisAlignment.end,
          children: [
            TextButton(
              key: const Key('webwork-settings-sync-backoff-defaults'),
              onPressed: _policy.isDefault
                  ? null
                  : () {
                      setState(() => _problem = null);
                      widget.onChanged(
                        widget.settings.copyWith(
                          backoff: TomBackoffPolicy.defaults,
                        ),
                      );
                    },
              child: const Text('Restore measured defaults'),
            ),
            TextButton(
              key: const Key('webwork-settings-sync-backoff-apply'),
              onPressed: _submit,
              child: const Text('Apply'),
            ),
          ],
        ),
      ],
    );
  }
}

/// Per-document direction (D28 §11), one row per open document.
///
/// Only open documents are listed: a direction is a per-locator override and a
/// locator the user cannot currently see is one they cannot meaningfully judge.
/// Overrides for closed documents survive untouched — [_apply] edits one key.
/// The words the settings say for [direction] — never the enum's identifier.
String _syncDirectionLabel(TomSyncDirection direction) => switch (direction) {
  TomSyncDirection.twoWay => 'Both ways',
  TomSyncDirection.pullOnly => 'Receive only',
  TomSyncDirection.pushOnly => 'Send only',
};

class _DirectionList extends StatelessWidget {
  final WebworkSyncSettings settings;
  final ValueChanged<WebworkSyncSettings> onChanged;

  const _DirectionList({required this.settings, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final app = WebworkAppState.of(context);
    final locators = app.workspace.documents.keys.toList()..sort();
    if (locators.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: Text(
            'Direction',
            style: Theme.of(context).textTheme.labelSmall,
          ),
        ),
        // A column rather than a ListTile with a trailing dropdown: the side
        // panel is narrow, and at a large text scale a trailing control takes
        // the whole width and the tile cannot lay out.
        for (final locator in locators)
          Padding(
            key: Key('webwork-settings-sync-direction-$locator'),
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  locator,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
                // D28 §10, said where each open document's sync is set. The
                // handle's own format, which is what its save will write.
                if (!(app.workspace.handleFor(locator)?.format.isEncrypted ??
                    !webworkIsPlaintextSyncTarget(locator)))
                  Text(
                    webworkPlaintextSyncStatement,
                    key: Key('webwork-settings-sync-plaintext-$locator'),
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                DropdownButton<TomSyncDirection>(
                  isExpanded: true,
                  value: settings.directionFor(locator),
                  items: [
                    for (final direction in TomSyncDirection.values)
                      DropdownMenuItem(
                        value: direction,
                        child: Text(_syncDirectionLabel(direction)),
                      ),
                  ],
                  onChanged: (direction) => direction == null
                      ? null
                      : onChanged(settings.withDirection(locator, direction)),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// The D3 §1.2 `collaboration` group — D11 §4.2's container-form preference,
/// and a read-only view of §5's backend pin.
///
/// **The form pin is the only editable thing here, and that asymmetry is the
/// design.** D11 §5's amendment makes the backend pin something only a
/// *completed* migration writes, precisely so a settings toggle cannot point a
/// folder at a store holding none of its annotations. So the backend is shown
/// — a user asking "where do my comments go" should not have to guess — and
/// changing it sends them to `TomBackendMigrationPanel`, the same panel the
/// Collaboration area offers, through the same `showWebworkBackendMigration`.
///
/// **A pin never converts.** §4.2 resolves a folder's form by discovery first:
/// an existing collaboration file always wins over the preference, because a
/// folder holding an encrypted sidecar and a setting saying plaintext must not
/// grow a second file beside the first. A pin therefore governs the file a
/// folder does not have yet, and on a folder that already has one it does
/// nothing at all until somebody converts. Saying that out loud, and offering
/// the conversion beside it, is the whole of this section's job — a pin that
/// silently did nothing would be worse than no pin.
///
/// The locations listed are the folders currently open **plus** every location
/// already pinned. The second half is not tidiness: a pin whose folder is
/// closed would otherwise be unreachable, and a stale preference nobody can
/// clear is exactly the settings failure D3 §1.2 keeps warning about. Free
/// entry of an arbitrary prefix is deliberately *not* offered — the key is a
/// locator, and a typo produces a pin that matches nothing, which reads
/// identically to no pin at all.
class WebworkCollaborationSettingsSection extends StatelessWidget {
  const WebworkCollaborationSettingsSection({super.key});

  @override
  Widget build(BuildContext context) {
    final annotations = WebworkAppState.of(context).annotations;
    if (annotations == null) return const SizedBox.shrink();
    return _CollaborationFields(controller: annotations);
  }
}

class _CollaborationFields extends StatelessWidget {
  final TomAnnotationController controller;

  const _CollaborationFields({required this.controller});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controller,
    builder: (context, _) {
      final theme = Theme.of(context);
      final settings = controller.settings;
      final locations = <String>{
        for (final store in controller.stores) store.scope.folder,
        ...settings.forms.keys,
        ...settings.backends.keys,
      }.toList()..sort();

      return Column(
        key: const Key('webwork-settings-collaboration'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Divider(height: 16),
          const WebworkSettingsHeading('Collaboration'),
          if (locations.isEmpty)
            const ListTile(
              key: Key('webwork-settings-collaboration-empty'),
              dense: true,
              subtitle: Text(
                'No folder is open and nothing is pinned. Preferences are '
                'per storage location, so there is nothing to state yet.',
              ),
            )
          else
            for (final location in locations)
              _LocationTile(controller: controller, location: location),
          // Only after a write was actually refused — D3 §1.3 permits no
          // plaintext settings copy, so before a P8 key exists there is
          // nowhere to put one. The pin is live and will not survive a
          // restart, which a user is entitled to know now rather than
          // discover next launch.
          if (controller.settingsPersisted == false)
            ListTile(
              key: const Key('webwork-settings-collaboration-unsaved'),
              dense: true,
              leading: Icon(
                Icons.warning_amber_outlined,
                color: theme.colorScheme.tertiary,
              ),
              title: const Text('Applied, but not saved'),
              subtitle: const Text(
                'The settings file needs a key. These preferences are in '
                'effect now and will reset when the app restarts.',
              ),
            ),
        ],
      );
    },
  );
}

/// One storage location: its form preference, and what its backend is.
class _LocationTile extends StatelessWidget {
  final TomAnnotationController controller;
  final String location;

  const _LocationTile({required this.controller, required this.location});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scope = TomAnnotationScope(
      names: webworkCollaborationNames,
      location,
    );
    final pinned = controller.settings.forms[location];
    final actual = controller.collaborationFormOf(scope);
    final backend = controller.backendOf(scope);

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            location,
            style: theme.textTheme.bodyMedium,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          // The label above the field, not beside it: the panel is 320 px
          // wide, and at double text scale "Container format:" alone was
          // wider than that.
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Container format', style: theme.textTheme.labelSmall),
              DropdownButton<TomCollaborationForm?>(
                key: Key('webwork-settings-form-$location'),
                isExpanded: true,
                value: pinned,
                items: [
                  const DropdownMenuItem<TomCollaborationForm?>(
                    value: null,
                    child: Text('No preference'),
                  ),
                  for (final form in TomCollaborationForm.values)
                    DropdownMenuItem<TomCollaborationForm?>(
                      value: form,
                      child: Text(
                        tomCollaborationFormLabel(
                          webworkAnnotationUiTexts(),
                          form,
                          scope.names,
                        ),
                      ),
                    ),
                ],
                onChanged: (form) => controller.applySettings(
                  controller.settings.withForm(location, form),
                ),
              ),
            ],
          ),
          if (actual != null)
            Text(
              'This folder holds '
              '${tomCollaborationFormLabel(webworkAnnotationUiTexts(), actual, scope.names)}.',
              style: theme.textTheme.labelSmall,
            ),
          // The pin alone changes nothing about a file that already exists
          // (§4.2: discovery wins), so where the two disagree the section says
          // so and offers the conversion rather than letting the preference
          // look like it took effect.
          if (actual != null && pinned != null && pinned != actual)
            _ConversionOffer(controller: controller, scope: scope),
          Row(
            children: [
              Expanded(
                child: Text(
                  backend == null
                      ? 'Backend: not open'
                      : 'Backend: ${tomBackendLabel(webworkAnnotationUiTexts(), backend)}',
                  style: theme.textTheme.labelSmall,
                ),
              ),
              // Read-only here by design (§5): only a completed migration
              // writes the backend pin, so the change is made where the copy
              // and its report are.
              TextButton(
                key: Key('webwork-settings-backend-$location'),
                onPressed: backend == null
                    ? null
                    : () => showWebworkBackendMigration(
                        context,
                        WebworkAppState.of(context),
                        controller,
                        scope,
                      ),
                child: const Text('Change…'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// The "your preference does not match the file" row, and the way to settle it.
class _ConversionOffer extends StatelessWidget {
  final TomAnnotationController controller;
  final TomAnnotationScope scope;

  const _ConversionOffer({required this.controller, required this.scope});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'The preference applies to a file this folder does not have yet. '
            'Its existing annotations stay where they are until they are '
            'converted.',
            key: const Key('webwork-settings-form-mismatch'),
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.tertiary,
            ),
          ),
          if (controller.canConvertCollaborationForm)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                key: Key('webwork-settings-convert-${scope.folder}'),
                onPressed: () => showWebworkBackendMigration(
                  context,
                  WebworkAppState.of(context),
                  controller,
                  scope,
                ),
                child: const Text('Convert this folder…'),
              ),
            ),
        ],
      ),
    );
  }
}

/// The D3 §1.2 `ai` group — which VS Code window the hosted transport uses.
///
/// **The choice is offered, never typed**, and that is the whole point of the
/// section. A window reports the basename of its open `.code-workspace` file
/// without the extension, falling back to the workspace's reported name and
/// then to the root folder's basename — so the value is frequently not the
/// folder name a user would guess. Typing it wrong fails as `unreachable`,
/// which reads as "the editor is not running" and sends the user looking in the
/// wrong place entirely.
///
/// Absent when the build has no hosted transport to ask about — the browser
/// root starts no local process, so there is nothing to discover and an empty
/// picker would be a control that can never do anything.
class WebworkAiSettingsSection extends StatelessWidget {
  const WebworkAiSettingsSection({super.key});

  @override
  Widget build(BuildContext context) {
    final ai = WebworkAppState.of(context).ai;
    if (ai.discoverWorkspaces == null) return const SizedBox.shrink();
    return ListenableBuilder(
      listenable: ai,
      builder: (context, _) => _AiFields(ai: ai),
    );
  }
}

class _AiFields extends StatefulWidget {
  const _AiFields({required this.ai});

  final WebworkAiController ai;

  @override
  State<_AiFields> createState() => _AiFieldsState();
}

class _AiFieldsState extends State<_AiFields> {
  /// D13 §9 `ai.nodePath`, as typed. Applied on submit and on focus loss,
  /// not per keystroke: a half-typed path is not a setting, and applying it
  /// would rebuild the transport selector on every character.
  late final TextEditingController _nodePath = TextEditingController(
    text: widget.ai.settings.nodePath ?? '',
  );
  final FocusNode _nodeFocus = FocusNode();

  @override
  void initState() {
    super.initState();
    // Scanned when the section appears rather than on a button press. The
    // question is "what can I choose from", and a picker that starts empty and
    // needs a click to become useful has made the user do the asking.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(widget.ai.refreshWorkspaces());
    });
    _nodeFocus.addListener(() {
      if (!_nodeFocus.hasFocus) _applyNodePath();
    });
  }

  @override
  void dispose() {
    _nodePath.dispose();
    _nodeFocus.dispose();
    super.dispose();
  }

  /// Writes the field into the settings: blank is "discover", which the
  /// group stores as nothing rather than as an executable called "".
  void _applyNodePath() {
    final ai = widget.ai;
    final typed = _nodePath.text.trim();
    final next = typed.isEmpty ? null : typed;
    if (next == ai.settings.nodePath) return;
    ai.applySettings(ai.settings.copyWith(nodePath: next));
  }

  Future<void> _pickNodePath(WebworkExecutablePicker picker) async {
    final ai = widget.ai;
    final chosen = await picker.pickExecutable(context);
    if (chosen == null || !mounted) return;
    _nodePath.text = chosen;
    ai.applySettings(ai.settings.copyWith(nodePath: chosen));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ai = widget.ai;
    final pinned = ai.settings.hostedWorkspace;
    final candidates = ai.candidates;

    // The identities currently answering, deduplicated: two windows on one
    // workspace answer identically (D13 §2.3) and the *setting* cannot tell
    // them apart, so offering the name twice would promise a choice the pin
    // cannot express. Which of them is then used, and that it was ambiguous,
    // is the transport's own notice to give.
    final offered = <String>{
      for (final c in candidates ?? const []) c.identity,
    };

    // A pin that nothing is answering to is KEPT and shown as such. Settings
    // are routinely edited with the editor closed, so dropping it would erase
    // a correct configuration for being momentarily unverifiable — and it is
    // exactly the case the user needs named, because otherwise the failure
    // arrives later as "unreachable".
    final stale =
        pinned != null && candidates != null && !offered.contains(pinned);

    // The field follows the setting when something other than the field
    // changed it — the picker, the settings container being read — but never
    // while the user is typing in it.
    final storedNodePath = ai.settings.nodePath ?? '';
    if (!_nodeFocus.hasFocus && _nodePath.text != storedNodePath) {
      _nodePath.text = storedNodePath;
    }
    final executablePicker = webworkExecutablePickerOf(context);

    // One `RadioGroup` over the whole section rather than a `groupValue` on
    // each tile: the selection is one fact and the tiles are its renderings,
    // and this is the shape Flutter now requires.
    return RadioGroup<String?>(
      groupValue: pinned,
      onChanged: (value) =>
          ai.applySettings(ai.settings.copyWith(hostedWorkspace: value)),
      child: Column(
        key: const Key('webwork-settings-ai'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Divider(height: 16),
          WebworkSettingsHeading(
            WebworkAiSettingsWords.heading(),
            trailing: ai.isDiscovering
                ? const SizedBox(
                    key: Key('webwork-settings-ai-scanning'),
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : IconButton(
                    key: const Key('webwork-settings-ai-rescan'),
                    icon: const Icon(Icons.refresh, size: 18),
                    tooltip: WebworkAiSettingsWords.rescan(),
                    onPressed: ai.refreshWorkspaces,
                  ),
          ),
          SwitchListTile(
            key: const Key('webwork-settings-ai-enabled'),
            dense: true,
            title: Text(WebworkAiSettingsWords.use()),
            subtitle: Text(
              ai.settings.enabled
                  ? WebworkAiSettingsWords.enabled()
                  : WebworkAiSettingsWords.disabled(),
            ),
            value: ai.settings.enabled,
            onChanged: (value) =>
                ai.applySettings(ai.settings.copyWith(enabled: value)),
          ),
          // D13 §9 `ai.folderEnabled`: one switch per folder of an
          // open document, plus any location that carries a rule, so a rule on
          // a folder that is closed now can still be seen and removed. Disabled
          // while the global switch is off — that switch already wins.
          for (final folder in _aiFolders(context, ai))
            SwitchListTile(
              key: Key('webwork-settings-ai-folder-$folder'),
              dense: true,
              title: Text(folder),
              subtitle: Text(
                ai.settings.folderEnabled.containsKey(folder)
                    ? WebworkAiSettingsWords.folderRule()
                    : WebworkAiSettingsWords.folderInherits(),
              ),
              value: ai.settings.enabledForFolder(folder),
              onChanged: ai.settings.enabled
                  ? (allowed) => ai.applySettings(
                      _withFolder(ai.settings, folder, allowed),
                    )
                  : null,
            ),
          RadioListTile<String?>(
            key: const Key('webwork-settings-ai-any'),
            dense: true,
            value: null,
            title: Text(WebworkAiSettingsWords.anyWindow()),
            subtitle: Text(WebworkAiSettingsWords.anyWindowHint()),
          ),
          for (final identity in offered)
            RadioListTile<String?>(
              key: Key('webwork-settings-ai-workspace-$identity'),
              dense: true,
              value: identity,
              title: Text(identity),
              subtitle: Text(
                _portsFor(identity, candidates!).length > 1
                    ? WebworkAiSettingsWords.ports(
                        _portsFor(identity, candidates),
                      )
                    : WebworkAiSettingsWords.port(
                        _portsFor(identity, candidates).single,
                      ),
              ),
            ),
          if (stale)
            RadioListTile<String?>(
              key: const Key('webwork-settings-ai-stale'),
              dense: true,
              value: pinned,
              secondary: Icon(
                Icons.help_outline,
                color: theme.colorScheme.tertiary,
              ),
              title: Text(pinned),
              subtitle: Text(WebworkAiSettingsWords.stale()),
            ),
          if (candidates != null && candidates.isEmpty)
            ListTile(
              key: const Key('webwork-settings-ai-none'),
              dense: true,
              title: Text(WebworkAiSettingsWords.noWindow()),
              subtitle: Text(WebworkAiSettingsWords.noWindowHint()),
            ),
          // D13 §9 `ai.nodePath`: the Node.js the standalone AI
          // server runs on. Absent for a build with no standalone transport —
          // nothing would run on it. Typeable, unlike the workspace pin: a
          // path is something a user can know, and Discover shows what the
          // search finds without it so the override is an informed one.
          if (ai.discoverNode != null) ...[
            const Divider(height: 16),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
              child: Text(
                WebworkAiSettingsWords.nodeHeading(),
                style: theme.textTheme.labelMedium,
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    child: TextField(
                      key: const Key('webwork-settings-ai-node'),
                      controller: _nodePath,
                      focusNode: _nodeFocus,
                      decoration: InputDecoration(
                        isDense: true,
                        hintText: WebworkAiSettingsWords.nodeHint(),
                      ),
                      onSubmitted: (_) => _applyNodePath(),
                    ),
                  ),
                  if (executablePicker != null)
                    IconButton(
                      key: const Key('webwork-settings-ai-node-pick'),
                      icon: const Icon(Icons.folder_open, size: 18),
                      tooltip: WebworkAiSettingsWords.nodePick(),
                      onPressed: () => _pickNodePath(executablePicker),
                    ),
                  if (ai.isDiscoveringNode)
                    const Padding(
                      padding: EdgeInsets.all(12),
                      child: SizedBox(
                        key: Key('webwork-settings-ai-node-discovering'),
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    )
                  else
                    TextButton(
                      key: const Key('webwork-settings-ai-node-discover'),
                      onPressed: () {
                        _applyNodePath();
                        unawaited(ai.refreshNode());
                      },
                      child: Text(WebworkAiSettingsWords.nodeDiscover()),
                    ),
                ],
              ),
            ),
            if (ai.nodeDiscovery case final found?)
              ListTile(
                key: const Key('webwork-settings-ai-node-found'),
                dense: true,
                leading: Icon(
                  found.found ? Icons.check_circle_outline : Icons.help_outline,
                  color: found.found
                      ? theme.colorScheme.primary
                      : theme.colorScheme.tertiary,
                ),
                title: Text(
                  found.found
                      ? WebworkAiSettingsWords.nodeFound()
                      : WebworkAiSettingsWords.nodeMissing(found.floor),
                ),
                // Where the search looked and what it found, in
                // tom_tool_installer_ui's words.
                subtitle: Text(
                  agentSdkNodeFindingsText(found.findings, found.floor),
                ),
              ),
          ],
          // Shown only after a write was actually refused — the same rule the
          // sync group keeps, and for the same D3 §1.3 reason.
          if (ai.settingsPersisted == false)
            ListTile(
              key: const Key('webwork-settings-ai-unsaved'),
              dense: true,
              leading: Icon(
                Icons.warning_amber_outlined,
                color: theme.colorScheme.tertiary,
              ),
              title: Text(WebworkAiSettingsWords.unsaved()),
              subtitle: Text(WebworkAiSettingsWords.unsavedHint()),
            ),
        ],
      ),
    );
  }

  List<int> _portsFor(
    String identity,
    List<WebworkAiWorkspaceCandidate> candidates,
  ) => [
    for (final c in candidates)
      if (c.identity == identity) c.port,
  ]..sort();
}

/// The D3 §7.1 diagnostics log — where it is, how to get at it, and how much
/// it keeps.
///
/// Not a §1.2 settings group: §7.1 puts the location and the level in
/// **device** settings, which describe the machine and are deliberately not
/// synced. The level is the one thing here a user sets — `debug` is how a
/// support request gets verbose output without a rebuild — and `info` stays
/// the default.
///
/// **Absent when the host writes no log**, which is the honest answer for the
/// browser — a rolling file is not a thing a tab has — and for any build that
/// binds only the in-memory ring. A section that offered to reveal a file that
/// does not exist would be worse than none.
class WebworkDiagnosticsSettingsSection extends StatefulWidget {
  const WebworkDiagnosticsSettingsSection({super.key});

  @override
  State<WebworkDiagnosticsSettingsSection> createState() =>
      _DiagnosticsSettingsSectionState();
}

/// What each level keeps, in the words the section uses.
String _logLevelLabel(TomDiagnosticLevel level) => switch (level) {
  TomDiagnosticLevel.error => 'Errors only',
  TomDiagnosticLevel.warn => 'Errors and warnings',
  TomDiagnosticLevel.info => 'Operations (default)',
  TomDiagnosticLevel.debug => 'Everything, for troubleshooting',
};

class _DiagnosticsSettingsSectionState
    extends State<WebworkDiagnosticsSettingsSection> {
  /// Whether the last level set was recorded; null until one is set.
  bool? _saved;

  Future<void> _setLevel(
    WebworkDiagnosticsLog log,
    TomDiagnosticLevel level,
  ) async {
    final saved = await log.setLevel(level);
    if (!mounted) return;
    setState(() => _saved = saved);
  }

  @override
  Widget build(BuildContext context) {
    final log = WebworkAppState.of(context).diagnosticsLog;
    if (log == null) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final failure = log.failure;
    return Padding(
      key: const Key('webwork-settings-diagnostics'),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const WebworkSettingsHeading('Logs', padding: EdgeInsets.zero),
          const SizedBox(height: 4),
          Text(
            'Operations are logged to a rolling file on this device. It '
            'records what was done and where — never document content, and '
            'never a secret.',
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: 6),
          SelectableText(log.path, style: theme.textTheme.bodySmall),
          if (failure != null) ...[
            const SizedBox(height: 6),
            Text(
              'Logging stopped: $failure',
              key: const Key('webwork-diagnostics-failure'),
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.error,
              ),
            ),
          ],
          const SizedBox(height: 6),
          DropdownButton<TomDiagnosticLevel>(
            key: const Key('webwork-diagnostics-level'),
            // The panel's width, so a label never runs past a phone's edge.
            isExpanded: true,
            value: log.level,
            onChanged: (level) {
              if (level != null) unawaited(_setLevel(log, level));
            },
            items: [
              for (final level in TomDiagnosticLevel.values)
                DropdownMenuItem(
                  key: Key('webwork-diagnostics-level-${level.name}'),
                  value: level,
                  child: Text(_logLevelLabel(level)),
                ),
            ],
          ),
          if (_saved == false)
            Text(
              'Applied, but not saved: this device\'s settings file could not '
              'be written, so the next start uses the level it states.',
              key: const Key('webwork-diagnostics-level-not-saved'),
              style: theme.textTheme.bodySmall,
            ),
          const SizedBox(height: 6),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              key: const Key('webwork-diagnostics-reveal'),
              onPressed: log.reveal,
              icon: const Icon(Icons.folder_open_outlined, size: 16),
              label: const Text('Reveal log'),
            ),
          ),
        ],
      ),
    );
  }
}

/// The executable picker the host behind [context] offers, if any — the AI
/// section's Choose button exists only where this answers.
WebworkExecutablePicker? webworkExecutablePickerOf(BuildContext context) {
  final actions = WebworkAppState.maybeOf(context)?.actions;
  return actions is WebworkExecutablePicker
      ? actions as WebworkExecutablePicker
      : null;
}

/// The folders the AI section offers a rule for: every open document's
/// folder, and every location that already carries a rule.
List<String> _aiFolders(BuildContext context, WebworkAiController ai) {
  final app = WebworkAppState.maybeOf(context);
  return {
    if (app != null)
      for (final locator in app.workspace.documents.keys)
        webworkAnnotationScopeFor(locator).folder,
    ...ai.settings.folderEnabled.keys,
  }.toList()..sort();
}

/// [settings] with [folder] allowed or not, storing a rule only where one is
/// needed: switching a folder back to what its container already says
/// removes its own rule rather than restating the container's.
WebworkAiSettings _withFolder(
  WebworkAiSettings settings,
  String folder,
  bool allowed,
) {
  final inherited = settings.withFolderEnabled(folder, null);
  return inherited.enabledForFolder(folder) == allowed
      ? inherited
      : settings.withFolderEnabled(folder, allowed);
}
