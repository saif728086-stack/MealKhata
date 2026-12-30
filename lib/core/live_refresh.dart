import 'dart:async';

/// Keeps an open screen on the latest server data without
/// pull-to-refresh or leaving and re-entering: runs [refresh]
/// every few seconds, never overlapping, failures swallowed
/// (the current data stays; the next tick retries).
///
/// Screens pass a silent reload that swaps data in place —
/// no skeleton, no error screen, no form state touched.
class LiveRefresher {
  Timer? _timer;
  bool _busy = false;

  void start(
    Future<void> Function() refresh, {
    Duration interval = const Duration(seconds: 5),
  }) {
    _timer?.cancel();
    _timer = Timer.periodic(interval, (_) async {
      if (_busy) return;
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

  void dispose() {
    _timer?.cancel();
    _timer = null;
  }
}
