/// The shell's words around AI: the D13 §8 install notice
/// ([WebworkAiInstallWords]) and an install that failed unexpectedly. Read
/// from `lib/resources/tom_webwork_ui_en.json` under the package's scope when
/// they are shown; what the AI server's installer and the gate say is
/// `tom_tool_installer_ui`'s.
library;

import 'package:tom_core_kernel_base/tom_core_kernel_base.dart' show TomTexts;

import '../content/attachment.dart' show webworkUiScope;

/// An install that threw instead of answering: the error's [type] only, never
/// its text (D3 §7.1).
String webworkAiInstallCrashText(String type) {
  final texts = TomTexts(webworkUiScope());
  return texts.text('ai.install.crashText.label', params: {'type': type});
}

/// The words of the D13 §8 install notice.
abstract final class WebworkAiInstallWords {
  static TomTexts get _texts => TomTexts(webworkUiScope());

  /// The notice's title.
  static String title() => _texts.text('ai.install.titleText.label');

  /// What Install downloads, under whose terms, and what it needs.
  static String explanation() =>
      _texts.text('ai.install.explanationText.label');

  /// The line before the link to the full explanation.
  static String linkLead() => _texts.text('ai.install.linkLeadText.label');

  /// The copy button's tooltip.
  static String copyLink() => _texts.text('ai.install.copyLinkText.label');

  /// A failed install, with [reason] worded by whoever knows it.
  static String failed(String reason) =>
      _texts.text('ai.install.failedText.label', params: {'reason': reason});

  /// A finished install that opened the gate.
  static String doneAvailable() =>
      _texts.text('ai.install.doneAvailableText.label');

  /// A finished install after which the gate is still shut, and [reason]
  /// (the gate's, in its words; null when it has none).
  static String doneUnavailable(String? reason) => _texts.text(
    'ai.install.doneUnavailableText.label',
    params: {'reason': reason},
  );

  /// The button that closes a finished notice.
  static String close() => _texts.text('ai.install.closeText.label');

  /// The button that closes the notice without installing.
  static String notNow() => _texts.text('ai.install.notNowText.label');

  /// The install button while the install runs.
  static String installing() => _texts.text('ai.install.installingText.label');

  /// The install button after a failed install.
  static String tryAgain() => _texts.text('ai.install.tryAgainText.label');

  /// The install button.
  static String install() => _texts.text('ai.install.installText.label');
}
