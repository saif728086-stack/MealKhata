import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/network_error.dart';
import '../domain/accounts.dart';

class SupabaseAccountsRepository implements AccountsRepository {
  const SupabaseAccountsRepository();

  SupabaseClient get _client => Supabase.instance.client;

  String get _uid => _client.auth.currentUser!.id;

  String _date(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';

  AccountsFailure _map(Object error) {
    if (isNetworkError(error)) {
      return const AccountsFailure(networkErrorMessage);
    }
    final text = error.toString();
    if (text.contains('bazar_first')) {
      return const AccountsFailure(
        'আগে বাজার যোগ করুন, তারপর মিল যোগ করা যাবে।',
      );
    }
    if (text.contains('no_open_period')) {
      return const AccountsFailure(
        'নতুন মাস শুরু করা হয়নি। ম্যানেজারকে নতুন মাস শুরু করতে বলুন।',
      );
    }
    if (text.contains('month_closed')) {
      return const AccountsFailure('এই মাসের হিসাব বন্ধ করা হয়েছে।');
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
  Future<void> updateEntryAmount(String table, String id, double amount) async {
    try {
      await _client.from(table).update({'amount': amount}).eq('id', id);
    } catch (error) {
      throw _map(error);
    }
  }

  @override
  Future<DetailedMonth> detailedMonth(String messId, DateTime month) async {
    try {
      final start = DateTime(month.year, month.month);
      final end = DateTime(month.year, month.month + 1);
      // Period-aware when migration 00013 is live and viewing the
      // current month: a period closed/started mid-month must not
      // mix entries. Guarded: any failure falls back to dates.
      String? periodId;
      final now = DateTime.now();
      if (month.year == now.year && month.month == now.month) {
        try {
          final result = await _client.rpc(
            'current_period_id',
            params: {'p_mess_id': messId},
          );
          if (result is String && result.isNotEmpty) periodId = result;
        } catch (_) {
          periodId = null;
        }
      }
      Future<List<Map<String, dynamic>>> load(
        String table,
        String columns,
      ) async {
        var query = _client.from(table).select(columns).eq('mess_id', messId);
        query = periodId != null
            ? query.eq('period_id', periodId)
            : query
                  .gte('entry_date', _date(start))
                  .lt('entry_date', _date(end));
        final rows = await query.order('entry_date', ascending: false);
        return [
          for (final row in rows as List) Map<String, dynamic>.from(row as Map),
        ];
      }

      final mealRows = await load(
        'meal_entries',
        'id, user_id, entry_date, quantity, breakfast, lunch, dinner',
      );
      final depositRows = await load(
        'deposits',
        'id, user_id, entry_date, amount, note',
      );
      final bazarRows = await load(
        'bazar_entries',
        'id, buyer_id, entry_date, amount, note',
      );
      final expenseRows = await load(
        'expenses',
        'id, entry_date, amount, category',
      );

      final shareRows = <Map<String, dynamic>>[];
      if (expenseRows.isNotEmpty) {
        final rows = await _client
            .from('expense_shares')
            .select('expense_id, user_id')
            .inFilter('expense_id', [for (final r in expenseRows) r['id']]);
        shareRows.addAll([
          for (final row in rows as List) Map<String, dynamic>.from(row as Map),
        ]);
      }

      final ids = <String>{
        for (final r in mealRows) r['user_id'] as String,
        for (final r in depositRows) r['user_id'] as String,
        for (final r in bazarRows) r['buyer_id'] as String,
        for (final r in shareRows) r['user_id'] as String,
      };
      final names = <String, String>{};
      if (ids.isNotEmpty) {
        final profiles = await _client
            .from('profiles')
            .select('id, full_name')
            .inFilter('id', ids.toList());
        for (final profile in profiles) {
          names[profile['id'] as String] =
              (profile['full_name'] as String?) ?? '';
        }
      }
      String nameOf(Object? id) => names[id] ?? 'সদস্য';
      double n(Map<String, dynamic> r, String k) =>
          (r[k] as num?)?.toDouble() ?? 0;
      DateTime d(Map<String, dynamic> r) =>
          DateTime.parse(r['entry_date'] as String);

      return DetailedMonth(
        meals: [
          for (final r in mealRows)
            MealDayEntry(
              id: r['id'] as String,
              userId: r['user_id'] as String,
              name: nameOf(r['user_id']),
              date: d(r),
              breakfast: n(r, 'breakfast'),
              lunch: n(r, 'lunch'),
              dinner: n(r, 'dinner'),
              quantity: n(r, 'quantity'),
            ),
        ],
        deposits: [
          for (final r in depositRows)
            DepositEntry(
              id: r['id'] as String,
              userId: r['user_id'] as String,
              name: nameOf(r['user_id']),
              amount: n(r, 'amount'),
              date: d(r),
              note: r['note'] as String?,
            ),
        ],
        bazars: [
          for (final r in bazarRows)
            BazarEntry(
              id: r['id'] as String,
              buyerId: r['buyer_id'] as String,
              buyerName: nameOf(r['buyer_id']),
              amount: n(r, 'amount'),
              date: d(r),
              note: r['note'] as String?,
            ),
        ],
        expenses: [
          for (final r in expenseRows)
            () {
              final shares = [
                for (final s in shareRows)
                  if (s['expense_id'] == r['id']) s['user_id'] as String,
              ];
              return ExpenseEntry(
                id: r['id'] as String,
                amount: n(r, 'amount'),
                category: (r['category'] as String?) ?? 'অন্যান্য',
                date: d(r),
                shareUserIds: shares,
                shareNames: [for (final id in shares) nameOf(id)],
              );
            }(),
        ],
      );
    } catch (error) {
      throw _map(error);
    }
  }

  @override
  Future<List<AccountEntry>> history(String messId) async {
    try {
      // Raw rows first, then one profiles lookup for all names
      // (no FK embed: entry tables point at auth.users).
      final raw = <(String, String, String, Map<String, dynamic>)>[];
      Future<void> load(
        String table,
        String title,
        String amountKey,
        String ownerKey,
      ) async {
        final rows = await _client
            .from(table)
            .select('id, entry_date, $amountKey, $ownerKey')
            .eq('mess_id', messId)
            .order('entry_date', ascending: false)
            .limit(50);
        for (final row in rows as List) {
          raw.add((
            table,
            title,
            amountKey,
            Map<String, dynamic>.from(row as Map),
          ));
        }
      }

      await load('meal_entries', 'মিল', 'quantity', 'user_id');
      await load('bazar_entries', 'বাজার খরচ', 'amount', 'buyer_id');
      await load('deposits', 'জমা', 'amount', 'user_id');
      await load('expenses', 'অন্যান্য খরচ', 'amount', 'created_by');

      String? ownerOf(String table, Map<String, dynamic> map) =>
          (table == 'bazar_entries'
                  ? map['buyer_id']
                  : table == 'expenses'
                  ? map['created_by']
                  : map['user_id'])
              as String?;

      final ids = <String>{
        for (final (table, _, _, map) in raw)
          if (ownerOf(table, map) != null) ownerOf(table, map)!,
      };
      final names = <String, String>{};
      if (ids.isNotEmpty) {
        final profiles = await _client
            .from('profiles')
            .select('id, full_name')
            .inFilter('id', ids.toList());
        for (final profile in profiles) {
          names[profile['id'] as String] =
              (profile['full_name'] as String?) ?? '';
        }
      }

      final entries = [
        for (final (table, title, amountKey, map) in raw)
          AccountEntry(
            id: map['id'] as String,
            table: table,
            title: title,
            amount: (map[amountKey] as num).toDouble(),
            date: map['entry_date'] as String,
            memberName: names[ownerOf(table, map)] ?? 'সদস্য',
          ),
      ];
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
  DetailedMonth detailedValue = const DetailedMonth();
  int addCalls = 0;
  DateTime? lastSummaryMonth;
  DateTime? lastDetailedMonth;
  DateTime? lastBalancesMonth;

  @override
  Future<DetailedMonth> detailedMonth(String messId, DateTime month) async {
    lastDetailedMonth = month;
    return detailedValue;
  }

  @override
  Future<void> updateEntryAmount(
    String table,
    String id,
    double amount,
  ) async => addCalls++;

  @override
  Future<DashboardSummary> summary(String messId, DateTime month) async {
    lastSummaryMonth = month;
    return value;
  }

  @override
  Future<List<AccountEntry>> history(String messId) async => const [];

  @override
  Future<void> deleteEntry(String table, String id) async => addCalls++;

  @override
  Future<List<MemberBalance>> memberBalances(
    String messId,
    DateTime month,
  ) async {
    lastBalancesMonth = month;
    return const [];
  }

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
