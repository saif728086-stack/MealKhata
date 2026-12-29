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

  /// Manager grants/revokes a member's special permission to
  /// add entries like a manager.
  Future<void> setMemberCanAdd(String messId, String userId, bool canAdd);

  /// Member sends a meal on/off request for [date]. Re-sending
  /// the same date+type replaces the pending request.
  Future<void> createMealRequest({
    required String messId,
    required DateTime date,
    required bool mealOn,
    double quantity = 1,
    String? note,
  });

  /// Own meal requests in [messId], newest first.
  Future<List<MealRequest>> myMealRequests(String messId);

  /// Pending meal requests for [messId] (manager only server-side).
  Future<List<MealRequest>> pendingMealRequests(String messId);

  /// Manager approves/rejects a meal request. Approving an 'on'
  /// request creates the meal entry server-side.
  Future<void> decideMealRequest(String requestId, bool approve);

  /// Manager adds a member without a phone, by name only.
  /// [email] is optional contact info; [role] defaults to member.
  Future<MessMember> addOfflineMember(
    String messId,
    String name, {
    String? email,
    MessRole role = MessRole.member,
  });

  /// Manager edits a member: name and role always; [email]
  /// only for offline members (a real account's email is
  /// read-only server-side). Needs migration 00015.
  Future<MessMember> updateMember(
    String messId,
    String userId, {
    required String name,
    String? email,
    MessRole role = MessRole.member,
  });

  /// Claims an offline membership carrying my email, if any.
  /// Silent no-op when already in a mess (one email, one mess).
  Future<void> claimOfflineMemberships();

  /// Manager closes the current accounting period (মাস) on any
  /// day — periods are not tied to calendar months. Server
  /// notifies every active member. Needs migration 00013;
  /// before that it fails with a clear database-update message.
  Future<void> closeCurrentPeriod(String messId);

  /// Manager starts a new accounting period with the same
  /// members (membership is untouched). Needs migration 00013.
  /// [transferBalance]: carry last closed period's পাবে/দেবে
  /// into the new period (migration 00022).
  Future<void> startNewPeriod(String messId, {bool transferBalance = false});

  /// Manager updates mess settings: name, currency symbol and
  /// meal-request deadline ('HH:mm'). Needs migration 00021
  /// for the currency/deadline columns.
  Future<void> updateMessSettings(
    String messId, {
    required String name,
    required String currency,
  });

  /// Post a message into the mess chat as the signed-in user
  /// (month-close summary goes there, not PDF to everyone).
  Future<void> postChatMessage(String messId, String body);
}
