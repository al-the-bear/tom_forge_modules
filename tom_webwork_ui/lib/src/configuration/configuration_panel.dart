/// The left panels of the pinned Configuration and Account areas (D4 §2.1,
/// §5): Webwork's settings groups as `tom_configuration_ui` tiles in one
/// column. The middle panel keeps what it showed, so a setting is changed
/// beside the document it concerns.
library;

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:tom_configuration_ui/tom_configuration_ui.dart';
import 'package:tom_credentials_ui/tom_credentials_ui.dart'
    show TomSignInIndicator;
import 'package:tom_forge_core/tom_forge_core.dart';
import 'package:tom_forge_kit/tom_forge_kit.dart' show ForgeTextScope;
import 'package:tom_forge_shared_ui/tom_forge_shared_ui.dart' show ForgeGraded;

import '../content/attachment.dart' show webworkUiScope;
import '../notifications/notification_sources.dart' show webworkPlaceName;
import '../shell/app_state.dart';
import '../shell/document_properties.dart';
import '../shell/panels/device_settings_sections.dart'
    show WebworkDeviceScopeHeader;
import '../shell/panels/settings_storage_banner.dart';
import '../texts/package_scope.dart';
import 'configuration_descriptions.dart';
import 'configuration_group_wiring.dart' show WebworkConfigurationGroups;
import 'webwork_configuration.dart';

/// The tiles of [ids] that have something to configure on this build.
List<Widget> _tiles(WebworkConfiguration configuration, List<String> ids) => [
  for (final id in ids)
    if (configuration.isAvailable(id))
      if (configuration.descriptionOf(id) case final description?)
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 4, 8, 4),
          child: ForgeConfigurationTile.of(
            ForgeConfigurationSectionRef(
              description,
              description.sections.single,
            ),
            textScope: webworkConfigurationTextScope(),
          ),
        ),
];

/// The tiles over the session's values.
class _Tiles extends StatelessWidget {
  const _Tiles({required this.configuration, required this.children});

  final WebworkConfiguration configuration;
  final List<Widget> Function() children;

  @override
  Widget build(BuildContext context) {
    // Drawn at once: before its load the values service answers the
    // defaults, and the tiles follow it when the stored values arrive.
    unawaited(configuration.load());
    // The hooks that open a dialog or a picker do it over this panel.
    configuration.groups.panelContext = context;
    return ForgeConfigurationScope(
      values: configuration.values,
      registry: webworkConfigurationEditors(),
      style: ForgeConfigurationTileStyle.compact,
      iconResolver: webworkConfigurationIcon,
      // The host's executable picker, for every file and tool path; a
      // folder path shows no Browse (the desktop root has no folder dialog).
      pickPath: configuration.groups.filePathPicker,
      canPickPath: WebworkConfigurationGroups.canPickPath,
      // Every tile built: the groups are few, and a setting can be scrolled
      // to wherever it is.
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: children(),
        ),
      ),
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
    child: Text(text, style: Theme.of(context).textTheme.titleSmall),
  );
}

class _Note extends StatelessWidget {
  const _Note(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
    child: Text(text, style: Theme.of(context).textTheme.bodySmall),
  );
}

/// The Configuration area's left panel: the settings container's state, the
/// synced groups, this device's groups, the area documents and the active
/// document's properties.
class WebworkConfigurationPanel extends StatelessWidget {
  const WebworkConfigurationPanel({super.key, this.withAccount = false});

  /// Adds the Account area's groups below: a host with one settings surface
  /// (Forge's configuration page in Webforge).
  final bool withAccount;

  static const panelKey = Key('webwork-settings-panel');
  static const documentPropertiesKey = Key(
    'webwork-configuration-document-properties',
  );

  @override
  Widget build(BuildContext context) {
    final app = WebworkAppState.of(context);
    final configuration = app.configuration;
    return KeyedSubtree(
      key: panelKey,
      child: _Tiles(
        configuration: configuration,
        children: () {
          final textScope = ForgeTextScope(webworkUiScope());
          return [
            // The one fact that qualifies every synced line below.
            const WebworkSettingsStorageBanner(),
            _Heading(textScope.text('configuration.syncedText.label')),
            ..._tiles(configuration, webworkSyncedConfigurationIds),
            _Heading(textScope.text('configuration.deviceText.label')),
            // Which file this device's settings live in, or that the build
            // keeps none.
            const WebworkDeviceScopeHeader(),
            ..._tiles(configuration, webworkDeviceConfigurationIds),
            // Configuration's last group before the active document: each
            // shortcut area's document (D4 §2.1).
            _Heading(textScope.text('configuration.areaDocumentsText.label')),
            ..._tiles(configuration, webworkAreaDocumentsConfigurationIds),
            _Heading(
              textScope.text('configuration.documentPropertiesText.label'),
            ),
            const _DocumentProperties(),
            if (withAccount) ...[
              _Heading(textScope.text('account.accountText.label')),
              ..._accountChildren(app),
            ],
          ];
        },
      ),
    );
  }
}

/// Document properties of the active document (D4 §5.1).
class _DocumentProperties extends StatelessWidget {
  const _DocumentProperties();

  @override
  Widget build(BuildContext context) {
    final app = WebworkAppState.of(context);
    return ListenableBuilder(
      listenable: Listenable.merge([app, app.tabs]),
      builder: (context, _) {
        final textScope = ForgeTextScope(webworkUiScope());
        // The document in front of the middle panel, which Configuration
        // leaves showing (D4 §2.1).
        final locator = app.tabs.activeTab?.documentLocator;
        if (locator == null || !app.workspace.documents.containsKey(locator)) {
          return _Note(
            textScope.text('configuration.noActiveDocumentText.label'),
          );
        }
        final grade = textScope.auth('configuration.documentPropertiesButton');
        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                webworkPlaceName(locator),
                style: Theme.of(context).textTheme.bodyMedium,
              ),
              const SizedBox(height: 4),
              ForgeGraded(
                grade: grade,
                child: OutlinedButton(
                  key: WebworkConfigurationPanel.documentPropertiesKey,
                  onPressed: !grade.isInteractive
                      ? null
                      : () {
                          // Checked again when it runs.
                          if (!ForgeTextScope(webworkUiScope())
                              .auth('configuration.documentPropertiesButton')
                              .isInteractive) {
                            return;
                          }
                          unawaited(
                            showWebworkDocumentProperties(
                              context,
                              app,
                              locator,
                            ),
                          );
                        },
                  child: Text(
                    textScope.text(
                      'configuration.documentPropertiesButton.label',
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// The Account area's left panel: identity, tokens, the browser root's
/// sign-in and the teams to come.
class WebworkAccountPanel extends StatelessWidget {
  const WebworkAccountPanel({super.key});

  static const panelKey = Key('webwork-account-panel');
  static const teamsKey = Key('webwork-account-teams');

  @override
  Widget build(BuildContext context) {
    final app = WebworkAppState.of(context);
    final configuration = app.configuration;
    return KeyedSubtree(
      key: panelKey,
      child: _Tiles(
        configuration: configuration,
        children: () => _accountChildren(app),
      ),
    );
  }
}

/// The Account area's entries: identity and tokens, the sign-in, the teams.
List<Widget> _accountChildren(WebworkAppState app) {
  final textScope = ForgeTextScope(webworkUiScope());
  return [
    ..._tiles(app.configuration, webworkAccountConfigurationIds),
    if (app.signIn case final signIn?) ...[
      _Heading(textScope.text('account.signInText.label')),
      Padding(
        padding: const EdgeInsets.fromLTRB(12, 0, 16, 8),
        child: Align(
          alignment: Alignment.centerLeft,
          // tom_credentials_ui's, made in its package's scope.
          child: webworkInPackageScope(
            'tom_credentials_ui',
            () => TomSignInIndicator(controller: signIn),
          ),
        ),
      ),
    ],
    _Heading(textScope.text('account.teamsText.label')),
    KeyedSubtree(
      key: WebworkAccountPanel.teamsKey,
      child: _Note(textScope.text('account.teamsComingText.label')),
    ),
  ];
}
