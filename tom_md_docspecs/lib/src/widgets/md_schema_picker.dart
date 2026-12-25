import 'package:material_ui/material_ui.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart'
    show TomAuthState, TomTexts;
import 'package:tom_doc_specs/tom_doc_specs.dart' as specs;
import 'package:tom_md_editor/tom_md_editor.dart';

/// A dialog-based schema picker that shows available schemas with a preview
/// of their structure (section count, form types, etc.).
///
/// Returns the selected [specs.DocSpecSchema] or `null` if cancelled.
///
/// ```dart
/// final schema = await MdSchemaPicker.show(
///   context: context,
///   schemas: availableSchemas,
///   theme: editorTheme,
/// );
/// ```
class MdSchemaPicker extends StatefulWidget {
  const MdSchemaPicker({
    super.key,
    required this.schemas,
    required this.theme,
    this.currentSchemaId,
  });

  /// Available schemas to choose from.
  final List<specs.DocSpecSchema> schemas;

  /// Editor theme.
  final MdEditorTheme theme;

  /// Currently active schema ID (highlighted in the list).
  final String? currentSchemaId;

  /// Show the picker dialog and return the selected schema. The dialog is
  /// a new route, not below the editor: it carries the editor's texts of
  /// [context] along ([MdEditorTexts.wrap]).
  static Future<specs.DocSpecSchema?> show({
    required BuildContext context,
    required List<specs.DocSpecSchema> schemas,
    required MdEditorTheme theme,
    String? currentSchemaId,
  }) {
    return showDialog<specs.DocSpecSchema>(
      context: context,
      builder: (_) => MdEditorTexts.wrap(
        context,
        Dialog(
          child: SizedBox(
            width: 480,
            height: 520,
            child: MdSchemaPicker(
              schemas: schemas,
              theme: theme,
              currentSchemaId: currentSchemaId,
            ),
          ),
        ),
      ),
    );
  }

  @override
  State<MdSchemaPicker> createState() => _MdSchemaPickerState();
}

class _MdSchemaPickerState extends State<MdSchemaPicker> {
  specs.DocSpecSchema? _selected;
  String _filter = '';

  @override
  Widget build(BuildContext context) {
    final basic = widget.theme.basic;
    final texts = MdEditorTexts.forPackage(context, 'tom_md_docspecs');
    final notPermitted = MdEditorTexts.of(context).notPermitted;
    final filterGrade = texts.auth('schemaPicker.filterField');
    final cancelGrade = texts.auth('schemaPicker.cancelButton');
    final selectGrade = texts.auth('schemaPicker.selectButton');
    Widget graded(TomAuthState grade, Widget child) => grade.isInteractive
        ? child
        : Tooltip(message: notPermitted, child: child);
    final filtered = _filter.isEmpty
        ? widget.schemas
        : widget.schemas.where((s) {
            final q = _filter.toLowerCase();
            return s.id.toLowerCase().contains(q) ||
                s.version.toLowerCase().contains(q);
          }).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Header
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: basic.surface,
            border: Border(bottom: BorderSide(color: basic.border)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                texts.text('schemaPicker.selectSchemaDialog.title'),
                style: TextStyle(
                  color: basic.text,
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
              if (filterGrade.isVisible) ...[
                const SizedBox(height: 8),
                graded(
                  filterGrade,
                  TextField(
                    autofocus: true,
                    enabled: filterGrade.isInteractive,
                    style: TextStyle(color: basic.text, fontSize: 13),
                    decoration: InputDecoration(
                      hintText: texts.text('schemaPicker.filterField.hint'),
                      hintStyle: TextStyle(
                        color: basic.textMuted,
                        fontSize: 13,
                      ),
                      prefixIcon: Icon(
                        Icons.search,
                        size: 18,
                        color: basic.textMuted,
                      ),
                      isDense: true,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(basic.borderRadius),
                      ),
                    ),
                    onChanged: (v) => setState(() => _filter = v),
                  ),
                ),
              ],
            ],
          ),
        ),

        // Schema list + preview
        Expanded(
          child: Row(
            children: [
              // List
              SizedBox(
                width: 200,
                child: ListView.builder(
                  itemCount: filtered.length,
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  itemBuilder: (ctx, i) {
                    final schema = filtered[i];
                    final isCurrent = schema.fullId == widget.currentSchemaId;
                    final isSelected = identical(schema, _selected);
                    return ListTile(
                      dense: true,
                      selected: isSelected,
                      selectedTileColor: basic.accent.withValues(alpha: 0.1),
                      title: Text(
                        schema.id,
                        style: TextStyle(
                          color: isSelected ? basic.accent : basic.text,
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      subtitle: Text(
                        'v${schema.version}',
                        style: TextStyle(color: basic.textMuted, fontSize: 11),
                      ),
                      trailing: isCurrent
                          ? Icon(
                              Icons.check_circle,
                              size: 16,
                              color: basic.accent,
                            )
                          : null,
                      onTap: () => setState(() => _selected = schema),
                    );
                  },
                ),
              ),

              // Divider
              VerticalDivider(width: 1, color: basic.border),

              // Preview
              Expanded(
                child: _selected != null
                    ? _buildPreview(_selected!, basic, texts)
                    : Center(
                        child: Text(
                          texts.text('schemaPicker.previewHintText.label'),
                          style: TextStyle(
                            color: basic.textMuted,
                            fontSize: 13,
                          ),
                        ),
                      ),
              ),
            ],
          ),
        ),

        // Actions
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            border: Border(top: BorderSide(color: basic.border)),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              if (cancelGrade.isVisible)
                graded(
                  cancelGrade,
                  TextButton(
                    onPressed: cancelGrade.isInteractive
                        ? () => Navigator.of(context).pop()
                        : null,
                    child: Text(texts.text('schemaPicker.cancelButton.label')),
                  ),
                ),
              const SizedBox(width: 8),
              if (selectGrade.isVisible)
                graded(
                  selectGrade,
                  FilledButton(
                    onPressed: _selected != null && selectGrade.isInteractive
                        ? () => Navigator.of(context).pop(_selected)
                        : null,
                    child: Text(texts.text('schemaPicker.selectButton.label')),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildPreview(
    specs.DocSpecSchema schema,
    MdBasicTheme basic,
    TomTexts texts,
  ) {
    final sectionCount = schema.document.sections.length;
    final typeCount = schema.sectionTypes.length;
    final formCount = schema.formTypes?.length ?? 0;
    final tagCount = schema.customTags.length;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Title
          Text(
            schema.fullId,
            style: TextStyle(
              color: basic.accent,
              fontSize: 15,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 12),

          // Stats row
          Wrap(
            spacing: 16,
            runSpacing: 8,
            children: [
              _statChip(
                texts.text(
                  'schemaPicker.sectionsCountText.label',
                  params: {'count': sectionCount},
                ),
                Icons.list,
                basic,
              ),
              _statChip(
                texts.text(
                  'schemaPicker.typesCountText.label',
                  params: {'count': typeCount},
                ),
                Icons.category,
                basic,
              ),
              if (formCount > 0)
                _statChip(
                  texts.text(
                    'schemaPicker.formsCountText.label',
                    params: {'count': formCount},
                  ),
                  Icons.edit_note,
                  basic,
                ),
              if (tagCount > 0)
                _statChip(
                  texts.text(
                    'schemaPicker.tagsCountText.label',
                    params: {'count': tagCount},
                  ),
                  Icons.label,
                  basic,
                ),
            ],
          ),
          const SizedBox(height: 16),

          // Document sections
          Text(
            texts.text('schemaPicker.documentStructureText.label'),
            style: TextStyle(
              color: basic.textSecondary,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 4),
          ...schema.document.sections.entries.map((e) {
            final optional = e.value.optional ?? false;
            return Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Row(
                children: [
                  Icon(
                    optional ? Icons.check_box_outline_blank : Icons.check_box,
                    size: 14,
                    color: optional ? basic.textMuted : basic.accent,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    e.key,
                    style: TextStyle(color: basic.text, fontSize: 12),
                  ),
                  const SizedBox(width: 4),
                  Text(
                    '(${e.value.sectionType})',
                    style: TextStyle(
                      color: basic.textMuted,
                      fontSize: 11,
                      fontFamily: basic.monoFontFamily,
                    ),
                  ),
                ],
              ),
            );
          }),

          // Section types
          if (schema.sectionTypes.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(
              texts.text('schemaPicker.sectionTypesText.label'),
              style: TextStyle(
                color: basic.textSecondary,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 4),
            ...schema.sectionTypes.entries.map((e) {
              final desc = e.value.description;
              return Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.code, size: 14, color: basic.textMuted),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text.rich(
                        TextSpan(
                          children: [
                            TextSpan(
                              text: e.key,
                              style: TextStyle(
                                color: basic.text,
                                fontSize: 12,
                                fontFamily: basic.monoFontFamily,
                              ),
                            ),
                            if (desc != null)
                              TextSpan(
                                text: ' — $desc',
                                style: TextStyle(
                                  color: basic.textMuted,
                                  fontSize: 11,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              );
            }),
          ],
        ],
      ),
    );
  }

  Widget _statChip(String label, IconData icon, MdBasicTheme basic) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: basic.accent.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: basic.accent),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              color: basic.text,
              fontSize: 12,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}
