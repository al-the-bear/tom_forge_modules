import 'package:flutter/foundation.dart';

// ============================================================
// DEBUG MODE SWITCH — Forge quest view
// ============================================================
// true  → event trail of the quest view (catalogue, tab and session changes,
//         reads, polls, watches) to debugPrint
// false → zero-cost no-op (the compiler drops every trace call)
//
// KEEP THIS FLAG. Flip it to true when investigating which file the quest
// view read, when it refreshed a tab, and why.
//
// See: tom_ai/modules_forge/_agent_guidelines/debug_mode.md
// ============================================================
const bool kForgeQuestViewDebug = false;

/// Prints [event] to the trail when [kForgeQuestViewDebug] is on.
void questViewTrailEvent(String event) {
  if (!kForgeQuestViewDebug) return;
  final now = DateTime.now();
  final ts =
      '${now.hour.toString().padLeft(2, '0')}'
      ':${now.minute.toString().padLeft(2, '0')}'
      ':${now.second.toString().padLeft(2, '0')}'
      '.${now.millisecond.toString().padLeft(3, '0')}';
  debugPrint('[FQV $ts] $event');
}
