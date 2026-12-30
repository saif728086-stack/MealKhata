import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../core/network_error.dart';
import '../../../core/offline_cache.dart';
import '../../../core/retry.dart';
import '../domain/create_mess_use_case.dart';
import '../domain/join_mess_use_case.dart';
import '../domain/mess.dart';
import '../domain/mess_repository.dart';

/// State layer for mess creation and joining.
///
/// Holds loading/error state, blocks duplicate submission while a
/// request is in flight, and exposes the resulting mess on success
/// (possible only with the mock repository until Supabase lands).
class MessController extends ChangeNotifier {
  MessController(MessRepository repository)
    : _repository = repository,
      _createMess = CreateMessUseCase(repository),
      _joinMess = JoinMessUseCase(repository);

  final MessRepository _repository;
  final CreateMessUseCase _createMess;
  final JoinMessUseCase _joinMess;

  List<Mess> _myMesses = const [];
  bool _isLoadingMesses = false;
  bool _hasLoadedMesses = false;
  bool _hasLoadedMembers = false;
  List<MessMember> _members = const [];
  Mess? _pendingRequest;
  List<MessMember> _pendingMembers = const [];
  List<MealRequest> _pendingMealRequests = const [];

  Mess? get pendingRequest => _pendingRequest;
  List<MessMember> get pendingMembers => _pendingMembers;

  /// Meal requests waiting for the manager (manager only).
  List<MealRequest> get pendingMealRequests => _pendingMealRequests;
  bool _isLoadingMembers = false;

  List<Mess> get myMesses => _myMesses;

  /// True when mess/member data on screen came from the offline
  /// cache because the network load failed.
  bool _isOfflineCached = false;
  bool get isOfflineCached => _isOfflineCached;
  bool get isLoadingMesses => _isLoadingMesses;

  /// False until the first load finishes: screens must show a
  /// skeleton, never the empty state, before that.
  bool get hasLoadedMesses => _hasLoadedMesses;
  bool get hasLoadedMembers => _hasLoadedMembers;
  List<MessMember> get members => _members;
  bool get isLoadingMembers => _isLoadingMembers;

  Future<void> loadMembers(String messId) async {
    // Silent refresh once members are on screen: the live
    // poll reloads every few seconds, and flipping the
    // loading flag each time flashed a spinner over the
    // meal form (Rayhan, 2026-12-30). Only the first load
    // (nothing to show yet) shows loading.
    final silent = _members.isNotEmpty;
    if (!silent) {
      _isLoadingMembers = true;
      notifyListeners();
    }
    _errorMessage = null;
    try {
      final loaded = List<MessMember>.of(
        await withRetry(
          () => _repository.members(messId),
          maxAttempts: 2,
          baseDelay: firstLoadBaseDelay,
          attemptTimeout: firstLoadAttemptTimeout,
          lastAttemptTimeout: firstLoadLastAttemptTimeout,
        ),
      );
      // Keep the on-screen order stable across reloads: a
      // permission toggle must not move that member to the
      // bottom. New members append at the end.
      if (_members.isNotEmpty) {
        final previousOrder = {
          for (var i = 0; i < _members.length; i++) _members[i].id: i,
        };
        loaded.sort((a, b) {
          final ai = previousOrder[a.id];
          final bi = previousOrder[b.id];
          if (ai != null && bi != null) return ai.compareTo(bi);
          if (ai != null) return -1;
          if (bi != null) return 1;
          return 0;
        });
      }
      _members = loaded;
      OfflineCache.save('members_$messId', [
        for (final member in _members) member.toJson(),
      ]);
    } catch (error) {
      final cached = await OfflineCache.read('members_$messId');
      if (cached is List) {
        _members = [
          for (final v in cached)
            if (v is Map) MessMember.fromJson(Map<String, dynamic>.from(v)),
        ];
        _isOfflineCached = true;
        _errorMessage = null;
      } else {
        _errorMessage = error is MessFailure
            ? error.message
            : friendlyErrorMessage(error);
      }
    } finally {
      _isLoadingMembers = false;
      _hasLoadedMembers = true;
      notifyListeners();
    }
  }

  bool _claimInFlight = false;

  /// Set when the background claim finishes while a mess load
  /// is still running, so that load can re-check once at the
  /// end (the claim may have created the membership after the
  /// mess query already ran).
  bool _claimFinishedDuringLoad = false;

  /// Claim is best-effort decoration for the first load: it
  /// runs in the background and never blocks the skeleton.
  /// When it finishes and the user still shows no mess, one
  /// reload (without claiming again) picks up a membership
  /// the claim just created.
  void _claimInBackground() {
    if (_claimInFlight) return;
    _claimInFlight = true;
    unawaited(() async {
      var claimed = false;
      try {
        await withTimeout(
          () => _repository.claimOfflineMemberships(),
          timeout: const Duration(seconds: 4),
        );
        claimed = true;
      } catch (_) {
        // Claiming must never block or fail the dashboard.
      }
      _claimInFlight = false;
      if (!claimed) return;
      if (_isLoadingMesses) {
        _claimFinishedDuringLoad = true;
      } else if (_hasLoadedMesses &&
          _myMesses.isEmpty &&
          _errorMessage == null) {
        unawaited(loadMyMesses(claim: false));
      }
    }());
  }

  Future<Mess?> _fetchPendingRequest() async {
    try {
      return await withTimeout(
        () => _repository.pendingRequest(),
        timeout: firstLoadAttemptTimeout,
      );
    } catch (_) {
      return null;
    }
  }

  /// Manager pending lists are banners next to the mess list:
  /// load them in parallel in the background so a slow call
  /// cannot hold the skeleton, then notify when they land.
  void _loadPendingListsInBackground() {
    if (_myMesses.isEmpty || _myMesses.first.myRole != MessRole.manager) {
      _pendingMembers = const [];
      _pendingMealRequests = const [];
      return;
    }
    final messId = _myMesses.first.id;
    unawaited(() async {
      await Future.wait([
        () async {
          try {
            _pendingMembers = await withTimeout(
              () => _repository.pendingMembers(messId),
              timeout: const Duration(seconds: 2),
            );
          } catch (_) {
            _pendingMembers = const [];
          }
        }(),
        () async {
          try {
            _pendingMealRequests = await withTimeout(
              () => _repository.pendingMealRequests(messId),
              timeout: const Duration(seconds: 2),
            );
          } catch (_) {
            _pendingMealRequests = const [];
          }
        }(),
      ]);
      notifyListeners();
    }());
  }

  Future<void> loadMyMesses({bool claim = true}) async {
    _isLoadingMesses = true;
    _errorMessage = null;
    notifyListeners();
    // Non-blocking: a hanging claim call offline must never
    // keep the dashboard on skeleton (user report 2026-12-28).
    if (claim) _claimInBackground();
    // Runs beside the mess query, capped at one attempt
    // timeout, so it adds nothing to the worst-case stage.
    final pendingRequest = _fetchPendingRequest();
    try {
      _myMesses = await withRetry(
        () => _repository.myMesses(),
        maxAttempts: 2,
        baseDelay: firstLoadBaseDelay,
        attemptTimeout: firstLoadAttemptTimeout,
        lastAttemptTimeout: firstLoadLastAttemptTimeout,
      );
      _isOfflineCached = false;
      OfflineCache.save('my_messes', [
        for (final mess in _myMesses) mess.toJson(),
      ]);
      _pendingRequest = await pendingRequest;
      _loadPendingListsInBackground();
    } catch (error) {
      // Offline: do NOT silently swap in the cache. The user
      // asked for the two options every time — আবার চেষ্টা করুন /
      // সর্বশেষ ডিটেইলস — so the error state shows even when a
      // cache exists, and সর্বশেষ ডিটেইলস loads it on tap.
      // Only when mess data is already on screen (a refresh
      // failed) do we keep showing it, flagged offline.
      if (_myMesses.isNotEmpty) {
        _isOfflineCached = true;
      }
      _errorMessage = error is MessFailure
          ? error.message
          : friendlyErrorMessage(error);
    } finally {
      _isLoadingMesses = false;
      _hasLoadedMesses = true;
      notifyListeners();
      if (_claimFinishedDuringLoad) {
        _claimFinishedDuringLoad = false;
        if (_myMesses.isEmpty && _errorMessage == null) {
          unawaited(loadMyMesses(claim: false));
        }
      }
    }
  }

  /// "সর্বশেষ ডিটেইলস" on the network error state: show the
  /// last cached mess list instead of the error. Returns false
  /// when nothing was ever cached.
  Future<bool> showLastCachedDetails() async {
    final cached = await OfflineCache.read('my_messes');
    if (cached is List && cached.isNotEmpty) {
      final messes = [
        for (final v in cached)
          if (v is Map) Mess.fromJson(Map<String, dynamic>.from(v)),
      ];
      if (messes.isNotEmpty) {
        _myMesses = messes;
        _isOfflineCached = true;
        _errorMessage = null;
        _hasLoadedMesses = true;
        notifyListeners();
        return true;
      }
    }
    return false;
  }

  bool _isLoading = false;
  String? _errorMessage;
  Mess? _resultMess;

  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;
  Mess? get resultMess => _resultMess;

  void clearError() {
    if (_errorMessage != null) {
      _errorMessage = null;
      notifyListeners();
    }
  }

  Future<bool> createMess({
    required String name,
    String? address,
    String? description,
  }) {
    return _run(
      () => _createMess(name: name, address: address, description: description),
    );
  }

  Future<bool> joinMess({required String code}) {
    return _run(() => _joinMess(code: code));
  }

  Future<void> loadPendingMembers(String messId) async {
    try {
      _pendingMembers = await _repository.pendingMembers(messId);
    } catch (_) {
      _pendingMembers = const [];
    }
    notifyListeners();
  }

  Future<bool> approveMember(String messId, String userId) async {
    try {
      await _repository.approveMember(messId, userId);
      // Refresh pending (dashboard banner count) and the
      // member list, so an approved member shows at once.
      await loadPendingMembers(messId);
      await loadMembers(messId);
      return true;
    } on MessFailure catch (failure) {
      _errorMessage = failure.message;
      notifyListeners();
      return false;
    } catch (error) {
      _errorMessage = friendlyErrorMessage(error);
      notifyListeners();
      return false;
    }
  }

  Future<bool> rejectMember(String messId, String userId) async {
    try {
      await _repository.rejectMember(messId, userId);
      // Refresh pending (dashboard banner count) and the
      // member list, so an approved member shows at once.
      await loadPendingMembers(messId);
      await loadMembers(messId);
      return true;
    } on MessFailure catch (failure) {
      _errorMessage = failure.message;
      notifyListeners();
      return false;
    } catch (error) {
      _errorMessage = friendlyErrorMessage(error);
      notifyListeners();
      return false;
    }
  }

  Future<void> loadPendingMealRequests(String messId) async {
    try {
      _pendingMealRequests = await _repository.pendingMealRequests(messId);
    } catch (_) {
      _pendingMealRequests = const [];
    }
    notifyListeners();
  }

  Future<bool> decideMealRequest(
    String messId,
    String requestId,
    bool approve,
  ) async {
    try {
      await _repository.decideMealRequest(requestId, approve);
      await loadPendingMealRequests(messId);
      return true;
    } on MessFailure catch (failure) {
      _errorMessage = failure.message;
      notifyListeners();
      return false;
    } catch (error) {
      _errorMessage = friendlyErrorMessage(error);
      notifyListeners();
      return false;
    }
  }

  Future<bool> createMealRequest({
    required String messId,
    required DateTime date,
    required bool mealOn,
    double quantity = 1,
    String? note,
  }) async {
    try {
      await _repository.createMealRequest(
        messId: messId,
        date: date,
        mealOn: mealOn,
        quantity: quantity,
        note: note,
      );
      return true;
    } on MessFailure catch (failure) {
      _errorMessage = failure.message;
      notifyListeners();
      return false;
    } catch (error) {
      _errorMessage = friendlyErrorMessage(error);
      notifyListeners();
      return false;
    }
  }

  Future<List<MealRequest>> myMealRequests(String messId) async {
    try {
      return await _repository.myMealRequests(messId);
    } catch (error) {
      _errorMessage = friendlyErrorMessage(error);
      notifyListeners();
      return const [];
    }
  }

  /// Manager grants/revokes special add permission, then the
  /// member list reloads so the switch shows the new state.
  Future<bool> setMemberCanAdd(
    String messId,
    String userId,
    bool canAdd,
  ) async {
    try {
      await _repository.setMemberCanAdd(messId, userId, canAdd);
      await loadMembers(messId);
      return true;
    } on MessFailure catch (failure) {
      _errorMessage = failure.message;
      notifyListeners();
      return false;
    } catch (error) {
      _errorMessage = friendlyErrorMessage(error);
      notifyListeners();
      return false;
    }
  }

  /// Manager adds a member without a phone, by name only.
  Future<bool> addOfflineMember(
    String messId,
    String name, {
    String? email,
    MessRole role = MessRole.member,
  }) async {
    try {
      await _repository.addOfflineMember(
        messId,
        name,
        email: email,
        role: role,
      );
      await loadMembers(messId);
      return true;
    } on MessFailure catch (failure) {
      _errorMessage = failure.message;
      notifyListeners();
      return false;
    } catch (error) {
      _errorMessage = friendlyErrorMessage(error);
      notifyListeners();
      return false;
    }
  }

  /// Manager edits a member (name, offline email, role), then
  /// the member list reloads so the card shows the new values.
  Future<bool> updateMember(
    String messId,
    String userId, {
    required String name,
    String? email,
    MessRole role = MessRole.member,
  }) async {
    try {
      await _repository.updateMember(
        messId,
        userId,
        name: name,
        email: email,
        role: role,
      );
      await loadMembers(messId);
      return true;
    } on MessFailure catch (failure) {
      _errorMessage = failure.message;
      notifyListeners();
      return false;
    } catch (error) {
      _errorMessage = friendlyErrorMessage(error);
      notifyListeners();
      return false;
    }
  }

  /// মাস বন্ধ করুন: closes the current period any day; the
  /// server notifies all members. PDF share is the caller's job.
  Future<bool> closeCurrentPeriod(String messId) async {
    try {
      await _repository.closeCurrentPeriod(messId);
      return true;
    } on MessFailure catch (failure) {
      _errorMessage = failure.message;
      notifyListeners();
      return false;
    } catch (error) {
      _errorMessage = friendlyErrorMessage(error);
      notifyListeners();
      return false;
    }
  }

  /// নতুন মাস শুরু: same members, fresh period.
  Future<bool> startNewPeriod(
    String messId, {
    bool transferBalance = false,
  }) async {
    try {
      await _repository.startNewPeriod(
        messId,
        transferBalance: transferBalance,
      );
      return true;
    } on MessFailure catch (failure) {
      _errorMessage = failure.message;
      notifyListeners();
      return false;
    } catch (error) {
      _errorMessage = friendlyErrorMessage(error);
      notifyListeners();
      return false;
    }
  }

  Future<bool> updateMessSettings(
    String messId, {
    required String name,
    required String currency,
  }) async {
    try {
      await _repository.updateMessSettings(
        messId,
        name: name,
        currency: currency,
      );
      await loadMyMesses(claim: false);
      return true;
    } on MessFailure catch (failure) {
      _errorMessage = failure.message;
      notifyListeners();
      return false;
    } catch (error) {
      _errorMessage = friendlyErrorMessage(error);
      notifyListeners();
      return false;
    }
  }

  Future<bool> postChatMessage(String messId, String body) async {
    try {
      await _repository.postChatMessage(messId, body);
      return true;
    } on MessFailure catch (failure) {
      _errorMessage = failure.message;
      notifyListeners();
      return false;
    } catch (error) {
      _errorMessage = friendlyErrorMessage(error);
      notifyListeners();
      return false;
    }
  }

  Future<bool> cancelJoinRequest() async {
    try {
      await _repository.cancelJoinRequest();
      _pendingRequest = null;
      notifyListeners();
      return true;
    } on MessFailure catch (failure) {
      _errorMessage = failure.message;
      notifyListeners();
      return false;
    } catch (error) {
      _errorMessage = friendlyErrorMessage(error);
      notifyListeners();
      return false;
    }
  }

  Future<bool> _run(Future<Mess> Function() action) async {
    if (_isLoading) {
      return false;
    }
    _isLoading = true;
    _errorMessage = null;
    _resultMess = null;
    notifyListeners();
    try {
      _resultMess = await action();
      // Keep the shared mess list fresh so the dashboard and
      // আমার মেস show the new mess without a manual reload.
      try {
        _myMesses = await _repository.myMesses();
        _pendingRequest = await _repository.pendingRequest();
      } catch (_) {
        // The create/join itself succeeded; a list refresh
        // failure must not turn it into an error.
      }
      return true;
    } on MessFailure catch (failure) {
      _errorMessage = failure.message;
      return false;
    } catch (error) {
      _errorMessage = friendlyErrorMessage(error);
      return false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }
}
