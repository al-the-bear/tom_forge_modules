/// The texts a composition root installs before its first widget (the
/// workspace guideline i18n.md section 8).
///
/// A root assembles one file per language from the packages it mounts
/// (`buildkit :tom-resources`, its `buildkit.yaml`'s `tom-resources:` entry)
/// and installs it here. Tom Core's components read their texts by id under
/// the scope they are constructed in, and reading before a provider is
/// installed is an error, so the install comes before `runApp`.
library;

import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart'
    show TomTextResourceProvider;

/// Loads the assembled texts at [asset] from [bundle] (default the root's
/// asset bundle) and installs them as the application's text resources.
Future<void> webworkInstallTextResources(
  String asset, {
  AssetBundle? bundle,
}) async {
  final text = await (bundle ?? rootBundle).loadString(asset);
  TomTextResourceProvider.setAppResourceProvider(
    TomTextResourceProvider.from(jsonDecode(text) as Map<String, dynamic>),
  );
}
