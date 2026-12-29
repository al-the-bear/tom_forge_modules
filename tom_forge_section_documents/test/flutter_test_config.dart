import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  final texts = PackageTexts.load('tom_forge_section_documents');
  // The key dialog, below the module that shows it.
  final keys = PackageTexts.load(
    'tom_credentials_ui',
    packageRoot: '../../modules/tom_credentials_ui',
  );
  setUp(
    () => installTexts(
      mergeTexts([
        texts.mountedAt(),
        keys.mountedAt('tom_forge_section_documents.tom_credentials_ui'),
      ]),
    ),
  );
  tearDown(clearTexts);
  await testMain();
}
