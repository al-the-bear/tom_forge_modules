/// The encrypted collaboration container as a D28 §9 sync codec (D11 §2.2).
///
/// This is the piece that puts an encrypted folder on the scheduler. The unit
/// owns pull → §7.2 merge → CAS commit, which is form-independent; this owns
/// the only part that is not, the bytes.
///
/// **It writes onto the container it is replacing, and that is the whole
/// point.** §2.2 keeps one KDBX entry per section bucket precisely so each
/// bucket carries its own `KdbxEntry.history`. Encoding a fresh container from
/// state alone would produce a file that is byte-correct, decodes to the right
/// annotations, and has silently discarded every prior version of every bucket
/// — a data loss with no error and no symptom until somebody looks for a
/// version that is gone.
///
/// Behind `tom_webwork_kdbx.dart` (seam S26). The port it implements lives in
/// core's default barrel, so the plaintext build names the seam without linking
/// the KDBX layer, and a composition root supplies this the way it supplies the store
/// factory and the §4.2 converter.
library;

// Section references: D11

import 'package:tom_annotations/tom_annotations.dart';
import 'dart:typed_data';


import '../model/annotation_scope.dart';
import 'kdbx_collaboration_store.dart';
import 'package:tom_kdbx_store/tom_kdbx_store.dart';

/// The encrypted form (D11 §2.2) as a [TomCollaborationContainerCodec].
final class WebworkKdbxCollaborationContainerCodec
    implements TomCollaborationContainerCodec {
  /// The collaboration keys (§2.3, P8) — the separate provider, for the reason
  /// [WebworkKdbxAnnotationStore.keys] is separate.
  final TomKdbxKeyProvider keys;

  final KdbxFormat format;

  /// The container this codec reads and writes.
  ///
  /// Needed rather than incidental: a P8 key is resolved **per file**
  /// (constraint 7), so the codec cannot ask for one without naming which file
  /// it is opening.
  final String locator;

  WebworkKdbxCollaborationContainerCodec({
    required this.keys,
    required this.locator,
    KdbxFormat? format,
  }) : format = format ?? KdbxFormat();

  /// The codec for the encrypted collaboration file inside [folder].
  ///
  /// The locator is derived rather than passed, for the reason the unit derives
  /// its own from the codec's form: a codec pointed at the wrong file reports a
  /// decrypt failure about a file the user believes is fine.
  factory WebworkKdbxCollaborationContainerCodec.forFolder({
    required TomKdbxKeyProvider keys,
    required String folder,
    KdbxFormat? format,
  }) =>
      WebworkKdbxCollaborationContainerCodec(
        keys: keys,
        locator: TomCollaborationForm.kdbx.locatorIn(
          TomAnnotationScope(folder, names: webworkCollaborationNames),
        ),
        format: format,
      );

  @override
  TomCollaborationForm get form => TomCollaborationForm.kdbx;

  @override
  Future<TomCollaboration> decode(Uint8List bytes) async =>
      WebworkKdbxAnnotationStore.readCollaboration(
        await WebworkKdbxAnnotationStore.openContainer(
          keys: keys,
          format: format,
          locator: locator,
          bytes: bytes,
        ),
      );

  @override
  Future<Uint8List> encode(
    TomCollaboration state, {
    Uint8List? current,
  }) async {
    final file = current == null
        ? WebworkKdbxAnnotationStore.createContainer(
            keys: keys,
            format: format,
            locator: locator,
          )
        : await WebworkKdbxAnnotationStore.openContainer(
            keys: keys,
            format: format,
            locator: locator,
            bytes: current,
          );
    // In place, so every bucket's existing history travels with it, and a
    // bucket that disappeared goes to the recycle bin rather than vanishing —
    // §2.2's tombstone, which is what another device's merge reads.
    WebworkKdbxAnnotationStore.writeCollaboration(file, state);
    return file.save();
  }
}
