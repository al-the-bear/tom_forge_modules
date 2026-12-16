// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

import 'package:tom_core_kernel_base/tom_core_kernel_base.dart';

/// The document editor's texts and grades: Tom Core's text resources
/// (`lib/resources/tom_specs_document_editor_en.json`) and authorization
/// (`..._auth.json`), read under the scope the editor was constructed in
/// (the scope its [SpecDocumentController] was made in; an application
/// mounts the package there, by default under its name).
///
/// Without installed text resources nothing is looked up: the id's full
/// path is shown, as Tom Core shows a missing text.
class SpecDocumentTexts {
  /// The texts under the scope current now.
  SpecDocumentTexts([TomTexts? texts]) : texts = texts ?? TomTexts();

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
