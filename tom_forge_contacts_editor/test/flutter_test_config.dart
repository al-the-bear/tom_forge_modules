import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  final texts = PackageTexts.load('tom_forge_contacts_editor');
  // The contacts widgets, below the adapter that constructs them.
  final widgets = PackageTexts.load(
    'tom_contacts_ui',
    packageRoot: '../../modules/tom_contacts_ui',
  );
  setUp(
    () => installTexts(
      mergeTexts([
        texts.mountedAt(),
        widgets.mountedAt('tom_forge_contacts_editor.tom_contacts_ui'),
      ]),
    ),
  );
  tearDown(clearTexts);
  await testMain();
}
