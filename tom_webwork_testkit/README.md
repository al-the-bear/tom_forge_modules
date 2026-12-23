# tom_webwork_testkit

Webwork's own test fixtures that more than one Webwork package's suite needs.

License: BSD-3-Clause.
Quest context: `_ai/quests/webwork/` (D33 §3.2; testing).

A Dart package's `test/` directory cannot be imported from another package.
Two packages' suites that need the same helper therefore either keep a copy
each, or reach across by a relative path that breaks when either tree moves.
This package is the third way for a fixture that is **Webwork's**: the helper
is in a `lib/`, and every package whose suite uses it names this package as a
**dev dependency**. It lives in `tom_forge_modules` beside the Webwork
libraries, the lowest layer that uses it, so a library and an application can
both take it without one repository layer reaching up into another:

```yaml
dev_dependencies:
  tom_webwork_testkit:
    path: ../tom_webwork_testkit   # from a library; ../../tom_ai/modules_forge/tom_webwork_testkit from an app_webwork root
```

Nothing a product links depends on it. `tool/package_seams.dart` in
`tom_webwork_core` fails a `dependencies:` entry naming it, a `lib/` file
importing it, and a test reaching into another package's `test/` tree
(TEST-SHARE).

## What is here

| Library | What it is |
| --- | --- |
| `resource_mounts.dart` | `webworkResourceMounts`: a composition root's `tom-resources:` mounts against the packages of its graph (`pubspec.lock`) — every package with a resource file is mounted, a Flutter one for its widgets and a pure-Dart one for the text references it hands out — and `findings(notYetMounted)` holding the root's list of packages not mounted yet to the Flutter packages without a resource file, in both directions — the RA-2/RA-3 checks the roots' `test/resource_assembly_test.dart` run. |
| `script_editor_summaries.dart` | `staleWebworkScriptSummaries`: rebuilds a composition root's D33 §3.2 script-editor bundles with the bundler and answers the committed files that differ — the regeneration obligation both roots' suites hold, since this project runs no CI. `webworkScriptSummaryFiles` names the two bundle files. |
| `webwork_texts.dart` | `installWebworkTexts(packages)` installs the English files of the Webwork packages named, each mounted under its name at the top level as every root mounts them, and `webworkTestText` resolves a text reference (`tom_webwork_core`'s `WebworkCoreText`, `tom_webwork_export`'s `WebworkExportText`, …) with its parameters there — what a test asserts a refusal, a marker or a label says. |
| `text_coverage.dart` | The text and authorization coverage of the workspace guidelines `i18n.md` § 7 and `ui_authorization.md` § 8, with Webwork's carriers defined once (`webworkTextCarriers`, `webworkAuthCarriers`, `webworkNonUserCalls`): `expectWebworkTextCoverage` is the one call of a package's `test/i18n_coverage_test.dart`, `expectWebworkAuthCoverage` of its `test/auth_coverage_test.dart`; a package adds only a carrier or an allowed literal of its own. Over `tom_resource_testing` (Tom Core, by path). The rules are `app_webwork/_agent_guidelines/i18n.md` and `ui_authorization.md`. |

## The coverage as a process

`bin/webwork_coverage.dart` runs the text or authorization coverage of one
package and prints its findings, from this package's folder:

```sh
dart run bin/webwork_coverage.dart texts tom_webwork_core ../tom_webwork_core < allowed.json
```

The allowed literals come as JSON on standard input, a list of
`{file, text, reason}` (empty: none); the exit code is 0 when
the package agrees with its files, 1 with findings, 64 for a usage error. A
package whose own test graph cannot take the testkit (`tom_webwork_core`,
whose dev dependencies resolve Tom Core from pub.dev) runs it from its tests
as a subprocess.

## What is deliberately not here

Test support that is not Webwork's lives beside what it supports, so any
package's suite can use it:

- **The roots, the Dart CLI, the network wait and the live-GitHub contract**
  are `tom_test_support` (`tom_ai/basics/tom_test_support`): `roots.dart`,
  `dart_cli.dart`, `pump_until.dart` and `github_live.dart`.
- **The in-memory remote** is `package:tom_core_storage/testing.dart`
  (`TomMemoryRemote`, `TomMemoryStorage`), beside the storage port.
- **A fake provider run** is `package:tom_llm/testing.dart`
  (`llmFakeRun`), beside the provider contract.
- **The in-memory GitHub** is `package:tom_github_api/testing.dart`, beside the
  client it stands in for.
- **The golden harness and the `WidgetTester` wait** are
  `package:tom_ui_testing/tom_ui_testing.dart`.
- **Anything one package uses.** A helper with one user stays in that
  package's `test/support/`.
- **Anything that names `package:test`.** A Flutter package tests with
  `flutter_test`, which pins its own version of the test API.

## Adding a fixture

Move a Webwork fixture here when a second package's suite needs it, as a
library of its own under `lib/`, and export it from
`tom_webwork_testkit.dart`. Add the package to the `dev_dependencies:` of the
package that now uses it. A helper that is not Webwork's goes to
`tom_test_support` or to the `testing.dart` of the package it stands in for.

## Entry points

- `package:tom_webwork_testkit/resource_mounts.dart` — `dart:io`, `path`, `yaml`.
- `package:tom_webwork_testkit/script_editor_summaries.dart` — `dart:io`,
  `path`, and a Dart CLI it spawns.
- `package:tom_webwork_testkit/text_coverage.dart` — `tom_resource_testing`.
- `package:tom_webwork_testkit/webwork_texts.dart` — `tom_resource_testing`,
  `tom_core_kernel`, `tom_forge_core`.
- `package:tom_webwork_testkit/tom_webwork_testkit.dart` — all of them.

## Example

```dart
import 'package:tom_webwork_testkit/script_editor_summaries.dart';

void main() {
  // The bundle files every composition root commits under
  // assets/summaries/, and which the staleness check rebuilds.
  webworkScriptSummaryFiles.forEach(print);
}
```

The compiled form is `example/readme_example.dart`.

Status: 0.1.0 — green under `dart test`, with no network and no credential.
