/// webwork 05a_woneb14 — the drop target over a tab (D2 §2.5).
library;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:super_drag_and_drop/super_drag_and_drop.dart';
import 'package:tom_webwork_file_drop/tom_webwork_file_drop.dart';

void main() {
  testWidgets('WONEBF14-D1: it wraps its child in a drop region that takes '
      'files', (tester) async {
    debugWebworkFileDropEnabled = true;
    addTearDown(() => debugWebworkFileDropEnabled = null);
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => webworkFileDrop(
            context,
            onFiles: (_) {},
            child: const Text('tab'),
          ),
        ),
      ),
    );
    final region = tester.widget<DropRegion>(find.byType(DropRegion));
    expect(region.formats, Formats.standardFormats);
    expect(find.text('tab'), findsOneWidget);
  });

  testWidgets('WONEBF14-D2: under flutter test, where no plugin is '
      'registered, the child comes back unwrapped', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => webworkFileDrop(
            context,
            onFiles: (_) {},
            child: const Text('tab'),
          ),
        ),
      ),
    );
    expect(find.byType(DropRegion), findsNothing);
    expect(find.text('tab'), findsOneWidget);
  });
}
