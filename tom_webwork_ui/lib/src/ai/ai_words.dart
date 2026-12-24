/// The shell's words around AI: the D13 §8 install notice
/// ([WebworkAiInstallWords]), the AI settings section with its Node.js path
/// ([WebworkAiSettingsWords]) and an install that failed unexpectedly. Read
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

/// The words of the AI settings section (D13 §9).
abstract final class WebworkAiSettingsWords {
  static TomTexts get _texts => TomTexts(webworkUiScope());

  /// The section's heading.
  static String heading() => _texts.text('ai.settings.headingText.label');

  /// The tooltip of the button that looks for VS Code windows again.
  static String rescan() => _texts.text('ai.settings.rescanText.label');

  /// The AI switch.
  static String use() => _texts.text('ai.settings.useText.label');

  /// What the switch does while it is on.
  static String enabled() => _texts.text('ai.settings.enabledText.label');

  /// What the switch does while it is off.
  static String disabled() => _texts.text('ai.settings.disabledText.label');

  /// A folder that carries its own rule.
  static String folderRule() => _texts.text('ai.settings.folderRuleText.label');

  /// A folder that follows the folder containing it.
  static String folderInherits() =>
      _texts.text('ai.settings.folderInheritsText.label');

  /// The choice of whichever VS Code window answers.
  static String anyWindow() => _texts.text('ai.settings.anyWindowText.label');

  /// When that choice is right.
  static String anyWindowHint() =>
      _texts.text('ai.settings.anyWindowHintText.label');

  /// A workspace answering on several [ports], which a pin cannot tell
  /// apart.
  static String ports(List<int> ports) =>
      _texts.text('ai.settings.portsText.label', params: {'ports': ports});

  /// A workspace answering on [port].
  static String port(int port) =>
      _texts.text('ai.settings.portText.label', params: {'port': port});

  /// A pinned workspace that is not answering now.
  static String stale() => _texts.text('ai.settings.staleText.label');

  /// No VS Code window answers.
  static String noWindow() => _texts.text('ai.settings.noWindowText.label');

  /// How to make one answer.
  static String noWindowHint() =>
      _texts.text('ai.settings.noWindowHintText.label');

  /// The heading of the Node.js path.
  static String nodeHeading() =>
      _texts.text('ai.settings.nodeHeadingText.label');

  /// The Node.js path field's hint.
  static String nodeHint() => _texts.text('ai.settings.nodeHintText.label');

  /// The tooltip of the button that chooses the node executable.
  static String nodePick() => _texts.text('ai.settings.nodePickText.label');

  /// The button that runs the Node search.
  static String nodeDiscover() =>
      _texts.text('ai.settings.nodeDiscoverText.label');

  /// The search found a Node.
  static String nodeFound() => _texts.text('ai.settings.nodeFoundText.label');

  /// The search found no Node at or above [floor].
  static String nodeMissing(int floor) => _texts.text(
    'ai.settings.nodeMissingText.label',
    params: {'floor': floor},
  );

  /// A choice that applies but could not be kept.
  static String unsaved() => _texts.text('ai.settings.unsavedText.label');

  /// Why it could not be kept.
  static String unsavedHint() =>
      _texts.text('ai.settings.unsavedHintText.label');
}
