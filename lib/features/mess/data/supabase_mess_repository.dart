import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/config/supabase_config.dart';
import '../../../core/error_log.dart';
import '../../../core/network_error.dart';
import '../domain/mess.dart';
import '../domain/mess_repository.dart';

/// Supabase mess repository.
///
/// Creation and joining go through server RPC functions
/// (`create_mess`, `join_mess` in docs/supabase-schema.sql), so the
/// invitation code is generated and checked on the server and Row
/// Level Security limits every row to mess members. When no
/// project is configured yet, calls fail honestly instead of
/// simulating success.
class SupabaseMessRepository implements MessRepository {
  const SupabaseMessRepository();

  static const String pendingMessage =
      'মেসের তথ্য আনা যাচ্ছে না। আবার চেষ্টা করুন।';

  SupabaseClient get _client {
    if (!SupabaseConfig.isConfigured) {
      throw const MessFailure(pendingMessage);
    }
    return Supabase.instance.client;
  }

  Mess _toMess(Map<String, dynamic> row, MessRole role) {
    return Mess(
      id: row['id'] as String,
      name: row['name'] as String,
      address: row['address'] as String?,
      description: row['description'] as String?,
      code: row['code'] as String?,
      myRole: role,
    );
  }

  MessFailure _mapError(PostgrestException error) {
    // Keep the raw server error on-device: the generic Bengali
    // message alone made the meal-request failure undebuggable.
    ErrorLog.record(
      'Postgrest ${error.code}: ${error.message} ${error.details ?? ''}',
      null,
    );
    if (isNetworkError(error)) {
      return const MessFailure(networkErrorMessage);
    }
    final message = error.message;
    if (message.contains('mess_code_expired')) {
      return const MessFailure('এই কোডের মেয়াদ শেষ। নতুন কোড নিন।');
    }
    if (message.contains('mess_code_not_found')) {
      return const MessFailure(
        'এই কোডে কোনো মেস পাওয়া যায়নি। কোডটা আবার দেখুন।',
      );
    }
    if (message.contains('not_signed_in')) {
      return const MessFailure('আগে লগইন করুন।');
    }
    if (message.contains('already_in_mess')) {
      return const MessFailure(
        'আপনি ইতিমধ্যে একটি মেসে আছেন। একজন একটি মেসেই থাকতে পারবেন।',
      );
    }
    if (message.contains('manager_only')) {
      return const MessFailure('শুধু ম্যানেজার এই কাজটি করতে পারবেন।');
    }
    if (message.contains('request_not_found')) {
      return const MessFailure('অনুরোধটি আর নেই।');
    }
    if (message.contains('member_not_found')) {
      return const MessFailure('সদস্যটি এই মেসে নেই।');
    }
    // Offline-member email problems (migration 00015): keep
    // these distinct from the generic failure so the manager
    // knows the email itself was rejected, and why.
    if (message.contains('invalid_email')) {
      return const MessFailure(
        'এই email ঠিক নয়। সঠিক email লিখুন, অথবা নাম দিলে '
        'যে default email বসে সেটাই রাখুন।',
      );
    }
    if (message.contains('member_already_in_mess')) {
      return const MessFailure(
        'এই email-এর সদস্য ইতিমধ্যে একটি মেসে আছে। '
        'একজন একটি মেসেই থাকতে পারবেন।',
      );
    }
    if (message.contains('email_already_used')) {
      return const MessFailure(
        'এই email অন্য সদস্যের নামে আছে। অন্য email দিন।',
      );
    }
    if (message.contains('email_belongs_to_account')) {
      return const MessFailure(
        'এই email-এর আসল account আছে। তাকে যোগ করতে হলে '
        'সদস্য সরিয়ে নতুন মেম্বার হিসেবে এই email দিয়ে যোগ করুন।',
      );
    }
    if (message.contains('last_manager_cannot_be_removed')) {
      return const MessFailure(
        'মেসে অন্তত একজন ম্যানেজার থাকতেই হবে। '
        'আগে অন্য কাউকে ম্যানেজার করুন।',
      );
    }
    // A foreign check constraint rejecting the placeholder
    // email, or a unique email index: name the email as the
    // problem instead of the generic/meal-request wording.
    if ((error.code == '23514' || error.code == '23505') &&
        (message.contains('email') ||
            '${error.details ?? ''}'.contains('email'))) {
      return const MessFailure(
        'এই email গ্রহণ করা হয়নি। অন্য email দিয়ে চেষ্টা করুন, '
        'সমস্যা থাকলে database update (00015) হয়েছে কিনা দেখুন।',
      );
    }
    if (error.code == '23503' &&
        (message.contains('profiles') || message.contains('mess_members'))) {
      // Generated offline uuid blocked by a leftover FK to
      // auth.users: migration 00015 removes it.
      return const MessFailure(
        'অ্যাকাউন্ট ছাড়া সদস্য যোগের জন্য database update '
        '(00015) এখনো হয়নি।',
      );
    }
    if (error.code == '23505' ||
        message.contains('duplicate') ||
        message.contains('meal_requests_mess_id_user_id')) {
      return const MessFailure('এই তারিখে আগেই রিকুয়েস্ট পাঠানো হয়েছে।');
    }
    if (error.code == '42501' || message.contains('row-level security')) {
      return const MessFailure(
        'এই তারিখে আগেই রিকুয়েস্টের সিদ্ধান্ত হয়েছে। '
        'নতুন তারিখে রিকুয়েস্ট পাঠান।',
      );
    }
    if (message.contains('bazar_first')) {
      return const MessFailure('আগে বাজার যোগ করুন, তারপর মিল যোগ করা যাবে।');
    }
    if (message.contains('period_already_open')) {
      return const MessFailure('একটা মাস ইতিমধ্যে চলছে। আগে সেটা বন্ধ করুন।');
    }
    if (message.contains('no_open_period')) {
      return const MessFailure(
        'নতুন মাস শুরু করা হয়নি। ম্যানেজারকে নতুন মাস শুরু করতে বলুন।',
      );
    }
    if (message.contains('period_migration_missing') ||
        error.code == 'PGRST202' ||
        message.contains('Could not find the function')) {
      return const MessFailure('এই কাজের জন্য database update এখনো হয়নি।');
    }
    if (message.contains('is_offline')) {
      // profiles.is_offline missing on live DB until migration
      // 00014/00015: say so plainly instead of the generic error.
      return const MessFailure(
        'অ্যাকাউন্ট ছাড়া সদস্য যোগের জন্য database update '
        '(00015) এখনো হয়নি।',
      );
    }
    if (message.contains('member_name_required')) {
      return const MessFailure('সদস্যের নাম দিন।');
    }
    if (message.contains('mess_name_required')) {
      return const MessFailure('মেসের নাম দিন');
    }
    // Unknown server error: show the real message instead of a
    // generic line, so the failure is diagnosable from the phone.
    return MessFailure(
      'কিছু একটা সমস্যা হয়েছে। আবার চেষ্টা করুন। '
      '(${error.code ?? ''} ${error.message})',
    );
  }

  @override
  Future<Mess> createMess({
    required String name,
    String? address,
    String? description,
  }) async {
    try {
      final row = await _client.rpc<Map<String, dynamic>>(
        'create_mess',
        params: {
          'p_name': name,
          'p_address': address,
          'p_description': description,
        },
      );
      return _toMess(row, MessRole.manager);
    } on MessFailure {
      rethrow;
    } on PostgrestException catch (error) {
      throw _mapError(error);
    } catch (error) {
      throw MessFailure(friendlyErrorMessage(error));
    }
  }

  @override
  Future<Mess> joinMess({required String code}) async {
    try {
      final row = await _client.rpc<Map<String, dynamic>>(
        'join_mess',
        params: {'p_code': code},
      );
      final mess = _toMess(row, MessRole.member);
      return Mess(
        id: mess.id,
        name: mess.name,
        address: mess.address,
        description: mess.description,
        code: mess.code,
        myRole: MessRole.member,
        myStatus: row['member_status'] as String? ?? 'pending',
      );
    } on MessFailure {
      rethrow;
    } on PostgrestException catch (error) {
      throw _mapError(error);
    } catch (error) {
      throw MessFailure(friendlyErrorMessage(error));
    }
  }

  @override
  Future<List<Mess>> myMesses() async {
    try {
      final userId = _client.auth.currentUser?.id;
      if (userId == null) {
        throw const MessFailure('আগে লগইন করুন।');
      }
      // Settings columns arrive with migration 00021; fall back
      // to the old select so the dashboard never breaks before it.
      List<dynamic> rows;
      try {
        rows = await _client
            .from('mess_members')
            .select(
              'role, can_add, messes(id, name, address, description, '
              'currency)',
            )
            .eq('user_id', userId)
            .eq('status', 'active');
      } on PostgrestException catch (error) {
        if (!error.message.contains('currency')) {
          rethrow;
        }
        rows = await _client
            .from('mess_members')
            .select('role, can_add, messes(id, name, address, description)')
            .eq('user_id', userId)
            .eq('status', 'active');
      }
      final messes = <Mess>[];
      for (final row in rows) {
        final messRow = row['messes'] as Map<String, dynamic>?;
        if (messRow == null) {
          continue;
        }
        final role = switch (row['role'] as String?) {
          'manager' => MessRole.manager,
          _ => MessRole.member,
        };
        String? code;
        if (role != MessRole.member) {
          final invite = await _client
              .from('mess_invites')
              .select('code')
              .eq('mess_id', messRow['id'] as String)
              .eq('status', 'active')
              .maybeSingle();
          code = invite?['code'] as String?;
        }
        messes.add(
          Mess(
            id: messRow['id'] as String,
            name: messRow['name'] as String,
            address: messRow['address'] as String?,
            description: messRow['description'] as String?,
            code: code,
            myRole: role,
            myCanAdd: row['can_add'] as bool? ?? false,
            currency: messRow['currency'] as String? ?? '৳',
          ),
        );
      }
      return messes;
    } on MessFailure {
      rethrow;
    } on PostgrestException catch (error) {
      throw _mapError(error);
    } catch (error) {
      throw MessFailure(friendlyErrorMessage(error));
    }
  }

  @override
  Future<List<MessMember>> members(String messId) async {
    try {
      // No direct foreign key mess_members -> profiles, so the
      // names come from a second query instead of an embed.
      final rows = await _client
          .from('mess_members')
          .select('user_id, role, can_add')
          .eq('mess_id', messId)
          .eq('status', 'active')
          // Stable order: without this Postgres returns an
          // updated row (e.g. can_add toggled) last, so the
          // member jumped to the bottom of the list.
          .order('joined_at', ascending: true)
          .order('user_id', ascending: true);
      final ids = [for (final row in rows) row['user_id'] as String];
      final names = <String, String>{};
      final avatars = <String, String?>{};
      final offline = <String, bool>{};
      final emails = <String, String?>{};
      if (ids.isNotEmpty) {
        // Live DB may lack profiles.is_offline until migration
        // 00014 runs (2026-12-28: column absent, offline add
        // failed). Fall back to a select without it so the
        // member list never breaks over the missing column.
        List<dynamic> profiles;
        try {
          profiles = await _client
              .from('profiles')
              .select('id, full_name, avatar_url, is_offline, email')
              .inFilter('id', ids);
        } on PostgrestException catch (error) {
          if (!error.message.contains('is_offline')) rethrow;
          profiles = await _client
              .from('profiles')
              .select('id, full_name, avatar_url, email')
              .inFilter('id', ids);
        }
        for (final profile in profiles) {
          names[profile['id'] as String] =
              profile['full_name'] as String? ?? '';
          avatars[profile['id'] as String] = profile['avatar_url'] as String?;
          offline[profile['id'] as String] =
              profile['is_offline'] as bool? ?? false;
          emails[profile['id'] as String] = profile['email'] as String?;
        }
      }
      return [
        for (final row in rows)
          MessMember(
            id: row['user_id'] as String,
            name: names[row['user_id'] as String] ?? '',
            role: switch (row['role'] as String?) {
              'manager' => MessRole.manager,
              _ => MessRole.member,
            },
            canAdd: row['can_add'] as bool? ?? false,
            avatarUrl: avatars[row['user_id'] as String],
            isOffline: offline[row['user_id'] as String] ?? false,
            email: emails[row['user_id'] as String],
          ),
      ];
    } on MessFailure {
      rethrow;
    } on PostgrestException catch (error) {
      throw _mapError(error);
    } catch (error) {
      throw MessFailure(friendlyErrorMessage(error));
    }
  }

  Future<void> _rpcVoid(String fn, [Map<String, dynamic>? params]) async {
    try {
      await _client.rpc<void>(fn, params: params);
    } on MessFailure {
      rethrow;
    } on PostgrestException catch (error) {
      throw _mapError(error);
    } catch (error) {
      throw MessFailure(friendlyErrorMessage(error));
    }
  }

  @override
  Future<Mess?> pendingRequest() async {
    try {
      final userId = _client.auth.currentUser?.id;
      if (userId == null) return null;
      final row = await _client
          .from('mess_members')
          .select('messes(id, name, address, description)')
          .eq('user_id', userId)
          .eq('status', 'pending')
          .maybeSingle();
      final messRow = row?['messes'] as Map<String, dynamic>?;
      if (messRow == null) return null;
      return Mess(
        id: messRow['id'] as String,
        name: messRow['name'] as String,
        address: messRow['address'] as String?,
        description: messRow['description'] as String?,
        myRole: MessRole.member,
        myStatus: 'pending',
      );
    } catch (_) {
      return null;
    }
  }

  @override
  Future<List<MessMember>> pendingMembers(String messId) async {
    try {
      final rows = await _client
          .from('mess_members')
          .select('user_id')
          .eq('mess_id', messId)
          .eq('status', 'pending')
          .order('joined_at');
      final ids = [for (final row in rows) row['user_id'] as String];
      final names = <String, String>{};
      final avatars = <String, String?>{};
      if (ids.isNotEmpty) {
        final profiles = await _client
            .from('profiles')
            .select('id, full_name, avatar_url')
            .inFilter('id', ids);
        for (final profile in profiles) {
          names[profile['id'] as String] =
              profile['full_name'] as String? ?? '';
          avatars[profile['id'] as String] = profile['avatar_url'] as String?;
        }
      }
      return [
        for (final row in rows)
          MessMember(
            id: row['user_id'] as String,
            name: names[row['user_id'] as String] ?? '',
            role: MessRole.member,
            avatarUrl: avatars[row['user_id'] as String],
          ),
      ];
    } on MessFailure {
      rethrow;
    } on PostgrestException catch (error) {
      throw _mapError(error);
    } catch (error) {
      throw MessFailure(friendlyErrorMessage(error));
    }
  }

  @override
  Future<void> approveMember(String messId, String userId) =>
      _rpcVoid('approve_member', {'p_mess_id': messId, 'p_user_id': userId});

  @override
  Future<void> rejectMember(String messId, String userId) =>
      _rpcVoid('reject_member', {'p_mess_id': messId, 'p_user_id': userId});

  @override
  Future<void> cancelJoinRequest() => _rpcVoid('cancel_join_request');

  @override
  Future<void> setMemberCanAdd(String messId, String userId, bool canAdd) =>
      _rpcVoid('set_member_can_add', {
        'p_mess_id': messId,
        'p_user_id': userId,
        'p_can_add': canAdd,
      });

  String _dateOnly(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-'
      '${date.month.toString().padLeft(2, '0')}-'
      '${date.day.toString().padLeft(2, '0')}';

  @override
  Future<void> createMealRequest({
    required String messId,
    required DateTime date,
    required bool mealOn,
    double quantity = 1,
    String? note,
  }) async {
    try {
      final userId = _client.auth.currentUser?.id;
      if (userId == null) {
        throw const MessFailure('আগে লগইন করুন।');
      }
      // No upsert: PostgREST upsert against RLS failed with a
      // generic error on the user's phone (2026-12-28, manager
      // sending own request). Explicit select-then-write:
      // no row -> insert; pending row -> replace it; decided row
      // -> try to reset it to pending (manager can; a member is
      // stopped by RLS and gets the clear decided message from
      // _mapError instead of a generic failure).
      final type = mealOn ? 'on' : 'off';
      final cleanNote = (note == null || note.trim().isEmpty)
          ? null
          : note.trim();
      final existing = await _client
          .from('meal_requests')
          .select('id, status')
          .eq('mess_id', messId)
          .eq('user_id', userId)
          .eq('request_date', _dateOnly(date))
          .eq('meal_type', type)
          .order('created_at', ascending: false)
          .limit(1)
          .maybeSingle();
      if (existing == null) {
        await _client.from('meal_requests').insert({
          'mess_id': messId,
          'user_id': userId,
          'request_date': _dateOnly(date),
          'meal_type': type,
          'quantity': quantity,
          'note': cleanNote,
          'status': 'pending',
        });
      } else {
        final updated = await _client
            .from('meal_requests')
            .update({
              'quantity': quantity,
              'note': cleanNote,
              'status': 'pending',
            })
            .eq('id', existing['id'] as String)
            .select('id');
        // RLS silently matches 0 rows when a member tries to
        // reset an already-decided request: surface that as the
        // clear decided message, never as fake success.
        if ((updated as List).isEmpty) {
          throw const MessFailure(
            'এই তারিখে আগেই রিকুয়েস্টের সিদ্ধান্ত হয়েছে। '
            'নতুন তারিখে রিকুয়েস্ট পাঠান।',
          );
        }
      }
    } on MessFailure {
      rethrow;
    } on PostgrestException catch (error) {
      throw _mapError(error);
    } catch (error) {
      throw MessFailure(friendlyErrorMessage(error));
    }
  }

  Future<List<MealRequest>> _mealRequests(
    String messId, {
    required bool onlyMine,
    required bool onlyPending,
  }) async {
    try {
      var query = _client
          .from('meal_requests')
          .select(
            'id, mess_id, user_id, request_date, meal_type, '
            'quantity, note, status',
          )
          .eq('mess_id', messId);
      if (onlyMine) {
        final userId = _client.auth.currentUser?.id;
        if (userId == null) return const [];
        query = query.eq('user_id', userId);
      }
      if (onlyPending) {
        query = query.eq('status', 'pending');
      }
      final rows = await query.order('request_date', ascending: true);
      final ids = {for (final row in rows) row['user_id'] as String}.toList();
      final names = <String, String>{};
      final avatars = <String, String?>{};
      if (ids.isNotEmpty) {
        final profiles = await _client
            .from('profiles')
            .select('id, full_name, avatar_url')
            .inFilter('id', ids);
        for (final profile in profiles) {
          names[profile['id'] as String] =
              profile['full_name'] as String? ?? '';
          avatars[profile['id'] as String] = profile['avatar_url'] as String?;
        }
      }
      return [
        for (final row in rows)
          MealRequest(
            id: row['id'] as String,
            messId: row['mess_id'] as String,
            userId: row['user_id'] as String,
            requesterName: names[row['user_id'] as String] ?? '',
            date: DateTime.parse(row['request_date'] as String),
            mealOn: row['meal_type'] == 'on',
            quantity: (row['quantity'] as num?)?.toDouble() ?? 1,
            note: row['note'] as String?,
            status: row['status'] as String? ?? 'pending',
            requesterAvatarUrl: avatars[row['user_id'] as String],
          ),
      ];
    } on MessFailure {
      rethrow;
    } on PostgrestException catch (error) {
      throw _mapError(error);
    } catch (error) {
      throw MessFailure(friendlyErrorMessage(error));
    }
  }

  @override
  Future<List<MealRequest>> myMealRequests(String messId) =>
      _mealRequests(messId, onlyMine: true, onlyPending: false);

  @override
  Future<List<MealRequest>> pendingMealRequests(String messId) =>
      _mealRequests(messId, onlyMine: false, onlyPending: true);

  @override
  Future<void> decideMealRequest(String requestId, bool approve) => _rpcVoid(
    'decide_meal_request',
    {'p_id': requestId, 'p_approve': approve},
  );

  @override
  Future<MessMember> addOfflineMember(
    String messId,
    String name, {
    String? email,
    MessRole role = MessRole.member,
  }) async {
    try {
      final cleanEmail = (email == null || email.trim().isEmpty)
          ? null
          : email.trim();
      final result = await _client.rpc<dynamic>(
        'add_offline_member',
        params: {
          'p_mess_id': messId,
          'p_name': name.trim(),
          'p_email': cleanEmail,
          'p_role': role == MessRole.manager ? 'manager' : 'member',
        },
      );
      final map = switch (result) {
        Map() => Map<String, dynamic>.from(result),
        List() when result.isNotEmpty && result.first is Map =>
          Map<String, dynamic>.from(result.first as Map),
        _ => <String, dynamic>{},
      };
      return MessMember(
        id: '${map['id'] ?? map['user_id'] ?? ''}',
        name: map['name'] as String? ?? name.trim(),
        role: map['role'] == 'manager' ? MessRole.manager : MessRole.member,
        isOffline: map['is_offline'] as bool? ?? true,
        email: map['email'] as String? ?? cleanEmail,
      );
    } on MessFailure {
      rethrow;
    } on PostgrestException catch (error) {
      throw _mapError(error);
    } catch (error) {
      ErrorLog.record('add_offline_member: $error', null);
      throw MessFailure(
        isNetworkError(error)
            ? networkErrorMessage
            : 'সদস্য যোগ হয়নি। ($error)',
      );
    }
  }

  @override
  Future<MessMember> updateMember(
    String messId,
    String userId, {
    required String name,
    String? email,
    MessRole role = MessRole.member,
  }) async {
    try {
      final cleanEmail = (email == null || email.trim().isEmpty)
          ? null
          : email.trim();
      final result = await _client.rpc<dynamic>(
        'update_mess_member',
        params: {
          'p_mess_id': messId,
          'p_user_id': userId,
          'p_name': name.trim(),
          'p_email': cleanEmail,
          'p_role': role == MessRole.manager ? 'manager' : 'member',
        },
      );
      final map = Map<String, dynamic>.from(result as Map);
      return MessMember(
        id: map['id'] as String? ?? userId,
        name: map['name'] as String? ?? name.trim(),
        role: map['role'] == 'manager' ? MessRole.manager : MessRole.member,
        isOffline: map['is_offline'] as bool? ?? false,
        email: map['email'] as String? ?? cleanEmail,
      );
    } on MessFailure {
      rethrow;
    } on PostgrestException catch (error) {
      throw _mapError(error);
    } catch (error) {
      throw MessFailure(friendlyErrorMessage(error));
    }
  }

  @override
  Future<void> closeCurrentPeriod(String messId) =>
      _rpcVoid('close_current_period', {'p_mess_id': messId});

  @override
  Future<void> startNewPeriod(
    String messId, {
    bool transferBalance = false,
  }) async {
    try {
      await _client.rpc<void>(
        'start_new_period',
        params: {'p_mess_id': messId, 'p_transfer_balance': transferBalance},
      );
    } on PostgrestException catch (error) {
      final missing =
          error.message.contains('p_transfer_balance') ||
          error.message.contains('start_new_period');
      if (missing && !transferBalance) {
        // Pre-00022 database: old one-arg function still works
        // when no transfer was asked for.
        await _rpcVoid('start_new_period', {'p_mess_id': messId});
        return;
      }
      if (missing) {
        throw const MessFailure(
          'ব্যালেন্স ট্রান্সফারের database update বাকি আছে। '
          'কিছুক্ষণ পরে আবার চেষ্টা করুন।',
        );
      }
      throw _mapError(error);
    } catch (error) {
      throw MessFailure(friendlyErrorMessage(error));
    }
  }

  @override
  Future<void> updateMessSettings(
    String messId, {
    required String name,
    required String currency,
  }) async {
    try {
      final rows = await _client
          .from('messes')
          .update({'name': name, 'currency': currency})
          .eq('id', messId)
          .select('id');
      if ((rows as List).isEmpty) {
        // RLS filtered the update out: not a manager.
        throw const MessFailure('শুধু ম্যানেজার সেটিংস বদলাতে পারবেন।');
      }
    } on MessFailure {
      rethrow;
    } on PostgrestException catch (error) {
      if (error.message.contains('currency')) {
        throw const MessFailure(
          'মেস সেটিংসের database update বাকি আছে। '
          'কিছুক্ষণ পরে আবার চেষ্টা করুন।',
        );
      }
      throw _mapError(error);
    } catch (error) {
      throw MessFailure(friendlyErrorMessage(error));
    }
  }

  @override
  Future<void> postChatMessage(String messId, String body) async {
    try {
      await _client.from('mess_messages').insert({
        'mess_id': messId,
        'user_id': _client.auth.currentUser!.id,
        'body': body,
      });
    } on PostgrestException catch (error) {
      throw _mapError(error);
    } catch (error) {
      throw MessFailure(friendlyErrorMessage(error));
    }
  }

  @override
  Future<void> claimOfflineMemberships() async {
    try {
      await _client.rpc<dynamic>('claim_offline_memberships');
    } catch (_) {
      // Silent: claiming must never block the dashboard.
    }
  }
}
