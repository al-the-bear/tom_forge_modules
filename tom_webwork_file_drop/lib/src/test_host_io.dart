import 'dart:io';

/// Whether this process is a `flutter test` run, where no platform plugin is
/// registered.
bool get webworkRunsUnderFlutterTest =>
    Platform.environment.containsKey('FLUTTER_TEST');
