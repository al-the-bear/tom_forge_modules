import 'package:flutter/widgets.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart'
    show TomFunctionObserver, TomObservable, TomObservableObservation;
import 'package:tom_flutter_ui_forms/tom_flutter_ui_forms.dart' show TomField;

import '../configuration_ui_trail.dart';
import '../forge_setting_editor_registry.dart';
import 'setting_advice.dart';

/// An editor drawn by one of `tom_flutter_ui_forms`'s form fields (a
/// `TomFormFieldFamily` field, no `TomForm` around it): [create] makes the
/// field with the value in effect; what the user makes in it goes to the
/// request's `onChanged`, and a value changed from outside (a reset, another
/// window) is put into the field.
class ForgeSettingTomField<T extends Object> extends StatefulWidget {
  const ForgeSettingTomField({
    super.key,
    required this.request,
    required this.create,
  });

  /// What is edited.
  final ForgeSettingEditorRequest request;

  /// Makes the field under [tomId] holding [initial].
  final TomField<T> Function(String tomId, T initial) create;

  @override
  State<ForgeSettingTomField<T>> createState() =>
      _ForgeSettingTomFieldState<T>();
}

class _ForgeSettingTomFieldState<T extends Object>
    extends State<ForgeSettingTomField<T>> {
  late final TomField<T> _field;
  late final TomFunctionObserver<TomObservable> _observer;
  bool _syncing = false;

  /// What the field holds, for the advisor (the value in effect until the
  /// user types).
  Object? _draft;

  @override
  void initState() {
    super.initState();
    _draft = widget.request.value;
    _field = widget.create(widget.request.fieldId, widget.request.value as T);
    _observer = _field >> (_) => _onFieldChanged();
  }

  void _onFieldChanged() {
    if (_syncing) return;
    final value = _field.get();
    configurationUiTrail(
      'edit ${widget.request.setting.storage.location} = $value',
    );
    if (ForgeSettingAdvice.wanted(widget.request) && mounted) {
      setState(() => _draft = value);
    }
    widget.request.onChanged(value);
  }

  @override
  void didUpdateWidget(covariant ForgeSettingTomField<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    final setting = widget.request.setting;
    final value = widget.request.value;
    if (setting.sameValue(oldWidget.request.value, value)) return;
    _draft = value;
    if (setting.sameValue(_field.get(), value)) return;
    _syncing = true;
    try {
      _field.set(value as T);
    } finally {
      _syncing = false;
    }
  }

  @override
  void dispose() {
    _field.removeObserver(_observer);
    _field.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final enabled = widget.request.enabled;
    final field = Semantics(
      label: widget.request.label,
      enabled: enabled,
      child: IgnorePointer(
        ignoring: !enabled,
        child: Opacity(opacity: enabled ? 1 : 0.5, child: _field.widget),
      ),
    );
    if (!ForgeSettingAdvice.wanted(widget.request)) return field;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        field,
        ForgeSettingAdvice(request: widget.request, draft: _draft),
      ],
    );
  }
}
