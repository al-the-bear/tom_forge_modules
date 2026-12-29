/// The Documents area's empty state (D4 §2.1): what its middle panel shows
/// with nothing open — still a drop target for an Explorer row (the
/// layout's).
library;

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart'
    show TomAuthState;
import 'package:tom_forge_kit/tom_forge_kit.dart'
    show
        ForgeTextScope,
        forgeActionListed,
        forgeActionMayRun,
        forgeActionPermitted;
import 'package:tom_forge_shared_ui/tom_forge_shared_ui.dart' show ForgeGraded;

import '../area_documents/area_documents.dart' show webworkRegisterLocation;
import '../content/attachment.dart' show webworkUiScope;
import '../lifecycle/open_flow.dart' show runWebworkOpen;
import 'app_state.dart';
import 'shell_actions.dart';
import 'status_line.dart' show webworkDocumentDisplayName;

/// Create, open, the documents opened recently, and register a location:
/// the empty state's own actions. New and Open are the frame's actions
/// (`webwork.newDocument`, `webwork.openDocument`), shown and run under their
/// grades; New offers the quick-start documents (the create dialog's *Start
/// with*). A recent document opens again through the host's open flow, under
/// Open's grade. *Register a location* is offered where the host can pick
/// places and keeps them (`WebworkLocationPicker`, `WebworkLocationBrowser`).
class WebworkWelcomePane extends StatelessWidget {
  const WebworkWelcomePane({super.key});

  static const newKey = ValueKey('welcome-new');
  static const openKey = ValueKey('welcome-open');
  @visibleForTesting
  static const registerKey = ValueKey('welcome-register-location');

  /// The row of a recent document.
  @visibleForTesting
  static ValueKey<String> recentKey(String locator) =>
      ValueKey('welcome-recent-$locator');

  @override
  Widget build(BuildContext context) {
    final app = WebworkAppState.of(context);
    return ListenableBuilder(
      listenable: Listenable.merge([app, app.recentDocuments]),
      builder: (context, _) => _build(context, app),
    );
  }

  Widget _build(BuildContext context, WebworkAppState app) {
    final textScope = ForgeTextScope(webworkUiScope());
    final theme = Theme.of(context);
    final actions = app.actions;
    final open = app.kitApi.actionRegistry.getAction('webwork.openDocument');
    final mayOpen = open != null && actions != null && forgeActionListed(open);
    final recent = [
      for (final locator in app.recentDocuments.locators)
        if (!app.workspace.openDocuments.containsKey(locator)) locator,
    ];
    final register = textScope.auth(
      'areas.documents.welcome.registerLocationButton',
    );
    final canRegister =
        register.isVisible &&
        actions is WebworkLocationPicker &&
        actions is WebworkLocationBrowser;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: ListView(
          key: const ValueKey('welcome-pane'),
          shrinkWrap: true,
          padding: const EdgeInsets.all(24),
          children: [
            Text(
              textScope.text('areas.documents.welcomeText.label'),
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontStyle: FontStyle.italic,
              ),
            ),
            const SizedBox(height: 16),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 8,
              runSpacing: 8,
              children: [
                _ActionButton(
                  key: newKey,
                  app: app,
                  grade: textScope.auth('areas.documents.welcome.newButton'),
                  actionId: 'webwork.newDocument',
                  icon: Icons.note_add_outlined,
                  label: textScope.text(
                    'areas.documents.welcome.newButton.label',
                  ),
                ),
                _ActionButton(
                  key: openKey,
                  app: app,
                  grade: textScope.auth('areas.documents.welcome.openButton'),
                  actionId: 'webwork.openDocument',
                  icon: Icons.folder_open_outlined,
                  label: textScope.text(
                    'areas.documents.welcome.openButton.label',
                  ),
                ),
                if (canRegister)
                  ForgeGraded(
                    grade: register,
                    child: OutlinedButton.icon(
                      key: registerKey,
                      icon: const Icon(Icons.add_location_alt_outlined),
                      label: Text(
                        textScope.text(
                          'areas.documents.welcome.registerLocationButton.label',
                        ),
                      ),
                      onPressed: register.isInteractive
                          ? () => unawaited(_register(context, actions!))
                          : null,
                    ),
                  ),
              ],
            ),
            if (recent.isNotEmpty && mayOpen) ...[
              const SizedBox(height: 24),
              Text(
                textScope.text('areas.documents.welcome.recentText.label'),
                style: theme.textTheme.titleSmall,
              ),
              const SizedBox(height: 4),
              for (final locator in recent)
                ListTile(
                  key: recentKey(locator),
                  dense: true,
                  leading: const Icon(Icons.description_outlined, size: 20),
                  title: Text(_name(locator)),
                  subtitle: Text(
                    locator,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  onTap: () {
                    // Checked again when it runs, as every action.
                    if (!forgeActionMayRun(open, where: 'welcomeRecent')) {
                      return;
                    }
                    unawaited(
                      runWebworkOpen(
                        context,
                        pickLocator: (_) async => locator,
                      ),
                    );
                  },
                ),
            ],
          ],
        ),
      ),
    );
  }

  static String _name(String locator) {
    try {
      return webworkDocumentDisplayName(locator);
    } on FormatException {
      return locator;
    }
  }

  /// Picks a place and registers it — checked again when it runs.
  static Future<void> _register(
    BuildContext context,
    WebworkShellActions actions,
  ) async {
    final textScope = ForgeTextScope(webworkUiScope());
    if (!textScope
        .auth('areas.documents.welcome.registerLocationButton')
        .isInteractive) {
      return;
    }
    if (actions is! WebworkLocationPicker ||
        actions is! WebworkLocationBrowser) {
      return;
    }
    final location = await (actions as WebworkLocationPicker).pickLocation(
      context,
    );
    if (location == null || !context.mounted) return;
    await webworkRegisterLocation(
      context,
      WebworkAppState.of(context),
      location,
    );
  }
}

/// A frame action as a button: shown and enabled under the action's own
/// grade and availability, run through it.
class _ActionButton extends StatelessWidget {
  const _ActionButton({
    super.key,
    required this.app,
    required this.grade,
    required this.actionId,
    required this.icon,
    required this.label,
  });

  final WebworkAppState app;

  /// The button's own grade; the action's applies too.
  final TomAuthState grade;
  final String actionId;
  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    final action = app.kitApi.actionRegistry.getAction(actionId);
    if (action == null || !forgeActionListed(action) || !grade.isVisible) {
      return const SizedBox.shrink();
    }
    final enabled =
        action.isEnabled() &&
        forgeActionPermitted(action) &&
        grade.isInteractive;
    return ForgeGraded(
      grade: grade,
      child: FilledButton.tonalIcon(
        icon: Icon(icon),
        label: Text(label),
        onPressed: enabled
            ? () {
                if (!grade.isInteractive ||
                    !forgeActionMayRun(action, where: 'welcome')) {
                  return;
                }
                unawaited(action.execute(const {}));
              }
            : null,
      ),
    );
  }
}
