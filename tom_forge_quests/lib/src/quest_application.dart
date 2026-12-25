import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tom_flutter_ui/tom_flutter_ui.dart' show TomText;
import 'package:tom_forge_kit/tom_forge_kit.dart';
import 'package:tom_forge_shell/tom_forge_shell.dart'
    show
        ForgeApplication,
        ForgeApplicationContext,
        ForgeApplicationFactory,
        ForgeApplicationLifecycle,
        MiddlePanelConfig,
        PanelConfig,
        PanelLayout,
        PanelTabConfig;

import 'quests_trail.dart';

/// The application kind of a quest application, in the registry and in
/// `.forge/state/applications.json`.
const questApplicationKind = 'quest';

/// The payload key holding the quest id of a quest application.
const questPayloadKey = 'quest';

/// The quest a quest application shows, or null for any other application.
String? questOf(ForgeApplication application) =>
    application.kind == questApplicationKind
    ? application.payload[questPayloadKey] as String?
    : null;

/// The containers of a quest application's frame: where the quest runtime's
/// views go.
enum ForgeQuestContainer {
  /// The quest's views (`@TOM`).
  tom(Icons.flag_outlined),

  /// The workspace's views (`@TOM WS`).
  tomWorkspace(Icons.workspaces_outline),

  /// The chat (`@CHAT`).
  chat(Icons.chat_bubble_outline),

  /// The workspace's output (`@WS`).
  workspace(Icons.terminal);

  const ForgeQuestContainer(this.icon);

  /// The container's icon.
  final IconData icon;
}

/// The name of [container] (its tab title, `@TOM` ...), read in
/// [textScope].
String forgeQuestContainerName(
  ForgeTextScope textScope,
  ForgeQuestContainer container,
) => switch (container) {
  ForgeQuestContainer.tom => textScope.text('areas.tomTab.text'),
  ForgeQuestContainer.tomWorkspace => textScope.text(
    'areas.tomWorkspaceTab.text',
  ),
  ForgeQuestContainer.chat => textScope.text('areas.chatTab.text'),
  ForgeQuestContainer.workspace => textScope.text('areas.workspaceTab.text'),
};

/// The grade of [container]'s tab in [textScope] (`areas.<container>Tab`):
/// a container the user may not see gets no tab.
TomAuthState forgeQuestContainerGrade(
  ForgeTextScope textScope,
  ForgeQuestContainer container,
) => switch (container) {
  ForgeQuestContainer.tom => textScope.auth('areas.tomTab'),
  ForgeQuestContainer.tomWorkspace => textScope.auth('areas.tomWorkspaceTab'),
  ForgeQuestContainer.chat => textScope.auth('areas.chatTab'),
  ForgeQuestContainer.workspace => textScope.auth('areas.workspaceTab'),
};

/// What [container] shows of [quest]: the text renders its own words from
/// [textScope]'s scope, with the quest as its parameter.
TomText forgeQuestContainerPlaceholder(
  ForgeTextScope textScope,
  ForgeQuestContainer container,
  String quest, {
  TextStyle? style,
}) {
  final scope = textScope.scope;
  final params = {'quest': quest};
  return switch (container) {
    ForgeQuestContainer.tom => TomText(
      tomId: 'areas.tomPlaceholderText',
      scope: scope,
      params: params,
      style: style,
    ),
    ForgeQuestContainer.tomWorkspace => TomText(
      tomId: 'areas.tomWorkspacePlaceholderText',
      scope: scope,
      params: params,
      style: style,
    ),
    ForgeQuestContainer.chat => TomText(
      tomId: 'areas.chatPlaceholderText',
      scope: scope,
      params: params,
      style: style,
    ),
    ForgeQuestContainer.workspace => TomText(
      tomId: 'areas.workspacePlaceholderText',
      scope: scope,
      params: params,
      style: style,
    ),
  };
}

/// Makes the quest applications: one [ForgeApplication] of kind
/// [questApplicationKind] per quest, its payload `{'quest': <id>}`, titled by
/// the registry's caller (the quest id). The frame is a [PanelLayout]: @TOM
/// and @TOM WS as the left panel's tabs, one middle group for editors, @CHAT
/// and @WS as the bottom panel's tabs — each holding a
/// [ForgeQuestPlaceholderView] until the quest runtime's views take its
/// place. At most one application per quest is the opener's rule
/// (`ForgeQuestsModule.openQuest`); the factory makes what it is asked for,
/// as a restore needs.
class ForgeQuestApplicationFactory implements ForgeApplicationFactory {
  /// The applications' texts are read in [textScope] (the quests module's;
  /// by default the scope the factory is constructed in).
  ForgeQuestApplicationFactory({ForgeTextScope? textScope})
    : textScope = textScope ?? ForgeTextScope();

  /// Where the quest applications read their texts.
  final ForgeTextScope textScope;

  @override
  String get kind => questApplicationKind;

  @override
  ForgeApplication create(ForgeApplicationContext context, String title) {
    final quest = context.payload[questPayloadKey];
    if (quest is! String || quest.isEmpty) {
      throw ArgumentError.value(
        context.payload,
        'payload',
        'a quest application needs {"$questPayloadKey": <quest id>}',
      );
    }
    questsTrailEvent('create ${context.id} for quest "$quest"');
    PanelTabConfig tab(ForgeQuestContainer container) => PanelTabConfig(
      title: forgeQuestContainerName(textScope, container),
      icon: container.icon,
      sections: [ForgeQuestPlaceholderView(quest, container, textScope)],
    );
    return ForgeApplication(
      id: context.id,
      title: title,
      icon: Icons.flag,
      kind: kind,
      payload: context.payload,
      lifecycle: ForgeQuestApplicationLifecycle(quest, textScope: textScope),
      layout: PanelLayout(
        leftPanel: PanelConfig(
          initialSize: 280,
          tabs: [
            for (final container in const [
              ForgeQuestContainer.tom,
              ForgeQuestContainer.tomWorkspace,
            ])
              if (forgeQuestContainerGrade(textScope, container).isVisible)
                tab(container),
          ],
        ),
        bottomPanel: PanelConfig(
          initialSize: 220,
          tabs: [
            for (final container in const [
              ForgeQuestContainer.chat,
              ForgeQuestContainer.workspace,
            ])
              if (forgeQuestContainerGrade(textScope, container).isVisible)
                tab(container),
          ],
        ),
        middlePanels: const [MiddlePanelConfig()],
      ),
    );
  }
}

/// The lifecycle of a quest application. What it reports is what the quest
/// runtime running for the quest sets: [backgroundWork] while its queue or
/// timers run (the application's state is then never evicted), [busyLabel]
/// as the switcher's badge, and while busy a close — and a quit (Forge asks
/// every application's `closing`) — is vetoed with what it is busy with.
/// Before a runtime is connected both stay unset, and the application closes
/// unasked.
class ForgeQuestApplicationLifecycle extends ForgeApplicationLifecycle {
  ForgeQuestApplicationLifecycle(this.quest, {ForgeTextScope? textScope})
    : textScope = textScope ?? ForgeTextScope();

  /// Where the lifecycle reads the reason it gives for refusing to close.
  final ForgeTextScope textScope;

  /// The quest the application shows.
  final String quest;

  /// Whether the quest runtime has work running while the application is not
  /// shown.
  final ValueNotifier<bool> backgroundWork = ValueNotifier(false);

  /// What the quest runtime is busy with (e.g. "Queue sending 3 prompts"), or
  /// null when idle.
  final ValueNotifier<String?> busyLabel = ValueNotifier(null);

  @override
  ValueListenable<bool> get hasBackgroundWork => backgroundWork;

  @override
  ValueListenable<String?> get busy => busyLabel;

  @override
  Future<String?> closing(ForgeApplication application) async {
    final label = busyLabel.value;
    questsTrailEvent('closing ${application.id}: ${label ?? 'idle'}');
    return label == null
        ? null
        : textScope.text(
            'application.busyMessage.text',
            params: {'quest': quest, 'work': label},
          );
  }

  @override
  void activated(ForgeApplication application) =>
      questsTrailEvent('activated ${application.id} ($quest)');

  @override
  void closed(ForgeApplication application) {
    questsTrailEvent('closed ${application.id} ($quest)');
  }
}

/// What a container of the quest application frame shows until the quest
/// runtime's views are there: the container, the quest, and that the runtime
/// is not connected yet.
class ForgeQuestPlaceholderView extends ForgeView {
  ForgeQuestPlaceholderView(this.quest, this.container, [ForgeTextScope? scope])
    : textScope = scope ?? ForgeTextScope(),
      title = ValueNotifier(
        forgeQuestContainerName(scope ?? ForgeTextScope(), container),
      );

  final String quest;
  final ForgeQuestContainer container;

  /// Where the view reads its texts.
  final ForgeTextScope textScope;

  @override
  final ValueListenable<String> title;

  @override
  final ValueListenable<String?> titleExtension = ValueNotifier(null);

  @override
  IconData get icon => container.icon;

  @override
  ForgeComponentSizeHints get sizeHints => const ForgeComponentSizeHints();

  @override
  Widget buildMain(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      key: ValueKey('forge.quest.placeholder.${container.name}.$quest'),
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          forgeQuestContainerPlaceholder(
            textScope,
            container,
            quest,
            style: theme.textTheme.titleSmall,
          ),
          const SizedBox(height: 4),
          Text(
            textScope.text('areas.notConnectedText.label'),
            style: theme.textTheme.bodySmall,
          ),
        ],
      ),
    );
  }

  @override
  Widget buildCopy(BuildContext context) => buildMain(context);
}
