/// The collaboration group drawn by its own panel (D4 §5, C17): the editor
/// of its tile in the Configuration area (`configuration/`), since
/// `tom_configuration_ui` has no editor for a backend choice with its
/// migration; the heading of the section steps aside there, the tile naming
/// the group.
///
/// A section whose group has nothing to configure on this build is absent
/// rather than empty.
library;

import 'package:tom_annotations_ui/tom_annotations_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';

import '../../collaboration/section_annotation_panel.dart';
import '../app_state.dart';
import 'settings_scope.dart';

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
/// **A pin never converts.** D11 §4.2 resolves a folder's form by discovery
/// first: an existing collaboration file always wins over the preference,
/// because a folder holding an encrypted sidecar and a setting saying plaintext
/// must not grow a second file beside the first. A pin therefore governs the
/// file a folder does not have yet, and on a folder that already has one it
/// does nothing at all until somebody converts. Saying that out loud, and
/// offering the conversion beside it, is the whole of this section's job — a
/// pin that silently did nothing would be worse than no pin.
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
          // (D11 §4.2: discovery wins), so where the two disagree the section
          // says so and offers the conversion rather than letting the
          // preference look like it took effect.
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
              // Read-only here by design (D11 §5): only a completed migration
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
