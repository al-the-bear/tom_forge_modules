// Section references: tom_specs_editor_specification.md

import 'dart:async';

import 'package:tom_core_agentic/tom_core_agentic.dart';
import 'package:tom_file_system/tom_file_system.dart';
import 'package:tom_forge_kit/tom_forge_kit.dart';
import 'package:tom_agentic_ui/tom_agentic_ui.dart';

import 'agent_chat_view.dart';
import 'queue/prompt_queue_editor.dart';
import 'trail/prompt_trail_editor.dart';

/// Reusable agent chat module (§4.2, §6, §11).
///
/// Contributed by any agent/chat-enabled Forge tool. It owns the connection,
/// send, prompt-trail and prompt-queue controllers and exposes the three §5
/// placement-ready surfaces: the [chatView] (connection picker + composer) for
/// the bottom panel, plus the [queueEditor] (Col 2) and [trailEditor] (Col 3)
/// for the middle splits. On [activate] it restores the persisted binding and
/// queue/trail state, then kicks off a port scan (19900–19909) so the picker is
/// populated as soon as the application is shown.
///
/// It is a [ForgeKitModule]: it needs nothing of a host beyond the kit, so
/// any application registers it — the panel shell's registry too
/// (`DefaultShellApi.registerModule`, or `DefaultModuleRegistry.register`
/// after `activate`), which places its editors and view as the application
/// lays them out.
///
/// All controllers are injectable so tests (and hosts that want to share one
/// connection across modules) can supply their own — e.g. a [sendController]
/// built over a fake transport so no socket is opened. A controller not given
/// keeps its sidecar (bridge choice, session id, trail, queue) in the
/// workspace [TomFileSystem] passed as `fileSystem`, at the default location
/// or the one `environment` (the host's process environment) names.
class AgentChatModule extends ForgeKitModule {
  AgentChatModule({
    required TomFileSystem fileSystem,
    Map<String, String> environment = const {},
    AgentConnectionController? controller,
    AgentSendController? sendController,
    PromptTrailController? trailController,
    PromptQueueController? queueController,
    PromptCompose? compose,
    PromptCompose? composePreview,
    List<ChatComposerProfile> profiles = const <ChatComposerProfile>[],
    String? selectedProfileId,
    void Function(String? profileId)? onProfileSelected,
    void Function(String turnId)? onTurnBegin,
    void Function()? onTurnEnd,
  }) : controller =
           controller ??
           AgentConnectionController(
             store: BridgeChoiceStore.resolveDefault(
               fileSystem,
               environment: environment,
             ),
           ) {
    this.sendController =
        sendController ??
        AgentSendController(
          connection: this.controller,
          sessionStore: SpecSessionStore.resolveDefault(
            fileSystem,
            environment: environment,
          ),
        );
    this.trailController =
        trailController ??
        PromptTrailController(
          store: PromptTrailStore.resolveDefault(
            fileSystem,
            environment: environment,
          ),
        );
    coordinator = ChatSendCoordinator(
      send: this.sendController,
      trail: this.trailController,
      compose: compose,
      onTurnBegin: onTurnBegin,
      onTurnEnd: onTurnEnd,
    );
    this.queueController =
        queueController ??
        PromptQueueController(
          coordinator: coordinator,
          store: PromptQueueStore.resolveDefault(
            fileSystem,
            environment: environment,
          ),
        );
    _view = AgentChatView(
      controller: this.controller,
      sendController: this.sendController,
      queueController: this.queueController,
      coordinator: coordinator,
      composePreview: composePreview,
      profiles: profiles,
      selectedProfileId: selectedProfileId,
      onProfileSelected: onProfileSelected,
      textScope: textScope,
    );
    // The view is graded in the module's scope wherever a host draws it
    // (`forgeViewBody`).
    forgeBindViewAuth(_view, textScope, 'views.chatView');
    _views = [_view];
    _queueEditor = PromptQueueEditor(
      controller: this.queueController,
      textScope: textScope,
    );
    _trailEditor = PromptTrailEditor(
      controller: this.trailController,
      textScope: textScope,
    );
    _editors = [_queueEditor, _trailEditor];
  }

  /// The shared connection controller (scan + binding state).
  final AgentConnectionController controller;

  /// The send controller streaming agent answers (§7).
  late final AgentSendController sendController;

  /// The prompt trail of request/answer pairs (§11.3).
  late final PromptTrailController trailController;

  /// The prompt queue (§11.2).
  late final PromptQueueController queueController;

  /// Sends a composed prompt and records the exchange in the trail (§11.1).
  late final ChatSendCoordinator coordinator;

  late final AgentChatView _view;
  late final List<ForgeView> _views;
  late final PromptQueueEditor _queueEditor;
  late final PromptTrailEditor _trailEditor;
  late final List<ForgeEditor> _editors;

  /// The chat view (connection picker + composer), for the bottom panel.
  AgentChatView get chatView => _view;

  /// The prompt-queue editor, for the §5 Col 2 middle split.
  PromptQueueEditor get queueEditor => _queueEditor;

  /// The prompt-trail editor, for the §5 Col 3 middle split.
  PromptTrailEditor get trailEditor => _trailEditor;

  @override
  String get displayName => textScope.text('module.nameText.label');

  @override
  void activate(ForgeKitApi api) {
    // Restore the persisted binding + queue/trail, then scan for live servers.
    // The scan runs asynchronously; the picker reflects progress via the
    // controller.
    unawaited(controller.loadPersisted());
    unawaited(trailController.load());
    unawaited(queueController.load());
    unawaited(controller.scan());
  }

  @override
  void deactivate() {}

  @override
  List<ForgeEditor> get editors => _editors;

  @override
  List<ForgeView> get views => _views;

  @override
  List<ForgeAction> get actions => const [];

  @override
  List<ForgeShortcutBinding> get shortcuts => const [];
}
