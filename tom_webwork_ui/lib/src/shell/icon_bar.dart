/// The icon bar (D4 §2.4, W5): the action table's groups as
/// `tom_forge_shared_ui`'s action bar draws them, from the kit's actions
/// (`webworkKitActions`) — each button its action's state in the kit now
/// (label, icon, key, whether it can run, its grade), pressed through
/// `executeAction`.
library;

import 'package:material_ui/material_ui.dart';
import 'package:tom_forge_kit/editor_state.dart';
import 'package:tom_forge_kit/tom_forge_kit.dart';
import 'package:tom_forge_shared_ui/tom_forge_shared_ui.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart';

import '../actions/action_focus.dart';
import '../actions/action_table.dart';
import '../actions/kit_actions.dart';
import '../content/attachment.dart' show webworkUiScope;
import 'app_state.dart';
import 'formatting_actions.dart';

/// The icon bar's groups for [app], left to right as D4 §2.4 draws them:
/// the file actions, edit (the kit's standard undo and redo), the output
/// actions, formatting, structure, the per-type file actions, sync now, the
/// view actions.
///
/// With [compact], the D4 §3.1 reduced phone row, and its curation rule: a
/// button leaves the row when the phone offers the same action somewhere
/// **anchored** — a place that is where it is, whatever the user has done
/// to the screen. The Explorer's long-press menu is anchored to the tree, so
/// save as, print and copy leave; the D4 §3.2 overlay cluster is not anchored
/// (it is dragged to any corner and dims when left alone), so new and save,
/// whose only other home is the cluster, stay. Open has no second
/// affordance at all. Sync now stays, while a document syncs. The row
/// scrolls, so the rule is never about width. The formatting group is one
/// button opening it as a sheet, and the structure group is the row's
/// overflow menu ([WebworkPhoneActionRow]).
List<ForgeActionGroup> webworkIconBarGroups(
  WebworkAppState app, {
  bool compact = false,
}) {
  const undo = StandardEditingActions.undoActionId;
  const redo = StandardEditingActions.redoActionId;
  final structure = [
    for (final action in webworkActionsIn(WebworkActionGroup.structure))
      action.id,
  ];
  final sections = compact
      ? <(String, List<String>)>[
          (
            'file',
            ['webwork.newDocument', 'webwork.openDocument', 'webwork.save'],
          ),
          ('edit', [undo, redo]),
          ('formatting', [WebworkKitActionIds.showFormatting]),
          ('sync', [WebworkKitActionIds.syncNow]),
        ]
      : <(String, List<String>)>[
          (
            'file',
            [
              'webwork.newDocument',
              'webwork.openDocument',
              'webwork.save',
              'webwork.saveAs',
              'webwork.saveAll',
            ],
          ),
          ('edit', [undo, redo]),
          ('output', ['webwork.print', 'webwork.copyFormatted']),
          ('formatting', [for (final f in webworkFormattingActions) f.id]),
          ('structure', structure),
          ('perType', ['webwork.importICalendar', 'webwork.exportICalendar']),
          ('sync', [WebworkKitActionIds.syncNow]),
          ('view', ['webwork.splitRight', 'webwork.toggleSource']),
        ];
  return [
    for (final (id, actionIds) in sections)
      ForgeActionGroup(
        id: 'webwork.iconBar.$id',
        items: [
          for (final actionId in actionIds) ?webworkIconBarItem(app, actionId),
        ],
      ),
  ];
}

/// The button for the kit action [actionId] of [app], or null when it is not
/// shown now (not registered, not visible, graded none).
///
/// An action that does not apply is present and disabled, with the reason as
/// its tooltip (a structure command at a focus it cannot act on, the source
/// toggle on a password section). The source toggle and the formatting
/// commands that are on now (a mark of the selection, the block type) are
/// drawn pressed.
ForgeActionItem? webworkIconBarItem(WebworkAppState app, String actionId) {
  final api = app.kitApi;
  final state = ForgeActionState.of(api, actionId);
  if (state == null || !state.visible) return null;
  return ForgeActionItem(
    id: state.id,
    icon: state.icon ?? Icons.extension,
    label: (state.enabled ? null : _reasonFor(app, actionId)) ?? state.label,
    shortcut: state.shortcut,
    enabled: ForgeFixedListenable<bool>(state.enabled),
    notPermitted: state.notPermitted,
    selected: switch (_selectedFor(app, actionId)) {
      null => null,
      final on => ForgeFixedListenable<bool>(on),
    },
    onInvoke: () => api.executeAction(actionId),
  );
}

/// Why [actionId] cannot run now, when the table says why.
String? _reasonFor(WebworkAppState app, String actionId) {
  if (actionId == 'webwork.toggleSource') {
    final tab = app.tabs.activeTab;
    final section = tab == null ? null : app.workspace.sectionFor(tab);
    if (section?.type == WebworkBodyKind.password) {
      final textScope = ForgeTextScope(webworkUiScope());
      return textScope.text('common.noSourceViewMessage.text');
    }
    return null;
  }
  for (final action in webworkActions) {
    if (action.id == actionId) {
      return action.unavailable(app, WebworkActionFocus.of(app));
    }
  }
  return null;
}

/// Whether the toggle [actionId] is on now; null for an action that is no
/// toggle.
bool? _selectedFor(WebworkAppState app, String actionId) {
  if (actionId == 'webwork.toggleSource') return webworkSourceShown(app);
  for (final format in webworkFormattingActions) {
    if (format.id != actionId) continue;
    final tab = app.tabs.activeTab;
    final sink = tab == null
        ? null
        : app.richText.sinkFor(tab.documentLocator, tab.sectionId);
    if (!format.isToggle) return null;
    // A toggle without a body to read is drawn as a toggle that is off.
    return sink != null && (format.selectedIn(sink.state) ?? false);
  }
  return null;
}

/// The D4 §3.1 reduced phone row: the compact groups of
/// [webworkIconBarGroups] in a row that scrolls, and the overflow menu with
/// the Structure group, each entry disabled with its reason where it does
/// not apply.
class WebworkPhoneActionRow extends StatelessWidget {
  const WebworkPhoneActionRow({super.key});

  @override
  Widget build(BuildContext context) {
    final app = WebworkAppState.of(context);
    final textScope = ForgeTextScope(webworkUiScope());
    final more = textScope.auth('icons.moreIconButton');
    final api = app.kitApi;
    final structure = [
      for (final action in webworkActionsIn(WebworkActionGroup.structure))
        if (ForgeActionState.of(api, action.id) case final state?
            when state.visible)
          (state, action),
    ];
    return SizedBox(
      height: 40,
      child: Row(
        children: [
          Expanded(
            child: ForgeActionBar(
              groups: webworkIconBarGroups(app, compact: true),
              scrolls: true,
            ),
          ),
          if (more.isVisible && structure.isNotEmpty)
            ForgeNotPermitted.grade(
              grade: more,
              child: PopupMenuButton<String>(
                key: const Key('webwork-action-overflow'),
                enabled: more.isInteractive,
                tooltip: textScope.text('icons.moreIconButton.tooltip'),
                icon: const Icon(Icons.more_vert, size: 18),
                onSelected: api.executeAction,
                itemBuilder: (context) => [
                  for (final (state, action) in structure)
                    PopupMenuItem(
                      key: Key('webwork-action-${state.id}'),
                      value: state.id,
                      enabled: state.enabled,
                      child: ListTile(
                        dense: true,
                        leading: Icon(state.icon, size: 18),
                        title: Text(state.label),
                        subtitle: state.enabled
                            ? null
                            : switch (action.unavailable(
                                app,
                                WebworkActionFocus.of(app),
                              )) {
                                final reason? => Text(reason),
                                null => null,
                              },
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
