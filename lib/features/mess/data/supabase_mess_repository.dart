import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/config/supabase_config.dart';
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
    if (message.contains('mess_name_required')) {
      return const MessFailure('মেসের নাম দিন');
    }
    return const MessFailure('কিছু একটা সমস্যা হয়েছে। আবার চেষ্টা করুন।');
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
    } catch (_) {
      throw const MessFailure(
        'ইন্টারনেট সংযোগ পাওয়া যাচ্ছে না। আবার চেষ্টা করুন।',
      );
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
    } catch (_) {
      throw const MessFailure(
        'ইন্টারনেট সংযোগ পাওয়া যাচ্ছে না। আবার চেষ্টা করুন।',
      );
    }
  }

  @override
  Future<List<Mess>> myMesses() async {
    try {
      final userId = _client.auth.currentUser?.id;
      if (userId == null) {
        throw const MessFailure('আগে লগইন করুন।');
      }
      final rows = await _client
          .from('mess_members')
          .select('role, messes(id, name, address, description)')
          .eq('user_id', userId)
          .eq('status', 'active');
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
          ),
        );
      }
      return messes;
    } on MessFailure {
      rethrow;
    } on PostgrestException catch (error) {
      throw _mapError(error);
    } catch (_) {
      throw const MessFailure(
        'ইন্টারনেট সংযোগ পাওয়া যাচ্ছে না। আবার চেষ্টা করুন।',
      );
    }
  }

  @override
  Future<List<MessMember>> members(String messId) async {
    try {
      // No direct foreign key mess_members -> profiles, so the
      // names come from a second query instead of an embed.
      final rows = await _client
          .from('mess_members')
          .select('user_id, role')
          .eq('mess_id', messId)
          .eq('status', 'active');
      final ids = [for (final row in rows) row['user_id'] as String];
      final names = <String, String>{};
      if (ids.isNotEmpty) {
        final profiles = await _client
            .from('profiles')
            .select('id, full_name')
            .inFilter('id', ids);
        for (final profile in profiles) {
          names[profile['id'] as String] =
              profile['full_name'] as String? ?? '';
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
          ),
      ];
    } on MessFailure {
      rethrow;
    } on PostgrestException catch (error) {
      throw _mapError(error);
    } catch (_) {
      throw const MessFailure(
        'ইন্টারনেট সংযোগ পাওয়া যাচ্ছে না। আবার চেষ্টা করুন।',
      );
    }
  }

  Future<void> _rpcVoid(String fn, [Map<String, dynamic>? params]) async {
    try {
      await _client.rpc<void>(fn, params: params);
    } on MessFailure {
      rethrow;
    } on PostgrestException catch (error) {
      throw _mapError(error);
    } catch (_) {
      throw const MessFailure(
        'ইন্টারনেট সংযোগ পাওয়া যাচ্ছে না। আবার চেষ্টা করুন।',
      );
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
      if (ids.isNotEmpty) {
        final profiles = await _client
            .from('profiles')
            .select('id, full_name')
            .inFilter('id', ids);
        for (final profile in profiles) {
          names[profile['id'] as String] =
              profile['full_name'] as String? ?? '';
        }
      }
      return [
        for (final row in rows)
          MessMember(
            id: row['user_id'] as String,
            name: names[row['user_id'] as String] ?? '',
            role: MessRole.member,
          ),
      ];
    } on MessFailure {
      rethrow;
    } on PostgrestException catch (error) {
      throw _mapError(error);
    } catch (_) {
      throw const MessFailure(
        'ইন্টারনেট সংযোগ পাওয়া যাচ্ছে না। আবার চেষ্টা করুন।',
      );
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
}
