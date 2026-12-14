import 'errors.dart';

/// The generators the `tocGenerators` setting can name (spec_core_model §6).
///
/// All three are **declared**; only [headlines] is shipped in 1.0. Figures and
/// citations wait for the content-type specs that define figure and citation
/// blocks, so naming one is legal and yields nothing — `tom_webwork_export`'s
/// `create()` answers null and [shipped] says so — rather than being refused, which would make a
/// setting written by a later build unreadable here.
enum WebworkTocGeneratorKind {
  headlines,
  figures,
  citations;

  /// The setting's value when nobody stated one.
  static const List<WebworkTocGeneratorKind> defaults = [headlines];

  /// Whether this build has an implementation.
  bool get shipped => this == headlines;

  /// The kind named [name] — its wire name, which is its Dart name.
  static WebworkTocGeneratorKind parse(String name, {String? location}) {
    for (final kind in values) {
      if (kind.name == name) return kind;
    }
    throw WebworkFormatException(
      'unknown TOC generator "$name" — expected one of '
      '${values.map((v) => v.name).join(', ')}',
      location: location,
    );
  }
}
