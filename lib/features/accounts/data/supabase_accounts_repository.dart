import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/network_error.dart';
import '../../../core/utils/amount_format.dart';
import '../domain/accounts.dart';
import '../domain/notification_display.dart';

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
    // Duplicate meal (once per member per date). Check the
    // PostgrestException fields too: its toString does not
    // always carry the code/constraint name, and this used to
    // surface as the generic failure text.
    final pgCode = error is PostgrestException ? error.code : null;
    final pgText = error is PostgrestException
        ? '${error.message} ${error.details} ${error.hint}'
        : text;
    if (pgText.contains('meal_entries_once_per_day') ||
        text.contains('meal_entries_once_per_day') ||
        ((pgCode == '23505' ||
                pgText.contains('duplicate key') ||
                pgText.contains('unique constraint')) &&
            pgText.contains('meal'))) {
      return const AccountsFailure(
        'এই তারিখের মিল ইতোমধ্যে তোলা হয়েছে। একদিনে দুইবার '
        'মিল যোগ হবে না — বদলাতে মাসের বিস্তারিত হিসাব থেকে '
        'এডিট করুন।',
      );
    }
    if (text.contains('month_closed')) {
      return const AccountsFailure('বন্ধ মাসের হিসাব বদলানো যাবে না।');
    }
    if ((pgCode == '23505' || pgText.contains('duplicate key')) &&
        pgText.contains('bazar_duties')) {
      return const AccountsFailure(
        'এই তারিখে এই সদস্যের বাজার ডিউটি ইতোমধ্যে আছে। '
        'একই দিনে একজনের দুইবার ডিউটি হবে না।',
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
    final detail = pgText.trim();
    return AccountsFailure(
      detail.isEmpty
          ? 'কিছু একটা সমস্যা হয়েছে। আবার চেষ্টা করুন।'
          : 'কিছু একটা সমস্যা হয়েছে: $detail',
    );
  }

  /// The per-period RPCs ship in their own migration. Until it
  /// lands, viewing a closed period must say so plainly instead
  /// of failing generically or showing zeros.
  static const String periodRpcMissingMessage =
      'বন্ধ মাস দেখার database update হয়নি। '
      'কিছুক্ষণ পরে আবার চেষ্টা করুন।';

  bool _isMissingPeriodRpc(Object error) {
    final text = error.toString();
    return text.contains('dashboard_summary_period') ||
        text.contains('member_balances_period') ||
        text.contains('period_migration_missing') ||
        text.contains('PGRST202') ||
        text.contains('42883') ||
        text.contains('Could not find the function');
  }

  AccountsFailure _mapPeriod(Object error) => _isMissingPeriodRpc(error)
      ? const AccountsFailure(periodRpcMissingMessage)
      : _map(error);

  @override
  Future<List<AccountingPeriod>> periods(String messId) async {
    try {
      final rows = await _client
          .from('accounting_periods')
          .select('id, mess_id, start_date, end_date, closed_at, status')
          .eq('mess_id', messId)
          .order('start_date', ascending: false);
      return [
        for (final row in rows as List)
          AccountingPeriod.fromJson(Map<String, dynamic>.from(row as Map)),
      ];
    } catch (error) {
      throw _map(error);
    }
  }

  @override
  Future<DashboardSummary> summary(
    String messId,
    DateTime month, {
    String? periodId,
  }) async {
    try {
      final result = periodId != null
          ? await _client.rpc(
              'dashboard_summary_period',
              params: {'p_mess_id': messId, 'p_period_id': periodId},
            )
          : await _client.rpc(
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
      throw periodId != null ? _mapPeriod(error) : _map(error);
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
  Future<Set<String>> mealUserIdsOnDate(String messId, DateTime date) async {
    try {
      // Period-scoped: a new accounting period may reuse the
      // same calendar date; only meals in the OPEN period lock
      // the date. Fall back to date-only pre-00013.
      String? periodId;
      try {
        final pid = await _client.rpc(
          'current_period_id',
          params: {'p_mess_id': messId},
        );
        if (pid is String && pid.isNotEmpty) periodId = pid;
      } catch (_) {}
      var query = _client
          .from('meal_entries')
          .select('user_id')
          .eq('mess_id', messId)
          .eq('entry_date', _date(date));
      if (periodId != null) query = query.eq('period_id', periodId);
      final rows = await query;
      return {for (final row in rows) row['user_id'] as String};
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
  Future<void> updateMealEntry({
    required String entryId,
    required double breakfast,
    required double lunch,
    required double dinner,
  }) async {
    try {
      await _client
          .from('meal_entries')
          .update({
            'breakfast': breakfast,
            'lunch': lunch,
            'dinner': dinner,
            'quantity': breakfast + lunch + dinner,
          })
          .eq('id', entryId);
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
    // খালি share মানে server-এ সবার মধ্যে ভাগ — কাউকে
    // সিলেক্ট না করলে খরচ যোগই হবে না।
    if (shareUserIds.isEmpty) {
      throw const AccountsFailure('কমপক্ষে একজন সদস্য সিলেক্ট করুন');
    }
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
          .order('id', ascending: false)
          .limit(100);
      final maps = [
        for (final row in rows) Map<String, dynamic>.from(row as Map),
      ];
      // Actor names for the detail sheet, best-effort: the feed
      // must still load if this lookup fails.
      final actorIds = {
        for (final map in maps)
          if (map['actor_id'] is String) map['actor_id'] as String,
      }.toList();
      if (actorIds.isNotEmpty) {
        try {
          final profiles = await _client
              .from('profiles')
              .select('id, full_name')
              .inFilter('id', actorIds);
          final names = {
            for (final p in profiles as List)
              (p as Map)['id'] as String: p['full_name'] as String?,
          };
          for (final map in maps) {
            map['actor_name'] = names[map['actor_id']];
          }
        } catch (_) {
          // Names are decoration; rows still display.
        }
      }
      // Repairs legacy rows whose title is a raw date/amount
      // and whose kind never left the 'notice' default.
      final rows2 = [for (final map in maps) normalizeNotificationRow(map)];
      // Latest on top, always: rows inserted in the same
      // second share created_at, so id breaks the tie.
      rows2.sort((a, b) {
        final byTime = b.createdAt.compareTo(a.createdAt);
        return byTime != 0 ? byTime : b.id.compareTo(a.id);
      });
      return rows2;
    } catch (error) {
      throw _map(error);
    }
  }

  /// The bazar-duty confirm columns ship in their own
  /// migration. Until it lands, reads fall back to the legacy
  /// columns and confirm actions say so plainly instead of
  /// failing generically.
  static const String bazarDutyConfirmMissingMessage =
      'বাজার নিশ্চিত করার database update হয়নি। '
      'কিছুক্ষণ পরে আবার চেষ্টা করুন।';

  static const String bazarDutyAmountMissingMessage =
      'টাকার পরিমাণ সেভ করার database update হয়নি। '
      'পরিমাণ ছাড়া ডিউটি দিন, অথবা কিছুক্ষণ পরে আবার চেষ্টা করুন।';

  bool _isMissingColumn(Object error, String column) {
    final text = error.toString();
    return text.contains(column) &&
        (text.contains('PGRST204') ||
            text.contains('42703') ||
            text.contains('Could not find') ||
            text.contains('does not exist'));
  }

  bool _isMissingDutyStatusColumn(Object error) =>
      _isMissingColumn(error, 'status');

  /// Duty ids with a confirm/decide call already in flight.
  /// Static because the repository is const-constructed in
  /// several places; a double-tap must not run the transition
  /// (and the auto bazar entry) twice.
  static final Set<String> _dutyActionInFlight = {};

  Future<T> _guardDutyAction<T>(
    String dutyId,
    Future<T> Function() action,
  ) async {
    if (!_dutyActionInFlight.add(dutyId)) {
      throw const AccountsFailure('কাজটি হচ্ছে, একটু অপেক্ষা করুন।');
    }
    try {
      return await action();
    } finally {
      _dutyActionInFlight.remove(dutyId);
    }
  }

  /// Reads duty rows trying the richest column set first and
  /// dropping `bazar_amount`, then `status`, when the database
  /// does not have them yet. [build] runs one select with the
  /// given column list.
  Future<List<dynamic>> _selectDuties(
    Future<List<dynamic>> Function(String columns) build,
  ) async {
    const variants = [
      'id, mess_id, user_id, duty_date, note, status, bazar_amount, leftover_amount',
      'id, mess_id, user_id, duty_date, note, status, bazar_amount',
      'id, mess_id, user_id, duty_date, note, status',
      'id, mess_id, user_id, duty_date, note',
    ];
    for (var i = 0; i < variants.length; i++) {
      try {
        return await build(variants[i]);
      } catch (error) {
        final missing =
            _isMissingColumn(error, 'leftover_amount') ||
            _isMissingColumn(error, 'bazar_amount') ||
            _isMissingDutyStatusColumn(error);
        if (!missing || i == variants.length - 1) rethrow;
      }
    }
    return const [];
  }

  @override
  Future<List<BazarDuty>> bazarDutiesOn(String messId, DateTime date) async {
    try {
      final rows = await _selectDuties(
        (columns) => _client
            .from('bazar_duties')
            .select(columns)
            .eq('mess_id', messId)
            .eq('duty_date', _date(date))
            .order('created_at'),
      );
      final maps = [
        for (final row in rows) Map<String, dynamic>.from(row as Map),
      ];
      // Assignee names, best-effort like the notification feed:
      // the banner must still show if this lookup fails.
      final names = <String, String>{};
      final ids = {
        for (final map in maps)
          if (map['user_id'] is String) map['user_id'] as String,
      }.toList();
      if (ids.isNotEmpty) {
        try {
          final profiles = await _client
              .from('profiles')
              .select('id, full_name')
              .inFilter('id', ids);
          for (final p in profiles as List) {
            names[(p as Map)['id'] as String] =
                (p['full_name'] as String?) ?? '';
          }
        } catch (_) {
          // Names are decoration; duties still display.
        }
      }
      return [
        for (final map in maps)
          BazarDuty(
            id: map['id']?.toString() ?? '',
            userId: map['user_id']?.toString() ?? '',
            date: DateTime.tryParse(map['duty_date']?.toString() ?? '') ?? date,
            name: names[map['user_id']] ?? '',
            note: (map['note'] as String?)?.trim().isEmpty ?? true
                ? null
                : (map['note'] as String).trim(),
            status: (map['status'] as String?) ?? BazarDuty.statusPendingDuty,
            bazarAmount: (map['bazar_amount'] as num?)?.toDouble(),
            leftoverAmount: (map['leftover_amount'] as num?)?.toDouble(),
          ),
      ];
    } catch (error) {
      throw _map(error);
    }
  }

  @override
  Future<void> assignBazarDuty({
    required String messId,
    required String userId,
    required DateTime date,
    double? amount,
  }) async {
    try {
      final existing = await _client
          .from('bazar_duties')
          .select('id')
          .eq('mess_id', messId)
          .eq('user_id', userId)
          .eq('duty_date', _date(date))
          .limit(1);
      if ((existing as List).isNotEmpty) {
        throw const AccountsFailure(
          'এই তারিখে এই সদস্যের বাজার ডিউটি ইতোমধ্যে আছে। '
          'একই দিনে একজনের দুইবার ডিউটি হবে না।',
        );
      }
      await _client.from('bazar_duties').insert({
        'mess_id': messId,
        'user_id': userId,
        'duty_date': _date(date),
        // Only sent when set, so assigning without an amount
        // still works before the bazar_amount column exists;
        // with an amount a missing column fails plainly below
        // instead of silently dropping the টাকা নিয়ে যাবে.
        if (amount != null && amount > 0) 'bazar_amount': amount,
      });
    } on AccountsFailure {
      rethrow;
    } catch (error) {
      if (_isMissingColumn(error, 'bazar_amount')) {
        throw const AccountsFailure(bazarDutyAmountMissingMessage);
      }
      throw _map(error);
    }
  }

  /// One guarded status transition. The `.inFilter` on the
  /// current status makes a double-tap / already-decided duty
  /// update zero rows instead of flipping a decided duty;
  /// zero rows is reported, never silently "done". The
  /// timestamps/decider are stamped by the database trigger,
  /// and notifications are inserted there too (clients have
  /// no insert policy on `mess_notifications`).
  /// Returns the updated row, or null when zero rows matched.
  Future<Map<String, dynamic>?> _transitionBazarDuty(
    String dutyId, {
    required List<String> fromStatuses,
    required String toStatus,
    required String notAllowedMessage,
  }) async {
    try {
      final rows = await _client
          .from('bazar_duties')
          .update({'status': toStatus})
          .eq('id', dutyId)
          .inFilter('status', fromStatuses)
          .select(
            'id, mess_id, user_id, duty_date, note, status, bazar_amount, leftover_amount',
          );
      if ((rows as List).isEmpty) return null;
      return Map<String, dynamic>.from(rows.first as Map);
    } catch (caught) {
      var error = caught;
      if (_isMissingColumn(error, 'bazar_amount') ||
          _isMissingColumn(error, 'leftover_amount')) {
        // Amount column not live yet: retry the transition
        // without reading it back (no auto entry then).
        try {
          final rows = await _client
              .from('bazar_duties')
              .update({'status': toStatus})
              .eq('id', dutyId)
              .inFilter('status', fromStatuses)
              .select('id, mess_id, user_id, duty_date, note, status');
          if ((rows as List).isEmpty) return null;
          return Map<String, dynamic>.from(rows.first as Map);
        } catch (retryError) {
          error = retryError;
        }
      }
      if (_isMissingDutyStatusColumn(error)) {
        throw const AccountsFailure(bazarDutyConfirmMissingMessage);
      }
      final text = error.toString();
      if (text.contains('bazar_duty_transition') ||
          text.contains('row-level security') ||
          text.contains('42501')) {
        throw AccountsFailure(notAllowedMessage);
      }
      // A server trigger (migration 00016) adds the bazar
      // entry inside the approval update; if that insert is
      // refused (e.g. no open period) the whole approval
      // rolls back and the manager must hear why.
      throw _map(error);
    }
  }

  Future<Map<String, dynamic>?> _fetchDuty(String dutyId) async {
    final rows = await _selectDuties(
      (columns) =>
          _client.from('bazar_duties').select(columns).eq('id', dutyId),
    );
    if (rows.isEmpty) return null;
    return Map<String, dynamic>.from(rows.first as Map);
  }

  /// Adds the duty's bazar_amount as one bazar entry for the
  /// assignee, unless it is already there. "Already there" is
  /// an entry carrying the [BazarDuty.entryNoteFor] marker
  /// (added by an earlier approve, or by the migration-00016
  /// server trigger inside the approval update), or a same
  /// mess/buyer/date/amount entry the manager added by hand.
  /// Only the manager who won the guarded transition calls
  /// this, so two simultaneous approvals cannot both insert;
  /// after migration 00016 a unique index on
  /// `bazar_entries.bazar_duty_id` makes it atomic as well.
  Future<void> _ensureDutyBazarEntry(Map<String, dynamic> duty) async {
    final gross = (duty['bazar_amount'] as num?)?.toDouble() ?? 0;
    final leftover = (duty['leftover_amount'] as num?)?.toDouble() ?? 0;
    final amount = (gross - leftover).clamp(0, double.infinity);
    if (amount <= 0) return;
    final dutyId = duty['id'].toString();
    final messId = duty['mess_id'].toString();
    final buyerId = duty['user_id'].toString();
    final entryDate = duty['duty_date'].toString();
    final marker = BazarDuty.entryNoteFor(dutyId);
    try {
      final marked = await _client
          .from('bazar_entries')
          .select('id')
          .eq('mess_id', messId)
          .eq('note', marker)
          .limit(1);
      if ((marked as List).isNotEmpty) return;
      final manual = await _client
          .from('bazar_entries')
          .select('id')
          .eq('mess_id', messId)
          .eq('buyer_id', buyerId)
          .eq('entry_date', entryDate)
          .eq('amount', amount)
          .limit(1);
      if ((manual as List).isNotEmpty) return;
      final row = {
        'mess_id': messId,
        'buyer_id': buyerId,
        'entry_date': entryDate,
        'amount': amount,
        'note': marker,
        'created_by': _uid,
      };
      try {
        await _client.from('bazar_entries').insert({
          ...row,
          'bazar_duty_id': dutyId,
        });
      } catch (error) {
        if (_isMissingColumn(error, 'bazar_duty_id')) {
          // Pre-00016 database: the note marker alone is the
          // once-only record.
          await _client.from('bazar_entries').insert(row);
        } else if (error.toString().contains('23505')) {
          // Unique bazar_duty_id: the server trigger (or a
          // racing approval) already added it. Done, once.
          return;
        } else {
          rethrow;
        }
      }
    } catch (error) {
      // The duty is already completed at this point; say so
      // plainly with the amount so the manager can add the
      // entry by hand instead of it vanishing silently.
      throw AccountsFailure(
        'অনুমোদন হয়েছে, কিন্তু ${formatAmount(amount)} টাকা '
        'বাজার খরচে যোগ হয়নি। হিসাব থেকে যোগ করে দিন।',
      );
    }
  }

  @override
  Future<void> requestBazarDutyConfirm(
    String dutyId, {
    double? leftoverAmount,
  }) => _guardDutyAction(dutyId, () async {
    if (leftoverAmount != null && leftoverAmount > 0) {
      try {
        await _client
            .from('bazar_duties')
            .update({'leftover_amount': leftoverAmount})
            .eq('id', dutyId);
      } catch (error) {
        if (_isMissingColumn(error, 'leftover_amount')) {
          throw const AccountsFailure(
            'বেঁচে যাওয়া টাকার সুবিধা এখনো চালু হয়নি। '
            'database update লাগবে।',
          );
        }
        throw _map(error);
      }
    }
    final row = await _transitionBazarDuty(
      dutyId,
      fromStatuses: const [
        BazarDuty.statusPendingDuty,
        BazarDuty.statusRejected,
      ],
      toStatus: BazarDuty.statusConfirmRequested,
      notAllowedMessage:
          'এই ডিউটির জন্য এখন নিশ্চিতকরণ চাওয়া যাবে না। '
          'তালিকা আবার খুলে দেখুন।',
    );
    if (row == null) {
      throw const AccountsFailure(
        'এই ডিউটির জন্য এখন নিশ্চিতকরণ চাওয়া যাবে না। '
        'তালিকা আবার খুলে দেখুন।',
      );
    }
  });

  @override
  Future<void> decideBazarDutyConfirm(String dutyId, {required bool approve}) =>
      _guardDutyAction(dutyId, () async {
        const notAllowed =
            'এই অনুরোধের সিদ্ধান্ত আগেই হয়ে গেছে, '
            'অথবা শুধু ম্যানেজার সিদ্ধান্ত দিতে পারবেন।';
        if (!approve) {
          final row = await _transitionBazarDuty(
            dutyId,
            fromStatuses: const [BazarDuty.statusConfirmRequested],
            toStatus: BazarDuty.statusRejected,
            notAllowedMessage: notAllowed,
          );
          if (row == null) throw const AccountsFailure(notAllowed);
          return;
        }
        // Approve. An already-completed duty is a no-op success:
        // its entry was added by whoever completed it, and adding
        // again here is exactly the double this must avoid.
        Map<String, dynamic>? duty;
        try {
          duty = await _fetchDuty(dutyId);
        } catch (error) {
          if (_isMissingDutyStatusColumn(error)) {
            throw const AccountsFailure(bazarDutyConfirmMissingMessage);
          }
          throw _map(error);
        }
        if (duty == null) throw const AccountsFailure(notAllowed);
        final status =
            (duty['status'] as String?) ?? BazarDuty.statusPendingDuty;
        if (status == BazarDuty.statusCompleted) return;
        if (status != BazarDuty.statusConfirmRequested) {
          throw const AccountsFailure(notAllowed);
        }
        final updated = await _transitionBazarDuty(
          dutyId,
          fromStatuses: const [BazarDuty.statusConfirmRequested],
          toStatus: BazarDuty.statusCompleted,
          notAllowedMessage: notAllowed,
        );
        if (updated == null) {
          // Another manager decided first. If they approved, they
          // own the auto entry; never add a second one here.
          final now = await _fetchDuty(dutyId).catchError((_) => null);
          if (now?['status'] == BazarDuty.statusCompleted) return;
          throw const AccountsFailure(notAllowed);
        }
        await _ensureDutyBazarEntry(updated);
      });

  @override
  Future<void> completeOfflineBazarDuty(
    String dutyId, {
    double? leftoverAmount,
  }) => _guardDutyAction(dutyId, () async {
    const notAllowed =
        'ফোন ছাড়া সদস্যের ডিউটি সম্পন্ন করা যায়নি। '
        'শুধু ম্যানেজার পারবেন, আর database update '
        '(migration 00034) চালু থাকতে হবে।';
    if (leftoverAmount != null && leftoverAmount > 0) {
      try {
        await _client
            .from('bazar_duties')
            .update({'leftover_amount': leftoverAmount})
            .eq('id', dutyId);
      } catch (error) {
        if (_isMissingColumn(error, 'leftover_amount')) {
          throw const AccountsFailure(
            'বেঁচে যাওয়া টাকার সুবিধা এখনো চালু হয়নি। '
            'database update লাগবে।',
          );
        }
        throw _map(error);
      }
    }
    Map<String, dynamic>? duty;
    try {
      duty = await _fetchDuty(dutyId);
    } catch (error) {
      if (_isMissingDutyStatusColumn(error)) {
        throw const AccountsFailure(bazarDutyConfirmMissingMessage);
      }
      throw _map(error);
    }
    if (duty == null) throw const AccountsFailure(notAllowed);
    final status = (duty['status'] as String?) ?? BazarDuty.statusPendingDuty;
    // Already completed: its entry was added then; never twice.
    if (status == BazarDuty.statusCompleted) return;
    final updated = await _transitionBazarDuty(
      dutyId,
      fromStatuses: const [
        BazarDuty.statusPendingDuty,
        BazarDuty.statusRejected,
        BazarDuty.statusConfirmRequested,
      ],
      toStatus: BazarDuty.statusCompleted,
      notAllowedMessage: notAllowed,
    );
    if (updated == null) {
      final now = await _fetchDuty(dutyId).catchError((_) => null);
      if (now?['status'] == BazarDuty.statusCompleted) return;
      throw const AccountsFailure(notAllowed);
    }
    await _ensureDutyBazarEntry(updated);
  });

  @override
  Future<void> updateEntryAmount(String table, String id, double amount) async {
    try {
      await _client.from(table).update({'amount': amount}).eq('id', id);
    } catch (error) {
      throw _map(error);
    }
  }

  /// Which period_id a period/month view filters by, or null
  /// to filter by the calendar month's date range instead.
  ///
  /// An explicitly picked period (e.g. a closed one sharing
  /// this calendar month) filters by period_id directly.
  /// Otherwise period-aware when migration 00013 is live and
  /// viewing the current month: the open period via
  /// current_period_id, so a period closed/started mid-month
  /// must not mix entries. Guarded: any failure of the
  /// current-period lookup falls back to dates.
  Future<String?> _filterPeriodId(
    String messId,
    DateTime month,
    String? periodId,
  ) async {
    if (periodId != null) return periodId;
    final now = DateTime.now();
    if (month.year != now.year || month.month != now.month) return null;
    try {
      final result = await _client.rpc(
        'current_period_id',
        params: {'p_mess_id': messId},
      );
      if (result is String && result.isNotEmpty) return result;
    } catch (_) {
      // Fall through to the calendar-month date range.
    }
    return null;
  }

  @override
  Future<DetailedMonth> detailedMonth(
    String messId,
    DateTime month, {
    String? periodId,
  }) async {
    try {
      final start = DateTime(month.year, month.month);
      final end = DateTime(month.year, month.month + 1);
      final filterPeriodId = await _filterPeriodId(messId, month, periodId);
      Future<List<Map<String, dynamic>>> load(
        String table,
        String columns,
      ) async {
        var query = _client.from(table).select(columns).eq('mess_id', messId);
        query = filterPeriodId != null
            ? query.eq('period_id', filterPeriodId)
            : query
                  .gte('entry_date', _date(start))
                  .lt('entry_date', _date(end));
        final rows = await query.order('entry_date', ascending: false);
        return [
          for (final row in rows as List) Map<String, dynamic>.from(row as Map),
        ];
      }

      // Four independent tables: one round-trip wave, not
      // four sequential waits (screen load speed, 2026-12-30).
      final loaded = await Future.wait([
        load(
          'meal_entries',
          'id, user_id, entry_date, quantity, breakfast, lunch, dinner',
        ),
        load('deposits', 'id, user_id, entry_date, amount, note'),
        load('bazar_entries', 'id, buyer_id, entry_date, amount, note'),
        load('expenses', 'id, entry_date, amount, category'),
      ]);
      final mealRows = loaded[0];
      final depositRows = loaded[1];
      final bazarRows = loaded[2];
      final expenseRows = loaded[3];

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
  Future<List<AccountEntry>> history(
    String messId,
    DateTime month, {
    String? periodId,
  }) async {
    try {
      // Same period/month filter as detailedMonth: a picked
      // period by period_id, the current month by its open
      // period, any other month by its date range. Never the
      // latest entries across all periods.
      final start = DateTime(month.year, month.month);
      final end = DateTime(month.year, month.month + 1);
      final filterPeriodId = await _filterPeriodId(messId, month, periodId);
      // Raw rows first, then one profiles lookup for all names
      // (no FK embed: entry tables point at auth.users).
      final raw = <(String, String, String, Map<String, dynamic>)>[];
      Future<void> load(
        String table,
        String title,
        String amountKey,
        String ownerKey,
      ) async {
        var query = _client
            .from(table)
            .select(
              table == 'meal_entries'
                  ? 'id, entry_date, $amountKey, $ownerKey, '
                        'breakfast, lunch, dinner'
                  : 'id, entry_date, $amountKey, $ownerKey',
            )
            .eq('mess_id', messId);
        query = filterPeriodId != null
            ? query.eq('period_id', filterPeriodId)
            : query
                  .gte('entry_date', _date(start))
                  .lt('entry_date', _date(end));
        final rows = await query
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

      await Future.wait([
        load('meal_entries', 'মিল', 'quantity', 'user_id'),
        load('bazar_entries', 'বাজার খরচ', 'amount', 'buyer_id'),
        load('deposits', 'জমা', 'amount', 'user_id'),
        load('expenses', 'অন্যান্য খরচ', 'amount', 'created_by'),
      ]);

      String? ownerOf(String table, Map<String, dynamic> map) =>
          (table == 'bazar_entries'
                  ? map['buyer_id']
                  : table == 'expenses'
                  ? map['created_by']
                  : map['user_id'])
              as String?;

      // Shared অন্যান্য খরচ: who the expense is split between,
      // so history shows everyone's share, not only the
      // creator's name.
      final shareUserIds = <String, List<String>>{};
      final expenseIds = [
        for (final (table, _, _, map) in raw)
          if (table == 'expenses') map['id'] as String,
      ];
      if (expenseIds.isNotEmpty) {
        try {
          final shareRows = await _client
              .from('expense_shares')
              .select('expense_id, user_id')
              .inFilter('expense_id', expenseIds);
          for (final row in shareRows as List) {
            final map = Map<String, dynamic>.from(row as Map);
            shareUserIds
                .putIfAbsent(map['expense_id'] as String, () => [])
                .add(map['user_id'] as String);
          }
        } catch (_) {
          // Shares are decoration here; history still loads.
        }
      }

      // An expense with NO share rows is split between ALL
      // active members (server rule) — history must name
      // everyone, not only the creator.
      if (expenseIds.any((id) => (shareUserIds[id] ?? const []).isEmpty)) {
        try {
          final memberRows = await _client
              .from('mess_members')
              .select('user_id')
              .eq('mess_id', messId)
              .eq('status', 'active');
          final allMemberIds = [
            for (final row in memberRows as List)
              (row as Map)['user_id'] as String,
          ];
          for (final id in expenseIds) {
            if ((shareUserIds[id] ?? const []).isEmpty) {
              shareUserIds[id] = allMemberIds;
            }
          }
        } catch (_) {
          // History still loads with creator name only.
        }
      }

      final ids = <String>{
        for (final (table, _, _, map) in raw)
          if (ownerOf(table, map) != null) ownerOf(table, map)!,
        for (final userIds in shareUserIds.values) ...userIds,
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
            breakfast: (map['breakfast'] as num?)?.toDouble(),
            lunch: (map['lunch'] as num?)?.toDouble(),
            dinner: (map['dinner'] as num?)?.toDouble(),
            shareNames: [
              for (final userId
                  in shareUserIds[map['id'] as String] ?? const <String>[])
                names[userId] ?? 'সদস্য',
            ],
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
    DateTime month, {
    String? periodId,
  }) async {
    try {
      final result = periodId != null
          ? await _client.rpc(
              'member_balances_period',
              params: {'p_mess_id': messId, 'p_period_id': periodId},
            )
          : await _client.rpc(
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
      throw periodId != null ? _mapPeriod(error) : _map(error);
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
  List<AccountingPeriod> periodsValue = const [];
  List<MemberBalance> balancesValue = const [];
  int addCalls = 0;
  DateTime? lastSummaryMonth;
  DateTime? lastDetailedMonth;
  DateTime? lastBalancesMonth;
  String? lastSummaryPeriodId;
  String? lastDetailedPeriodId;
  String? lastBalancesPeriodId;
  String? lastPeriodsMessId;

  /// History fixtures: [historyValue] is the calendar-month
  /// pool (the mock filters it to the asked month, like the
  /// real date-range query); [historyByPeriodId] holds each
  /// period's own entries, returned only for that period.
  List<AccountEntry> historyValue = const [];
  Map<String, List<AccountEntry>> historyByPeriodId = const {};
  String? lastHistoryMessId;
  DateTime? lastHistoryMonth;
  String? lastHistoryPeriodId;

  @override
  Future<List<AccountingPeriod>> periods(String messId) async {
    lastPeriodsMessId = messId;
    return periodsValue;
  }

  @override
  Future<DetailedMonth> detailedMonth(
    String messId,
    DateTime month, {
    String? periodId,
  }) async {
    lastDetailedMonth = month;
    lastDetailedPeriodId = periodId;
    return detailedValue;
  }

  @override
  Future<void> updateEntryAmount(
    String table,
    String id,
    double amount,
  ) async => addCalls++;

  @override
  Future<DashboardSummary> summary(
    String messId,
    DateTime month, {
    String? periodId,
  }) async {
    lastSummaryMonth = month;
    lastSummaryPeriodId = periodId;
    return value;
  }

  @override
  Future<List<AccountEntry>> history(
    String messId,
    DateTime month, {
    String? periodId,
  }) async {
    lastHistoryMessId = messId;
    lastHistoryMonth = month;
    lastHistoryPeriodId = periodId;
    if (periodId != null) return historyByPeriodId[periodId] ?? const [];
    return [
      for (final entry in historyValue)
        if (DateTime.tryParse(entry.date) case final date?
            when date.year == month.year && date.month == month.month)
          entry,
    ];
  }

  @override
  Future<void> deleteEntry(String table, String id) async => addCalls++;

  @override
  Future<List<MemberBalance>> memberBalances(
    String messId,
    DateTime month, {
    String? periodId,
  }) async {
    lastBalancesMonth = month;
    lastBalancesPeriodId = periodId;
    return balancesValue;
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

  String? lastUpdatedMealEntryId;
  List<double>? lastUpdatedMealValues;

  @override
  Future<void> updateMealEntry({
    required String entryId,
    required double breakfast,
    required double lunch,
    required double dinner,
  }) async {
    addCalls++;
    lastUpdatedMealEntryId = entryId;
    lastUpdatedMealValues = [breakfast, lunch, dinner];
  }

  Set<String> mealUserIdsValue = const {};

  @override
  Future<Set<String>> mealUserIdsOnDate(String messId, DateTime date) async =>
      mealUserIdsValue;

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
  }) async {
    if (shareUserIds.isEmpty) {
      throw const AccountsFailure('কমপক্ষে একজন সদস্য সিলেক্ট করুন');
    }
    addCalls++;
  }

  List<MessNotification> notificationRows = const [];

  @override
  Future<List<MessNotification>> notifications(String messId) async =>
      notificationRows;

  List<BazarDuty> bazarDutyRows = const [];
  String? lastBazarDutyMessId;
  DateTime? lastBazarDutyDate;

  @override
  Future<List<BazarDuty>> bazarDutiesOn(String messId, DateTime date) async {
    lastBazarDutyMessId = messId;
    lastBazarDutyDate = date;
    return bazarDutyRows;
  }

  final List<String> bazarDutyConfirmRequests = [];
  final List<(String, bool)> bazarDutyConfirmDecisions = [];

  /// Duties assigned through the mock: (messId, userId, amount).
  final List<(String, String, double?)> bazarDutyAssignments = [];

  /// Auto bazar entries added on approve: (dutyId, buyerId,
  /// amount). Once per duty, like the real repository.
  final List<(String, String, double)> bazarDutyEntriesAdded = [];

  @override
  Future<void> assignBazarDuty({
    required String messId,
    required String userId,
    required DateTime date,
    double? amount,
  }) async {
    bazarDutyAssignments.add((messId, userId, amount));
    bazarDutyRows = [
      ...bazarDutyRows,
      BazarDuty(
        id: 'duty-${bazarDutyAssignments.length}',
        userId: userId,
        date: date,
        bazarAmount: amount,
      ),
    ];
  }

  @override
  Future<void> requestBazarDutyConfirm(
    String dutyId, {
    double? leftoverAmount,
  }) async {
    bazarDutyConfirmRequests.add(dutyId);
    bazarDutyRows = [
      for (final duty in bazarDutyRows)
        duty.id == dutyId
            ? duty.copyWith(
                status: BazarDuty.statusConfirmRequested,
                leftoverAmount: leftoverAmount,
              )
            : duty,
    ];
  }

  @override
  Future<void> decideBazarDutyConfirm(
    String dutyId, {
    required bool approve,
  }) async {
    bazarDutyConfirmDecisions.add((dutyId, approve));
    if (approve) {
      for (final duty in bazarDutyRows) {
        if (duty.id == dutyId &&
            duty.hasAmount &&
            !duty.isCompleted &&
            !bazarDutyEntriesAdded.any((e) => e.$1 == dutyId)) {
          bazarDutyEntriesAdded.add((dutyId, duty.userId, duty.netBazarAmount));
        }
      }
    }
    bazarDutyRows = [
      for (final duty in bazarDutyRows)
        duty.id == dutyId
            ? duty.copyWith(
                status: approve
                    ? BazarDuty.statusCompleted
                    : BazarDuty.statusRejected,
              )
            : duty,
    ];
  }

  final List<String> bazarDutyOfflineCompletions = [];

  @override
  Future<void> completeOfflineBazarDuty(
    String dutyId, {
    double? leftoverAmount,
  }) async {
    bazarDutyOfflineCompletions.add(dutyId);
    for (final duty in bazarDutyRows) {
      if (duty.id == dutyId &&
          duty.hasAmount &&
          !duty.isCompleted &&
          !bazarDutyEntriesAdded.any((e) => e.$1 == dutyId)) {
        final net = (duty.bazarAmount! - (leftoverAmount ?? 0)).clamp(
          0,
          double.infinity,
        );
        bazarDutyEntriesAdded.add((dutyId, duty.userId, net.toDouble()));
      }
    }
    bazarDutyRows = [
      for (final duty in bazarDutyRows)
        duty.id == dutyId
            ? duty.copyWith(
                status: BazarDuty.statusCompleted,
                leftoverAmount: leftoverAmount,
              )
            : duty,
    ];
  }
}
