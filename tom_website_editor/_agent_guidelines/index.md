# Tom Website Editor Guidelines

**Project:** `tom_website_editor`

## Test Ids

A test name starts with its id, `TWE-<AREA>-<n>: <description>` (`TWE` for Tom Website Editor). Each test file has an area of its own: `TWE-CTRL` for `website_control_controller_test.dart`, `TWE-CCTL` for `content/website_content_controller_test.dart` (its groups carry the ids), `TWE-CTL` for `website_editor_controller_test.dart`, `TWE-STRUCT` for `structure/website_structure_explorer_test.dart`, and so on; an area's sub-topics add a word (`TWE-STRUCT-SEARCH`).

Every id is unique in the package (the workspace rule: `dart/test_tracking.md` § ID Conventions): `issuekit :validate` reports a second use as `Duplicate <id>`. A new test continues after the highest number of its prefix; a new test file gets a prefix no other file uses; a group that carries an id takes `<PREFIX>-G<n>`, and the tests inside it then carry ids of their own or none.
