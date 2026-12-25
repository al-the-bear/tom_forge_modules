/// Reading what a keyed widget shows, whether the key sits on a plain Flutter
/// widget or on a Tom component that builds one.
library;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

/// The text the [Text] at or below [finder] shows.
String renderedText(WidgetTester tester, Finder finder) {
  final text = innerWidget<Text>(tester, finder);
  return text.data ?? text.textSpan!.toPlainText();
}

/// The first [T] at or below [finder].
T innerWidget<T extends Widget>(WidgetTester tester, Finder finder) =>
    tester.widget<T>(
      find
          .descendant(of: finder, matching: find.byType(T), matchRoot: true)
          .first,
    );
