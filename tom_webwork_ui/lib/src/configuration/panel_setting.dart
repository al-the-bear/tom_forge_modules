/// A settings group whose controls `tom_configuration_ui` has no editor for —
/// a list with add, rename and forget, a key typed twice, a measured cache, a
/// discovered AI window — as a setting of its own kind (`webwork.panel`)
/// whose editor is the group's own panel. The group is still one
/// description, one tile beside the others; only its editor is Webwork's.
library;

import 'package:material_ui/material_ui.dart';
import 'package:tom_configuration_ui/tom_configuration_ui.dart';
import 'package:tom_forge_core/tom_forge_core.dart';

/// The setting kind of [WebworkPanelSetting].
const webworkPanelSettingKind = 'webwork.panel';

/// A setting that keeps no value and is edited by the panel [panel] names.
class WebworkPanelSetting extends ForgeValuelessSetting {
  const WebworkPanelSetting({
    required super.id,
    required super.label,
    required this.panel,
    super.help,
  });

  /// The id the panel is registered under ([webworkPanelEditor]).
  final String panel;

  @override
  String get kind => webworkPanelSettingKind;
}

/// Tells the panels below that they are drawn in a tile, which shows the
/// group's title already: their own headings step aside.
class WebworkSettingsInTile extends InheritedWidget {
  const WebworkSettingsInTile({super.key, required super.child});

  /// Whether [context] is inside a tile.
  static bool of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<WebworkSettingsInTile>() !=
      null;

  @override
  bool updateShouldNotify(WebworkSettingsInTile oldWidget) => false;
}

/// The editor of [WebworkPanelSetting]s: builds the panel the setting names
/// from [panels], or nothing for a panel this build has none of.
ForgeSettingEditor webworkPanelEditor(Map<String, WidgetBuilder> panels) =>
    ForgeSettingEditor((context, request) {
      final setting = request.setting as WebworkPanelSetting;
      final build = panels[setting.panel];
      if (build == null) return const SizedBox.shrink();
      return WebworkSettingsInTile(
        // The panels' rows paint their ink on the nearest Material; the
        // tile's own background would hide it.
        child: Material(
          type: MaterialType.transparency,
          child: KeyedSubtree(
            key: ValueKey('webwork-configuration-panel-${setting.panel}'),
            child: Builder(builder: build),
          ),
        ),
      );
    });
