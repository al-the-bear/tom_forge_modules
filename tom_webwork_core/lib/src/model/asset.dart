/// Webwork's images as assets: the D21 §2.3 image kinds and MIME types, the
/// asset ids a document's sections reference, and the `webwork_image` block's
/// rules.
///
/// The content-addressed store itself — identity by SHA-256, deduplication,
/// verification on first read, live / historical / missing resolution, the
/// ceiling at ingest — is `tom_core_storage`'s [TomAssetStore], and its two
/// layouts are `tom_core_storage`'s [TomAssetBundleLayout] (D1 §5.6)
/// and `tom_kdbx_store`'s `TomKdbxAssetEntry` (§6.6). A document's store is
/// [WebworkDocument.assets], built over [webworkAssetTypes].
library;

import 'package:tom_core_storage/tom_core_storage.dart';

import 'file_section.dart';
import 'rich_text_sets.dart';
import 'section.dart';
import 'user_message.dart';

/// How a D21 asset is rendered (§2.3): a raster, or an SVG.
enum WebworkAssetKind {
  bitmap,
  vector;

  static WebworkAssetKind? tryParse(Object? name) {
    for (final kind in values) {
      if (kind.name == name) return kind;
    }
    return null;
  }
}

/// The kind of an asset that holds a foreign section's file (format spec
/// D1 §7.13): any MIME type, stored with the extension `bin`.
const webworkFileAssetKind = 'file';

/// The asset types a Webwork document accepts (D1 §5.6:
/// `png/jpg/gif/bmp/webp/svg`), with the file extension and the
/// [WebworkAssetKind] each implies; every other MIME type is a file asset
/// ([webworkFileAssetKind], D1 §7.13), which only a foreign section's `{asset}`
/// body names — an image block takes only the image kinds.
const webworkAssetTypes = TomAssetTypes({
  'image/png': (extension: 'png', kind: 'bitmap'),
  'image/jpeg': (extension: 'jpg', kind: 'bitmap'),
  'image/gif': (extension: 'gif', kind: 'bitmap'),
  'image/bmp': (extension: 'bmp', kind: 'bitmap'),
  'image/webp': (extension: 'webp', kind: 'bitmap'),
  'image/svg+xml': (extension: 'svg', kind: 'vector'),
}, otherKind: webworkFileAssetKind);

/// The asset ids [sections] reference — through `webwork_image` blocks, and
/// a foreign section's `{asset}` body (D1 §7.13) — the D21 §3.3 live set when
/// given the live sections.
///
/// A walk over the whole content tree rather than a rich-text projection, so
/// a block is counted wherever a body nests one: the rule is "referenced by a
/// live section", and a reference the walk missed is an asset the next save
/// would retire while a block still names it.
Set<String> webworkReferencedAssetIds(Iterable<WebworkSection> sections) {
  final ids = <String>{};
  void walk(Object? node) {
    if (node is Map) {
      if (node['type'] == WebworkBlockType.image.wire) {
        final data = node['data'] ?? node['attributes'];
        final asset = data is Map ? data['asset'] : null;
        if (asset is String && asset.isNotEmpty) ids.add(asset);
      }
      for (final value in node.values) {
        walk(value);
      }
    } else if (node is List) {
      for (final value in node) {
        walk(value);
      }
    }
  }

  for (final section in sections) {
    walk(section.content);
    final file = webworkFileAssetId(section);
    if (file != null) ids.add(file);
  }
  return ids;
}

/// What is wrong with a `webwork_image` block's attributes, or null when they
/// satisfy D21 §2.2.
///
/// Exactly one of `asset` / `url`; `kind` is `bitmap` or `vector`; a `url` is
/// absolute http(s); a vector image is an embedded asset (D21 §2.3 — an
/// external URL is always a bitmap in 1.0). `width`, `height` and `align` are
/// not checked: D21 §2.2 clamps them and never invalidates the node for them.
///
/// The answer decides only how the block is **shown** — the D21 §2.2
/// placeholder with its raw attributes. Nothing removes the node or rewrites
/// its data, so a block a later build understands differently survives this
/// one.
ForgeText? webworkImageBlockProblem(Map<Object?, Object?> attributes) {
  final asset = attributes['asset'];
  final url = attributes['url'];
  final hasAsset = asset is String && asset.isNotEmpty;
  final hasUrl = url is String && url.isNotEmpty;
  if (hasAsset && hasUrl) {
    return const WebworkCoreText('image.assetAndUrlMessage.text');
  }
  if (!hasAsset && !hasUrl) {
    return const WebworkCoreText('image.noAssetNoUrlMessage.text');
  }
  final kind = WebworkAssetKind.tryParse(attributes['kind']);
  if (kind == null) {
    return WebworkCoreText(
      'image.unknownKindMessage.text',
      params: {'kind': '${attributes['kind']}'},
    );
  }
  if (hasAsset && !_assetIdPattern.hasMatch(asset)) {
    return const WebworkCoreText('image.badAssetIdMessage.text');
  }
  if (hasUrl && !_urlPattern.hasMatch(url)) {
    return const WebworkCoreText('image.badUrlMessage.text');
  }
  if (hasUrl && kind == WebworkAssetKind.vector) {
    return const WebworkCoreText('image.vectorUrlMessage.text');
  }
  return null;
}

final _assetIdPattern = RegExp(r'^[0-9a-f]{64}$');
final _urlPattern = RegExp(r'^https?://');
