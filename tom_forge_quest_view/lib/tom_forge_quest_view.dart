/// The quest view of Tom Forge as a kit view ([ForgeQuestView]): a quest
/// folder's AI files in the tabs of the VS Code extension's Logs panel, plus
/// the quest's todos. It takes the kit, never the panel shell, so any
/// application on the kit shows it (Tom Forge through `tom_forge_quests`'
/// `ForgeQuestViewModule`, Webwork in a pane tab).
///
/// An application constructs the view in the scope it mounts this package's
/// texts and declarations under ([forgeQuestViewScope]).
library;

export 'src/forge_quest_files.dart';
export 'src/forge_quest_todo_source.dart';
export 'src/forge_quest_view.dart';
export 'src/quest_view_trail.dart' show kForgeQuestViewDebug;

/// The scope an application mounts this package under, its name: the view
/// is constructed in it.
const String forgeQuestViewScope = 'tom_forge_quest_view';
