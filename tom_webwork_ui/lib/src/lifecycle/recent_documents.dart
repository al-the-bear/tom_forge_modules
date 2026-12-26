/// The documents opened most recently on this device (D4 §2.1): what the
/// Documents area's empty state lists to open again.
library;

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:tom_webwork_core/tom_webwork_core.dart' show WebworkDeviceKeys;

/// The recent documents, newest first, at most
/// [WebworkDeviceKeys.recentDocumentsLimit].
///
/// The session records every document it opens ([record]); a root with a
/// device file takes the list it holds ([adopt]) and writes each change back
/// ([persist]). Without one the list lasts the session.
class WebworkRecentDocuments extends ChangeNotifier {
  List<String> _locators = const [];

  /// Writes the list to the device file, answering whether it landed; null
  /// for a root that keeps none.
  Future<bool> Function(List<String> locators)? persist;

  /// The locators, newest first.
  List<String> get locators => _locators;

  /// Takes the list the device file holds, without writing it back.
  void adopt(List<String> locators) {
    final next = _capped(locators);
    if (listEquals(next, _locators)) return;
    _locators = next;
    notifyListeners();
  }

  /// [locator] was opened: it moves to the front.
  void record(String locator) =>
      _change(_capped([locator, ..._locators.where((l) => l != locator)]));

  /// [locator] is no longer offered (it could not be opened, or the user
  /// forgot its location).
  void forget(String locator) =>
      _change([..._locators.where((l) => l != locator)]);

  void _change(List<String> next) {
    if (listEquals(next, _locators)) return;
    _locators = List.unmodifiable(next);
    notifyListeners();
    final write = persist;
    if (write != null) unawaited(write(_locators));
  }

  static List<String> _capped(List<String> locators) =>
      List.unmodifiable(locators.take(WebworkDeviceKeys.recentDocumentsLimit));
}
