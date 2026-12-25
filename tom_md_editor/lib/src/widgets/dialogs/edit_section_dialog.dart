import 'package:material_ui/material_ui.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart'
    show TomAuthState, TomTexts;

import '../../text/md_editor_texts.dart';

/// Information about a section type allowed at the current location.
typedef SectionTypeInfo = ({
  String typeName,
  String prefix,
  String? idPattern,
  String? idPatternErrorMessage,
});

/// Dialog for editing a section's headline, ID, tags, and comment metadata.
///
/// Displays headline and ID fields (with optional prefix autocomplete),
/// a tag editor with schema-allowed tags shown as filter chips,
/// plus one text field per metadata key.  Metadata keys come from:
///  - existing `commentMetadata` on the section (excluding 'tags')
///  - `requiredFields` declared by the schema for this section type
class EditSectionDialog extends StatefulWidget {
  const EditSectionDialog({
    super.key,
    required this.headlineController,
    required this.idController,
    required this.metaControllers,
    this.allowedSectionTypes = const [],
    this.hasSchema = false,
    this.schemaFields = const [],
    this.allowedTags = const [],
    this.initialTags = const [],
  });

  final TextEditingController headlineController;
  final TextEditingController idController;
  final Map<String, TextEditingController> metaControllers;

  /// Section types allowed at this location (context-sensitive).
  /// Each entry contains typeName, prefix, idPattern, and error message.
  final List<SectionTypeInfo> allowedSectionTypes;

  /// Whether schema mode is active. If false, only shows free-text ID field.
  final bool hasSchema;

  /// Schema-required metadata fields for this section type.
  final List<String> schemaFields;

  /// Tags allowed by the schema for this section type.
  /// If empty, any tags are allowed.
  final List<String> allowedTags;

  /// Initial tags from section's commentMetadata['tags'].
  final List<String> initialTags;

  @override
  State<EditSectionDialog> createState() => _EditSectionDialogState();
}

class _EditSectionDialogState extends State<EditSectionDialog> {
  final _newKeyController = TextEditingController();
  final _newTagController = TextEditingController();
  final _idSuffixController = TextEditingController();
  late List<String> _currentTags;
  String? _selectedPrefix;

  @override
  void initState() {
    super.initState();
    _currentTags = List<String>.from(widget.initialTags);
    _initializeIdParts();
  }

  void _initializeIdParts() {
    // Parse existing ID into prefix + suffix.
    final existingId = widget.idController.text;
    if (existingId.isEmpty || widget.allowedSectionTypes.isEmpty) {
      _selectedPrefix = null;
      _idSuffixController.text = existingId;
      return;
    }

    // Try to match a known prefix (case-insensitive).
    final lowerExistingId = existingId.toLowerCase();
    for (final typeInfo in widget.allowedSectionTypes) {
      final prefix = typeInfo.prefix;
      final lowerPrefix = prefix.toLowerCase();
      if (lowerExistingId == lowerPrefix) {
        // Use schema's prefix casing, not what user typed.
        _selectedPrefix = prefix;
        _idSuffixController.text = '';
        return;
      }
      // Check if ID starts with prefix followed by separator (-, ., _).
      if (lowerExistingId.startsWith(lowerPrefix)) {
        final rest = existingId.substring(prefix.length);
        if (rest.isEmpty ||
            rest.startsWith('-') ||
            rest.startsWith('.') ||
            rest.startsWith('_')) {
          // Use schema's prefix casing.
          _selectedPrefix = prefix;
          _idSuffixController.text = rest;
          return;
        }
      }
    }

    // No prefix match - use first available or null.
    _selectedPrefix = widget.allowedSectionTypes.isNotEmpty
        ? widget.allowedSectionTypes.first.prefix
        : null;
    _idSuffixController.text = existingId;
  }

  String get _completeId {
    if (_selectedPrefix == null || _selectedPrefix!.isEmpty) {
      return _idSuffixController.text;
    }
    return '$_selectedPrefix${_idSuffixController.text}';
  }

  void _updateIdController() {
    widget.idController.text = _completeId;
  }

  /// Get validation status for current ID.
  ({bool isValid, String? errorMessage}) _validateId(TomTexts texts) {
    if (widget.allowedSectionTypes.isEmpty) {
      return (isValid: true, errorMessage: null);
    }

    final id = _completeId;
    if (id.isEmpty) {
      return (isValid: true, errorMessage: null); // Empty ID is okay.
    }

    // Find the section type matching the selected prefix.
    final typeInfo = widget.allowedSectionTypes
        .where((t) => t.prefix == _selectedPrefix)
        .firstOrNull;

    if (typeInfo == null) {
      return (
        isValid: false,
        errorMessage: texts.text('sectionDetails.noMatchingTypeMessage.text'),
      );
    }

    final pattern = typeInfo.idPattern;
    if (pattern == null || pattern.isEmpty) {
      return (isValid: true, errorMessage: null); // No pattern = any ID okay.
    }

    try {
      final regex = RegExp(pattern);
      if (regex.hasMatch(id)) {
        return (isValid: true, errorMessage: null);
      }
      return (
        isValid: false,
        errorMessage:
            typeInfo.idPatternErrorMessage ??
            texts.text(
              'sectionDetails.patternMessage.text',
              params: {'pattern': pattern},
            ),
      );
    } catch (e) {
      return (
        isValid: false,
        errorMessage: texts.text(
          'sectionDetails.invalidRegexMessage.text',
          params: {'pattern': pattern},
        ),
      );
    }
  }

  @override
  void dispose() {
    _newKeyController.dispose();
    _newTagController.dispose();
    _idSuffixController.dispose();
    super.dispose();
  }

  void _addMetadataField() {
    final key = _newKeyController.text.trim();
    if (key.isEmpty || widget.metaControllers.containsKey(key)) return;
    if (key == 'tags') return; // Tags handled separately.
    setState(() {
      widget.metaControllers[key] = TextEditingController();
      _newKeyController.clear();
    });
  }

  void _addCustomTag() {
    final tag = _newTagController.text.trim();
    if (tag.isEmpty || _currentTags.contains(tag)) return;
    setState(() {
      _currentTags.add(tag);
      _newTagController.clear();
    });
  }

  /// Get semantic color for a tag based on its name.
  Color _tagColor(String tag, ColorScheme colorScheme) {
    final lower = tag.toLowerCase();
    if (lower == 'critical' || lower == 'error') return Colors.red;
    if (lower == 'high' || lower == 'warning') return Colors.orange;
    if (lower == 'medium' || lower == 'info') return Colors.blue;
    if (lower == 'low' || lower == 'minor') return Colors.green;
    return colorScheme.primary;
  }

  /// [child] as an element graded [grade]: with the not-permitted tooltip
  /// while it may not be used.
  Widget _gated(TomTexts texts, TomAuthState grade, Widget child) =>
      grade.isInteractive
      ? child
      : Tooltip(message: texts.notPermitted, child: child);

  @override
  Widget build(BuildContext context) {
    final texts = MdEditorTexts.of(context);
    final colorScheme = Theme.of(context).colorScheme;
    final mutedColor = colorScheme.onSurface.withValues(alpha: 0.5);

    final headlineGrade = texts.auth('sectionDetails.headlineField');
    final tagsGrade = texts.auth('sectionDetails.tagsField');
    final addTagGrade = texts.auth('sectionDetails.addTagField');
    final newTagGrade = texts.auth('sectionDetails.newTagField');
    final addTagButtonGrade = texts.auth('sectionDetails.addTagIconButton');
    final metadataGrade = texts.auth('sectionDetails.commentMetadataField');
    final newFieldGrade = texts.auth('sectionDetails.newFieldNameField');
    final addFieldGrade = texts.auth(
      'sectionDetails.addMetadataFieldIconButton',
    );
    final saveGrade = texts.auth('sectionDetails.saveButton');

    // Custom tags are tags not in allowedTags.
    final customTags = _currentTags
        .where((t) => !widget.allowedTags.contains(t))
        .toList();

    return AlertDialog(
      title: Text(texts.text('sectionDetails.editSectionDialog.title')),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // — Headline —
              if (headlineGrade.isVisible) ...[
                _gated(
                  texts,
                  headlineGrade,
                  TextField(
                    controller: widget.headlineController,
                    autofocus: true,
                    enabled: headlineGrade.isInteractive,
                    decoration: InputDecoration(
                      labelText: texts.text(
                        'sectionDetails.headlineField.label',
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
              ],

              // — ID —
              _buildIdEditor(texts, colorScheme, mutedColor),

              // — Tags —
              if (tagsGrade.isVisible) ...[
                const SizedBox(height: 16),
                Row(
                  children: [
                    Icon(Icons.label, size: 16, color: mutedColor),
                    const SizedBox(width: 6),
                    Text(
                      texts.text('sectionDetails.tagsField.label'),
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: colorScheme.onSurface.withValues(alpha: 0.7),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
              ],

              // Allowed tags as filter chips.
              if (tagsGrade.isVisible && widget.allowedTags.isNotEmpty) ...[
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: widget.allowedTags.map((tag) {
                    final isSelected = _currentTags.contains(tag);
                    final color = _tagColor(tag, colorScheme);
                    return _gated(
                      texts,
                      tagsGrade,
                      FilterChip(
                        label: Text(
                          tag,
                          style: TextStyle(
                            color: isSelected ? Colors.white : color,
                            fontWeight: FontWeight.w600,
                            fontSize: 12,
                          ),
                        ),
                        selected: isSelected,
                        selectedColor: color.withValues(alpha: 0.8),
                        backgroundColor: color.withValues(alpha: 0.1),
                        checkmarkColor: Colors.white,
                        side: BorderSide(color: color.withValues(alpha: 0.4)),
                        onSelected: tagsGrade.isInteractive
                            ? (selected) {
                                setState(() {
                                  if (selected) {
                                    _currentTags.add(tag);
                                  } else {
                                    _currentTags.remove(tag);
                                  }
                                });
                              }
                            : null,
                      ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 8),
              ],

              // Custom tags (deletable chips) - only shown when no allowed tags.
              if (tagsGrade.isVisible &&
                  widget.allowedTags.isEmpty &&
                  customTags.isNotEmpty) ...[
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: customTags.map((tag) {
                    final color = _tagColor(tag, colorScheme);
                    return _gated(
                      texts,
                      tagsGrade,
                      Chip(
                        label: Text(
                          tag,
                          style: TextStyle(
                            color: color,
                            fontWeight: FontWeight.w600,
                            fontSize: 12,
                          ),
                        ),
                        backgroundColor: color.withValues(alpha: 0.1),
                        side: BorderSide(color: color.withValues(alpha: 0.4)),
                        deleteIconColor: color,
                        onDeleted: tagsGrade.isInteractive
                            ? () {
                                setState(() => _currentTags.remove(tag));
                              }
                            : null,
                      ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 8),
              ],

              // Add tag: dropdown if allowedTags, free-text otherwise.
              if (widget.allowedTags.isNotEmpty && addTagGrade.isVisible) ...[
                // Dropdown for unselected allowed tags.
                Builder(
                  builder: (context) {
                    final unselected = widget.allowedTags
                        .where((t) => !_currentTags.contains(t))
                        .toList();
                    if (unselected.isEmpty) {
                      return Text(
                        texts.text(
                          'sectionDetails.allTagsSelectedMessage.text',
                        ),
                        style: TextStyle(
                          fontSize: 11,
                          fontStyle: FontStyle.italic,
                          color: mutedColor,
                        ),
                      );
                    }
                    return _gated(
                      texts,
                      addTagGrade,
                      DropdownButtonFormField<String>(
                        decoration: InputDecoration(
                          labelText: texts.text(
                            'sectionDetails.addTagField.label',
                          ),
                          isDense: true,
                        ),
                        hint: Text(
                          texts.text('sectionDetails.addTagField.hint'),
                        ),
                        items: unselected.map((tag) {
                          final color = _tagColor(tag, colorScheme);
                          return DropdownMenuItem(
                            value: tag,
                            child: Text(
                              tag,
                              style: TextStyle(
                                color: color,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          );
                        }).toList(),
                        onChanged: addTagGrade.isInteractive
                            ? (tag) {
                                if (tag != null &&
                                    !_currentTags.contains(tag)) {
                                  setState(() => _currentTags.add(tag));
                                }
                              }
                            : null,
                      ),
                    );
                  },
                ),
              ] else if (widget.allowedTags.isEmpty) ...[
                // Free-text field when no allowed tags defined.
                Row(
                  children: [
                    if (newTagGrade.isVisible)
                      Expanded(
                        child: _gated(
                          texts,
                          newTagGrade,
                          TextField(
                            controller: _newTagController,
                            enabled: newTagGrade.isInteractive,
                            decoration: InputDecoration(
                              hintText: texts.text(
                                'sectionDetails.newTagField.hint',
                              ),
                              isDense: true,
                            ),
                            onSubmitted: (_) => _addCustomTag(),
                          ),
                        ),
                      ),
                    const SizedBox(width: 8),
                    if (addTagButtonGrade.isVisible)
                      IconButton(
                        icon: const Icon(Icons.add, size: 18),
                        tooltip: addTagButtonGrade.isInteractive
                            ? texts.text(
                                'sectionDetails.addTagIconButton.tooltip',
                              )
                            : texts.notPermitted,
                        onPressed: addTagButtonGrade.isInteractive
                            ? _addCustomTag
                            : null,
                      ),
                  ],
                ),
              ],

              // — Comment Metadata —
              if (metadataGrade.isVisible &&
                  widget.metaControllers.isNotEmpty) ...[
                const SizedBox(height: 16),
                Text(
                  texts.text('sectionDetails.commentMetadataField.label'),
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: colorScheme.onSurface.withValues(alpha: 0.7),
                  ),
                ),
                const SizedBox(height: 8),
                for (final entry in widget.metaControllers.entries)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: _gated(
                      texts,
                      metadataGrade,
                      TextField(
                        controller: entry.value,
                        enabled: metadataGrade.isInteractive,
                        decoration: InputDecoration(
                          labelText: entry.key,
                          isDense: true,
                          suffixIcon: widget.schemaFields.contains(entry.key)
                              ? Tooltip(
                                  message: texts.text(
                                    'sectionDetails.requiredBySchemaTooltip.tooltip',
                                  ),
                                  child: Icon(
                                    Icons.star,
                                    size: 14,
                                    color: colorScheme.primary.withValues(
                                      alpha: 0.6,
                                    ),
                                  ),
                                )
                              : null,
                        ),
                      ),
                    ),
                  ),
              ],

              // — Add new metadata field —
              const SizedBox(height: 8),
              Row(
                children: [
                  if (newFieldGrade.isVisible)
                    Expanded(
                      child: _gated(
                        texts,
                        newFieldGrade,
                        TextField(
                          controller: _newKeyController,
                          enabled: newFieldGrade.isInteractive,
                          decoration: InputDecoration(
                            labelText: texts.text(
                              'sectionDetails.newFieldNameField.label',
                            ),
                            isDense: true,
                            hintText: texts.text(
                              'sectionDetails.newFieldNameField.hint',
                            ),
                          ),
                          onSubmitted: (_) => _addMetadataField(),
                        ),
                      ),
                    ),
                  const SizedBox(width: 8),
                  if (addFieldGrade.isVisible)
                    IconButton(
                      icon: const Icon(Icons.add_circle_outline, size: 20),
                      tooltip: addFieldGrade.isInteractive
                          ? texts.text(
                              'sectionDetails.addMetadataFieldIconButton.tooltip',
                            )
                          : texts.notPermitted,
                      onPressed: addFieldGrade.isInteractive
                          ? _addMetadataField
                          : null,
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(texts.text('common.cancelButton.label')),
        ),
        if (saveGrade.isVisible)
          _gated(
            texts,
            saveGrade,
            TextButton(
              onPressed: saveGrade.isInteractive
                  ? () => Navigator.pop(context, _currentTags)
                  : null,
              child: Text(texts.text('common.saveButton.label')),
            ),
          ),
      ],
    );
  }

  /// Build the ID editor with split prefix + suffix when in schema mode.
  Widget _buildIdEditor(
    TomTexts texts,
    ColorScheme colorScheme,
    Color mutedColor,
  ) {
    // No schema mode, or schema mode with no allowed types: a free-text field.
    if (!widget.hasSchema || widget.allowedSectionTypes.isEmpty) {
      final idGrade = texts.auth('sectionDetails.idField');
      if (!idGrade.isVisible) return const SizedBox.shrink();
      return _gated(
        texts,
        idGrade,
        TextField(
          controller: widget.idController,
          enabled: idGrade.isInteractive,
          decoration: InputDecoration(
            labelText: texts.text('sectionDetails.idField.label'),
            hintText: texts.text('sectionDetails.idField.hint'),
          ),
        ),
      );
    }

    // Schema mode with allowed types - split prefix dropdown + suffix.
    final prefixGrade = texts.auth('sectionDetails.typePrefixField');
    final suffixGrade = texts.auth('sectionDetails.idSuffixField');
    final validation = _validateId(texts);
    final completeId = _completeId;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Prefix dropdown - use Flexible to prevent overflow.
            if (prefixGrade.isVisible)
              Flexible(
                flex: 2,
                child: _gated(
                  texts,
                  prefixGrade,
                  DropdownButtonFormField<String>(
                    decoration: InputDecoration(
                      labelText: texts.text(
                        'sectionDetails.typePrefixField.label',
                      ),
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                    ),
                    isExpanded: true,
                    initialValue: _selectedPrefix,
                    items: widget.allowedSectionTypes.map((typeInfo) {
                      return DropdownMenuItem(
                        value: typeInfo.prefix,
                        child: Text(
                          typeInfo.prefix,
                          style: TextStyle(
                            fontFamily: 'monospace',
                            fontWeight: FontWeight.w600,
                            color: colorScheme.primary,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      );
                    }).toList(),
                    onChanged: prefixGrade.isInteractive
                        ? (value) {
                            setState(() {
                              _selectedPrefix = value;
                              _updateIdController();
                            });
                          }
                        : null,
                  ),
                ),
              ),
            const SizedBox(width: 8),
            // Suffix text field.
            if (suffixGrade.isVisible)
              Flexible(
                flex: 3,
                child: _gated(
                  texts,
                  suffixGrade,
                  TextField(
                    controller: _idSuffixController,
                    enabled: suffixGrade.isInteractive,
                    decoration: InputDecoration(
                      labelText: texts.text(
                        'sectionDetails.idSuffixField.label',
                      ),
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      hintText: texts.text('sectionDetails.idSuffixField.hint'),
                    ),
                    onChanged: (_) {
                      setState(() {
                        _updateIdController();
                      });
                    },
                  ),
                ),
              ),
            const SizedBox(width: 8),
            // Validation indicator.
            Padding(
              padding: const EdgeInsets.only(top: 14),
              child: validation.isValid
                  ? Icon(Icons.check_circle, size: 20, color: Colors.green[600])
                  : Tooltip(
                      message:
                          validation.errorMessage ??
                          texts.text(
                            'sectionDetails.invalidIdFormatTooltip.tooltip',
                          ),
                      child: Icon(
                        Icons.error,
                        size: 20,
                        color: Colors.red[600],
                      ),
                    ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        // Complete ID preview.
        if (completeId.isNotEmpty)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: validation.isValid
                  ? Colors.green.withValues(alpha: 0.1)
                  : Colors.red.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(4),
              border: Border.all(
                color: validation.isValid
                    ? Colors.green.withValues(alpha: 0.3)
                    : Colors.red.withValues(alpha: 0.3),
              ),
            ),
            child: Row(
              children: [
                Text(
                  texts.text('sectionDetails.completeIdText.label'),
                  style: TextStyle(fontSize: 11, color: mutedColor),
                ),
                Expanded(
                  child: Text(
                    completeId,
                    style: TextStyle(
                      fontSize: 12,
                      fontFamily: 'monospace',
                      fontWeight: FontWeight.w600,
                      color: validation.isValid
                          ? Colors.green[700]
                          : Colors.red[700],
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
