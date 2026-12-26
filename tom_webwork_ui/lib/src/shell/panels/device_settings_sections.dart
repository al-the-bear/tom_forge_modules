/// D4 §5 — the line above this device's groups in the Configuration area:
/// where the device file is. The groups themselves are tiles
/// (`configuration/`).
library;

import 'package:material_ui/material_ui.dart';

import '../app_state.dart';

/// The tab's first line: which file the tab edits, or that the build keeps
/// none and nothing on the tab outlives the session.
///
/// The browser root is the second case: a tab has no device file, and a tab
/// that looked like it saved would be worse than one that says it does not.
class WebworkDeviceScopeHeader extends StatelessWidget {
  const WebworkDeviceScopeHeader({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final location = WebworkAppState.of(context).device.location;
    return Padding(
      key: const Key('webwork-settings-device-file'),
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      child: location == null
          ? Text(
              'This build keeps no settings file for this device, so nothing '
              'on this tab is remembered: what you change here lasts until '
              'the app or the tab is closed.',
              key: const Key('webwork-settings-device-none'),
              style: theme.textTheme.bodySmall,
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Kept on this machine only and never synced.',
                  style: theme.textTheme.bodySmall,
                ),
                SelectableText(location, style: theme.textTheme.bodySmall),
              ],
            ),
    );
  }
}
