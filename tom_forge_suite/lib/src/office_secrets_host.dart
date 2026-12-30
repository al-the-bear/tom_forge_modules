// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

/// The suite's office password host over the Tom Secrets Manager
/// (`tom_office_secrets`): asked last, after the composition's and the
/// extensions' hosts, so a password an application keeps itself (a KDBX
/// Webwork document's) wins. A file's bytes come from the suite's file
/// system, the files the user answered *Never for this file* for are kept in
/// the shell's state store.
library;

import 'dart:typed_data';

import 'package:tom_file_system/tom_file_system.dart' show TomFileSystem;
import 'package:tom_forge_kit/tom_forge_kit.dart' show ForgeStateStore;
import 'package:tom_office_secrets/tom_office_secrets.dart';

/// The state-store key of the secrets host's never list.
const String forgeOfficeSecretsNeverKey = 'forge.officeSecrets.never';

/// The secrets host's never list in a [ForgeStateStore], under
/// [forgeOfficeSecretsNeverKey] as a sorted list of file keys.
class ForgeOfficeSecretsNeverStore implements TomSecretsOfficeNeverStore {
  /// The never list in [store].
  ForgeOfficeSecretsNeverStore(this.store);

  /// Where the list is kept.
  final ForgeStateStore store;

  @override
  Future<Set<String>> read() async {
    final kept = await store.read(forgeOfficeSecretsNeverKey);
    return kept is List ? {...kept.whereType<String>()} : <String>{};
  }

  @override
  Future<void> write(Set<String> keys) => store.write(
    forgeOfficeSecretsNeverKey,
    keys.isEmpty ? null : (keys.toList()..sort()),
  );
}

/// The bytes of the document [documentId] names (its URI, as the office
/// editor names a document) in [fileSystem], or null when it is no URI the
/// file system can read.
Future<Uint8List?> forgeOfficeDocumentBytes(
  TomFileSystem fileSystem,
  String documentId,
) async {
  final uri = Uri.tryParse(documentId);
  if (uri == null || !uri.hasScheme) return null;
  try {
    return (await fileSystem.read(uri)).bytes;
  } on Object {
    // Not a file of this file system (another one's, or gone): the host
    // offers nothing for it, and the editor asks the user.
    return null;
  }
}

/// The suite's secrets host: a [TomSecretsOfficePasswords] reading a file's
/// bytes from [fileSystem] and keeping its never list in [stateStore].
TomSecretsOfficePasswords forgeOfficeSecretsPasswords({
  required TomFileSystem fileSystem,
  required ForgeStateStore stateStore,
}) => TomSecretsOfficePasswords(
  bytesOf: (documentId) => forgeOfficeDocumentBytes(fileSystem, documentId),
  neverStore: ForgeOfficeSecretsNeverStore(stateStore),
);
