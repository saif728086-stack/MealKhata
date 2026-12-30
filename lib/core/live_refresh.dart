import 'dart:async';

import 'package:material_ui/material_ui.dart';

/// Keeps an open screen on the latest server data without
/// pull-to-refresh or leaving and re-entering: runs [refresh]
/// every few seconds, never overlapping, failures swallowed
/// (the current data stays; the next tick retries).
///
/// Screens pass a silent reload that swaps data in place —
/// no skeleton, no error screen, no form state touched.
///
/// Ticks are skipped while the app is in the background:
/// several stacked screens each polling every 5s burned
/// data/battery for data nobody was looking at. The first
/// tick after resume (within one interval) catches up, and
/// the dashboard also refreshes immediately on resume.
class LiveRefresher with WidgetsBindingObserver {
  Timer? _timer;
  bool _busy = false;
  bool _observing = false;
  AppLifecycleState? _lifecycle;

  void start(
    Future<void> Function() refresh, {
    Duration interval = const Duration(seconds: 5),
  }) {
    _timer?.cancel();
    if (!_observing) {
      _observing = true;
      _lifecycle = WidgetsBinding.instance.lifecycleState;
      WidgetsBinding.instance.addObserver(this);
    }
    _timer = Timer.periodic(interval, (_) async {
      if (_busy) return;
      final state = _lifecycle;
      if (state != null && state != AppLifecycleState.resumed) return;
      _busy = true;
      try {
        await refresh();
      } catch (_) {
        // Keep showing current data; next tick retries.
      } finally {
        _busy = false;
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _lifecycle = state;
  }

  void dispose() {
    _timer?.cancel();
    _timer = null;
    if (_observing) {
      _observing = false;
      WidgetsBinding.instance.removeObserver(this);
    }
  }
}
