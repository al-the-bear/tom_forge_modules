import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import 'package:tom_editors_shared/tom_editors_shared.dart'
    show ForgeEditorOwnsUndo, forgeCaretAtChange;

import '../../schema/yaml_schema.dart';
import '../../yaml_editor_theme.dart';

/// Inline editor for number (double/float) scalar values.
///
/// Like [IntegerEditor] but accepts decimals. Uses a numeric text field
/// with input filtering that allows a single decimal point.
///
/// ```dart
/// NumberEditor(
///   value: 3.14,
///   schemaNode: SchemaNode(type: SchemaType.number, minimum: 0),
///   onChanged: (v) => controller.setValue(path, v),
///   theme: YamlEditorTheme.dark(),
/// )
/// ```
class NumberEditor extends StatefulWidget {
  /// Current numeric value.
  final Object? value;

  /// Schema node for this field.
  final SchemaNode? schemaNode;

  /// Callback when the value changes.
  final ValueChanged<Object?>? onChanged;

  /// Whether the editor is read-only.
  final bool readOnly;

  /// Theme for styling.
  final YamlEditorTheme theme;

  /// Whether to show ± stepper buttons.
  final bool showStepper;

  /// Step increment for stepper buttons.
  final double stepIncrement;

  const NumberEditor({
    super.key,
    this.value,
    this.schemaNode,
    this.onChanged,
    this.readOnly = false,
    this.theme = const YamlEditorTheme(),
    this.showStepper = true,
    this.stepIncrement = 0.1,
  });

  @override
  State<NumberEditor> createState() => _NumberEditorState();
}

class _NumberEditorState extends State<NumberEditor> {
  late TextEditingController _textController;
  final FocusNode _focusNode = FocusNode();
  bool _isInRange = true;

  num? get _currentNum => num.tryParse(_textController.text);

  @override
  void initState() {
    super.initState();
    _textController = TextEditingController(text: _formatValue(widget.value));
    _validateRange(_currentNum);
    _focusNode.addListener(_onFocusChanged);
  }

  @override
  void didUpdateWidget(NumberEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.value != widget.value) {
      var formatted = _formatValue(widget.value);
      if (_textController.text != formatted) {
        // The value changed outside the field (an undo or redo): show it
        // with the caret at the change.
        _textController.value = TextEditingValue(
          text: formatted,
          selection: forgeCaretAtChange(_textController.text, formatted),
        );
      }
      _validateRange(_currentNum);
    }
  }

  @override
  void dispose() {
    _focusNode.removeListener(_onFocusChanged);
    _focusNode.dispose();
    _textController.dispose();
    super.dispose();
  }

  String _formatValue(Object? value) {
    if (value == null) return '';
    if (value is num) return value.toString();
    return value.toString();
  }

  void _validateRange(num? value) {
    if (value == null) {
      _isInRange = true;
      return;
    }
    var min = widget.schemaNode?.minimum;
    var max = widget.schemaNode?.maximum;
    _isInRange = true;
    if (min != null && value < min) _isInRange = false;
    if (max != null && value > max) _isInRange = false;
  }

  /// Writes each number the field holds while typing — never the empty or
  /// half-typed text between two numbers (`''`, `-`, `1.`), which would put
  /// an intermediate null into the document. Leaving the field settles it.
  void _onChanged(String text) {
    var parsed = num.tryParse(text);
    _validateRange(parsed);
    setState(() {});
    if (parsed != null && parsed != widget.value) {
      widget.onChanged?.call(parsed);
    }
  }

  /// Focus left the field: an emptied field is the value removed; text that
  /// is no number shows the value again.
  void _onFocusChanged() {
    if (_focusNode.hasFocus || widget.readOnly) return;
    final text = _textController.text;
    if (text.isEmpty) {
      if (widget.value != null) widget.onChanged?.call(null);
    } else if (num.tryParse(text) == null) {
      _textController.text = _formatValue(widget.value);
      _validateRange(_currentNum);
      setState(() {});
    }
  }

  void _step(double delta) {
    var current = (_currentNum ?? 0).toDouble();
    var next = current + delta;
    var min = widget.schemaNode?.minimum;
    var max = widget.schemaNode?.maximum;
    if (min != null && next < min) next = min.toDouble();
    if (max != null && next > max) next = max.toDouble();
    // Round to avoid floating point noise
    next = double.parse(next.toStringAsFixed(10));
    _textController.text = next.toString();
    _validateRange(next);
    setState(() {});
    widget.onChanged?.call(next);
  }

  @override
  Widget build(BuildContext context) {
    var colors = widget.theme.colors;
    var fonts = widget.theme.fonts;
    var borderColor = _isInRange ? colors.surface : colors.errorColor;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Flexible(
          // The edits go into the document's history; the field keeps none.
          child: ForgeEditorOwnsUndo(
            child: TextField(
              controller: _textController,
              focusNode: _focusNode,
              onChanged: widget.readOnly ? null : _onChanged,
              readOnly: widget.readOnly,
              keyboardType: const TextInputType.numberWithOptions(
                signed: true,
                decimal: true,
              ),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'^-?\d*\.?\d*$')),
              ],
              style: TextStyle(
                fontFamily: fonts.valueFontFamily,
                fontSize: fonts.valueFontSize,
                fontWeight: fonts.valueFontWeight,
                color: colors.numberColor,
                height: fonts.lineHeight,
              ),
              decoration: InputDecoration(
                isDense: true,
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                hintText: _hintText,
                hintStyle: TextStyle(
                  fontFamily: fonts.valueFontFamily,
                  fontSize: fonts.valueFontSize,
                  color: colors.hintColor,
                ),
                filled: true,
                fillColor: colors.surface,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(4),
                  borderSide: BorderSide(color: borderColor, width: 1),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(4),
                  borderSide: BorderSide(color: borderColor, width: 1),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(4),
                  borderSide: BorderSide(
                    color: _isInRange ? colors.keyColor : colors.errorColor,
                    width: 1.5,
                  ),
                ),
              ),
            ),
          ),
        ),
        if (widget.showStepper && !widget.readOnly) ...[
          const SizedBox(width: 4),
          _StepperButton(
            icon: Icons.remove,
            onPressed: () => _step(-widget.stepIncrement),
            color: colors.numberColor,
            hoverColor: colors.hoverColor,
          ),
          const SizedBox(width: 2),
          _StepperButton(
            icon: Icons.add,
            onPressed: () => _step(widget.stepIncrement),
            color: colors.numberColor,
            hoverColor: colors.hoverColor,
          ),
        ],
      ],
    );
  }

  String? get _hintText {
    var parts = <String>[];
    var min = widget.schemaNode?.minimum;
    var max = widget.schemaNode?.maximum;
    if (min != null) parts.add('min: $min');
    if (max != null) parts.add('max: $max');
    if (parts.isNotEmpty) return parts.join(', ');
    return widget.schemaNode?.description;
  }
}

class _StepperButton extends StatefulWidget {
  final IconData icon;
  final VoidCallback onPressed;
  final Color color;
  final Color hoverColor;

  const _StepperButton({
    required this.icon,
    required this.onPressed,
    required this.color,
    required this.hoverColor,
  });

  @override
  State<_StepperButton> createState() => _StepperButtonState();
}

class _StepperButtonState extends State<_StepperButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: widget.onPressed,
        child: Container(
          width: 24,
          height: 24,
          decoration: BoxDecoration(
            color: _hovered ? widget.hoverColor : Colors.transparent,
            borderRadius: BorderRadius.circular(4),
          ),
          child: Icon(widget.icon, size: 14, color: widget.color),
        ),
      ),
    );
  }
}
