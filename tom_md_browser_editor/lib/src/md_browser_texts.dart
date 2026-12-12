// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

import 'package:tom_core_kernel_base/tom_core_kernel_base.dart';

/// The component's texts and grades: Tom Core's text resources
/// (`lib/resources/tom_md_browser_editor_en.json`) and authorization
/// (`..._auth.json`), read under the scope the component was constructed in.
///
/// Without installed text resources nothing is looked up: the id's full
/// path is shown, as Tom Core shows a missing text.
class MdBrowserTexts {
  /// The texts under the scope current now.
  MdBrowserTexts([TomTexts? texts]) : texts = texts ?? TomTexts();

  /// The scoped text accessor.
  final TomTexts texts;

  /// The text of [id] with [params].
  String text(String id, {Map<String, Object?>? params}) {
    try {
      return texts.text(id, params: params);
    } on TomResourceException {
      return texts.path(id);
    }
  }

  /// The grade of the element [id] (its authorization path is its text id
  /// under the scope).
  TomAuthState auth(String id) => TomAuthorization.resolveAuth(texts.path(id));
}
