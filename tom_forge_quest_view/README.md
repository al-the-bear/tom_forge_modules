# Tom Forge Quest View

The quest view of Tom Forge as a kit view: a quest folder's AI files in the
tabs of the VS Code extension's Logs panel, plus the quest's todos, over any
application on the Forge kit. It takes the kit and never the panel shell, so
Webwork shows it as well as Tom Forge.

## What it shows

`ForgeQuestView` over a quest folder (`_ai/quests/<quest>/`):

- **MD Trail** (rendered) and **Trail**: the live trail of the session chosen
  (`default`, `chat`, the others the folder has, or the extension's own);
- **Prompts** and **Answers**: the session's `history/` pair;
- **Current Prompt**: the prompt in the trail bucket beside the quest folder,
  in the variant chosen (chat or queue; literal, user or system);
- **Progress**, **Overview**, **Notes**, **Questions**, **Decisions**,
  **Deferred**, **Refresh** and **Doc Update**: the quest's documents;
- **Todos**: the aggregate of the quest's todo files.

Each tab shows the newest 256 KiB of its file, read again when the file
changes (by a poll, the file system's events and, with `watch`, a watch).
*Open file* opens the file shown through the application.

## Using it

```dart
import 'package:tom_forge_quest_view/tom_forge_quest_view.dart';

final view = forgeInScope(
  forgeQuestViewScope,
  () => ForgeQuestView.forApi(api, quest: '/work/_ai/quests/demo'),
);
```

An application mounts this package's texts and declarations under
`forgeQuestViewScope` (`tom_forge_quest_view`, its `buildkit.yaml`
`tom-resources`) and constructs the view in that scope. In Tom Forge,
`tom_forge_quests`' `ForgeQuestViewModule` contributes it to an application;
`forgeQuestFoldersUnder` and `forgeIsQuestShaped` find quest folders under a
root.

## Licence

BSD-3-Clause, like the rest of Tom Forge.
