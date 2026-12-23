/// Webwork's own test fixtures that more than one Webwork package's suite
/// needs.
///
/// A package's `test/` directory cannot be imported from another package, so
/// a Webwork-specific fixture two suites share is here, in a package each of
/// them names as a **dev dependency**. Nothing a product links depends on it.
/// Test support that is not Webwork's lives beside what it supports:
/// `package:tom_test_support` (the roots, the Dart CLI, the network wait, the
/// live-GitHub contract, the licence audit of a root's resolved packages), `package:tom_core_storage/testing.dart` (the
/// in-memory remote), `package:tom_llm/testing.dart` (a fake run),
/// `package:tom_github_api/testing.dart` (the in-memory GitHub) and
/// `package:tom_ui_testing/tom_ui_testing.dart` (the golden harness and the
/// `WidgetTester` wait).
///
/// * `script_editor_summaries.dart` — whether a composition root's committed
///   script-editor bundles are what the bundler builds now.
/// * `resource_mounts.dart` — whether a composition root mounts every
///   package of its graph that has a resource file.
/// * `webwork_texts.dart` — the Webwork packages' texts installed in a test,
///   and a text reference read in them.
/// * `text_coverage.dart` — the text and authorization coverage every Webwork
///   package's tests run, with the carriers defined once.
library;

export 'resource_mounts.dart';
export 'script_editor_summaries.dart';
export 'text_coverage.dart';
export 'webwork_texts.dart';
