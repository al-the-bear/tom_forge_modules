/// Interprets a layout's d4rt-flutter source into a widget, where the
/// platform has the interpreter: natively `FlutterD4rt`
/// (`layout_render_native.dart`); on the web nothing
/// (`layout_render_web.dart`), because tom_d4rt_flutter's `dart:ui` bridges
/// do not compile with dart2js.
library;

export 'layout_render_web.dart'
    if (dart.library.io) 'layout_render_native.dart';
