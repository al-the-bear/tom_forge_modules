// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;

import 'spec_model.dart';

/// The bundled class-graph model's asset key (`assets/spec_model.json` of this
/// package, produced by `tom_specs_clitool`'s `:model-json`, stamped with the
/// `tom_specs_model` version). Flutter gives a dependency's assets its package
/// prefix, so the key is the same in every app that hosts the editor —
/// `tom_specs_editor` and Webwork alike.
const specModelAssetKey =
    'packages/tom_specs_document_editor/assets/spec_model.json';

/// Loads the bundled spec model (from [key], [specModelAssetKey] by default)
/// and parses it into a [SpecModel].
///
/// A free function so a host can hand the future to its views at
/// construction, while tests inject a synthetic model instead of touching the
/// asset bundle.
Future<SpecModel> loadSpecModelFromAsset({
  String key = specModelAssetKey,
}) async {
  final raw = await rootBundle.loadString(key);
  return SpecModel.fromJson(json.decode(raw) as Map<String, dynamic>);
}
