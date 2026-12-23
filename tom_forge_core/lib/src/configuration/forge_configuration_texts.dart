import 'forge_core_text.dart';
import 'forge_text.dart';

/// The messages the setting kinds validate with, as [ForgeCoreText]s: the
/// entries `configuration.validation.*Message` and
/// `configuration.hook.*Message` of `lib/resources/tom_forge_core_en.json`,
/// read at the root under `tom_forge_core` wherever they are shown.
abstract final class ForgeConfigurationTexts {
  /// The stored or typed value is not of the setting's type.
  static const wrongType = ForgeCoreText(
    'configuration.validation.wrongTypeMessage.text',
  );

  /// Below the setting's minimum.
  static ForgeText min(num min) => ForgeCoreText(
    'configuration.validation.minMessage.text',
    params: {'min': min},
  );

  /// Above the setting's maximum.
  static ForgeText max(num max) => ForgeCoreText(
    'configuration.validation.maxMessage.text',
    params: {'max': max},
  );

  /// Empty where a value is required.
  static const required = ForgeCoreText(
    'configuration.validation.requiredMessage.text',
  );

  /// Does not match the setting's pattern ([pattern] is not shown: a regular
  /// expression is no wording for a user).
  static ForgeText pattern(String pattern) =>
      const ForgeCoreText('configuration.validation.patternMessage.text');

  /// Longer than the setting allows.
  static ForgeText maxLength(int max) => ForgeCoreText(
    'configuration.validation.maxLengthMessage.text',
    params: {'max': max},
  );

  /// Not one of a choice setting's values.
  static const choice = ForgeCoreText(
    'configuration.validation.choiceMessage.text',
  );

  /// An item listed twice where duplicates are not allowed.
  static ForgeText duplicate(String item) => ForgeCoreText(
    'configuration.validation.duplicateMessage.text',
    params: {'item': item},
  );

  /// One item of a list or map is wrong: [message] says why (resolved with
  /// the same lookup, so it is translated too).
  static ForgeText item(String item, ForgeText message) => ForgeCoreText(
    'configuration.validation.itemMessage.text',
    params: {'item': item, 'message': message},
  );

  /// A line break in a single-line value.
  static const multiline = ForgeCoreText(
    'configuration.validation.multilineMessage.text',
  );

  /// A key binding without a key where one is required.
  static const keyRequired = ForgeCoreText(
    'configuration.validation.keyRequiredMessage.text',
  );

  /// A key binding without a modifier where one is required.
  static const modifierRequired = ForgeCoreText(
    'configuration.validation.modifierRequiredMessage.text',
  );

  /// A chord with too few or too many keys.
  static ForgeText chordLength(int min, int max) => ForgeCoreText(
    'configuration.validation.chordLengthMessage.text',
    params: {'min': min, 'max': max},
  );

  /// A date or time before the earliest allowed ([limit], as text).
  static ForgeText notBefore(String limit) => ForgeCoreText(
    'configuration.validation.notBeforeMessage.text',
    params: {'limit': limit},
  );

  /// A date or time after the latest allowed ([limit], as text).
  static ForgeText notAfter(String limit) => ForgeCoreText(
    'configuration.validation.notAfterMessage.text',
    params: {'limit': limit},
  );

  /// A setting whose storage binding the application has not supplied.
  static ForgeText noBinding(String binding) => ForgeCoreText(
    'configuration.validation.noBindingMessage.text',
    params: {'binding': binding},
  );

  /// A hook the setting names that the application has not supplied
  /// ([hook] is the application's id, not shown).
  static ForgeText hookMissing(String hook) =>
      const ForgeCoreText('configuration.hook.missingMessage.text');

  /// A hook run that threw ([message]: what it threw).
  static ForgeText hookFailed(String message) => ForgeCoreText(
    'configuration.hook.failedMessage.text',
    params: {'message': message},
  );
}
