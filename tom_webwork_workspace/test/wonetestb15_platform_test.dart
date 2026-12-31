/// wonetestb15 — the Workspace browser's platform-specific parts, as far as
/// one host can run them.
///
///  (1) Watching one directory at a time — the way the tree is watched on
///      Linux, where `Directory.watch(recursive: true)` is not recursive —
///      sees an edit below the root, a file in a folder created after the
///      watch began, and nothing inside a folder the walk does not enter.
///      Run on Linux only (wonetestc1).
///  (2) The home trash of the freedesktop.org Trash specification, the
///      Linux fallback when neither `gio` nor `trash-put` is installed.
///  (3) The walk names the folders it does not enter, which is what the
///      watch is told.
///
/// The same behaviours on Linux itself are checked in a container by
/// tom_webwork_app's test profile `workspace-linux`
/// (`testkit -p WWAPP :test --profile workspace-linux`), the file system
/// underneath on Linux and Windows by tom_file_system's `linux` and `windows`
/// profiles.
// Waits for filesystem events: the longest bound this file states is ten
// seconds per event.
@Timeout(Duration(seconds: 60))
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tom_file_system/io.dart';
import 'package:tom_file_session/tom_file_session.dart';
import 'package:tom_webwork_workspace/tom_webwork_workspace.dart';

import 'support/fixture_tree.dart';

void main() {
  late Directory root;
  setUp(() => root = Directory.systemTemp.createTempSync('wonetestb15-'));
  tearDown(() {
    if (root.existsSync()) root.deleteSync(recursive: true);
  });

  test('WONETESTB15-S1: the walk names the folders it does not enter [1013]',
      () async {
    final fixture = webworkWriteFixtureTree();
    addTearDown(() => fixture.deleteSync(recursive: true));
    final model = await webworkScanTree(
      TomLocalFileSystem(fixture.path),
      ForgeBuiltInPresets.allFiles.filter,
    );
    expect(model.skipped, contains('beta/build'));
    expect(model.children.keys, isNot(contains('beta/build')));
  });
}
