/// Runs a data load with exponential backoff: up to [maxAttempts]
/// tries, waiting [baseDelay], then double, then double again
/// (400ms, 800ms, ...). The last error is rethrown so callers can
/// fall back to cache or show an error state with retry.
Future<T> withRetry<T>(
  Future<T> Function() action, {
  int maxAttempts = 3,
  Duration baseDelay = const Duration(milliseconds: 400),
  Future<void> Function(Duration)? sleeper,
}) async {
  var delay = baseDelay;
  for (var attempt = 1; ; attempt++) {
    try {
      return await action();
    } catch (_) {
      if (attempt >= maxAttempts) rethrow;
      await (sleeper ?? Future.delayed)(delay);
      delay *= 2;
    }
  }
}
