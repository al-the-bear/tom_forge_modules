/// The words of the `read` grade (the workspace guideline
/// `ui_authorization.md` section 3): what a disabled control says while the
/// user may only read a document ([WebworkAppState.isReadOnly]).
library;

import 'package:tom_core_kernel_base/tom_core_kernel_base.dart' show TomTexts;

import '../content/attachment.dart' show webworkUiScope;

/// Why an action that changes a document is unavailable while the user may
/// only read it, in the reader's words.
String webworkReadOnlyReason() {
  final texts = TomTexts(webworkUiScope());
  return texts.text('readOnly.notPermittedText.label');
}
