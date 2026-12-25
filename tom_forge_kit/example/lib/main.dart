import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tom_file_system/tom_file_system.dart';
import 'package:tom_forge_core/tom_forge_core.dart'
    show ForgeContextMenuContribution;
import 'package:tom_forge_kit/tom_forge_kit.dart';
import 'package:tom_forge_shared_ui/tom_forge_shared_ui.dart'
    show ForgeRightPanel;

/// A minimal host of the kit: one window without editors that builds a
/// [DefaultKitApi] over a [ForgeMemoryStateStore] and an in-memory file
/// system, registers a module and lists the kit's actions as text. Beside
/// them a right panel ([ForgeRightPanelModel]) with a global Notifications
/// tab and a Review tab that only the Review area adds.
void main() => runApp(const KitExampleApp());

/// An editor host for a window that shows no editors: it only tells the
/// kit state what was asked.
class NoEditorHost implements ForgeEditorHost {
  NoEditorHost(this.state);

  final DefaultKitState state;

  @override
  Future<void> showEditor(
    ForgeEditor editor, {
    bool focus = true,
    Object? placement,
  }) async {
    state.addOpenEditor(editor);
    if (focus) state.setActiveEditor(editor);
  }

  @override
  Future<bool> closeEditor(ForgeEditor editor) async {
    state.removeOpenEditor(editor);
    return true;
  }

  @override
  void bringToFront(ForgeEditor editor) => state.setActiveEditor(editor);

  @override
  Future<ForgeEditor?> openEditorFor(Uri uri, {Object? placement}) async =>
      null;
}

/// A module contributing two actions.
class GreetingModule extends ForgeKitModule {
  final List<String> log = [];

  late final List<ForgeAction> _actions = [
    for (final id in ['example.hello', 'example.goodbye'])
      ForgeAction(
        id: id,
        label: id == 'example.hello' ? 'Say hello' : 'Say goodbye',
        execute: (_) async {
          log.add(id);
          return null;
        },
        isEnabled: () => true,
        isVisible: () => true,
      ),
  ];

  @override
  String get displayName => 'Greetings';

  @override
  void activate(ForgeKitApi api) {}

  @override
  void deactivate() {}

  @override
  List<ForgeEditor> get editors => const [];

  @override
  List<ForgeView> get views => const [];

  @override
  List<ForgeAction> get actions => _actions;

  @override
  List<ForgeShortcutBinding> get shortcuts => const [];

  @override
  List<ForgeContextMenuContribution> get contextMenus => const [];
}

/// A view showing a fixed text, for the right panel's subpanels.
class TextView extends ForgeView {
  TextView(String title, this.text) : title = ValueNotifier(title);

  @override
  final ValueNotifier<String> title;

  final ValueListenable<String> text;

  @override
  ValueListenable<String?> get titleExtension => ValueNotifier(null);

  @override
  IconData get icon => Icons.notes;

  @override
  ForgeComponentSizeHints get sizeHints => const ForgeComponentSizeHints(
    minSize: Size(120, 40),
    preferredSize: Size(260, 80),
  );

  @override
  Widget buildMain(BuildContext context) => ValueListenableBuilder<String>(
    valueListenable: text,
    builder: (context, value, _) =>
        Padding(padding: const EdgeInsets.all(8), child: Text(value)),
  );

  @override
  Widget buildCopy(BuildContext context) => buildMain(context);
}

class KitExampleApp extends StatefulWidget {
  const KitExampleApp({super.key});

  @override
  State<KitExampleApp> createState() => _KitExampleAppState();
}

class _KitExampleAppState extends State<KitExampleApp> {
  final DefaultKitState _state = DefaultKitState();
  final ForgeMemoryStateStore _store = ForgeMemoryStateStore();
  late final DefaultKitApi _api = DefaultKitApi(
    editorHost: NoEditorHost(_state),
    fileSystem: TomMemoryFileSystem(seed: const {'/notes.txt': 'notes'}),
    stateStore: _store,
    state: _state,
  );
  bool _restored = false;

  /// What the Notifications tab lists.
  final ValueNotifier<String> _arrivals = ValueNotifier('Nothing yet.');
  int _arrivalCount = 0;

  late final ForgeRightPanelModel _rightPanel =
      ForgeRightPanelModel(
        globalTabs: [
          ForgeRightPanelTab(
            id: 'example.notifications',
            title: 'Notifications',
            icon: Icons.notifications_outlined,
            subpanels: [
              ForgeRightPanelSubpanel(
                id: 'arrivals',
                view: TextView('Arrivals', _arrivals),
              ),
            ],
          ),
        ],
        store: _store,
      )..setAreaTabs('review', [
        ForgeRightPanelTab(
          id: 'example.review',
          title: 'Review',
          icon: Icons.rate_review_outlined,
          subpanels: [
            ForgeRightPanelSubpanel(
              id: 'outline',
              view: TextView('Outline', ValueNotifier('1 Introduction')),
            ),
            ForgeRightPanelSubpanel(
              id: 'items',
              view: TextView('Review items', ValueNotifier('No open items.')),
            ),
          ],
        ),
      ]);

  @override
  void initState() {
    super.initState();
    _api.registerModule(GreetingModule());
    _rightPanel.restore();
    _api.restore().then((_) {
      if (mounted) setState(() => _restored = true);
    });
  }

  @override
  void dispose() {
    _rightPanel.dispose();
    _arrivals.dispose();
    _api.dispose();
    super.dispose();
  }

  void _arrive() {
    _arrivalCount++;
    _arrivals.value = '$_arrivalCount notification(s) arrived.';
    _rightPanel.notifyArrival('example.notifications');
  }

  @override
  Widget build(BuildContext context) {
    final actions = _api.actionRegistry.allActions;
    return MaterialApp(
      title: 'Tom Forge Kit',
      home: Scaffold(
        body: Row(
          children: [
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: ListView(
                  children: [
                    Text(
                      'Tom Forge Kit: ${actions.length} actions'
                      '${_restored ? '' : ' (restoring)'}',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    for (final action in actions)
                      Text(
                        '${action.id}: ${action.label}'
                        '${_api.isActionEnabled(action.id) ? '' : ' (disabled)'}',
                        key: ValueKey(action.id),
                      ),
                    const SizedBox(height: 16),
                    ListenableBuilder(
                      listenable: _rightPanel,
                      builder: (context, _) => Wrap(
                        spacing: 8,
                        children: [
                          for (final (area, label) in const [
                            (null, 'No area'),
                            ('review', 'Review area'),
                          ])
                            ChoiceChip(
                              key: ValueKey('example.area.${area ?? 'none'}'),
                              label: Text(label),
                              selected: _rightPanel.activeArea == area,
                              onSelected: (_) => _rightPanel.activateArea(area),
                            ),
                          OutlinedButton(
                            key: const ValueKey('example.notify'),
                            onPressed: _arrive,
                            child: const Text('Notify'),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const VerticalDivider(width: 1),
            SizedBox(width: 280, child: ForgeRightPanel(model: _rightPanel)),
          ],
        ),
      ),
    );
  }
}
