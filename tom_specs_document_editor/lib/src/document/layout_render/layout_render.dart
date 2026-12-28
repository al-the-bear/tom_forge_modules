/// Interprets a layout's d4rt-flutter source into a widget with
/// `FlutterD4rt` (tom_d4rt_flutter), one implementation on every platform the
/// editor builds for, the web included: it compiles with dart2js and runs in
/// a browser as natively.
library;

import 'package:flutter/widgets.dart';
import 'package:tom_d4rt_flutter/tom_d4rt_flutter.dart' show FlutterD4rt;

/// The interpreter every render shares: constructing one registers the
/// whole Flutter bridge surface, which is paid once per isolate. No
/// permission is ever granted to it, so a layout that imports `dart:io` or
/// `dart:isolate`, or touches files, the network or processes, is refused.
FlutterD4rt? _shared;

/// [source]'s `build(context)`, interpreted: the widget it returns. Throws
/// what the interpreter throws (a parse error, a refused permission, no
/// `build`, a result that is no widget).
Widget specRenderLayout(String source, BuildContext context) =>
    (_shared ??= FlutterD4rt()).build<Widget>(source, context);
