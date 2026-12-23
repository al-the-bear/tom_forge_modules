// The explorer's keys are `/`-separated on every host: a Windows file URI
// gives `/C:/...`, never the host's `C:\...`, and a key turns back into the
// same URI (the explorer listed nothing on Windows while it keyed by
// `toFilePath()`).

import 'package:flutter_test/flutter_test.dart';
import 'package:tom_forge_file_explorer/src/forge_explorer_tree_walk.dart';

void main() {
  group('explorer keys', () {
    test('FEX-PATH-1: a Windows file URI keys with / and its drive', () {
      final uri = Uri.file(r'C:\w\lib\a b.dart', windows: true);
      expect(forgeExplorerPathOf(uri), '/C:/w/lib/a b.dart');
      expect(forgeExplorerUriOf(forgeExplorerPathOf(uri)), uri);
    });

    test('FEX-PATH-2: a POSIX file URI keys as its path, round trip', () {
      final uri = Uri.file('/w/a b#c.md', windows: false);
      expect(forgeExplorerPathOf(uri), '/w/a b#c.md');
      expect(forgeExplorerUriOf('/w/a b#c.md'), uri);
    });

    test('FEX-PATH-3: a folder keys without its trailing /, the root as /', () {
      expect(
        forgeExplorerFolderPath(Uri.directory(r'C:\w', windows: true)),
        '/C:/w',
      );
      expect(forgeExplorerFolderPath(Uri.directory('/', windows: false)), '/');
    });
  });
}
