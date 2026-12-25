import 'package:material_ui/material_ui.dart' show Icons;
import 'package:tom_forge_core/tom_forge_core.dart';
import 'package:tom_forge_kit/tom_forge_kit.dart';

/// The Dart editor's options as a configuration description: the shared
/// text settings ([ForgeEditorSettings.textGroups]) and the Dart editor's
/// own (toolbar, autocompletion, diagnostics, toolbar buttons), stored in
/// the editor-specific configuration of `dart` under the keys the editor
/// reads.
///
/// Its texts are this package's, read in the scope of the editor type that
/// carries it (`forgeDartEditorType`); their ids are the elements'
/// authorization ids (`configuration.forgeEditorDartPanel...`).
abstract final class ForgeDartEditorConfiguration {
  /// The editor type id the settings are stored under.
  static const editorTypeId = 'dart';

  /// The description's id.
  static const descriptionId = 'forge.editor.dart';

  /// The id of its one section.
  static const sectionId = 'editor';

  /// `<description>/<section>` (`ForgeConfigurationSectionRef.id`).
  static const sectionRef = '$descriptionId/$sectionId';

  static ForgeBoolSetting _toggle(
    String key,
    ForgeText label, {
    String? id,
    bool defaultValue = true,
  }) => ForgeEditorSettings.toggle(
    editorTypeId,
    key,
    label,
    id: id,
    defaultValue: defaultValue,
  );

  /// The description.
  static final description = ForgeConfigurationDescription(
    id: descriptionId,
    title: const ForgeText.id('configuration.forgeEditorDartPanel.title'),
    sections: [
      ForgeSettingsSection(
        id: sectionId,
        title: const ForgeText.id(
          'configuration.forgeEditorDartPanel.editorSection.title',
        ),
        icon: ForgeIconRef(Icons.code.codePoint),
        order: 2,
        settings: [
          ...ForgeEditorSettings.textGroups(editorTypeId),
          ForgeSettingsGroup(
            id: 'toolbar',
            title: const ForgeText.id(
              'configuration.forgeEditorDartPanel.editorSection.toolbarSection.title',
            ),
            settings: [
              _toggle(
                'showToolbar',
                const ForgeText.id(
                  'configuration.forgeEditorDartPanel.showToolbarSwitch.label',
                ),
              ),
              // The editor's own line-number column, apart from the text
              // setting of the same name.
              _toggle(
                'showLineNumbers',
                const ForgeText.id(
                  'configuration.forgeEditorDartPanel.toolbarLineNumbersSwitch.label',
                ),
                id: 'toolbarLineNumbers',
              ),
            ],
          ),
          ForgeSettingsGroup(
            id: 'autocompletion',
            title: const ForgeText.id(
              'configuration.forgeEditorDartPanel.editorSection.autocompletionSection.title',
            ),
            settings: [
              _toggle(
                'autoCompleteEnabled',
                const ForgeText.id(
                  'configuration.forgeEditorDartPanel.autoCompleteEnabledSwitch.label',
                ),
              ),
              _toggle(
                'popupPreferBelow',
                const ForgeText.id(
                  'configuration.forgeEditorDartPanel.popupPreferBelowSwitch.label',
                ),
              ),
              ForgeIntSetting(
                id: 'maxCompletionItems',
                storage: ForgeEditorSettings.specific(
                  editorTypeId,
                  'maxCompletionItems',
                ),
                label: const ForgeText.id(
                  'configuration.forgeEditorDartPanel.maxCompletionItemsField.label',
                ),
                defaultValue: 8,
                min: 1,
              ),
            ],
          ),
          ForgeSettingsGroup(
            id: 'diagnosticsErrors',
            title: const ForgeText.id(
              'configuration.forgeEditorDartPanel.editorSection.diagnosticsErrorsSection.title',
            ),
            settings: [
              _toggle(
                'showErrorTooltips',
                const ForgeText.id(
                  'configuration.forgeEditorDartPanel.showErrorTooltipsSwitch.label',
                ),
              ),
              _toggle(
                'showErrorMarkers',
                const ForgeText.id(
                  'configuration.forgeEditorDartPanel.showErrorMarkersSwitch.label',
                ),
              ),
            ],
          ),
          ForgeSettingsGroup(
            id: 'diagnosticsWarnings',
            title: const ForgeText.id(
              'configuration.forgeEditorDartPanel.editorSection.diagnosticsWarningsSection.title',
            ),
            settings: [
              _toggle(
                'showWarningTooltips',
                const ForgeText.id(
                  'configuration.forgeEditorDartPanel.showWarningTooltipsSwitch.label',
                ),
              ),
              _toggle(
                'showWarningMarkers',
                const ForgeText.id(
                  'configuration.forgeEditorDartPanel.showWarningMarkersSwitch.label',
                ),
              ),
            ],
          ),
          ForgeSettingsGroup(
            id: 'diagnosticsInfo',
            title: const ForgeText.id(
              'configuration.forgeEditorDartPanel.editorSection.diagnosticsInfoSection.title',
            ),
            settings: [
              _toggle(
                'showInfoTooltips',
                const ForgeText.id(
                  'configuration.forgeEditorDartPanel.showInfoTooltipsSwitch.label',
                ),
                defaultValue: false,
              ),
              _toggle(
                'showInfoMarkers',
                const ForgeText.id(
                  'configuration.forgeEditorDartPanel.showInfoMarkersSwitch.label',
                ),
                defaultValue: false,
              ),
            ],
          ),
          ForgeSettingsGroup(
            id: 'toolbarButtons',
            title: const ForgeText.id(
              'configuration.forgeEditorDartPanel.editorSection.toolbarButtonsSection.title',
            ),
            settings: [
              _toggle(
                'showAutoCompleteToggle',
                const ForgeText.id(
                  'configuration.forgeEditorDartPanel.showAutoCompleteToggleSwitch.label',
                ),
              ),
              _toggle(
                'showErrorToggles',
                const ForgeText.id(
                  'configuration.forgeEditorDartPanel.showErrorTogglesSwitch.label',
                ),
              ),
              _toggle(
                'showWarningToggles',
                const ForgeText.id(
                  'configuration.forgeEditorDartPanel.showWarningTogglesSwitch.label',
                ),
              ),
              _toggle(
                'showInfoToggles',
                const ForgeText.id(
                  'configuration.forgeEditorDartPanel.showInfoTogglesSwitch.label',
                ),
              ),
              _toggle(
                'showPopupPositionToggle',
                const ForgeText.id(
                  'configuration.forgeEditorDartPanel.showPopupPositionToggleSwitch.label',
                ),
              ),
              _toggle(
                'showOpenReferenceButton',
                const ForgeText.id(
                  'configuration.forgeEditorDartPanel.showOpenReferenceButtonSwitch.label',
                ),
              ),
            ],
          ),
        ],
      ),
    ],
  );
}
