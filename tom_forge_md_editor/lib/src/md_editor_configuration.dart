import 'package:material_ui/material_ui.dart' show Icons;
import 'package:tom_forge_core/tom_forge_core.dart';
import 'package:tom_forge_kit/tom_forge_kit.dart';

/// The Markdown editor's options as a configuration description: the shared
/// text settings ([ForgeEditorSettings.textGroups]) and the Markdown
/// editor's own (layout, raw editor, main panel, tree, features, code
/// blocks, tables, search, behaviour, the schema folder), stored in the
/// editor-specific configuration of `md` under the keys the editor reads.
///
/// Its texts are this package's, read in the scope of the editor type that
/// carries it (`forgeMarkdownEditorType`); their ids are the elements'
/// authorization ids (`configuration.forgeEditorMdPanel...`).
abstract final class ForgeMarkdownEditorConfiguration {
  /// The editor type id the settings are stored under.
  static const editorTypeId = 'md';

  /// The description's id.
  static const descriptionId = 'forge.editor.md';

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

  static ForgeSettingsGroup _group(
    String id,
    ForgeText title,
    List<ForgeSetting<Object>> settings,
  ) => ForgeSettingsGroup(id: id, title: title, settings: settings);

  /// The description.
  static final description = ForgeConfigurationDescription(
    id: descriptionId,
    title: const ForgeText.id('configuration.forgeEditorMdPanel.title'),
    sections: [
      ForgeSettingsSection(
        id: sectionId,
        title: const ForgeText.id(
          'configuration.forgeEditorMdPanel.editorSection.title',
        ),
        icon: ForgeIconRef(Icons.description_outlined.codePoint),
        order: 4,
        settings: [
          ...ForgeEditorSettings.textGroups(editorTypeId),
          _group(
            'layout',
            const ForgeText.id(
              'configuration.forgeEditorMdPanel.editorSection.layoutSection.title',
            ),
            [
              _toggle(
                'showTree',
                const ForgeText.id(
                  'configuration.forgeEditorMdPanel.showTreeSwitch.label',
                ),
              ),
              _toggle(
                'showToolbar',
                const ForgeText.id(
                  'configuration.forgeEditorMdPanel.showToolbarSwitch.label',
                ),
                defaultValue: false,
              ),
              _toggle(
                'showStatusBar',
                const ForgeText.id(
                  'configuration.forgeEditorMdPanel.showStatusBarSwitch.label',
                ),
              ),
              _toggle(
                'showSearchBox',
                const ForgeText.id(
                  'configuration.forgeEditorMdPanel.showSearchBoxSwitch.label',
                ),
              ),
            ],
          ),
          _group(
            'rawEditor',
            const ForgeText.id(
              'configuration.forgeEditorMdPanel.editorSection.rawEditorSection.title',
            ),
            [
              _toggle(
                'autoHideEditor',
                const ForgeText.id(
                  'configuration.forgeEditorMdPanel.autoHideEditorSwitch.label',
                ),
              ),
              _toggle(
                'livePreview',
                const ForgeText.id(
                  'configuration.forgeEditorMdPanel.livePreviewSwitch.label',
                ),
              ),
              _toggle(
                'allowEditorPositionChange',
                const ForgeText.id(
                  'configuration.forgeEditorMdPanel.allowEditorPositionChangeSwitch.label',
                ),
              ),
            ],
          ),
          _group(
            'mainPanel',
            const ForgeText.id(
              'configuration.forgeEditorMdPanel.editorSection.mainPanelSection.title',
            ),
            [
              // The main panel's line numbers, apart from the text setting
              // of the same name.
              _toggle(
                'showLineNumbers',
                const ForgeText.id(
                  'configuration.forgeEditorMdPanel.mainPanelLineNumbersSwitch.label',
                ),
                id: 'mainPanelLineNumbers',
                defaultValue: false,
              ),
              _toggle(
                'showSectionBorders',
                const ForgeText.id(
                  'configuration.forgeEditorMdPanel.showSectionBordersSwitch.label',
                ),
              ),
              _toggle(
                'highlightCurrentSection',
                const ForgeText.id(
                  'configuration.forgeEditorMdPanel.highlightCurrentSectionSwitch.label',
                ),
              ),
              _toggle(
                'enableSmoothScrolling',
                const ForgeText.id(
                  'configuration.forgeEditorMdPanel.enableSmoothScrollingSwitch.label',
                ),
              ),
            ],
          ),
          _group(
            'tree',
            const ForgeText.id(
              'configuration.forgeEditorMdPanel.editorSection.treeSection.title',
            ),
            [
              _toggle(
                'expandAllByDefault',
                const ForgeText.id(
                  'configuration.forgeEditorMdPanel.expandAllByDefaultSwitch.label',
                ),
              ),
              _toggle(
                'showValidationMarkers',
                const ForgeText.id(
                  'configuration.forgeEditorMdPanel.showValidationMarkersSwitch.label',
                ),
              ),
              _toggle(
                'enableDragAndDrop',
                const ForgeText.id(
                  'configuration.forgeEditorMdPanel.enableDragAndDropSwitch.label',
                ),
              ),
              _toggle(
                'showSectionIcons',
                const ForgeText.id(
                  'configuration.forgeEditorMdPanel.showSectionIconsSwitch.label',
                ),
                defaultValue: false,
              ),
            ],
          ),
          _group(
            'features',
            const ForgeText.id(
              'configuration.forgeEditorMdPanel.editorSection.featuresSection.title',
            ),
            [
              _toggle(
                'enableMermaid',
                const ForgeText.id(
                  'configuration.forgeEditorMdPanel.enableMermaidSwitch.label',
                ),
              ),
              _toggle(
                'enableMath',
                const ForgeText.id(
                  'configuration.forgeEditorMdPanel.enableMathSwitch.label',
                ),
              ),
              _toggle(
                'enableFootnotes',
                const ForgeText.id(
                  'configuration.forgeEditorMdPanel.enableFootnotesSwitch.label',
                ),
              ),
              _toggle(
                'enableTaskLists',
                const ForgeText.id(
                  'configuration.forgeEditorMdPanel.enableTaskListsSwitch.label',
                ),
              ),
              _toggle(
                'enableInteractiveTaskLists',
                const ForgeText.id(
                  'configuration.forgeEditorMdPanel.enableInteractiveTaskListsSwitch.label',
                ),
              ),
              _toggle(
                'enableTables',
                const ForgeText.id(
                  'configuration.forgeEditorMdPanel.enableTablesSwitch.label',
                ),
              ),
              _toggle(
                'enableSyntaxHighlighting',
                const ForgeText.id(
                  'configuration.forgeEditorMdPanel.enableSyntaxHighlightingSwitch.label',
                ),
              ),
            ],
          ),
          _group(
            'codeBlocks',
            const ForgeText.id(
              'configuration.forgeEditorMdPanel.editorSection.codeBlocksSection.title',
            ),
            [
              _toggle(
                'showCodeBlockLanguage',
                const ForgeText.id(
                  'configuration.forgeEditorMdPanel.showCodeBlockLanguageSwitch.label',
                ),
              ),
              _toggle(
                'showCopyCodeButton',
                const ForgeText.id(
                  'configuration.forgeEditorMdPanel.showCopyCodeButtonSwitch.label',
                ),
              ),
              _toggle(
                'showCodeEditButton',
                const ForgeText.id(
                  'configuration.forgeEditorMdPanel.showCodeEditButtonSwitch.label',
                ),
              ),
              _toggle(
                'enableCodeEditing',
                const ForgeText.id(
                  'configuration.forgeEditorMdPanel.enableCodeEditingSwitch.label',
                ),
              ),
            ],
          ),
          _group(
            'tables',
            const ForgeText.id(
              'configuration.forgeEditorMdPanel.editorSection.tablesSection.title',
            ),
            [
              _toggle(
                'showTableEditButton',
                const ForgeText.id(
                  'configuration.forgeEditorMdPanel.showTableEditButtonSwitch.label',
                ),
              ),
              _toggle(
                'enableTableEditing',
                const ForgeText.id(
                  'configuration.forgeEditorMdPanel.enableTableEditingSwitch.label',
                ),
              ),
            ],
          ),
          _group(
            'search',
            const ForgeText.id(
              'configuration.forgeEditorMdPanel.editorSection.searchSection.title',
            ),
            [
              _toggle(
                'enableSearch',
                const ForgeText.id(
                  'configuration.forgeEditorMdPanel.enableSearchSwitch.label',
                ),
              ),
              _toggle(
                'enableReplace',
                const ForgeText.id(
                  'configuration.forgeEditorMdPanel.enableReplaceSwitch.label',
                ),
              ),
              _toggle(
                'enableRegexSearch',
                const ForgeText.id(
                  'configuration.forgeEditorMdPanel.enableRegexSearchSwitch.label',
                ),
                defaultValue: false,
              ),
            ],
          ),
          _group(
            'behavior',
            const ForgeText.id(
              'configuration.forgeEditorMdPanel.editorSection.behaviorSection.title',
            ),
            [
              _toggle(
                'readOnly',
                const ForgeText.id(
                  'configuration.forgeEditorMdPanel.readOnlySwitch.label',
                ),
                defaultValue: false,
              ),
              _toggle(
                'confirmDelete',
                const ForgeText.id(
                  'configuration.forgeEditorMdPanel.confirmDeleteSwitch.label',
                ),
              ),
              _toggle(
                'autoSave',
                const ForgeText.id(
                  'configuration.forgeEditorMdPanel.autoSaveSwitch.label',
                ),
                defaultValue: false,
              ),
            ],
          ),
          _group(
            'schema',
            const ForgeText.id(
              'configuration.forgeEditorMdPanel.editorSection.schemaSection.title',
            ),
            [
              ForgePathSetting(
                id: 'docspecSchemasPath',
                storage: ForgeEditorSettings.specific(
                  editorTypeId,
                  'docspecSchemasPath',
                ),
                label: const ForgeText.id(
                  'configuration.forgeEditorMdPanel.docspecSchemasPathField.label',
                ),
                pathKind: ForgePathKind.folder,
              ),
            ],
          ),
        ],
      ),
    ],
  );
}
