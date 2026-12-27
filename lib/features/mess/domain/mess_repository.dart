import 'mess.dart';

/// A mess operation failure with a Bengali message safe to show.
class MessFailure implements Exception {
  const MessFailure(this.message);

  final String message;

  @override
  String toString() => 'MessFailure: $message';
}

/// Mess operations the app depends on.
///
/// The production implementation will talk to Supabase (see
/// docs/supabase-auth.md for the integration plan). Until then the
/// app uses a pending implementation that fails honestly, and
/// tests use a mock. Nothing here simulates success.
abstract interface class MessRepository {
  /// Creates a mess owned by the signed-in user.
  Future<Mess> createMess({
    required String name,
    String? address,
    String? description,
  });

  /// Joins an existing mess using its invitation [code].
  Future<Mess> joinMess({required String code});

  /// Messes the signed-in user actively belongs to, with their role.
  Future<List<Mess>> myMesses();

  /// Active members of [messId] with their roles.
  Future<List<MessMember>> members(String messId);

  /// Own pending join request (mess awaiting manager approval),
  /// or null when there is none.
  Future<Mess?> pendingRequest();

  /// Pending join requests for [messId] (manager only server-side).
  Future<List<MessMember>> pendingMembers(String messId);

  /// Manager approves a pending request.
  Future<void> approveMember(String messId, String userId);

  /// Manager rejects a pending request.
  Future<void> rejectMember(String messId, String userId);

  /// Cancels own pending join request.
  Future<void> cancelJoinRequest();
}
