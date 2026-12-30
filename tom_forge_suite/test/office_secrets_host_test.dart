// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

/// The suite's adapters for the Tom Secrets Manager's office password host:
///
/// - SOS-1: the never list is kept in the state store under
///   `forgeOfficeSecretsNeverKey`, sorted, and an empty list removes it;
/// - SOS-2: a document's bytes come from the file system by its URI, and a
///   document the file system cannot read (no URI, gone) has none.
library;

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:tom_file_system/tom_file_system.dart' show TomMemoryFileSystem;
import 'package:tom_forge_kit/tom_forge_kit.dart' show ForgeMemoryStateStore;
import 'package:tom_forge_suite/forge_suite.dart';

void main() {
  test('SOS-1: the never list lives in the state store, sorted', () async {
    final store = ForgeMemoryStateStore();
    final never = ForgeOfficeSecretsNeverStore(store);

    expect(await never.read(), isEmpty);
    await never.write({'tom-file:sha256:bb', 'tom-file:sha256:aa'});
    expect(await store.read(forgeOfficeSecretsNeverKey), [
      'tom-file:sha256:aa',
      'tom-file:sha256:bb',
    ]);
    expect(await ForgeOfficeSecretsNeverStore(store).read(), {
      'tom-file:sha256:aa',
      'tom-file:sha256:bb',
    });

    await never.write({});
    expect(await store.read(forgeOfficeSecretsNeverKey), isNull);
  });

  test('SOS-2: a document\'s bytes come from the file system', () async {
    final fileSystem = TomMemoryFileSystem(seed: {'/docs/plan.docx': 'bytes'});
    final uri = fileSystem.uriOf('docs/plan.docx').toString();

    expect(
      utf8.decode((await forgeOfficeDocumentBytes(fileSystem, uri))!),
      'bytes',
    );
    expect(await forgeOfficeDocumentBytes(fileSystem, '$uri.gone'), isNull);
    expect(await forgeOfficeDocumentBytes(fileSystem, 'not a uri'), isNull);
  });
}
