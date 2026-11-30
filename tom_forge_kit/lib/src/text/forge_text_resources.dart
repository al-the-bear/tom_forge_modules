import 'dart:convert';

import 'package:flutter/services.dart' show AssetBundle, rootBundle;
import 'package:tom_core_kernel/tom_core_kernel.dart'
    show TomScope, TomTextResourceProvider;

/// Loads an application's assembled text resources and installs them as
/// Tom Core's text resources (the workspace guideline `i18n.md` section 8):
/// the file `buildkit :tom-resources` wrote from the application's mounts,
/// which the application declares as an asset
/// (`assets/resources/<app>_<language>.json`).
///
/// An application awaits this before its first widget is constructed: a
/// component reads its texts when it is constructed, and one constructed
/// without them shows ids.
Future<void> forgeInstallTextResources(
  String asset, {
  AssetBundle? bundle,
}) async {
  final text = await (bundle ?? rootBundle).loadString(asset);
  forgeInstallTexts(jsonDecode(text) as Map<String, dynamic>);
}

/// Installs [texts] (an assembled resource file's content) as Tom Core's
/// text resources.
void forgeInstallTexts(Map<String, dynamic> texts) =>
    TomTextResourceProvider.setAppResourceProvider(
      TomTextResourceProvider.from(texts),
    );

/// Runs [body] in the scope [scopePath] (`shell`, or nested
/// `workbench.explorer`): an application constructs each module and
/// component inside the scope it mounts that package's texts and
/// authorization declarations under, so their ids resolve there.
T forgeInScope<T>(String scopePath, T Function() body) {
  final ids = scopePath.split('.');
  T run(int index) => index == ids.length
      ? body()
      : TomScope.withScope(ids[index], () => run(index + 1));
  return run(0);
}
