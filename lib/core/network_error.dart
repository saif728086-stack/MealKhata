import 'dart:async';

/// Shown whenever a request fails because the phone has no working
/// internet connection, instead of a vague generic error.
const String networkErrorMessage =
    'ইন্টারনেট সংযোগ নেই। নেট চালু করে আবার চেষ্টা করুন।';

/// True when [error] looks like a connectivity failure: no internet,
/// DNS lookup failure, unreachable/refused/reset connection, TLS
/// handshake failure, or a request timeout.
///
/// Supabase wraps these differently per API (for example
/// `AuthRetryableFetchException` carrying a `ClientException` /
/// `SocketException` message), so this checks the error text as well
/// as the type, and works for auth, Postgrest and storage errors.
bool isNetworkError(Object error) {
  // A timeout alone is not proof the network is gone (slow
  // server / weak signal): only real connectivity failures
  // below earn the "ইন্টারনেট সংযোগ নেই" message.
  if (error is TimeoutException) return false;
  final text = '${error.runtimeType} $error'.toLowerCase();
  const markers = [
    'socketexception',
    'clientexception',
    'authretryablefetchexception',
    'handshakeexception',
    'failed host lookup',
    'network is unreachable',
    'connection refused',
    'connection reset',
    'connection closed',
    'connection terminated',
    'connection timed out',
    'connection abort',
    'software caused connection abort',
    'no address associated with hostname',
    'name or service not known',
    'temporary failure in name resolution',
    'err_internet_disconnected',
    'err_name_not_resolved',
    'failed to fetch',
    'network request failed',
    'timed out',
    'ইন্টারনেট সংযোগ নেই',
  ];
  return markers.any(text.contains);
}

/// Bengali message for [error]: the network message when it is a
/// connectivity failure, otherwise [fallback].
String friendlyErrorMessage(
  Object error, {
  String fallback = 'কিছু একটা সমস্যা হয়েছে। আবার চেষ্টা করুন।',
}) {
  return isNetworkError(error) ? networkErrorMessage : fallback;
}
