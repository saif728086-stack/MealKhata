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
// Generous budgets (2026-12-30): BD -> eu-west round trips
// routinely pass 700ms on a working connection, and a
// timeout is not proof of no network. False "নেটওয়ার্ক নেই"
// is worse than a slightly longer skeleton; a truly dead
// connection errors fast on its own.
const Duration firstLoadAttemptTimeout = Duration(seconds: 4);
const Duration firstLoadBaseDelay = Duration(milliseconds: 300);

/// Last first-load attempt gets a real chance: at app start the
/// connection is cold (DNS/TLS) and 700ms alone produced a
/// false "ইন্টারনেট সংযোগ নেই" on a working connection (user
/// report 2026-12-30). Offline is declared only after this
/// longer attempt also fails; a truly dead connection usually
/// errors fast instead of hanging to the timeout.
const Duration firstLoadLastAttemptTimeout = Duration(seconds: 8);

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
  Duration attemptTimeout = const Duration(seconds: 10),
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

/// Budget for a single write (add হিসাব, approve, settings)
/// on a slow connection. Writes previously had no cap at
/// all: on a dead connection the save button spun for
/// minutes, the user killed the app not knowing whether it
/// saved, then entered it again — a duplicate. 20s is
/// generous for BD -> eu-west; past it the UI reports
/// the slow-write message instead of spinning forever. Writes
/// are never auto-retried: a timed-out insert may already
/// have committed on the server.
const Duration writeTimeout = Duration(seconds: 20);

/// Caps a single best-effort call (avatar, claim, pending lists)
/// so it can never block the main load behind it.
Future<T> withTimeout<T>(
  Future<T> Function() action, {
  Duration timeout = const Duration(seconds: 4),
}) => action().timeout(timeout);
