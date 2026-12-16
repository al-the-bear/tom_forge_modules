/// 05d_woneb1: a component is constructed in its own package's top-level
/// scope, whichever package constructs it and whatever scope that is in.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart';
import 'package:tom_webwork_ui/tom_webwork_ui.dart';

void main() {
  test('WPSCOPE-1: the scope is the package name at the top level', () {
    expect(
      TomScope.buildScopePath(webworkPackageScope('tom_board_ui')),
      'tom_board_ui',
    );
  });

  test('WPSCOPE-2: it does not nest under the caller\'s scope, nor in '
      'itself', () {
    final path = TomScope.withScope(
      'tom_webwork_todos',
      () => webworkInPackageScope(
        'tom_board_ui',
        () => webworkInPackageScope(
          'tom_board_ui',
          () => TomScope.current.getScopePath(),
        ),
      ),
    );
    expect(path, 'tom_board_ui');
  });

  test('WPSCOPE-3: one instance per package', () {
    expect(
      identical(webworkPackageScope('a_pkg'), webworkPackageScope('a_pkg')),
      isTrue,
    );
    expect(webworkUiScope(), same(webworkPackageScope('tom_webwork_ui')));
  });
}
