/// D4 §3.2: the phone overlay cluster's corner and arrangement are device
/// settings, written as they change; D4 §5's layout reset. The areas, the
/// open documents and the tabs are the area layout's to keep (D4 §2.7).
///
/// Where they are written is the composition root's decision (S26) — the
/// shell may not name `device.webwork.yaml` — so this holds a [write] callback
/// the root binds, as the cache and preferences controllers do.
library;

import 'dart:async';

import '../controller/workspace_controller.dart';
import '../tabs/tabs.dart';

/// Writes the phone overlay cluster's place whenever it settles on a new one.
///
/// **Inert until [arm].** A start restores the stored arrangement first, and
/// a writer listening before then would record the empty workspace a start
/// begins with over the arrangement it is about to restore. The restore flow
/// arms it once it is done, whether or not anything was restored.
///
/// **Debounced.** A separator drag changes the layout on every frame and each
/// write is a commit of the device file; [delay] after the last change one
/// write lands, carrying the arrangement as it is then. A change that leaves
/// the layout as it was last written — a re-render, a save that notified —
/// writes nothing.
class WebworkLayoutPersistence {
  final WebworkWorkspaceController workspace;

  /// The tabs [reset] lays out again; null: only the overlay is reset.
  final WebworkTabs? tabs;
  final Duration delay;

  WebworkLayoutPersistence(
    this.workspace, {
    this.tabs,
    this.delay = const Duration(milliseconds: 750),
  });

  /// The overlay's place as it stands.
  WebworkWorkspaceLayout get current => WebworkWorkspaceLayout(
    overlayCorner: workspace.overlayCorner,
    overlayArrangement: workspace.overlayArrangement,
  );

  /// Writes a layout to device settings, answering whether it landed. Null
  /// for a build that keeps no device settings, which then writes nothing.
  Future<bool> Function(WebworkWorkspaceLayout layout)? write;

  /// Removes every layout key from device settings (D4 §5's layout reset),
  /// answering whether that landed. Null for a build that keeps none.
  Future<bool> Function()? clear;

  bool _armed = false;
  WebworkWorkspaceLayout? _written;
  Timer? _timer;

  /// Whether changes are being written.
  bool get armed => _armed;

  /// Whether a change is waiting for [delay] to pass.
  bool get pending => _timer?.isActive ?? false;

  /// Starts writing changes. The layout as it is now counts as written: it is
  /// what was just restored, or what a start with nothing stored begins with.
  void arm() {
    if (_armed) return;
    _armed = true;
    _written = current;
    workspace.addListener(_changed);
  }

  void _changed() {
    if (write == null) return;
    final written = _written;
    if (written != null && current.sameAs(written)) {
      _timer?.cancel();
      return;
    }
    _timer?.cancel();
    _timer = Timer(delay, () => unawaited(flush()));
  }

  /// Writes the current layout now, if it differs from the last one written.
  Future<bool> flush() async {
    _timer?.cancel();
    _timer = null;
    final writer = write;
    if (!_armed || writer == null) return false;
    final layout = current;
    final written = _written;
    if (written != null && layout.sameAs(written)) return true;
    _written = layout;
    final landed = await writer(layout);
    // A refused write is not "written": forgetting it lets the next flush —
    // the next change, or [dispose] — try again, instead of treating the
    // arrangement on disk as the one the user left.
    if (!landed && identical(_written, layout)) _written = written;
    return landed;
  }

  /// D4 §5's "Reset pane layout": the live arrangement back to the shell's
  /// defaults (`WebworkTabs.resetLayout`: one pane, nothing closed, the
  /// overlay in its corner; the area layout removes its stored layout) and
  /// the overlay keys removed from device settings, so the next start uses
  /// the defaults too.
  ///
  /// The reset arrangement counts as written — it is what a device stating no
  /// layout restores — so nothing is written back until the user arranges
  /// something again. Answers whether the keys were removed; false on a build
  /// that keeps no device settings, where the live reset is all there is.
  Future<bool> reset() async {
    final tabs = this.tabs;
    if (tabs != null) {
      tabs.resetLayout();
    } else {
      workspace
        ..setOverlayCorner(WebworkOverlayCorner.bottomRight)
        ..setOverlayArrangement(WebworkOverlayArrangement.column);
    }
    _timer?.cancel();
    _timer = null;
    if (_armed) _written = current;
    final clearer = clear;
    return clearer == null ? false : await clearer();
  }

  /// Stops listening, writing what was still waiting.
  void dispose() {
    if (pending) unawaited(flush());
    _timer?.cancel();
    if (_armed) workspace.removeListener(_changed);
    _armed = false;
  }
}
