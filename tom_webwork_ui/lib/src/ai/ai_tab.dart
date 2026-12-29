/// The bottom panel's AI tab (D4 §2.11, wave 1b1): today's AI — the D13
/// §12.5 trail panel, `tom_ai_trail_ui`'s `TomAiTrailView` over the D13
/// sessions, one subtab per session and the All tab — hosted in the Documents
/// area's bottom panel instead of below its panes. Absent where the root has
/// no AI transport.
///
/// The trail controller keeps saying whether "the panel" is open: its chip in
/// the status line, a docked run and `aiTrailAutoOpen` open it, the view's
/// close button closes it. [WebworkAiTabLink] holds that state level with the
/// layout: the panel open is the AI tab shown in front, so opening the trail
/// shows the tab, closing it hides the bottom panel, and the user hiding the
/// panel or bringing another tab to front closes the trail.
library;

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:tom_ai_trail_ui/tom_ai_trail_ui.dart';
import 'package:tom_area_layout/tom_area_layout.dart';

import '../texts/package_scope.dart';

/// The AI tab's id in the bottom panel.
const webworkAiTabId = 'ai';

/// The AI tab's body.
const webworkAiTabBodyKey = Key('webwork-ai-tab');

/// The AI tab's body: the trail view in `tom_ai_trail_ui`'s scope, at the
/// bottom panel's height.
class WebworkAiTabBody extends StatelessWidget {
  const WebworkAiTabBody({super.key, required this.trail});

  final TomAiTrailController trail;

  @override
  Widget build(BuildContext context) => KeyedSubtree(
    key: webworkAiTabBodyKey,
    child: webworkInPackageScope(
      'tom_ai_trail_ui',
      () => TomAiTrailView(
        controller: trail,
        onClose: () => trail.setOpen(false),
      ),
    ),
  );
}

/// Keeps the trail's open state and the AI tab in front of the shown bottom
/// panel the same, in both directions.
class WebworkAiTabLink {
  WebworkAiTabLink({required this.trail, required this.layout}) {
    trail.addListener(_onTrail);
    layout.addListener(_onLayout);
    // A trail the root found open (`aiTrailPanel`) shows its tab.
    _onTrail();
  }

  final TomAiTrailController trail;
  final TomAreaLayoutController layout;

  bool _syncing = false;

  /// Whether the AI tab is the shown bottom panel's tab in front.
  bool get _isAiTabShown =>
      layout.isBottomShown && layout.bottomTabId == webworkAiTabId;

  bool get _hasAiTab => layout.bottomTabs.any((t) => t.id == webworkAiTabId);

  void _onTrail() {
    if (_syncing || !_hasAiTab) return;
    final shown = _isAiTabShown;
    if (trail.isOpen == shown) return;
    _syncing = true;
    try {
      if (trail.isOpen) {
        // Opened by the trail (a run, its chip): at least the height the
        // trail panel had, so a docked run has room.
        if (layout.bottomHeight < trail.height) {
          layout.bottomHeight = trail.height;
        }
        layout.selectBottomTab(webworkAiTabId);
      } else {
        layout.toggleBottomTab(webworkAiTabId);
      }
    } finally {
      _syncing = false;
    }
  }

  void _onLayout() {
    if (_syncing || !_hasAiTab) return;
    final shown = _isAiTabShown;
    if (trail.isOpen == shown) return;
    _syncing = true;
    try {
      // Written as the trail writes its own choice (`aiTrailPanel`).
      unawaited(trail.setOpen(shown));
    } finally {
      _syncing = false;
    }
  }

  void dispose() {
    trail.removeListener(_onTrail);
    layout.removeListener(_onLayout);
  }
}
