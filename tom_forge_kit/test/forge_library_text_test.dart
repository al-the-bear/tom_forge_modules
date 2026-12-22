/// A library's text (ForgeText.library) is read at the root under its
/// package name wherever it is shown; the kit's own texts are such texts.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:tom_forge_kit/tom_forge_kit.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

void main() {
  test('FLT-1: under a module scope a library text reads the root, an id '
      'the module', () {
    installTexts({
      'lib_x': {
        'greetingText': {'label': r'Hello ${name}'},
      },
      'shell': {
        'lib_x': {
          'greetingText': {'label': 'wrong: under the module'},
        },
        'ownText': {'label': 'the module'},
      },
    });
    final scope = forgeInScope('shell', ForgeTextScope.new);
    expect(scope.path, 'shell');
    expect(
      scope.resolve(
        const ForgeText.library(
          'lib_x',
          'greetingText.label',
        ).withParams({'name': 'Ada'}),
      ),
      'Hello Ada',
    );
    expect(scope.resolve(const ForgeText.id('ownText.label')), 'the module');
  });

  test("FLT-2: the kit's words are its file's, read when asked for", () {
    expect(forgeMenuTitle(ForgeMenuLocation.file), 'File');
    expect(
      forgeKitWords(
        const ForgeKitText(
          'openWith.setDefaultMenuItem.label',
          params: {'key': '.md'},
        ),
      ),
      'Set default for .md',
    );
  });

  test('FLT-3: a notification action of a library is graded at the root', () {
    final scope = forgeInScope('shell', ForgeTextScope.new);
    expect(
      forgeNotificationActionAuth(
        scope,
        const ForgeText.library('lib_x', 'retryButton.label'),
      ),
      TomAuthState.full,
    );
  });

  test('FLT-4: a library text scope reads under the package at the root', () {
    installTexts({
      'lib_x': {
        'emptyText': {'label': 'Nothing here'},
      },
    });
    final scope = forgeInScope('shell', () => ForgeTextScope.library('lib_x'));
    expect(scope.path, 'lib_x');
    expect(scope.text('emptyText.label'), 'Nothing here');
  });
}
