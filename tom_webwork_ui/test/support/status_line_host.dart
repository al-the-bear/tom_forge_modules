/// The status line as the desktop shell draws it (D4 §2.3): the shared
/// status bar with Webwork's items, in Webwork's frame theme.
library;

import 'package:material_ui/material_ui.dart';
import 'package:tom_forge_shared_ui/tom_forge_shared_ui.dart';
import 'package:tom_webwork_ui/tom_webwork_ui.dart';

/// The status line of the [WebworkAppState] above it.
class StatusLineHost extends StatelessWidget {
  const StatusLineHost({super.key});

  @override
  Widget build(BuildContext context) {
    final app = WebworkAppState.of(context);
    return Theme(
      data: webworkFrameTheme(Theme.of(context)),
      child: ForgeStatusBar(items: webworkStatusItems(app), rebuild: app),
    );
  }
}
