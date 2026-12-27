// An output channel's bound: the newest lines up to a line count or a byte
// count, whichever is reached first; what is held says from when and whether
// older text was dropped.

import 'package:test/test.dart';
import 'package:tom_forge_core/tom_forge_core.dart';

void main() {
  final t0 = DateTime(2026, 12, 27, 10);
  List<(DateTime, String)> lines(int n, {String text = 'line'}) => [
    for (var i = 0; i < n; i++) (t0.add(Duration(seconds: i)), '$text $i'),
  ];

  group('forgeBoundedOutput', () {
    test('within the bound: everything, from the first line, not trimmed', () {
      final text = forgeBoundedOutput(
        lines(3),
        const ForgeOutputBound(lines: 10, bytes: 1000),
      );
      expect(text.lines, ['line 0', 'line 1', 'line 2']);
      expect(text.holdsFrom, t0);
      expect(text.trimmed, isFalse);
      expect(text.joined, 'line 0\nline 1\nline 2\n');
    });

    test('the line count is reached first: the newest lines', () {
      final text = forgeBoundedOutput(
        lines(5),
        const ForgeOutputBound(lines: 2, bytes: 1000),
      );
      expect(text.lines, ['line 3', 'line 4']);
      expect(text.holdsFrom, t0.add(const Duration(seconds: 3)));
      expect(text.trimmed, isTrue);
    });

    test('the byte count is reached first (UTF-8, a newline each)', () {
      // 'line N' is 6 bytes, 7 with its newline: 20 bytes hold two lines.
      final text = forgeBoundedOutput(
        lines(5),
        const ForgeOutputBound(lines: 100, bytes: 20),
      );
      expect(text.lines, ['line 3', 'line 4']);
      expect(text.trimmed, isTrue);
      // A non-ASCII character counts by its UTF-8 bytes.
      final wide = forgeBoundedOutput([
        (t0, 'ä'),
        (t0, 'ää'),
      ], const ForgeOutputBound(lines: 100, bytes: 5));
      expect(wide.lines, ['ää']);
    });

    test('nothing held: no from, not trimmed', () {
      final text = forgeBoundedOutput(const [], const ForgeOutputBound());
      expect(text.lines, isEmpty);
      expect(text.holdsFrom, isNull);
      expect(text.trimmed, isFalse);
    });
  });

  group('DefaultOutputChannel', () {
    test('keeps its bound by lines and by bytes, says from when, and a '
        'clear starts afresh', () {
      final channel = DefaultOutputChannel('demo', maxLines: 3, maxBytes: 200);
      addTearDown(channel.dispose);
      expect(channel.holdsFrom, isNull);
      expect(channel.trimmed, isFalse);
      for (var i = 0; i < 5; i++) {
        channel.appendLine('entry $i');
      }
      expect(channel.lines.map((l) => l.text), [
        'entry 2',
        'entry 3',
        'entry 4',
      ]);
      expect(channel.trimmed, isTrue);
      expect(channel.holdsFrom, channel.lines.first.timestamp);

      final bytes = DefaultOutputChannel('bytes', maxBytes: 24);
      addTearDown(bytes.dispose);
      for (var i = 0; i < 5; i++) {
        bytes.appendLine('entry $i'); // 7 bytes + 1
      }
      expect(bytes.lines.map((l) => l.text), ['entry 2', 'entry 3', 'entry 4']);
      expect(bytes.trimmed, isTrue);

      channel.clear();
      expect(channel.lines, isEmpty);
      expect(channel.trimmed, isFalse);
      expect(channel.holdsFrom, isNull);
    });

    test('its text is the [HH:MM:SS] [TYPE] form, bounded', () {
      final channel = DefaultOutputChannel('demo', maxLines: 2);
      addTearDown(channel.dispose);
      channel.appendLine('one');
      channel.appendLine('two', type: OutputMessageType.warn);
      channel.appendLine('three', type: OutputMessageType.error);
      final text = channel.text;
      expect(text.lines, hasLength(2));
      expect(
        text.lines.first,
        matches(RegExp(r'^\[\d\d:\d\d:\d\d\] \[WARN\] two$')),
      );
      expect(text.lines.last, endsWith('[ERROR] three'));
      expect(text.trimmed, isTrue);
      expect(text.holdsFrom, channel.lines.first.timestamp);
    });
  });
}
