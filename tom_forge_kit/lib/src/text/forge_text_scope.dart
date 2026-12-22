import 'package:tom_core_kernel_base/tom_core_kernel_base.dart'
    show
        TomAuthState,
        TomAuthorization,
        TomScope,
        TomScopeBase,
        TomTextPolicy,
        TomTextResourceProvider,
        TomTextTemplate,
        TomTexts;
import 'package:tom_forge_core/tom_forge_core.dart'
    show ForgeText, ForgeTextResolver;

/// Reads texts the way the workspace guideline `i18n.md` says code that is no
/// widget reads them: under the scope its component was constructed in.
///
/// A [ForgeTextScope] is a thin layer over Tom Core's scoped text accessor
/// [TomTexts] ([texts]): it captures `TomScope.current` when it is
/// constructed, and [texts] builds the paths, looks the texts up in the
/// application's `TomTextResourceProvider` and renders them in Tom Core's
/// text language (`TomTextTemplate`, described in `tom_core_kernel`'s
/// `doc/resources/text_language.md`: a parameter is `${name}`, braces
/// without a prefix are plain text). A module, a service or a controller
/// holds one (a module has its own: `ForgeKitModule.textScope`), and an
/// application constructs the component inside the scope it mounts the
/// component's package under, exactly as it does for a widget. [resolve]
/// then reads a [ForgeText.id]'s id as `<scope path>.<id>`, so a package
/// mounted under two scopes has two independent sets of texts.
///
/// What is Forge's own stays here: [resolve] takes a [ForgeText], whose
/// parameters may be [ForgeText]s themselves (resolved under this scope
/// first); a [ForgeText.literal] is never read as a template; a
/// [ForgeText.library] is read at the root, wherever it is shown; a [ForgeText]
/// of a package not migrated yet (an absolute key with an English fallback)
/// is tried under the scope, then alone, then its fallback is shown; [auth]
/// grades an element under the scope; and without installed text resources
/// nothing is looked up (the fallback, or the path, is shown). A count text
/// is read through [texts] (`texts.count(id, n)`).
class ForgeTextScope implements ForgeTextResolver {
  /// A text scope of [scope], by default of `TomScope.current`.
  ForgeTextScope([TomScope? scope]) : texts = TomTexts(scope);

  /// The text scope of the root scope: an id is read as it is written.
  static final ForgeTextScope root = ForgeTextScope(TomScope.defaultScope);

  /// The text scope of a widget library [package] (the workspace guideline
  /// `i18n.md` section 4.5): a scope named after the package at the root,
  /// where every application mounts the library, so its widgets read their
  /// fixed wordings and their grades there whoever shows them.
  factory ForgeTextScope.library(String package) => ForgeTextScope(
    TomScopeBase(scopeId: package, parentScope: TomScope.defaultScope),
  );

  /// Tom Core's texts of this scope: they build the paths, look the texts
  /// up and render them.
  final TomTexts texts;

  /// The Tom scope texts are read under.
  TomScope get scope => texts.scope;

  /// The scope's path (`workbench.shell`; empty at the root).
  String get path => texts.scopePath;

  /// The full resource path of [id] under this scope.
  String pathOf(String id) => texts.path(id);

  /// [text] in the installed text resources' words: an id under this scope
  /// only; a key with a fallback under this scope, then alone, then the
  /// fallback; a literal as it is. An id nothing resolves shows its full
  /// path. Parameters are filled, a [ForgeText] parameter resolved the same
  /// way.
  @override
  String resolve(ForgeText text) {
    // A literal is a runtime text (a file's name, a process's output): shown
    // as it came, never read as a template, since it may hold the text
    // language's markers. Only a literal given parameters (`withParams`) is
    // filled, as a string built outside the resource system: under the
    // standalone policy, after a marker that policy forbids is escaped, so
    // it shows as written instead of reading the application's texts.
    if (text.isLiteral) {
      final literal = text.fallback ?? '';
      if (text.params.isEmpty) return literal;
      return TomTextTemplate.renderRestricted(
        TomTextTemplate.sanitize(
          literal,
          policy: TomTextPolicy.standalone,
        ).text,
        params: _resolvedParams(text.params),
        policy: TomTextPolicy.standalone,
      );
    }
    // A library's text (ForgeText.library) is the same wherever it is shown:
    // read at the root, where the application mounts the library under its
    // package name, never under the scope of the component showing it.
    if (text.isLibrary && path.isNotEmpty) return root.resolve(text);
    final params = _resolvedParams(text.params);
    final fallback = text.fallback;
    // Why: TomTexts reads the application's provider, which throws while
    // none is installed; without texts the fallback or the path is shown.
    if (!forgeTextResourcesInstalled) {
      return _fill(fallback ?? pathOf(text.key), params, key: pathOf(text.key));
    }
    if (fallback == null) return texts.text(text.key, params: params);
    return texts.textOrNull(text.key, params: params) ??
        (path.isEmpty
            ? null
            : root.texts.textOrNull(text.key, params: params)) ??
        _fill(fallback, params, key: pathOf(text.key));
  }

  /// The text of [id] (relative to the owning package) with [params].
  String text(String id, {Map<String, Object?> params = const {}}) =>
      resolve(ForgeText.id(id, params: params));

  /// The authorization grade of the element [id] (relative to the owning
  /// package, as its text id: `actions.saveAction`, `views.outlineView`)
  /// under this scope: what `TomAuthorization` answers for [pathOf] of the
  /// id, the path a `tom_flutter_ui` widget with that `tomId` constructed
  /// in this scope is graded by (the workspace guideline
  /// `ui_authorization.md` section 4). Read it during build, so a
  /// `TomAuthorization.refresh()` shows on the next one.
  TomAuthState auth(String id) => TomAuthorization.resolveAuth(pathOf(id));

  /// A text that is in no resource (a fallback, or the path of an id while
  /// no texts are installed) rendered with [params]; [key] names the text in
  /// an error and anchors its relative imports.
  String _fill(String text, Map<String, Object?> params, {String? key}) =>
      TomTextTemplate.renderText(text, key: key, params: params);

  /// [params] with every [ForgeText] value resolved under this scope.
  Map<String, Object?> _resolvedParams(Map<String, Object?> params) => {
    for (final MapEntry(:key, :value) in params.entries)
      key: value is ForgeText ? resolve(value) : value,
  };

  @override
  String toString() => 'ForgeTextScope(${path.isEmpty ? '<root>' : path})';
}

/// The text the application's `TomTextResourceProvider` holds under [key],
/// or null: none, or no text resources installed.
///
/// Whether resources are installed is asked with
/// `TomTextResourceProvider.isAppResourceProviderInstalled`, which neither
/// throws nor logs; `getAppResources()` alone would throw an exception that
/// logs itself as an error.
String? forgeTextLookup(String key) =>
    TomTextResourceProvider.isAppResourceProviderInstalled
    ? TomTextResourceProvider.getAppResources().getTextOrNull(key)
    : null;

/// Whether the application has installed text resources.
bool get forgeTextResourcesInstalled =>
    TomTextResourceProvider.isAppResourceProviderInstalled;
