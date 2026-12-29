/// Trims and scrubs a real calendar export into a provider fixture.
///
/// ```bash
/// buildkit -p WWCORE :tool scrub-ics -- --fold 73 --keep 34,35,36 EXPORT.ics OUT.ics
/// buildkit -p WWCORE :tool scrub-ics -- --survey EXPORT.ics
/// ```
///
/// A provider fixture is evidence of how a provider writes iCalendar, so the
/// bytes it keeps must be the provider's. This program therefore only
/// **drops** and **replaces**; it never re-serializes a line it keeps:
///
/// * `--keep` names top-level components by their index in the export (the
///   numbers `--survey` prints). The calendar header, the kept components and
///   every `VTIMEZONE` a kept component references are written, in the
///   export's order, with the export's line ending; everything else is
///   dropped.
/// * A property that carries what a person wrote or who they are is replaced:
///   SUMMARY, DESCRIPTION, LOCATION and COMMENT get neutral text (keeping one
///   `\,` and one `\n` escape, which are constructs under test); ATTENDEE and
///   ORGANIZER get `example.com` addresses and neutral names, consistently per
///   original address; URL-valued properties get an `example.com` URL;
///   X-WR-CALNAME and X-WR-CALDESC are always replaced. A replaced property is
///   re-folded at `--fold` octets (default 75), the only line whose folding
///   changes. UIDs are never touched.
///
/// `--survey` prints one line per VEVENT — index, line count, UID prefix,
/// start kind and the properties that matter for choosing — and never a
/// value, so choosing what to keep reads no one's calendar.
///
/// The program refuses to write a fixture that still holds an `@` outside a
/// UID or an `example.com` address, or any word given to `--forbid` (the
/// account owner's names, say), so an unscrubbed property cannot slip
/// through. Exit 0 when written (or surveyed), 1 when refused, 2 on a usage
/// error.
library;

import 'dart:convert';
import 'dart:io';

const _scrubText = {
  'SUMMARY': 'Scrubbed event {n}',
  'DESCRIPTION': r'Scrubbed description\, line one.\nLine two.',
  'LOCATION': r'Example room\, 1 Example Street',
  'COMMENT': 'Scrubbed comment.',
  'X-WR-CALDESC': 'Scrubbed calendar description',
};
const _urlProps = {
  'URL',
  'ATTACH',
  'CONFERENCE',
  'X-GOOGLE-CONFERENCE',
  'IMAGE',
};
const _personProps = {'ATTENDEE', 'ORGANIZER'};

/// One content line: its unfolded text and the physical lines it came from.
typedef _Logical = ({String text, List<String> lines});

({String newline, List<_Logical> logical}) _read(String path) {
  final data = utf8.decode(File(path).readAsBytesSync());
  final newline = data.contains('\r\n') ? '\r\n' : '\n';
  final physical = data.split(newline);
  if (physical.isNotEmpty && physical.last.isEmpty) physical.removeLast();
  final logical = <_Logical>[];
  for (final line in physical) {
    if ((line.startsWith(' ') || line.startsWith('\t')) && logical.isNotEmpty) {
      final last = logical.removeLast();
      logical.add((
        text: last.text + line.substring(1),
        lines: [...last.lines, line],
      ));
    } else {
      logical.add((text: line, lines: [line]));
    }
  }
  return (newline: newline, logical: logical);
}

({
  List<_Logical> header,
  List<List<_Logical>> components,
  List<_Logical> footer,
})
_split(List<_Logical> logical) {
  final header = <_Logical>[];
  final components = <List<_Logical>>[];
  final footer = <_Logical>[];
  List<_Logical>? current;
  var depth = 0;
  var seen = false;
  for (final item in logical) {
    final text = item.text;
    if (text == 'END:VCALENDAR') {
      footer.add(item);
      continue;
    }
    if (text.startsWith('BEGIN:') && text != 'BEGIN:VCALENDAR') {
      depth++;
      if (depth == 1) {
        current = [];
        seen = true;
      }
    }
    if (current != null) {
      current.add(item);
    } else if (!seen) {
      header.add(item);
    }
    if (text.startsWith('END:') && text != 'END:VCALENDAR') {
      depth--;
      if (depth == 0) {
        components.add(current!);
        current = null;
      }
    }
  }
  return (header: header, components: components, footer: footer);
}

String _nameOf(String text) => text.split(RegExp('[;:]')).first;

/// The parameters and the value: the value starts at the first ':' outside a
/// quoted parameter value.
(String, String) _valueOf(String text) {
  var quoted = false;
  for (var i = 0; i < text.length; i++) {
    final ch = text[i];
    if (ch == '"') {
      quoted = !quoted;
    } else if (ch == ':' && !quoted) {
      return (text.substring(0, i), text.substring(i + 1));
    }
  }
  return (text, '');
}

/// [text] folded at [width] octets, never inside a UTF-8 sequence.
List<String> _fold(String text, int width) {
  final out = <String>[];
  var raw = utf8.encode(text);
  var first = true;
  while (raw.isNotEmpty) {
    final limit = first ? width : width - 1;
    var cut = limit < raw.length ? limit : raw.length;
    while (cut < raw.length && (raw[cut] & 0xC0) == 0x80) {
      cut--;
    }
    final piece = utf8.decode(raw.sublist(0, cut));
    out.add(first ? piece : ' $piece');
    raw = raw.sublist(cut);
    first = false;
  }
  return out;
}

String _replaceParam(String params, String name, String replacement) =>
    params.replaceAll(RegExp('$name="[^"]*"|$name=[^;:]*'), replacement);

class _Scrubber {
  _Scrubber(this.width);

  final int width;
  final _people = <String, int>{};
  var _event = 0;

  int _person(String address) =>
      _people.putIfAbsent(address.toLowerCase(), () => _people.length + 1);

  List<String> line(_Logical item, {required bool inAlarm}) {
    final name = _nameOf(item.text);
    var (params, value) = _valueOf(item.text);
    String? replaced;
    if (name == 'SUMMARY' && !inAlarm) {
      _event++;
      replaced = '$params:${_scrubText[name]!.replaceAll('{n}', '$_event')}';
    } else if (_scrubText.containsKey(name) && name != 'SUMMARY') {
      replaced = '$params:${_scrubText[name]}';
    } else if (name == 'SUMMARY') {
      replaced = '$params:Reminder';
    } else if (name == 'X-WR-CALNAME') {
      replaced = '$params:Scrubbed calendar';
    } else if (_personProps.contains(name)) {
      final address = value.replaceFirst(
        RegExp('^mailto:', caseSensitive: false),
        '',
      );
      final k = _person(address);
      params = _replaceParam(params, 'CN', 'CN=Person $k');
      params = _replaceParam(params, 'EMAIL', 'EMAIL=person$k@example.com');
      params = _replaceParam(
        params,
        'SENT-BY',
        'SENT-BY="mailto:assistant@example.com"',
      );
      final scheme = value.toLowerCase().startsWith('mailto:') ? 'mailto:' : '';
      replaced = '$params:${scheme}person$k@example.com';
    } else if (_urlProps.contains(name)) {
      params = params.replaceAllMapped(
        RegExp(r'(FILENAME|LABEL|X-[A-Z-]*NAME)="[^"]*"'),
        (m) => '${m[1]}="scrubbed"',
      );
      replaced = '$params:https://example.com/scrubbed';
    }
    return replaced == null ? item.lines : _fold(replaced, width);
  }
}

void _survey(String path) {
  final components = _split(_read(path).logical).components;
  for (var i = 0; i < components.length; i++) {
    final texts = [for (final item in components[i]) item.text];
    if (texts.first != 'BEGIN:VEVENT') continue;
    final names = <String, int>{};
    for (final text in texts) {
      names.update(_nameOf(text), (n) => n + 1, ifAbsent: () => 1);
    }
    final start = texts.firstWhere((t) => t.startsWith('DTSTART'));
    final String kind;
    if (start.contains('VALUE=DATE')) {
      kind = 'allday';
    } else if (start.contains('TZID=')) {
      kind = 'tz=${RegExp('TZID=([^:;]*)').firstMatch(start)![1]}';
    } else {
      kind = start.endsWith('Z') ? 'utc' : 'float';
    }
    final features = [kind];
    for (final key in const [
      'RRULE',
      'RDATE',
      'EXDATE',
      'RECURRENCE-ID',
      'ATTENDEE',
      'ORGANIZER',
      'DESCRIPTION',
      'LOCATION',
      'ATTACH',
      'CONFERENCE',
      'URL',
      'X-GOOGLE-CONFERENCE',
      'X-APPLE-STRUCTURED-LOCATION',
    ]) {
      final count = names[key] ?? 0;
      if (count > 0) features.add('$key:$count');
    }
    final alarms = texts.where((t) => t == 'BEGIN:VALARM').length;
    if (alarms > 0) features.add('VALARM:$alarms');
    final uid = texts.firstWhere((t) => t.startsWith('UID')).substring(4);
    final prefix = uid.length > 12 ? uid.substring(0, 12) : uid;
    stdout.writeln('$i ${texts.length} $prefix ${features.join(' ')}');
  }
}

const _usage =
    'usage: scrub-ics [--survey] [--keep KEEP] [--fold FOLD] [--forbid FORBID] '
    'export [out]';

int _run(List<String> args) {
  var survey = false;
  var keepArg = '';
  var width = 75;
  var forbid = '';
  final positional = <String>[];
  for (var i = 0; i < args.length; i++) {
    final arg = args[i];
    String take(String name) {
      if (arg.startsWith('$name=')) return arg.substring(name.length + 1);
      if (i + 1 >= args.length) throw FormatException('$name needs a value');
      return args[++i];
    }

    if (arg == '--survey') {
      survey = true;
    } else if (arg == '--keep' || arg.startsWith('--keep=')) {
      keepArg = take('--keep');
    } else if (arg == '--fold' || arg.startsWith('--fold=')) {
      width = int.parse(take('--fold'));
    } else if (arg == '--forbid' || arg.startsWith('--forbid=')) {
      forbid = take('--forbid');
    } else if (arg.startsWith('-')) {
      throw FormatException('unrecognized argument: $arg');
    } else {
      positional.add(arg);
    }
  }
  if (positional.isEmpty || positional.length > 2) {
    throw const FormatException('give EXPORT, and OUT unless --survey');
  }
  final export = positional.first;
  if (survey) {
    _survey(export);
    return 0;
  }
  if (positional.length < 2 || keepArg.isEmpty) {
    throw const FormatException('give OUT and --keep, or --survey');
  }
  final out = positional[1];
  final keep = {for (final i in keepArg.split(',')) int.parse(i)};
  final read = _read(export);
  final parts = _split(read.logical);
  final kept = [
    for (var i = 0; i < parts.components.length; i++)
      if (keep.contains(i)) parts.components[i],
  ];
  final tzids = <String>{};
  for (final component in kept) {
    for (final item in component) {
      tzids.addAll(
        RegExp('TZID=([^:;]*)').allMatches(item.text).map((m) => m[1]!),
      );
    }
  }
  final scrubber = _Scrubber(width);
  final lines = <String>[];
  for (final item in parts.header) {
    lines.addAll(scrubber.line(item, inAlarm: false));
  }
  for (var i = 0; i < parts.components.length; i++) {
    final component = parts.components[i];
    if (component.first.text == 'BEGIN:VTIMEZONE') {
      final tzid = component
          .firstWhere((item) => item.text.startsWith('TZID:'))
          .text
          .substring(5);
      if (!tzids.contains(tzid)) continue;
    } else if (!keep.contains(i)) {
      continue;
    }
    var inAlarm = false;
    for (final item in component) {
      if (item.text == 'BEGIN:VALARM') inAlarm = true;
      lines.addAll(scrubber.line(item, inAlarm: inAlarm));
      if (item.text == 'END:VALARM') inAlarm = false;
    }
  }
  for (final item in parts.footer) {
    lines.addAll(item.lines);
  }
  final newline = read.newline;
  final text = lines.join(newline) + newline;
  final example = RegExp(r'^[^@]*(@example\.com[^@]*)+$');
  final leaks = [
    for (final line in text.replaceAll('$newline ', '').split(newline))
      if (line.contains('@') &&
          !line.startsWith('UID:') &&
          !example.hasMatch(line))
        line,
  ];
  final forbidden = [
    for (final word in forbid.split(','))
      if (word.isNotEmpty && text.toLowerCase().contains(word.toLowerCase()))
        word,
  ];
  if (forbidden.isNotEmpty) {
    stderr.writeln(
      'refusing: ${forbidden.length} forbidden word(s) still present',
    );
    return 1;
  }
  if (leaks.isNotEmpty) {
    stderr.writeln(
      'refusing: ${leaks.length} line(s) still carry an address, '
      'first property: ${_nameOf(leaks.first)}',
    );
    return 1;
  }
  File(out).writeAsBytesSync(utf8.encode(text));
  stdout.writeln(
    '${kept.length} component(s), ${tzids.length} TZID(s) -> $out',
  );
  return 0;
}

void main(List<String> args) {
  try {
    exitCode = _run(args);
  } on FormatException catch (e) {
    stderr
      ..writeln(_usage)
      ..writeln('scrub-ics: error: ${e.message}');
    exitCode = 2;
  }
}
