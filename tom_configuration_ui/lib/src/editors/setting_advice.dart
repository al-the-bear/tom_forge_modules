import 'package:material_ui/material_ui.dart';

import '../forge_setting_editor_registry.dart';
import 'hook_widgets.dart' show ForgeStatusView;

/// What the setting's advisor (`ForgeSetting.advisor`) says about [draft],
/// the value as the user is making it, shown under an editor's input while
/// the user types: a status line, or nothing when the setting names no
/// advisor or it has nothing to say. It never refuses the value: the tile's
/// error text does that.
class ForgeSettingAdvice extends StatelessWidget {
  const ForgeSettingAdvice({
    super.key,
    required this.request,
    required this.draft,
    this.draftKey,
  });

  /// The editor's request (its setting and the values service).
  final ForgeSettingEditorRequest request;

  /// The setting's value as the user is making it, of the setting's type.
  final Object? draft;

  /// The part being typed (a list's item, a map entry's key), or null.
  final String? draftKey;

  /// Whether [request]'s setting names an advisor (an editor adds the line
  /// only then).
  static bool wanted(ForgeSettingEditorRequest request) =>
      request.setting.advisor != null && request.values != null;

  @override
  Widget build(BuildContext context) {
    final values = request.values;
    if (values == null) return const SizedBox.shrink();
    final advice = values.adviceFor(request.setting, draft, key: draftKey);
    if (advice == null) return const SizedBox.shrink();
    return Padding(
      key: ValueKey('forge.configuration.advice.${request.setting.id}'),
      padding: const EdgeInsets.only(top: 4),
      child: ForgeStatusView(status: advice),
    );
  }
}
