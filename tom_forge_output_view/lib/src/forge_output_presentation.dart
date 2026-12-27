import 'package:flutter/widgets.dart';
import 'package:tom_forge_kit/tom_forge_kit.dart'
    show ForgeOutputText, ForgeOutputChannel;

/// What an output channel tells the Output view about how to show it, for a
/// channel whose owner keeps and formats its own text (an application's
/// diagnostics, the runs of its scripts). A [ForgeOutputChannel] that also
/// implements this is shown by it; any other channel is shown as the kit's
/// `DefaultOutputChannel` holds it (`[HH:MM:SS] [TYPE] text`, its bound, a
/// *Clear* button).
abstract interface class ForgeOutputPresentation {
  /// What the channel shows now: its lines as its owner formats them, after
  /// its own filters, within its bound (`forgeBoundedOutput`), with from
  /// when it holds text and whether older text was dropped.
  ForgeOutputText get outputText;

  /// Whether the channel is the owner's record and the view offers no
  /// *Clear* for it. *Copy* is offered either way.
  bool get readOnly;

  /// Fires when [outputText] or [buildToolbar] may have changed: new text, a
  /// filter changed.
  Listenable get changes;

  /// The channel's own tool-bar controls, shown after the channel select:
  /// its filters (by level, by operation), an *Open log file* button. Empty
  /// for none. Built under the view, so they read their words and grades as
  /// the owner's widgets do.
  List<Widget> buildToolbar(BuildContext context);
}
