import 'package:tom_forge_core/tom_forge_core.dart' show ForgeText;

/// The package this library's texts are mounted and read under.
const forgeConfigurationUiPackage = 'tom_configuration_ui';

/// A text of `tom_configuration_ui` as a [ForgeText.library]: the same in
/// every tile, read at the root under [forgeConfigurationUiPackage], where
/// every application mounts the library.
class ForgeConfigurationUiText extends ForgeText {
  /// The text [id] (`<section>.<element>.<key>`) with its parameters.
  const ForgeConfigurationUiText(String id, {super.params})
    : super.library(forgeConfigurationUiPackage, id);
}

/// The strings the tiles show themselves, as [ForgeConfigurationUiText]s: the
/// entries `controls.*` of `lib/resources/tom_configuration_ui_en.json`, read
/// at the root under `tom_configuration_ui` wherever a tile is shown, and
/// resolved like every label ([ForgeConfigurationLabels]).
abstract final class ForgeConfigurationUiTexts {
  /// The tooltip of an entry's reset button.
  static const reset = ForgeConfigurationUiText(
    'controls.resetIconButton.tooltip',
  );

  /// The tooltip of the button that shows an entry's or a section's help.
  static const help = ForgeConfigurationUiText(
    'controls.helpIconButton.tooltip',
  );

  /// The button that opens the application's file or folder picker.
  static const browse = ForgeConfigurationUiText('controls.browseButton.label');

  /// The button that adds an item or a row.
  static const add = ForgeConfigurationUiText('controls.addButton.label');

  /// The tooltip of the button that removes an item or a row.
  static const remove = ForgeConfigurationUiText(
    'controls.removeIconButton.tooltip',
  );

  /// The hint of the field a new list item is typed into.
  static const newItem = ForgeConfigurationUiText('controls.newItemText.label');

  /// The default heading of a map's keys.
  static const key = ForgeConfigurationUiText('controls.keyText.label');

  /// The default heading of a map's values.
  static const value = ForgeConfigurationUiText('controls.valueText.label');

  /// The label of *none* in a choice or a map value that allows it.
  static const none = ForgeConfigurationUiText('controls.noneText.label');

  /// Shown while choices, rows or a status are read.
  static const loading = ForgeConfigurationUiText('controls.loadingText.label');

  /// The hint of a search box.
  static const search = ForgeConfigurationUiText(
    'controls.fontSearchField.hint',
  );

  /// Shown when a search keeps nothing.
  static const noMatches = ForgeConfigurationUiText(
    'controls.noMatchesText.label',
  );

  /// The title of the font picker, and the tooltip of the button that opens it.
  static const chooseFont = ForgeConfigurationUiText(
    'controls.chooseFontText.label',
  );

  /// The empty font name: the application's default font.
  static const defaultFont = ForgeConfigurationUiText(
    'controls.defaultFontText.label',
  );

  /// The font picker's filter for a code font.
  static const monospaceOnly = ForgeConfigurationUiText(
    'controls.monospaceOnlyText.label',
  );

  /// Shown while a key binding is captured.
  static const pressKeys = ForgeConfigurationUiText(
    'controls.pressKeysText.label',
  );

  /// Shown while a chord is captured.
  static const pressChord = ForgeConfigurationUiText(
    'controls.pressChordText.label',
  );

  /// Shown for a key binding that has no key.
  static const unbound = ForgeConfigurationUiText('controls.unboundText.label');

  /// The button (or tooltip) that starts capturing a key binding.
  static const change = ForgeConfigurationUiText('controls.changeButton.label');

  /// The button that removes a value (a key binding, a date).
  static const clear = ForgeConfigurationUiText('controls.clearButton.label');

  /// The button that cancels a dialog or a capture.
  static const cancel = ForgeConfigurationUiText('controls.cancelButton.label');

  /// The button that ends a chord's capture.
  static const done = ForgeConfigurationUiText('controls.doneButton.label');

  /// The button that confirms a dialog.
  static const ok = ForgeConfigurationUiText('controls.okButton.label');

  /// The button that removes every override of a key binding table.
  static const resetAll = ForgeConfigurationUiText(
    'controls.resetAllButton.label',
  );

  /// The tooltip of a key binding row's reset button.
  static const resetBinding = ForgeConfigurationUiText(
    'controls.resetBindingIconButton.tooltip',
  );

  /// The badge of a wildcard row of a key binding table.
  static const allEditors = ForgeConfigurationUiText(
    'controls.allEditorsText.label',
  );

  /// The tooltip of the button that binds a row's key for every editor.
  static const bindForAll = ForgeConfigurationUiText(
    'controls.bindForAllIconButton.tooltip',
  );

  /// The tooltip of the button that deletes a row's binding.
  static const removeBinding = ForgeConfigurationUiText(
    'controls.removeBindingIconButton.tooltip',
  );

  /// The button that searches for a tool.
  static const detect = ForgeConfigurationUiText('controls.detectButton.label');

  /// The button that checks a tool path again.
  static const checkAgain = ForgeConfigurationUiText(
    'controls.checkAgainButton.label',
  );

  /// Shown while a tool is searched for.
  static const searching = ForgeConfigurationUiText(
    'controls.searchingText.label',
  );

  /// Shown when a detection finds no candidate.
  static const noCandidates = ForgeConfigurationUiText(
    'controls.noCandidatesText.label',
  );

  /// The button that takes a detected candidate.
  static const use = ForgeConfigurationUiText('controls.useButton.label');

  /// Shown while an action runs.
  static const running = ForgeConfigurationUiText('controls.runningText.label');

  /// Shown when an action succeeded without a message.
  static const succeeded = ForgeConfigurationUiText(
    'controls.succeededText.label',
  );

  /// Shown when an action failed without a message.
  static const failed = ForgeConfigurationUiText('controls.failedText.label');

  /// Shown when the user stopped an action.
  static const cancelled = ForgeConfigurationUiText(
    'controls.cancelledText.label',
  );

  /// The button that stops a running action.
  static const stop = ForgeConfigurationUiText('controls.stopButton.label');

  /// Shown for a date setting without a date.
  static const noDate = ForgeConfigurationUiText('controls.noDateText.label');

  /// The tooltip of the button that opens the date picker.
  static const pickDate = ForgeConfigurationUiText(
    'controls.pickDateIconButton.tooltip',
  );

  /// The tooltip of the button that opens the time picker.
  static const pickTime = ForgeConfigurationUiText(
    'controls.pickTimeIconButton.tooltip',
  );

  /// Shown after a point in time kept in UTC.
  static const utc = ForgeConfigurationUiText('controls.utcText.label');

  /// The colour picker's title, and the tooltip of the button that opens it.
  static const chooseColour = ForgeConfigurationUiText(
    'controls.chooseColourText.label',
  );

  /// The colour picker's hue slider.
  static const hue = ForgeConfigurationUiText('controls.hueText.label');

  /// The colour picker's opacity slider.
  static const opacity = ForgeConfigurationUiText('controls.opacityText.label');

  /// A flow step's default button.
  static const continueLabel = ForgeConfigurationUiText(
    'controls.continueButton.label',
  );

  /// The tooltip of the button that copies a code or a link.
  static const copy = ForgeConfigurationUiText('controls.copyButton.label');

  /// The tooltip of a folded group's header.
  static const showGroup = ForgeConfigurationUiText(
    'controls.showGroupIconButton.tooltip',
  );

  /// The tooltip of an unfolded group's header.
  static const hideGroup = ForgeConfigurationUiText(
    'controls.hideGroupIconButton.tooltip',
  );

  /// A key binding table's conflict: the other actions bound alike.
  static ForgeText conflict(String actions) => ForgeConfigurationUiText(
    'controls.conflictText.label',
    params: {'actions': actions},
  );

  /// A key binding table's prefix conflict: the chords this binding begins.
  static ForgeText prefixConflict(String actions) => ForgeConfigurationUiText(
    'controls.prefixConflictText.label',
    params: {'actions': actions},
  );

  /// Where an action of a key binding table is active.
  static ForgeText scope(String scope) => ForgeConfigurationUiText(
    'controls.scopeText.label',
    params: {'scope': scope},
  );

  /// A detected candidate's version.
  static ForgeText version(String version) => ForgeConfigurationUiText(
    'controls.versionText.label',
    params: {'version': version},
  );

  /// The count of a status's items not listed.
  static ForgeText moreItems(int count) => ForgeConfigurationUiText(
    'controls.moreItemsText.label',
    params: {'count': count},
  );

  /// Shown in place of a setting whose kind has no editor registered.
  static ForgeText unknownKind(String kind) => ForgeConfigurationUiText(
    'controls.unknownKindMessage.text',
    params: {'kind': kind},
  );
}
