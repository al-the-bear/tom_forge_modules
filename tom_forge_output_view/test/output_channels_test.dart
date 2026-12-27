// The Output view's channels: a bounded default channel saying from when it
// holds text, and a channel whose owner formats, filters and keeps its text
// (read-only, its own tool-bar controls), each copied whole by Copy.

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tom_forge_kit/tom_forge_kit.dart';
import 'package:tom_forge_output_view/tom_forge_output_view.dart';
import 'package:tom_resource_testing/tom_resource_testing.dart';

/// A channel manager listing the channels it is given, as an application
/// with channels of its own hands the view.
class _Channels implements ForgeOutputChannelManager {
  _Channels(this.channels);

  @override
  final List<ForgeOutputChannel> channels;

  @override
  ForgeOutputChannel create(String name) => throw UnsupportedError(name);

  @override
  ForgeOutputChannel? get(String name) {
    for (final channel in channels) {
      if (channel.name == name) return channel;
    }
    return null;
  }
}

/// An owner's diagnostics channel: events with a level, an operation and
/// fields, shown as the owner formats them, filtered by level, bounded,
/// read-only, with a filter chip and an Open log file button.
class _Diagnostics extends ChangeNotifier
    implements ForgeOutputChannel, ForgeOutputPresentation {
  _Diagnostics(this.events);

  final List<(DateTime, String, String)> events;
  static const bound = ForgeOutputBound(lines: 3);
  bool errorsOnly = false;
  int logFileOpened = 0;

  @override
  String get name => 'Diagnostics';

  @override
  ForgeOutputText get outputText => forgeBoundedOutput([
    for (final (at, level, operation) in events)
      if (!errorsOnly || level == 'ERROR')
        (at, '${level.padRight(5)} $operation took=12ms'),
  ], bound);

  @override
  bool get readOnly => true;

  @override
  Listenable get changes => this;

  @override
  List<Widget> buildToolbar(BuildContext context) => [
    FilterChip(
      key: const ValueKey('demo.errorsOnly'),
      label: const Text('Errors only'),
      selected: errorsOnly,
      visualDensity: VisualDensity.compact,
      onSelected: (on) {
        errorsOnly = on;
        notifyListeners();
      },
    ),
    const SizedBox(width: 8),
    TextButton(
      onPressed: () => logFileOpened++,
      child: const Text('Open log file'),
    ),
  ];

  void add(DateTime at, String level, String operation) {
    events.add((at, level, operation));
    notifyListeners();
  }

  @override
  void append(String text, {OutputMessageType type = OutputMessageType.info}) {}

  @override
  void appendLine(
    String line, {
    OutputMessageType type = OutputMessageType.info,
  }) {}

  @override
  void clear() => throw StateError('a read-only channel is never cleared');

  @override
  void show({bool preserveFocus = true}) {}

  @override
  void hide() {}
}

final _t0 = DateTime(2026, 12, 27, 9, 30);

_Diagnostics _diagnostics() => _Diagnostics([
  (_t0, 'INFO', 'sync.pull'),
  (_t0.add(const Duration(seconds: 5)), 'ERROR', 'sync.push'),
  (_t0.add(const Duration(seconds: 9)), 'INFO', 'ai.request'),
  (_t0.add(const Duration(seconds: 12)), 'WARN', 'sync.merge'),
]);

Future<void> _show(
  WidgetTester tester,
  ForgeOutputChannelManager manager,
) async {
  tester.view.physicalSize = const Size(720, 260);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  // Developed and tested in the scope of its package's name.
  final view = runInScopePath(
    'tom_forge_output_view',
    () => ForgeOutputView(channelManager: manager),
  );
  await tester.pumpWidget(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      home: Scaffold(body: Builder(builder: view.buildMain)),
    ),
  );
  await tester.pumpAndSettle();
}

String? _clipboard;

void main() {
  setUp(() {
    _clipboard = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method == 'Clipboard.setData') {
            _clipboard = (call.arguments as Map)['text'] as String?;
          }
          return null;
        });
  });
  tearDown(
    () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null),
  );

  testWidgets('a bounded default channel says from when it holds text, '
      'copies it whole and clears it', (tester) async {
    final channel = DefaultOutputChannel('Build', maxLines: 2);
    addTearDown(channel.dispose);
    channel.appendLine('one');
    await _show(tester, _Channels([channel]));
    expect(
      find.textContaining(RegExp(r'^Holds text from \d\d:\d\d:\d\d$')),
      findsOneWidget,
    );

    channel.appendLine('two');
    channel.appendLine('three');
    await tester.pumpAndSettle();
    expect(find.textContaining('older text was dropped'), findsOneWidget);
    expect(find.textContaining('[INFO] one'), findsNothing);
    expect(find.textContaining('[INFO] three'), findsOneWidget);

    await tester.tap(find.byTooltip('Copy the whole channel'));
    await tester.pumpAndSettle();
    expect(_clipboard, channel.text.joined);
    expect(_clipboard, contains('[INFO] two\n'));

    expect(find.byTooltip('Clear'), findsOneWidget);
    await tester.tap(find.byTooltip('Clear'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('forge.output.holdsFrom')), findsNothing);
    expect(find.textContaining('three'), findsNothing);
  });

  testWidgets('a channel its owner presents: its formatting, its bound, its '
      'filters and controls in the tool bar, read-only (no Clear), Copy of '
      'what it holds', (tester) async {
    final diagnostics = _diagnostics();
    addTearDown(diagnostics.dispose);
    await _show(tester, _Channels([diagnostics]));

    // Bounded to three lines: the first event dropped.
    expect(find.textContaining('sync.pull'), findsNothing);
    expect(find.textContaining('ERROR sync.push took=12ms'), findsOneWidget);
    expect(
      find.text('Holds text from 09:30:05; older text was dropped'),
      findsOneWidget,
    );
    expect(find.byTooltip('Clear'), findsNothing);
    expect(find.byTooltip('Copy the whole channel'), findsOneWidget);

    // Its filter, in the tool bar, narrows what is shown.
    await tester.tap(find.byKey(const ValueKey('demo.errorsOnly')));
    await tester.pumpAndSettle();
    expect(find.textContaining('ai.request'), findsNothing);
    expect(find.textContaining('sync.push'), findsOneWidget);
    expect(find.text('Holds text from 09:30:05'), findsOneWidget);

    await tester.tap(find.text('Open log file'));
    expect(diagnostics.logFileOpened, 1);

    // New text follows; Copy takes the whole channel as it is shown.
    diagnostics.add(_t0.add(const Duration(seconds: 20)), 'ERROR', 'ai.reply');
    await tester.pumpAndSettle();
    expect(find.textContaining('ai.reply'), findsOneWidget);
    await tester.tap(find.byTooltip('Copy the whole channel'));
    expect(_clipboard, 'ERROR sync.push took=12ms\nERROR ai.reply took=12ms\n');
  });

  testWidgets('Copy is offered for an empty channel but does nothing', (
    tester,
  ) async {
    final channel = DefaultOutputChannel('Empty');
    addTearDown(channel.dispose);
    await _show(tester, _Channels([channel]));
    await tester.tap(find.byTooltip('Copy the whole channel'));
    expect(_clipboard, isNull);
  });

  group('goldens', () {
    testWidgets('a presented channel: filters, from when, no Clear', (
      tester,
    ) async {
      final diagnostics = _diagnostics();
      addTearDown(diagnostics.dispose);
      await _show(tester, _Channels([diagnostics]));
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/output_presented_channel.png'),
      );
    });

    testWidgets('a presented channel filtered to errors', (tester) async {
      final diagnostics = _diagnostics()..errorsOnly = true;
      addTearDown(diagnostics.dispose);
      await _show(tester, _Channels([diagnostics]));
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/output_presented_errors_only.png'),
      );
    });
  });
}
