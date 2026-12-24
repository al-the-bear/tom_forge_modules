/// What the shell says for a build that wired no AI (D13 §8: "not
/// configured" accuses nothing). The provider only says so as a value,
/// `LlmProvider.isConfigured`; the words are this package's.
library;

import 'package:tom_core_kernel_base/tom_core_kernel_base.dart' show TomTexts;

import '../content/attachment.dart' show webworkUiScope;

/// The sentence a disabled AI control shows when the build configured no
/// provider.
String webworkAiNotConfiguredText() {
  final texts = TomTexts(webworkUiScope());
  return texts.text('ai.notConfiguredText.label');
}
