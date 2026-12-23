import 'package:tom_forge_core/tom_forge_core.dart';

/// Where a task stands: what a progress display words, the task's own
/// [ProgressEvent.message] beside it.
enum ForgeProgressPhase {
  /// The task has started.
  started,

  /// The task reported an increment or a message.
  running,

  /// The task finished.
  completed,

  /// The task threw.
  failed,
}

/// Event emitted during progress tracking.
class ProgressEvent {
  final String title;
  final int? increment;

  /// What the task itself reported (its own words), or null.
  final String? message;

  /// Where the task stands.
  final ForgeProgressPhase phase;

  const ProgressEvent({
    required this.title,
    this.increment,
    this.message,
    this.phase = ForgeProgressPhase.running,
  });

  /// Whether the task is over ([ForgeProgressPhase.completed] or
  /// [ForgeProgressPhase.failed]).
  bool get isFinished =>
      phase == ForgeProgressPhase.completed ||
      phase == ForgeProgressPhase.failed;
}

/// Progress indicator management.
abstract class ForgeProgressManager {
  /// Stream of progress events for active tasks.
  Stream<ProgressEvent> get onProgress;

  /// Run a task with a progress indicator.
  Future<T> withProgress<T>({
    required String title,
    required ForgeProgressLocation location,
    required Future<T> Function(ForgeProgressReporter reporter) task,
    bool cancellable = false,
  });
}

/// Reports progress increments and messages.
abstract class ForgeProgressReporter {
  void report({int? increment, String? message});
}
