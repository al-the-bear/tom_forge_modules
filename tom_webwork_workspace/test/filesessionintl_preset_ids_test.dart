/// The Workspace browser names a filter preset by its id and shows its name
/// (webwork filesessionintl): a root's filter state stored under a built-in's
/// English name, from before the ids, still selects that preset, and a user
/// preset may take neither a built-in's id nor a name it shows or was stored
/// under.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:tom_file_session/tom_file_session.dart';
import 'package:tom_webwork_workspace/tom_webwork_workspace.dart';

void main() {
  test('FILESESSIONINTL-W1: a filter state stored under a built-in\'s '
      'English name reads as its id; a user preset\'s name stays as it is', () {
    expect(
      WebworkRootFilterState.decode({'preset': 'Text files'}).preset,
      ForgeBuiltInPresets.textFilesId,
    );
    expect(
      WebworkRootFilterState.decode({'preset': 'Tom quest folder'}).preset,
      ForgeBuiltInPresets.questFolderId,
    );
    expect(WebworkRootFilterState.decode({'preset': 'Mine'}).preset, 'Mine');
    expect(
      WebworkRootFilterState.initial.preset,
      ForgeBuiltInPresets.allFilesId,
    );
    expect(WebworkRootFilterState.initial.encode(), {
      'preset': ForgeBuiltInPresets.allFilesId,
    });
  });

  test(
    'FILESESSIONINTL-W2: the built-in names a menu shows are '
    'tom_file_session\'s texts; none can be taken by a user preset',
    () async {
      final browser = WebworkWorkspaceBrowser();
      addTearDown(browser.dispose);
      expect(
        [for (final p in browser.presets) p.label()],
        ['All files', 'Text files', 'Tom quest folder'],
      );
      for (final name in ['allFiles', 'All files', 'Tom quest folder']) {
        expect(await browser.saveAsPreset(name), isFalse, reason: name);
      }
    },
  );
}
