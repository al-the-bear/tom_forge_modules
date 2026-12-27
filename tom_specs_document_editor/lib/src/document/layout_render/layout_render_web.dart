import 'package:flutter/widgets.dart';

/// Whether this platform renders layouts live: not on the web, where
/// tom_d4rt_flutter's `dart:ui` bridges do not compile with dart2js.
const bool specLayoutRenderAvailable = false;

/// Never called where [specLayoutRenderAvailable] is false.
Widget specRenderLayout(String source, BuildContext context) =>
    throw UnsupportedError('Flutter layouts are not rendered on the web');
