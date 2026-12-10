# Tom Forge UI — Copilot Guidelines

Guidelines for `tom_forge_ui`, the Forge shell and its editor adapters. The
repository-wide guidelines are in [`../../_agent_guidelines/`](../../_agent_guidelines/index.md).

| Document | Purpose |
| --- | --- |
| [editor_history_contract.md](editor_history_contract.md) | The undo/history contract every Forge editor keeps: one history per document, dirty against the saved state, replaced content, Flutter's own text undo off, grouped typing, the one depth setting, the conformance harness |

## Test Ids

A test name starts with its id, `<PREFIX>-<n>: <description>`. Each test file has a prefix of its own: `FS` for `wonecmpc13_full_screen_application_test.dart`, `FSF` for `forge_state_files_test.dart`, `FT` for `external_tools_tile_test.dart`, `GI` for `keep_forge_state_out_of_git_test.dart`, and so on.

Every id is unique in the package (the workspace rule: `dart/test_tracking.md` § ID Conventions): `issuekit :validate` reports a second use as `Duplicate <id>`. A new test continues after the highest number of its prefix; a new test file gets a prefix no other file uses; a group that carries an id takes `<PREFIX>-G<n>`, and the tests inside it then carry ids of their own or none.
