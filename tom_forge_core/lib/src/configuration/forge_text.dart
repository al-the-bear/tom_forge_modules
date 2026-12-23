/// A user-visible text as a reference: a resource id with its parameters.
///
/// The configuration description and the other kit types are pure Dart and
/// take no localisation package, so a text they hold is a reference that
/// whoever shows it resolves. Two kinds exist:
///
/// - **An id without English** ([ForgeText.id]), the form of the workspace
///   guideline `i18n.md`: [key] is relative to its package
///   (`actions.saveAction.label`) and is read under the scope of the
///   component that owns it, through a [ForgeTextResolver] (`tom_forge_kit`'s
///   `ForgeTextScope`); the English text is in the package's
///   `lib/resources/<package-name>_en.json` only.
/// - **A library's id** ([ForgeText.library]), the form of a widget library
///   or a pure-Dart core whose texts are the same wherever they are shown
///   (the workspace guideline `i18n.md` section 4.5): [key] carries the
///   package (`tom_forge_core.configuration.validation.requiredMessage.text`)
///   and is read at the root, where an application mounts the package under
///   its name, whatever scope shows it ([isLibrary]). A package hands these
///   out through a const subclass that names it once (`ForgeCoreText`).
/// - **A key with an English fallback** ([ForgeText.new]), the form of the
///   packages not migrated yet: [key] is absolute (`forge.config.md.title`)
///   and [fallback] is shown where nothing translates it.
///
/// `{name}` placeholders in the text are filled from [params]; a parameter
/// that is itself a [ForgeText] is resolved the same way first (a message
/// naming the item it is about and why). [ForgeText.literal] is a runtime
/// text that nothing looks up.
class ForgeText {
  /// The text under [key], [fallback] when nothing translates it (a package
  /// not migrated yet).
  const ForgeText(this.key, String this.fallback, {this.params = const {}})
    : isLibrary = false;

  /// The text of the id [key], relative to the owning component's package,
  /// with no English in code: an unresolved one shows its path.
  const ForgeText.id(this.key, {this.params = const {}})
    : fallback = null,
      isLibrary = false;

  /// The text of the id [id] of the library [package], read at the root
  /// (`<package>.<id>`) wherever it is shown; no English in code.
  const ForgeText.library(String package, String id, {this.params = const {}})
    : key = '$package.$id',
      fallback = null,
      isLibrary = true;

  /// A runtime text that is never translated ([key] empty): a font's name,
  /// a choice a provider answers.
  const ForgeText.literal(String text)
    : key = '',
      fallback = text,
      params = const {},
      isLibrary = false;

  const ForgeText._(this.key, this.fallback, this.params, this.isLibrary);

  /// The resource id: relative to its package for a [ForgeText.id], an
  /// absolute key otherwise (`forge.shell.theme.label`); empty for a
  /// [ForgeText.literal], which no lookup is asked for.
  final String key;

  /// The English text shown when no resource has [key]; null for a
  /// [ForgeText.id].
  final String? fallback;

  /// Whether this is a [ForgeText.literal].
  bool get isLiteral => key.isEmpty;

  /// Whether this is a [ForgeText.library]: [key] is read at the root, not
  /// under the scope of the component that shows it.
  final bool isLibrary;

  /// The values of the `${name}` parameters.
  final Map<String, Object?> params;

  /// The same text with [values] added to its [params].
  ForgeText withParams(Map<String, Object?> values) =>
      ForgeText._(key, fallback, {...params, ...values}, isLibrary);

  /// The text: [lookup]'s answer for [key] (when it has one), else
  /// [fallback], else [key] itself (an id nothing resolves shows itself),
  /// with the placeholders filled.
  String resolve([String? Function(String key)? lookup]) => fill(
    key.isEmpty ? fallback ?? '' : lookup?.call(key) ?? fallback ?? key,
    lookup,
  );

  /// [text] with every `${name}` of [params] replaced by its value (a
  /// [ForgeText] value resolved with [lookup]). This is the plain parameter
  /// of Tom Core's text language, which a resolver with Tom Core
  /// (`ForgeTextScope` of `tom_forge_kit`) renders in full; braces without
  /// the `$` are text.
  String fill(String text, [String? Function(String key)? lookup]) {
    if (params.isEmpty) return text;
    var out = text;
    params.forEach((name, value) {
      final shown = value is ForgeText ? value.resolve(lookup) : '$value';
      out = out.replaceAll('\${$name}', shown);
    });
    return out;
  }

  @override
  bool operator ==(Object other) =>
      other is ForgeText &&
      other.key == key &&
      other.fallback == fallback &&
      other.isLibrary == isLibrary &&
      _sameParams(other.params, params);

  @override
  int get hashCode => Object.hash(key, fallback, isLibrary, params.length);

  static bool _sameParams(Map<String, Object?> a, Map<String, Object?> b) {
    if (a.length != b.length) return false;
    for (final entry in a.entries) {
      if (!b.containsKey(entry.key) || b[entry.key] != entry.value) {
        return false;
      }
    }
    return true;
  }

  /// The fallback (or the key) with its placeholders filled.
  @override
  String toString() => resolve();
}

/// Resolves [ForgeText]s for whoever shows them: the owning component's
/// text scope (`tom_forge_kit`'s `ForgeTextScope`), so a pure-Dart type
/// below the kit (an action, a description) can carry the way its texts are
/// read without knowing Tom Core.
abstract interface class ForgeTextResolver {
  /// [text] in the words of the installed text resources.
  String resolve(ForgeText text);
}
