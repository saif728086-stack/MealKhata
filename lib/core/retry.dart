import 'dart:async';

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
  Future<void> Function(Duration)? sleeper,
}) async {
  var delay = baseDelay;
  for (var attempt = 1; ; attempt++) {
    try {
      return await action().timeout(attemptTimeout);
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
