/// The scope a package's components are constructed in (webwork 05d_woneb1,
/// `app_webwork/_agent_guidelines/i18n.md` § Scopes).
///
/// Every package Webwork shows — its own `tom_webwork_*` packages and the
/// shared modules — is mounted once, at the top level, under its package
/// name, in every root; a component is constructed in its own package's
/// scope whichever package constructs it. So its texts are read at
/// `<package>.<id>` and its grades graded there, the same path its own tests
/// use, and no mount depends on which component happens to construct it.
library;

import 'package:tom_core_kernel_base/tom_core_kernel_base.dart'
    show TomScope, TomScopeBase;

final Map<String, TomScope> _scopes = {};

/// The top-level scope of [package]: `<package>`, directly under the root.
///
/// One instance per name, so running in it inside itself does not nest
/// (`TomScope.runInScope` recognises the instance).
TomScope webworkPackageScope(String package) => _scopes.putIfAbsent(
  package,
  () => TomScopeBase(scopeId: package, parentScope: TomScope.defaultScope),
);

/// [body] run in [package]'s top-level scope: a component it constructs
/// reads its texts and grades under `<package>`, whatever scope the caller
/// is in.
T webworkInPackageScope<T>(String package, T Function() body) =>
    webworkPackageScope(package).runInScope(body);
