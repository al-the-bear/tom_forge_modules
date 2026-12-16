/// The quest applications of Tom Forge, before the quest runtime: the
/// `quest` application factory, the quest picker over `_ai/quests/`, the
/// frame (@TOM and @TOM WS on the left, editors in the middle, @CHAT and @WS
/// at the bottom) with placeholder views, and the applications' lifecycle;
/// and [ForgeQuestViewModule], which contributes the quest view (a kit view
/// over a quest folder's AI files, the VS Code extension's Logs panel tabs;
/// package `tom_forge_quest_view`, re-exported here) to any application on
/// the kit.
library;

export 'src/forge_quests_module.dart';
export 'src/quest_application.dart';
export 'src/quest_catalogue.dart';
export 'src/quest_view/forge_quest_view_module.dart';
export 'src/quests_trail.dart' show kForgeQuestsDebug;
// The quest view the module contributes, from its own package.
export 'package:tom_forge_quest_view/tom_forge_quest_view.dart';
