/// Parsing of mess invite links.
///
/// Accepted shapes (all carry the same mess code):
/// - `miladdajoin://join/CODE` (current app link)
/// - `miladda://join/CODE` (older app link)
/// - `https://miladda.rayhanabedin.tech/join/CODE` (website link)
///
/// Anything else returns null, in particular
/// `miladda://auth-callback`, which belongs to Supabase and must
/// never be treated as an invite.
String? inviteCodeFromUri(Uri uri) {
  final scheme = uri.scheme.toLowerCase();
  final host = uri.host.toLowerCase();

  // Supabase email confirmation / password recovery.
  if (host == 'auth-callback') return null;

  final segments = uri.pathSegments
      .where((segment) => segment.isNotEmpty)
      .toList();

  String? rawCode;
  if (scheme == 'miladdajoin' || scheme == 'miladda') {
    // miladdajoin://join/CODE -> host "join", path "/CODE".
    // Also tolerate miladdajoin:///join/CODE (empty host).
    if (host == 'join' && segments.isNotEmpty) {
      rawCode = segments.first;
    } else if (segments.length >= 2 && segments.first == 'join') {
      rawCode = segments[1];
    }
  } else if (scheme == 'https' || scheme == 'http') {
    if (host == 'miladda.rayhanabedin.tech' &&
        segments.length >= 2 &&
        segments.first == 'join') {
      rawCode = segments[1];
    }
  }

  if (rawCode == null) return null;
  final code = Uri.decodeComponent(rawCode).trim().toUpperCase();
  // Same format the join screen accepts: 4-12 letters/digits/hyphen.
  if (!RegExp(r'^[A-Z0-9-]{4,12}$').hasMatch(code)) return null;
  return code;
}
