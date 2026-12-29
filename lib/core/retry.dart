import 'dart:async';

/// First-load budget (dashboard skeleton, user report
/// 2026-12-28): a hanging connection must reach the error
/// state with its retry buttons in about 2–3 seconds, not
/// sit on the skeleton. Two attempts at these values take
/// 700ms + 100ms + 700ms = 1.5s per load stage; the mess
/// stage plus the parallel summary/balances/members stage
/// therefore finish (or fail) in roughly 3s worst case.
/// Two attempts stay, so a weak connection still gets a
/// second chance before the error shows.
const Duration firstLoadAttemptTimeout = Duration(milliseconds: 700);
const Duration firstLoadBaseDelay = Duration(milliseconds: 100);

/// Last first-load attempt gets a real chance: at app start the
/// connection is cold (DNS/TLS) and 700ms alone produced a
/// false "ইন্টারনেট সংযোগ নেই" on a working connection (user
/// report 2026-12-30). Offline is declared only after this
/// longer attempt also fails; a truly dead connection usually
/// errors fast instead of hanging to the timeout.
const Duration firstLoadLastAttemptTimeout = Duration(seconds: 3);

/// Runs a data load with exponential backoff: up to [maxAttempts]
/// tries, waiting [baseDelay], then double, then double again
/// (400ms, 800ms, ...). The last error is rethrown so callers can
/// fall back to cache or show an error state with retry.
///
/// Each attempt is capped at [attemptTimeout]: on a dead or very
/// weak connection a Supabase request can otherwise hang for
/// minutes, leaving the skeleton on screen forever instead of
/// reaching the error state with its retry / last-details
/// options (user report 2026-12-28).
Future<T> withRetry<T>(
  Future<T> Function() action, {
  int maxAttempts = 3,
  Duration baseDelay = const Duration(milliseconds: 400),
  Duration attemptTimeout = const Duration(seconds: 5),
  Duration? lastAttemptTimeout,
  Future<void> Function(Duration)? sleeper,
}) async {
  var delay = baseDelay;
  for (var attempt = 1; ; attempt++) {
    try {
      return await action().timeout(
        attempt >= maxAttempts && lastAttemptTimeout != null
            ? lastAttemptTimeout
            : attemptTimeout,
      );
    } catch (_) {
      if (attempt >= maxAttempts) rethrow;
      await (sleeper ?? Future.delayed)(delay);
      delay *= 2;
    }
  }
}

/// Caps a single best-effort call (avatar, claim, pending lists)
/// so it can never block the main load behind it.
Future<T> withTimeout<T>(
  Future<T> Function() action, {
  Duration timeout = const Duration(seconds: 4),
}) => action().timeout(timeout);
