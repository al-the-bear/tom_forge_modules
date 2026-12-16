// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause

import 'package:tom_core_kernel_base/tom_core_kernel_base.dart' show TomScope;
import 'package:tom_specs_document_editor/tom_specs_document_editor.dart';

/// The editor's texts as a host gives them: made in the scope it mounts the
/// package under, its name (`test/flutter_test_config.dart` installs the
/// package's texts there).
SpecDocumentTexts specDocumentTestTexts() =>
    TomScope.withScope('tom_specs_document_editor', SpecDocumentTexts.new);
