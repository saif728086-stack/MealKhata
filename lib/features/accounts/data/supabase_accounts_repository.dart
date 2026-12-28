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
    if (text.contains('month_closed')) {
      return const AccountsFailure(
        'এই মাসের হিসাব বন্ধ করা হয়েছে। আগে মাস খুলুন।',
      );
    }
    if (text.contains('manager_only')) {
      return const AccountsFailure('শুধু ম্যানেজার এই কাজ করতে পারবেন।');
    }
    if (text.contains('cannot_remove_self')) {
      return const AccountsFailure('নিজেকে সরানো যাবে না।');
    }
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
  Future<void> addMeals({
    required String messId,
    required List<MealInput> meals,
    required DateTime date,
  }) async {
    final rows = [
      for (final meal in meals)
        if (meal.total > 0)
          {
            'mess_id': messId,
            'user_id': meal.userId,
            'entry_date': _date(date),
            'quantity': meal.total,
            'breakfast': meal.breakfast,
            'lunch': meal.lunch,
            'dinner': meal.dinner,
            'created_by': _uid,
          },
    ];
    if (rows.isEmpty) return;
    try {
      await _client.from('meal_entries').insert(rows);
    } catch (error) {
      throw _map(error);
    }
  }

  @override
  Future<void> addBazar({
    required String messId,
    required double amount,
    String? note,
    String? buyerId,
    bool depositAsBuyer = false,
    required DateTime date,
  }) async {
    try {
      await _client.from('bazar_entries').insert({
        'mess_id': messId,
        'buyer_id': buyerId ?? _uid,
        'entry_date': _date(date),
        'amount': amount,
        'note': note,
        'created_by': _uid,
      });
      if (depositAsBuyer && buyerId != null) {
        await _client.from('deposits').insert({
          'mess_id': messId,
          'user_id': buyerId,
          'entry_date': _date(date),
          'amount': amount,
          'note': 'বাজারের টাকা',
          'created_by': _uid,
        });
      }
    } catch (error) {
      throw _map(error);
    }
  }

  @override
  Future<void> addDeposit({
    required String messId,
    required String userId,
    required double amount,
    String? note,
    required DateTime date,
  }) async {
    try {
      await _client.from('deposits').insert({
        'mess_id': messId,
        'user_id': userId,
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
  Future<void> addExpense({
    required String messId,
    required double amount,
    required String category,
    List<String> shareUserIds = const [],
    required DateTime date,
  }) async {
    try {
      final row = await _client
          .from('expenses')
          .insert({
            'mess_id': messId,
            'entry_date': _date(date),
            'amount': amount,
            'category': category,
            'created_by': _uid,
          })
          .select('id')
          .single();
      if (shareUserIds.isNotEmpty) {
        await _client.from('expense_shares').insert([
          for (final userId in shareUserIds)
            {'expense_id': row['id'], 'user_id': userId},
        ]);
      }
    } catch (error) {
      throw _map(error);
    }
  }

  @override
  Future<List<MessNotification>> notifications(String messId) async {
    try {
      final rows = await _client
          .from('mess_notifications')
          .select()
          .eq('mess_id', messId)
          .order('created_at', ascending: false)
          .limit(100);
      return [
        for (final row in rows as List)
          () {
            final map = Map<String, dynamic>.from(row as Map);
            return MessNotification(
              id: map['id'] as String,
              kind: (map['kind'] as String?) ?? 'notice',
              title: (map['title'] as String?) ?? '',
              body: (map['body'] as String?) ?? '',
              createdAt:
                  DateTime.tryParse(map['created_at'] as String? ?? '') ??
                  DateTime.now(),
            );
          }(),
      ];
    } catch (error) {
      throw _map(error);
    }
  }

  @override
  Future<List<AccountEntry>> history(String messId) async {
    try {
      final entries = <AccountEntry>[];
      Future<void> load(String table, String title, String amountKey) async {
        final rows = await _client
            .from(table)
            .select('id, entry_date, $amountKey')
            .eq('mess_id', messId)
            .order('entry_date', ascending: false)
            .limit(50);
        for (final row in rows as List) {
          final map = Map<String, dynamic>.from(row as Map);
          entries.add(
            AccountEntry(
              id: map['id'] as String,
              table: table,
              title: title,
              amount: (map[amountKey] as num).toDouble(),
              date: map['entry_date'] as String,
            ),
          );
        }
      }

      await load('meal_entries', 'মিল', 'quantity');
      await load('bazar_entries', 'বাজার খরচ', 'amount');
      await load('deposits', 'জমা', 'amount');
      await load('expenses', 'অন্যান্য খরচ', 'amount');
      entries.sort((a, b) => b.date.compareTo(a.date));
      return entries;
    } catch (error) {
      throw _map(error);
    }
  }

  @override
  Future<void> deleteEntry(String table, String id) async {
    try {
      await _client.from(table).delete().eq('id', id);
    } catch (error) {
      throw _map(error);
    }
  }

  @override
  Future<List<MemberBalance>> memberBalances(
    String messId,
    DateTime month,
  ) async {
    try {
      final result = await _client.rpc(
        'member_balances',
        params: {
          'p_mess_id': messId,
          'p_year': month.year,
          'p_month': month.month,
        },
      );
      final rows = [
        for (final row in result as List) Map<String, dynamic>.from(row as Map),
      ];
      final avatars = <String, String?>{};
      final ids = [for (final map in rows) map['user_id'] as String];
      if (ids.isNotEmpty) {
        try {
          final profiles = await _client
              .from('profiles')
              .select('id, avatar_url')
              .inFilter('id', ids);
          for (final profile in profiles) {
            avatars[profile['id'] as String] = profile['avatar_url'] as String?;
          }
        } catch (_) {
          // Avatar is decoration; balances must still show.
        }
      }
      return [
        for (final map in rows)
          () {
            double n(String k) => (map[k] as num?)?.toDouble() ?? 0;
            return MemberBalance(
              userId: map['user_id'] as String,
              name: (map['name'] as String?) ?? '',
              role: (map['role'] as String?) ?? 'member',
              meals: n('meals'),
              deposits: n('deposits'),
              cost: n('cost'),
              balance: n('balance'),
              avatarUrl: avatars[map['user_id'] as String],
            );
          }(),
      ];
    } catch (error) {
      throw _map(error);
    }
  }

  @override
  Future<bool> monthClosed(String messId, DateTime month) async {
    try {
      final rows = await _client
          .from('accounting_months')
          .select('status')
          .eq('mess_id', messId)
          .eq('year', month.year)
          .eq('month', month.month)
          .limit(1);
      if ((rows as List).isEmpty) return false;
      return (rows.first as Map)['status'] == 'closed';
    } catch (error) {
      throw _map(error);
    }
  }

  @override
  Future<void> setMonthStatus(
    String messId,
    DateTime month,
    bool closed,
  ) async {
    try {
      await _client.rpc(
        'set_month_status',
        params: {
          'p_mess_id': messId,
          'p_year': month.year,
          'p_month': month.month,
          'p_status': closed ? 'closed' : 'open',
        },
      );
    } catch (error) {
      throw _map(error);
    }
  }

  @override
  Future<void> removeMember(String messId, String userId) async {
    try {
      await _client.rpc(
        'remove_member',
        params: {'p_mess_id': messId, 'p_user_id': userId},
      );
    } catch (error) {
      throw _map(error);
    }
  }

  @override
  Future<void> setMemberRole(String messId, String userId, String role) async {
    try {
      await _client.rpc(
        'set_member_role',
        params: {'p_mess_id': messId, 'p_user_id': userId, 'p_role': role},
      );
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
  Future<List<AccountEntry>> history(String messId) async => const [];

  @override
  Future<void> deleteEntry(String table, String id) async => addCalls++;

  @override
  Future<List<MemberBalance>> memberBalances(
    String messId,
    DateTime month,
  ) async => const [];

  @override
  Future<bool> monthClosed(String messId, DateTime month) async => false;

  @override
  Future<void> setMonthStatus(
    String messId,
    DateTime month,
    bool closed,
  ) async => addCalls++;

  @override
  Future<void> removeMember(String messId, String userId) async => addCalls++;

  @override
  Future<void> setMemberRole(String messId, String userId, String role) async =>
      addCalls++;

  @override
  Future<void> addMeal({
    required String messId,
    required String userId,
    required double quantity,
    required DateTime date,
  }) async => addCalls++;

  @override
  Future<void> addMeals({
    required String messId,
    required List<MealInput> meals,
    required DateTime date,
  }) async => addCalls += meals.where((m) => m.total > 0).length;

  @override
  Future<void> addBazar({
    required String messId,
    required double amount,
    String? note,
    String? buyerId,
    bool depositAsBuyer = false,
    required DateTime date,
  }) async => addCalls++;

  @override
  Future<void> addDeposit({
    required String messId,
    required String userId,
    required double amount,
    String? note,
    required DateTime date,
  }) async => addCalls++;

  @override
  Future<void> addExpense({
    required String messId,
    required double amount,
    required String category,
    List<String> shareUserIds = const [],
    required DateTime date,
  }) async => addCalls++;

  List<MessNotification> notificationRows = const [];

  @override
  Future<List<MessNotification>> notifications(String messId) async =>
      notificationRows;
}
