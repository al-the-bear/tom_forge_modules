import 'package:material_ui/material_ui.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart'
    show TomAuthState, TomTexts;
import 'package:tom_doc_specs/tom_doc_specs.dart' as specs;
import 'package:tom_md_editor/tom_md_editor.dart';

/// Collapsible panel showing schema metadata: section types, form types,
/// custom tags, and constraints.
///
/// Provides users with a browsable reference without needing to open
/// the raw YAML schema file.
class MdSchemaInfoPanel extends StatefulWidget {
  const MdSchemaInfoPanel({
    super.key,
    required this.schema,
    required this.theme,
  });

  final specs.DocSpecSchema schema;
  final MdEditorTheme theme;

  @override
  State<MdSchemaInfoPanel> createState() => _MdSchemaInfoPanelState();
}

class _MdSchemaInfoPanelState extends State<MdSchemaInfoPanel> {
  bool _expanded = false;
  String? _expandedType;

  @override
  Widget build(BuildContext context) {
    final basic = widget.theme.basic;
    final texts = MdEditorTexts.forPackage(context, 'tom_md_docspecs');
    final expandGrade = texts.auth('schemaInfo.expandButton');
    final detailsGrade = texts.auth('schemaInfo.typeDetailsButton');
    final notPermitted = MdEditorTexts.of(context).notPermitted;
    final header = Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: Row(
        children: [
          Icon(Icons.schema, size: 14, color: basic.accent),
          const SizedBox(width: 6),
          Text(
            widget.schema.fullId,
            style: TextStyle(
              color: basic.accent,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
          const Spacer(),
          Text(
            texts.text(
              'schemaInfo.typeCountText.label',
              params: {'count': widget.schema.sectionTypes.length},
            ),
            style: TextStyle(color: basic.textMuted, fontSize: 11),
          ),
          if (expandGrade.isVisible) ...[
            const SizedBox(width: 4),
            Icon(
              _expanded ? Icons.expand_less : Icons.expand_more,
              size: 16,
              color: basic.textMuted,
            ),
          ],
        ],
      ),
    );

    return Container(
      decoration: BoxDecoration(
        color: basic.surface,
        border: Border(bottom: BorderSide(color: basic.border, width: 0.5)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Header: a tap opens the body, unless its grade forbids it.
          if (!expandGrade.isVisible)
            header
          else if (!expandGrade.isInteractive)
            Tooltip(message: notPermitted, child: header)
          else
            InkWell(
              onTap: () => setState(() => _expanded = !_expanded),
              child: header,
            ),
          // Body
          if (_expanded && expandGrade.isInteractive)
            _buildBody(basic, texts, detailsGrade, notPermitted),
        ],
      ),
    );
  }

  Widget _buildBody(
    MdBasicTheme basic,
    TomTexts texts,
    TomAuthState detailsGrade,
    String notPermitted,
  ) {
    return Container(
      constraints: const BoxConstraints(maxHeight: 400),
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Document structure
            _buildSectionHeader(
              texts.text('schemaInfo.documentStructureText.label'),
              basic,
            ),
            _buildDocumentSections(basic, texts),
            const SizedBox(height: 8),
            // Section types
            _buildSectionHeader(
              texts.text(
                'schemaInfo.sectionTypesText.label',
                params: {'count': widget.schema.sectionTypes.length},
              ),
              basic,
            ),
            ...widget.schema.sectionTypes.entries.map(
              (e) => _buildTypeDef(
                e.key,
                e.value,
                basic,
                texts,
                detailsGrade,
                notPermitted,
              ),
            ),
            // Form types
            if (widget.schema.formTypes?.isNotEmpty ?? false) ...[
              const SizedBox(height: 8),
              _buildSectionHeader(
                texts.text(
                  'schemaInfo.formTypesText.label',
                  params: {'count': widget.schema.formTypes!.length},
                ),
                basic,
              ),
              ...widget.schema.formTypes!.entries.map(
                (e) => _buildFormType(e.key, e.value, basic),
              ),
            ],
            // Custom tags
            if (widget.schema.customTags.isNotEmpty) ...[
              const SizedBox(height: 8),
              _buildSectionHeader(
                texts.text('schemaInfo.customTagsText.label'),
                basic,
              ),
              _buildCustomTags(basic),
            ],
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  Widget _buildSectionHeader(String title, MdBasicTheme basic) {
    return Padding(
      padding: const EdgeInsets.only(top: 4, bottom: 4),
      child: Text(
        title,
        style: TextStyle(
          color: basic.textSecondary,
          fontSize: 11,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.5,
        ),
      ),
    );
  }

  Widget _buildDocumentSections(MdBasicTheme basic, TomTexts texts) {
    final optionalLabel = texts.text('schemaInfo.optionalText.label');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: widget.schema.document.sections.entries.map((entry) {
        final optional = entry.value.optional ?? false;
        return Padding(
          padding: const EdgeInsets.only(left: 8, bottom: 2),
          child: Row(
            children: [
              Icon(
                optional ? Icons.check_box_outline_blank : Icons.check_box,
                size: 12,
                color: optional ? basic.textMuted : basic.accent,
              ),
              const SizedBox(width: 4),
              Text(
                entry.key,
                style: TextStyle(color: basic.text, fontSize: 12),
              ),
              const SizedBox(width: 4),
              Text(
                '→ ${entry.value.sectionType}',
                style: TextStyle(
                  color: basic.textMuted,
                  fontSize: 11,
                  fontFamily: basic.monoFontFamily,
                ),
              ),
              if (optional)
                Text(
                  ' $optionalLabel',
                  style: TextStyle(
                    color: basic.textMuted,
                    fontSize: 11,
                    fontStyle: FontStyle.italic,
                  ),
                ),
            ],
          ),
        );
      }).toList(),
    );
  }

  Widget _buildTypeDef(
    String name,
    specs.SectionTypeDef typeDef,
    MdBasicTheme basic,
    TomTexts texts,
    TomAuthState detailsGrade,
    String notPermitted,
  ) {
    final isExpanded = _expandedType == name && detailsGrade.isInteractive;

    final row = Padding(
      padding: const EdgeInsets.symmetric(vertical: 2, horizontal: 4),
      child: Row(
        children: [
          if (detailsGrade.isVisible) ...[
            Icon(
              isExpanded ? Icons.expand_more : Icons.chevron_right,
              size: 14,
              color: basic.textMuted,
            ),
            const SizedBox(width: 2),
          ],
          Text(
            name,
            style: TextStyle(
              color: basic.text,
              fontSize: 12,
              fontFamily: basic.monoFontFamily,
              fontWeight: FontWeight.w500,
            ),
          ),
          if (typeDef.prefix != null) ...[
            const SizedBox(width: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
              decoration: BoxDecoration(
                color: basic.accent.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(3),
              ),
              child: Text(
                typeDef.prefix!,
                style: TextStyle(
                  color: basic.accent,
                  fontSize: 10,
                  fontFamily: basic.monoFontFamily,
                ),
              ),
            ),
          ],
        ],
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // A tap shows the type's details, unless its grade forbids it.
        if (!detailsGrade.isVisible)
          row
        else if (!detailsGrade.isInteractive)
          Tooltip(message: notPermitted, child: row)
        else
          InkWell(
            onTap: () {
              setState(() {
                _expandedType = isExpanded ? null : name;
              });
            },
            child: row,
          ),
        if (isExpanded) _buildTypeDetails(typeDef, basic, texts),
      ],
    );
  }

  Widget _buildTypeDetails(
    specs.SectionTypeDef typeDef,
    MdBasicTheme basic,
    TomTexts texts,
  ) {
    final details = <Widget>[];

    if (typeDef.description != null) {
      details.add(
        _detailRow(
          texts.text('schemaInfo.descriptionText.label'),
          typeDef.description!,
          basic,
        ),
      );
    }
    if (typeDef.format != null) {
      details.add(
        _detailRow(
          texts.text('schemaInfo.formatText.label'),
          typeDef.format!,
          basic,
        ),
      );
    }
    if (typeDef.maxCountInDocument != null) {
      details.add(
        _detailRow(
          texts.text('schemaInfo.maxInDocText.label'),
          typeDef.maxCountInDocument.toString(),
          basic,
        ),
      );
    }
    if (typeDef.maxSubsectionLevels != null) {
      details.add(
        _detailRow(
          texts.text('schemaInfo.maxChildLevelsText.label'),
          typeDef.maxSubsectionLevels.toString(),
          basic,
        ),
      );
    }
    if (typeDef.textRequired ?? false) {
      final constraint = [
        texts.text('schemaInfo.requiredText.label'),
        if (typeDef.minTextLength case final min?)
          texts.text('schemaInfo.minCharsText.label', params: {'count': min}),
        if (typeDef.maxTextLength case final max?)
          texts.text('schemaInfo.maxCharsText.label', params: {'count': max}),
      ].join(', ');
      details.add(
        _detailRow(
          texts.text('schemaInfo.textConstraintText.label'),
          constraint,
          basic,
        ),
      );
    }
    if (typeDef.patternCheckId != null) {
      details.add(
        _detailRow(
          texts.text('schemaInfo.idPatternText.label'),
          typeDef.patternCheckId!.pattern,
          basic,
          mono: true,
        ),
      );
    }
    if (typeDef.patternCheckText != null) {
      details.add(
        _detailRow(
          texts.text('schemaInfo.textPatternText.label'),
          typeDef.patternCheckText!.pattern,
          basic,
          mono: true,
        ),
      );
    }
    if (typeDef.allowedTags != null) {
      details.add(
        _detailRow(
          texts.text('schemaInfo.allowedTagsText.label'),
          typeDef.allowedTags!.join(', '),
          basic,
        ),
      );
    }
    if (typeDef.requiredFields != null) {
      details.add(
        _detailRow(
          texts.text('schemaInfo.requiredFieldsText.label'),
          typeDef.requiredFields!.join(', '),
          basic,
        ),
      );
    }
    if (typeDef.subsectionTypes != null) {
      final children = typeDef.subsectionTypes!.keys.join(', ');
      details.add(
        _detailRow(
          texts.text('schemaInfo.childrenText.label'),
          children,
          basic,
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.only(left: 24, bottom: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: details,
      ),
    );
  }

  Widget _detailRow(
    String label,
    String value,
    MdBasicTheme basic, {
    bool mono = false,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 100,
            child: Text(
              label,
              style: TextStyle(color: basic.textMuted, fontSize: 11),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: TextStyle(
                color: basic.text,
                fontSize: 11,
                fontFamily: mono ? basic.monoFontFamily : null,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFormType(
    String name,
    specs.FormTypeDef formType,
    MdBasicTheme basic,
  ) {
    final fields = formType.fields.map((f) => f.fieldname).join(', ');
    return Padding(
      padding: const EdgeInsets.only(left: 8, bottom: 2),
      child: Text.rich(
        TextSpan(
          children: [
            TextSpan(
              text: name,
              style: TextStyle(
                color: basic.text,
                fontSize: 12,
                fontFamily: basic.monoFontFamily,
              ),
            ),
            TextSpan(
              text: ': $fields',
              style: TextStyle(color: basic.textMuted, fontSize: 11),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCustomTags(MdBasicTheme basic) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: widget.schema.customTags.entries.map((entry) {
        String valueStr;
        if (entry.value is List) {
          valueStr = (entry.value as List).join(', ');
        } else if (entry.value is Map) {
          valueStr = (entry.value as Map).keys.join(', ');
        } else {
          valueStr = entry.value.toString();
        }
        return Padding(
          padding: const EdgeInsets.only(left: 8, bottom: 2),
          child: Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: entry.key,
                  style: TextStyle(
                    color: basic.text,
                    fontSize: 12,
                    fontFamily: basic.monoFontFamily,
                  ),
                ),
                TextSpan(
                  text: ': $valueStr',
                  style: TextStyle(color: basic.textMuted, fontSize: 11),
                ),
              ],
            ),
          ),
        );
      }).toList(),
    );
  }
}
