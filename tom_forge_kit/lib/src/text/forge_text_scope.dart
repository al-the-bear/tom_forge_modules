import 'package:tom_core_kernel/tom_core_kernel.dart'
    show
        TomAuthState,
        TomAuthorization,
        TomScope,
        TomTextPolicy,
        TomTextResourceProvider,
        TomTextTemplate;
import 'package:tom_forge_core/tom_forge_core.dart'
    show ForgeText, ForgeTextResolver;

/// Reads texts the way the workspace guideline `i18n.md` says code that is no
/// widget reads them: under the scope its component was constructed in.
///
/// A [ForgeTextScope] captures `TomScope.current` when it is constructed. A
/// module, a service or a controller holds one (a module has its own:
/// `ForgeKitModule.textScope`), and an application constructs the component
/// inside the scope it mounts the component's package under, exactly as it
/// does for a widget. [resolve] then reads a [ForgeText.id]'s id as
/// `<scope path>.<id>` from the application's `TomTextResourceProvider`, so
/// a package mounted under two scopes has two independent sets of texts.
///
/// A text is rendered in Tom Core's text language (`TomTextTemplate`,
/// `tom_core_kernel`'s `doc/resources/text_language.md`): a parameter is
/// `${name}`, and braces without a prefix are plain text. A parameter that
/// is itself a [ForgeText] is resolved under this scope first.
///
/// A [ForgeText] of a package not migrated yet (an absolute key with an
/// English fallback) resolves as before: its key is tried under the scope,
/// then alone, then its fallback is shown.
///
/// This is Forge's local abstraction for texts outside widgets; Tom Core's
/// own scoped text accessor (tom_core `txtscoped1`) will take its inner part
/// over.
class ForgeTextScope implements ForgeTextResolver {
  /// A text scope of [scope], by default of `TomScope.current`.
  ForgeTextScope([TomScope? scope]) : scope = scope ?? TomScope.current;

  /// The text scope of the root scope: an id is read as it is written.
  static final ForgeTextScope root = ForgeTextScope(TomScope.defaultScope);

  /// The Tom scope texts are read under.
  final TomScope scope;

  /// The scope's path (`workbench.shell`; empty at the root).
  String get path => scope.getScopePath();

  /// The full resource path of [id] under this scope.
  String pathOf(String id) {
    final path = this.path;
    return path.isEmpty ? id : '$path.$id';
  }

  /// [text] in the installed text resources' words: an id under this scope;
  /// a key with a fallback under this scope, then alone, then the fallback;
  /// a literal as it is. An id nothing resolves shows its full path.
  /// Parameters are filled, a [ForgeText] parameter resolved the same way.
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
    final scoped = forgeTextLookup(pathOf(text.key));
    final found = scoped ?? (path.isEmpty ? null : forgeTextLookup(text.key));
    return _fill(
      found ?? text.fallback ?? pathOf(text.key),
      text.params,
      key: pathOf(text.key),
    );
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

  /// [text] rendered with [params]; [key] names the text in an error and
  /// anchors its relative imports.
  String _fill(String text, Map<String, Object?> params, {String? key}) =>
      TomTextTemplate.renderText(
        text,
        key: key,
        params: _resolvedParams(params),
      );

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
