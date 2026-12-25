import 'package:material_ui/material_ui.dart' show Icons;
import 'package:tom_forge_core/tom_forge_core.dart';
import 'package:tom_forge_kit/tom_forge_kit.dart';

/// The YAML editor's options as a configuration description: the shared
/// text settings ([ForgeEditorSettings.textGroups]) and the YAML editor's
/// own (tree and structure, the schema folder, layout), stored in the
/// editor-specific configuration of `yaml` under the keys the editor reads.
///
/// Its texts are this package's, read in the scope of the editor type that
/// carries it (`forgeYamlEditorType`); their ids are the elements'
/// authorization ids (`configuration.forgeEditorYamlPanel...`).
abstract final class ForgeYamlEditorConfiguration {
  /// The editor type id the settings are stored under.
  static const editorTypeId = 'yaml';

  /// The description's id.
  static const descriptionId = 'forge.editor.yaml';

  /// The id of its one section.
  static const sectionId = 'editor';

  /// `<description>/<section>` (`ForgeConfigurationSectionRef.id`).
  static const sectionRef = '$descriptionId/$sectionId';

  static ForgeBoolSetting _toggle(String key, ForgeText label) =>
      ForgeEditorSettings.toggle(editorTypeId, key, label);

  /// The description.
  static final description = ForgeConfigurationDescription(
    id: descriptionId,
    title: const ForgeText.id('configuration.forgeEditorYamlPanel.title'),
    sections: [
      ForgeSettingsSection(
        id: sectionId,
        title: const ForgeText.id(
          'configuration.forgeEditorYamlPanel.editorSection.title',
        ),
        icon: ForgeIconRef(Icons.data_object.codePoint),
        order: 3,
        settings: [
          ...ForgeEditorSettings.textGroups(editorTypeId),
          ForgeSettingsGroup(
            id: 'treeAndStructure',
            title: const ForgeText.id(
              'configuration.forgeEditorYamlPanel.editorSection.treeAndStructureSection.title',
            ),
            settings: [
              _toggle(
                'showTreeLines',
                const ForgeText.id(
                  'configuration.forgeEditorYamlPanel.showTreeLinesSwitch.label',
                ),
              ),
              _toggle(
                'showCollapseToggles',
                const ForgeText.id(
                  'configuration.forgeEditorYamlPanel.showCollapseTogglesSwitch.label',
                ),
              ),
              _toggle(
                'showAddButtons',
                const ForgeText.id(
                  'configuration.forgeEditorYamlPanel.showAddButtonsSwitch.label',
                ),
              ),
              _toggle(
                'showRemoveButtons',
                const ForgeText.id(
                  'configuration.forgeEditorYamlPanel.showRemoveButtonsSwitch.label',
                ),
              ),
              _toggle(
                'showInlineValidation',
                const ForgeText.id(
                  'configuration.forgeEditorYamlPanel.showInlineValidationSwitch.label',
                ),
              ),
            ],
          ),
          ForgeSettingsGroup(
            id: 'schema',
            title: const ForgeText.id(
              'configuration.forgeEditorYamlPanel.editorSection.schemaSection.title',
            ),
            settings: [
              ForgePathSetting(
                id: 'yamlSchemasPath',
                storage: ForgeEditorSettings.specific(
                  editorTypeId,
                  'yamlSchemasPath',
                ),
                label: const ForgeText.id(
                  'configuration.forgeEditorYamlPanel.yamlSchemasPathField.label',
                ),
                pathKind: ForgePathKind.folder,
              ),
            ],
          ),
          ForgeSettingsGroup(
            id: 'layout',
            title: const ForgeText.id(
              'configuration.forgeEditorYamlPanel.editorSection.layoutSection.title',
            ),
            settings: [
              ForgeIntSetting(
                id: 'indentWidth',
                storage: ForgeEditorSettings.specific(
                  editorTypeId,
                  'indentWidth',
                ),
                label: const ForgeText.id(
                  'configuration.forgeEditorYamlPanel.indentWidthField.label',
                ),
                defaultValue: 24,
                min: 1,
              ),
              ForgeIntSetting(
                id: 'collapsedPreviewLines',
                storage: ForgeEditorSettings.specific(
                  editorTypeId,
                  'collapsedPreviewLines',
                ),
                label: const ForgeText.id(
                  'configuration.forgeEditorYamlPanel.collapsedPreviewLinesField.label',
                ),
                defaultValue: 2,
                min: 0,
              ),
            ],
          ),
        ],
      ),
    ],
  );
}
