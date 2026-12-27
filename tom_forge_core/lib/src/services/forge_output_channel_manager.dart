import 'dart:convert';

/// Output channel management for module logging.
abstract class ForgeOutputChannelManager {
  ForgeOutputChannel create(String name);
  ForgeOutputChannel? get(String name);
  List<ForgeOutputChannel> get channels;
}

/// A named output channel for appending text.
abstract class ForgeOutputChannel {
  String get name;
  void append(String text, {OutputMessageType type});
  void appendLine(String line, {OutputMessageType type});
  void clear();
  void show({bool preserveFocus = true});
  void hide();
  void dispose();
}

/// Message severity for output channel lines.
enum OutputMessageType {
  info('INFO'),
  warn('WARN'),
  error('ERROR'),
  debug('DEBUG');

  final String label;
  const OutputMessageType(this.label);
}

/// How much text an output channel keeps: the newest lines up to [lines] or
/// [bytes] (UTF-8, a newline each), whichever is reached first; older text
/// is dropped. A null [bytes] bounds by lines only.
class ForgeOutputBound {
  const ForgeOutputBound({this.lines = 1000, this.bytes});

  /// The most lines kept.
  final int lines;

  /// The most bytes kept, or null for no byte bound.
  final int? bytes;
}

/// What an output channel holds now, within its bound: the [lines] as shown,
/// from when ([holdsFrom]) and whether older text was dropped ([trimmed]).
class ForgeOutputText {
  const ForgeOutputText(this.lines, {this.holdsFrom, this.trimmed = false});

  /// Nothing held.
  static const empty = ForgeOutputText([]);

  /// The lines, oldest first, as the channel shows them.
  final List<String> lines;

  /// When the oldest kept text was written; null when nothing is held.
  final DateTime? holdsFrom;

  /// Whether the bound dropped older text.
  final bool trimmed;

  /// The lines as one text, each ended by a newline (what Copy copies).
  String get joined => lines.isEmpty ? '' : '${lines.join('\n')}\n';
}

/// [lines] (each with the time it was written) kept within [bound]: the
/// newest ones up to its line count or its byte count, whichever is reached
/// first, with from when they are held and whether older ones were dropped.
/// One implementation for every channel owner (`DefaultOutputChannel`, an
/// application's own channels).
ForgeOutputText forgeBoundedOutput(
  List<(DateTime, String)> lines,
  ForgeOutputBound bound,
) {
  final kept = <(DateTime, String)>[];
  var bytes = 0;
  final maxBytes = bound.bytes;
  for (final line in lines.reversed) {
    if (kept.length >= bound.lines) break;
    final size = forgeOutputLineBytes(line.$2);
    if (maxBytes != null && bytes + size > maxBytes) break;
    kept.add(line);
    bytes += size;
  }
  final shown = kept.reversed.toList();
  return ForgeOutputText(
    [for (final line in shown) line.$2],
    holdsFrom: shown.firstOrNull?.$1,
    trimmed: shown.length < lines.length,
  );
}

/// The bytes [line] takes in a bound: its UTF-8 length and a newline.
int forgeOutputLineBytes(String line) => utf8.encode(line).length + 1;
