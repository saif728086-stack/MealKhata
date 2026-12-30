import '../domain/mess.dart';
import '../domain/mess_repository.dart';

/// Mock mess repository for tests and development previews ONLY.
///
/// It must never be wired into the production app: creating or
/// joining a mess here does not touch any database. The returned
/// mess carries no invitation code, so no fake code is ever shown.
class MockMessRepository implements MessRepository {
  MockMessRepository({this.delay = Duration.zero, this.failure});

  /// Simulated latency, used to test loading states.
  final Duration delay;

  /// When set, every call throws this failure.
  final MessFailure? failure;

  /// Number of calls received, for duplicate-submission tests.
  final List<Mess> _myMesses = [];

  /// Email of the simulated signed-in user, for claim tests.
  String? currentUserEmail;

  /// True when the simulated user already belongs to a mess.
  bool alreadyInMess = false;
  int createCalls = 0;
  int joinCalls = 0;

  Future<Mess> _respond(Mess mess) async {
    if (delay > Duration.zero) {
      await Future<void>.delayed(delay);
    }
    final error = failure;
    if (error != null) {
      throw error;
    }
    return mess;
  }

  @override
  Future<Mess> createMess({
    required String name,
    String? address,
    String? description,
  }) async {
    createCalls++;
    final mess = await _respond(
      Mess(
        id: 'mock-mess',
        name: name,
        address: address,
        description: description,
        myRole: MessRole.manager,
      ),
    );
    _myMesses.add(mess);
    return mess;
  }

  Mess? pending;
  final List<MessMember> pendingList = [];

  @override
  Future<Mess> joinMess({required String code}) async {
    joinCalls++;
    final mess = await _respond(
      const Mess(
        id: 'mock-mess',
        name: 'নমুনা মেস',
        myRole: MessRole.member,
        myStatus: 'pending',
      ),
    );
    pending = mess;
    return mess;
  }

  @override
  Future<Mess?> pendingRequest() async => pending;

  @override
  Future<List<MessMember>> pendingMembers(String messId) async =>
      List.unmodifiable(pendingList);

  @override
  Future<void> approveMember(String messId, String userId) async {
    pendingList.removeWhere((m) => m.id == userId);
  }

  @override
  Future<void> rejectMember(String messId, String userId) async {
    pendingList.removeWhere((m) => m.id == userId);
  }

  @override
  Future<void> cancelJoinRequest() async {
    pending = null;
  }

  final Map<String, bool> canAddByUser = {};
  final List<MealRequest> mealRequestList = [];
  int decideCalls = 0;

  @override
  Future<void> setMemberCanAdd(
    String messId,
    String userId,
    bool canAdd,
  ) async {
    final error = failure;
    if (error != null) throw error;
    canAddByUser[userId] = canAdd;
    for (var i = 0; i < memberList.length; i++) {
      final m = memberList[i];
      if (m.id == userId) {
        memberList[i] = MessMember(
          id: m.id,
          name: m.name,
          role: m.role,
          canAdd: canAdd,
          avatarUrl: m.avatarUrl,
          isOffline: m.isOffline,
          email: m.email,
        );
      }
    }
  }

  @override
  Future<void> createMealRequest({
    required String messId,
    required DateTime date,
    required bool mealOn,
    double quantity = 1,
    String? note,
  }) async {
    mealRequestList.removeWhere(
      (r) => r.date == date && r.mealOn == mealOn && r.isPending,
    );
    mealRequestList.add(
      MealRequest(
        id: 'mock-request-${mealRequestList.length}',
        messId: messId,
        userId: 'mock-user',
        requesterName: 'নমুনা সদস্য',
        date: date,
        mealOn: mealOn,
        quantity: quantity,
        note: note,
      ),
    );
  }

  @override
  Future<List<MealRequest>> myMealRequests(String messId) async =>
      List.unmodifiable(mealRequestList);

  @override
  Future<List<MealRequest>> pendingMealRequests(String messId) async =>
      List.unmodifiable(mealRequestList.where((r) => r.isPending));

  @override
  Future<void> decideMealRequest(String requestId, bool approve) async {
    decideCalls++;
    final i = mealRequestList.indexWhere((r) => r.id == requestId);
    if (i < 0) return;
    final r = mealRequestList[i];
    mealRequestList[i] = MealRequest(
      id: r.id,
      messId: r.messId,
      userId: r.userId,
      requesterName: r.requesterName,
      date: r.date,
      mealOn: r.mealOn,
      quantity: r.quantity,
      note: r.note,
      status: approve ? 'approved' : 'rejected',
    );
  }

  @override
  Future<List<Mess>> myMesses() async {
    if (delay > Duration.zero) {
      await Future<void>.delayed(delay);
    }
    final error = failure;
    if (error != null) {
      throw error;
    }
    return List.unmodifiable(_myMesses);
  }

  final List<MessMember> memberList = [
    const MessMember(name: 'নমুনা সদস্য', role: MessRole.manager),
  ];

  @override
  Future<List<MessMember>> members(String messId) async {
    if (delay > Duration.zero) {
      await Future<void>.delayed(delay);
    }
    final error = failure;
    if (error != null) {
      throw error;
    }
    return List.unmodifiable(memberList);
  }

  @override
  Future<MessMember> addOfflineMember(
    String messId,
    String name, {
    String? email,
    MessRole role = MessRole.member,
  }) async {
    if (delay > Duration.zero) {
      await Future<void>.delayed(delay);
    }
    final error = failure;
    if (error != null) {
      throw error;
    }
    if (name.trim().isEmpty) {
      throw const MessFailure('সদস্যের নাম দিন।');
    }
    final cleanEmail = email?.trim().toLowerCase();
    if (cleanEmail != null &&
        cleanEmail.isNotEmpty &&
        memberList.any((m) => m.email?.toLowerCase() == cleanEmail)) {
      throw const MessFailure(
        'এই ইমেইল ইতিমধ্যে একটি মেসে আছে। একজন একটি মেসেই থাকতে পারবেন।',
      );
    }
    final member = MessMember(
      id: 'offline-${memberList.length}',
      name: name.trim(),
      role: role,
      isOffline: true,
      email: (email == null || email.trim().isEmpty) ? null : email.trim(),
    );
    memberList.add(member);
    return member;
  }

  @override
  Future<MessMember> updateMember(
    String messId,
    String userId, {
    required String name,
    String? email,
    MessRole role = MessRole.member,
  }) async {
    if (failure != null) throw failure!;
    if (name.trim().isEmpty) {
      throw const MessFailure('সদস্যের নাম দিন।');
    }
    final index = memberList.indexWhere((m) => m.id == userId);
    if (index < 0) {
      throw const MessFailure('সদস্যটি এই মেসে নেই।');
    }
    final old = memberList[index];
    final cleanEmail = (email == null || email.trim().isEmpty)
        ? null
        : email.trim();
    if (old.isOffline &&
        cleanEmail != null &&
        memberList.any(
          (m) =>
              m.id != userId &&
              m.email?.toLowerCase() == cleanEmail.toLowerCase(),
        )) {
      throw const MessFailure(
        'এই email অন্য সদস্যের নামে আছে। অন্য email দিন।',
      );
    }
    final updated = MessMember(
      id: old.id,
      name: name.trim(),
      role: role,
      canAdd: old.canAdd,
      avatarUrl: old.avatarUrl,
      isOffline: old.isOffline,
      // Real account email is read-only, like the server.
      email: old.isOffline ? cleanEmail : old.email,
    );
    memberList[index] = updated;
    return updated;
  }

  @override
  Future<void> claimOfflineMemberships() async {
    if (alreadyInMess) return;
    final email = currentUserEmail?.trim().toLowerCase();
    if (email == null || email.isEmpty) return;
    final index = memberList.indexWhere(
      (m) => m.isOffline && m.email?.toLowerCase() == email,
    );
    if (index < 0) return;
    final old = memberList[index];
    memberList[index] = MessMember(
      id: 'claimed-user',
      name: old.name,
      role: old.role,
      email: old.email,
    );
  }

  Map<String, String>? lastMessSettings;

  @override
  Future<void> updateMessSettings(
    String messId, {
    required String name,
    required String currency,
  }) async {
    if (failure != null) throw failure!;
    lastMessSettings = {'name': name, 'currency': currency};
  }

  final List<String> chatMessages = [];

  @override
  Future<void> postChatMessage(String messId, String body) async {
    if (failure != null) throw failure!;
    chatMessages.add(body);
  }

  int closePeriodCalls = 0;
  int startPeriodCalls = 0;

  @override
  Future<void> closeCurrentPeriod(String messId) async {
    if (failure != null) throw failure!;
    closePeriodCalls++;
  }

  bool? lastTransferBalance;

  @override
  Future<void> startNewPeriod(
    String messId, {
    bool transferBalance = false,
  }) async {
    if (failure != null) throw failure!;
    startPeriodCalls++;
    lastTransferBalance = transferBalance;
  }
}
