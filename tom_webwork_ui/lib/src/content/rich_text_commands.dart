import 'package:flutter/foundation.dart';
import 'package:tom_rich_text_editor/commands.dart';

export 'package:tom_rich_text_editor/commands.dart';

/// D6 §4: the seam a rich-text body registers on to receive the commands of
/// the single rich-text toolbar.
///
/// The shell icon bar's formatting group is the only formatting UI in the
/// product, and it binds to whichever multi-line rich-text body is being
/// edited. The shell may not name the package that implements one (S26), so
/// the body comes to the shell: it hands over a [TomRichTextCommandSink], and
/// the group sends it commands from the closed set of
/// `tom_rich_text_editor`'s `commands.dart` — D6 §2.2's blocks and §2.3's
/// inline attributes, as far as a command can produce them.

/// Which body the formatting group commands.
///
/// One, because there is one focused editor. A body registers when it is
/// given a selection and withdraws when it goes away.
///
/// **Blur does not withdraw it.** Using the toolbar means pointing at the
/// toolbar, and a body that withdrew on losing focus would disable every
/// control at the moment one was reached for. It is the rule block selection
/// follows, for the same reason.
class WebworkRichTextFocus extends ChangeNotifier {
  TomRichTextCommandSink? _sink;
  String? _locator;
  String? _sectionId;

  /// The registered body, or null.
  TomRichTextCommandSink? get sink => _sink;

  /// The registered body when it is the body of [sectionId] in [locator] —
  /// the active tab's — and null otherwise, so a body left registered by a
  /// tab that is no longer in front commands nothing.
  TomRichTextCommandSink? sinkFor(String locator, String sectionId) =>
      _locator == locator && _sectionId == sectionId ? _sink : null;

  void register(
    TomRichTextCommandSink sink, {
    required String locator,
    required String sectionId,
  }) {
    if (identical(_sink, sink)) return;
    _sink?.removeListener(notifyListeners);
    _sink = sink..addListener(notifyListeners);
    _locator = locator;
    _sectionId = sectionId;
    notifyListeners();
  }

  /// Withdraws [sink]. One that is not the registered body is ignored: a body
  /// going away after another has taken its place must not take that one
  /// with it.
  void withdraw(TomRichTextCommandSink sink) {
    if (!identical(_sink, sink)) return;
    sink.removeListener(notifyListeners);
    _sink = null;
    _locator = null;
    _sectionId = null;
    notifyListeners();
  }

  @override
  void dispose() {
    _sink?.removeListener(notifyListeners);
    _sink = null;
    super.dispose();
  }
}
