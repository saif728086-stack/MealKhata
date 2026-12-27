import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/accounts.dart';

class SupabaseAccountsRepository implements AccountsRepository {
  const SupabaseAccountsRepository();

  SupabaseClient get _client => Supabase.instance.client;

  String get _uid => _client.auth.currentUser!.id;

  String _date(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';

  AccountsFailure _map(Object error) {
    final text = error.toString();
    if (text.contains('row-level security') || text.contains('42501')) {
      return const AccountsFailure('শুধু ম্যানেজার হিসাব যোগ করতে পারবেন।');
    }
    return const AccountsFailure('কিছু একটা সমস্যা হয়েছে। আবার চেষ্টা করুন।');
  }

  @override
  Future<DashboardSummary> summary(String messId, DateTime month) async {
    try {
      final result = await _client.rpc(
        'dashboard_summary',
        params: {
          'p_mess_id': messId,
          'p_year': month.year,
          'p_month': month.month,
        },
      );
      return DashboardSummary.fromJson(
        Map<String, dynamic>.from(result as Map),
      );
    } catch (error) {
      throw _map(error);
    }
  }

  @override
  Future<void> addMeal({
    required String messId,
    required String userId,
    required double quantity,
    required DateTime date,
  }) async {
    try {
      await _client.from('meal_entries').insert({
        'mess_id': messId,
        'user_id': userId,
        'entry_date': _date(date),
        'quantity': quantity,
        'created_by': _uid,
      });
    } catch (error) {
      throw _map(error);
    }
  }

  @override
  Future<void> addBazar({
    required String messId,
    required double amount,
    String? note,
    required DateTime date,
  }) async {
    try {
      await _client.from('bazar_entries').insert({
        'mess_id': messId,
        'buyer_id': _uid,
        'entry_date': _date(date),
        'amount': amount,
        'note': note,
        'created_by': _uid,
      });
    } catch (error) {
      throw _map(error);
    }
  }

  @override
  Future<void> addDeposit({
    required String messId,
    required String userId,
    required double amount,
    required DateTime date,
  }) async {
    try {
      await _client.from('deposits').insert({
        'mess_id': messId,
        'user_id': userId,
        'entry_date': _date(date),
        'amount': amount,
        'created_by': _uid,
      });
    } catch (error) {
      throw _map(error);
    }
  }

  @override
  Future<void> addExpense({
    required String messId,
    required double amount,
    required String category,
    required DateTime date,
  }) async {
    try {
      await _client.from('expenses').insert({
        'mess_id': messId,
        'entry_date': _date(date),
        'amount': amount,
        'category': category,
        'created_by': _uid,
      });
    } catch (error) {
      throw _map(error);
    }
  }
}

class MockAccountsRepository implements AccountsRepository {
  DashboardSummary value = const DashboardSummary();
  int addCalls = 0;

  @override
  Future<DashboardSummary> summary(String messId, DateTime month) async =>
      value;

  @override
  Future<void> addMeal({
    required String messId,
    required String userId,
    required double quantity,
    required DateTime date,
  }) async => addCalls++;

  @override
  Future<void> addBazar({
    required String messId,
    required double amount,
    String? note,
    required DateTime date,
  }) async => addCalls++;

  @override
  Future<void> addDeposit({
    required String messId,
    required String userId,
    required double amount,
    required DateTime date,
  }) async => addCalls++;

  @override
  Future<void> addExpense({
    required String messId,
    required double amount,
    required String category,
    required DateTime date,
  }) async => addCalls++;
}
