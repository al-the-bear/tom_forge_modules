// The harmonium (D4 §2.5): opening a section closes the unpinned others,
// pinning opens and keeps a section, the open sections share the space by
// their shares, the layout round-trips through JSON, and in the bottom
// panel a collapsed section is a narrow strip with its title written
// vertically.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tom_area_layout/tom_area_layout.dart';

void main() {
  group('layout', () {
    test('HARM-1: opening one closes the unpinned others', () {
      final layout = TomHarmoniumLayout.initial(['a', 'b', 'c']);
      expect(layout.open, {'a'});
      final b = layout.toggled('b');
      expect(b.open, {'b'});
      final pinned = b.pinToggled('c');
      expect(pinned.open, {'b', 'c'});
      expect(pinned.toggled('a').open, {'a', 'c'});
      expect(pinned.toggled('c').open, {'b'});
    });

    test('HARM-2: a share moves between two sections, each kept above a '
        'tenth of their sum', () {
      final layout = const TomHarmoniumLayout(open: {'a', 'b'});
      final moved = layout.shareMoved('a', 'b', 5);
      expect(moved.shareOf('a'), closeTo(1.8, 1e-9));
      expect(moved.shareOf('b'), closeTo(0.2, 1e-9));
      expect(moved.shareOf('a') + moved.shareOf('b'), closeTo(2, 1e-9));
    });

    test('HARM-3: the layout round-trips through JSON; anything else reads '
        'as nothing', () {
      final layout = const TomHarmoniumLayout(
        open: {'b', 'a'},
        pinned: {'a'},
        shares: {'a': 1.25, 'b': 0.75},
      );
      expect(TomHarmoniumLayout.fromJson(layout.toJson()), layout);
      expect(TomHarmoniumLayout.fromJson('nope'), isNull);
    });
  });

  testWidgets('HARM-4: in the bottom panel a collapsed section is a strip; '
      'tapping it opens it', (tester) async {
    var layout = TomHarmoniumLayout.initial(['log', 'chat']);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) => TomHarmonium(
              axis: Axis.horizontal,
              layout: layout,
              onChanged: (next) => setState(() => layout = next),
              sections: [
                TomHarmoniumSection(
                  id: 'log',
                  title: () => 'Log',
                  builder: (_) => const Text('log body'),
                ),
                TomHarmoniumSection(
                  id: 'chat',
                  title: () => 'Chat',
                  builder: (_) => const Text('chat body'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    expect(find.text('log body'), findsOneWidget);
    expect(
      tester.getSize(find.byKey(TomHarmonium.headerKey('chat'))).width,
      TomHarmonium.stripExtent,
    );
    expect(
      find.ancestor(of: find.text('Chat'), matching: find.byType(RotatedBox)),
      findsOneWidget,
    );
    await tester.tap(find.byKey(TomHarmonium.headerKey('chat')));
    await tester.pumpAndSettle();
    expect(find.text('chat body'), findsOneWidget);
    expect(find.text('log body'), findsNothing);
  });
}
