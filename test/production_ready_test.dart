import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mealkhata/features/accounts/data/supabase_accounts_repository.dart';
import 'package:mealkhata/features/accounts/domain/accounts.dart';
import 'package:mealkhata/features/accounts/presentation/accounts_controller.dart';
import 'package:mealkhata/features/accounts/presentation/add_entry_screen.dart';
import 'package:mealkhata/features/mess/data/mock_mess_repository.dart';
import 'package:mealkhata/features/mess/domain/mess.dart';
import 'package:mealkhata/features/mess/presentation/mess_controller.dart';
import 'package:mealkhata/core/avatar_validation.dart';
import 'package:mealkhata/core/error_log.dart';
import 'package:mealkhata/core/retry.dart';
import 'package:mealkhata/features/accounts/presentation/history_report_screens.dart';
import 'package:mealkhata/core/widgets/jelly_delete.dart';
import 'package:mealkhata/features/auth/data/mock_auth_repository.dart';
import 'package:mealkhata/features/auth/presentation/auth_controller.dart';
import 'package:mealkhata/features/auth/presentation/auth_header.dart';
import 'package:mealkhata/features/auth/presentation/login_screen.dart';
import 'package:mealkhata/features/mess/presentation/mess_members_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FlakyAccountsRepository extends MockAccountsRepository {
  bool fail = false;

  @override
  Future<DashboardSummary> summary(
    String messId,
    DateTime month, {
    String? periodId,
  }) async {
    if (fail) throw const AccountsFailure('network down');
    return value;
  }

  @override
  Future<DetailedMonth> detailedMonth(
    String messId,
    DateTime month, {
    String? periodId,
  }) async {
    if (fail) throw const AccountsFailure('network down');
    return detailedValue;
  }

  @override
  Future<List<MemberBalance>> memberBalances(
    String messId,
    DateTime month, {
    String? periodId,
  }) async {
    if (fail) throw const AccountsFailure('network down');
    return const [
      MemberBalance(
        userId: 'u1',
        name: 'রাফি',
        role: 'manager',
        meals: 10,
        deposits: 1000,
        cost: 800,
        balance: 200,
      ),
    ];
  }
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('offline fallback shows last summary, detailed and balances', () async {
    final repository = _FlakyAccountsRepository()
      ..value = const DashboardSummary(messBalance: 500, totalDeposits: 3000)
      ..detailedValue = DetailedMonth(
        deposits: [
          DepositEntry(
            id: 'd1',
            userId: 'u1',
            name: 'রাফি',
            amount: 1000,
            date: DateTime(2026, 12, 5),
          ),
        ],
      );
    final controller = AccountsController(repository);

    await controller.loadSummary('m1');
    await controller.detailedMonth('m1');
    await controller.memberBalances('m1');
    expect(controller.isShowingCached, isFalse);

    repository.fail = true;
    await controller.loadSummary('m1');
    expect(controller.summary.messBalance, 500);
    expect(controller.summaryFromCache, isTrue);
    expect(controller.errorMessage, isNull);

    final detailed = await controller.detailedMonth('m1');
    expect(detailed.deposits.single.amount, 1000);
    expect(controller.detailedFromCache, isTrue);

    final balances = await controller.memberBalances('m1');
    expect(balances.single.balance, 200);
    expect(controller.balancesFromCache, isTrue);
  });

  test('no cache means the real error shows, nothing invented', () async {
    final repository = _FlakyAccountsRepository()..fail = true;
    final controller = AccountsController(repository);

    await controller.loadSummary('never-seen');
    expect(controller.summaryFromCache, isFalse);
    expect(controller.errorMessage, 'network down');
    expect(
      () => controller.detailedMonth('never-seen'),
      throwsA(isA<AccountsFailure>()),
    );
  });

  testWidgets('entry form: disabled reason + unsaved warning', (tester) async {
    tester.view.physicalSize = const Size(1080, 2600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final messController = MessController(MockMessRepository());
    final accountsController = AccountsController(MockAccountsRepository());
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => AddEntryScreen(
                  kind: EntryKind.deposit,
                  mess: const Mess(
                    id: 'mock-mess',
                    name: 'mess mela',
                    myRole: MessRole.manager,
                  ),
                  accountsController: accountsController,
                  messController: messController,
                ),
              ),
            ),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    // Amount empty: button disabled with the reason under it.
    expect(find.text('পরিমাণ দিন'), findsWidgets);

    await tester.enterText(find.byType(TextFormField).first, '500');
    await tester.pump();
    expect(find.text('মেম্বারের নাম সিলেক্ট করুন'), findsWidgets);

    // Back with unsaved input asks first; staying keeps the form.
    await tester.tap(find.byIcon(Icons.arrow_back));
    await tester.pumpAndSettle();
    expect(find.text('পরিবর্তন সংরক্ষণ হয়নি, বের হবেন?'), findsOneWidget);
    await tester.tap(find.text('থাকুন'));
    await tester.pumpAndSettle();
    expect(find.text('টাকা জমা করুন'), findsOneWidget);
  });

  testWidgets('add member: disabled reason + unsaved warning', (tester) async {
    tester.view.physicalSize = const Size(1080, 2600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final controller = MessController(MockMessRepository());
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => MessMembersScreen(
                  mess: const Mess(
                    id: 'mock-mess',
                    name: 'mess mela',
                    myRole: MessRole.manager,
                  ),
                  controller: controller,
                  initialTab: 1,
                ),
              ),
            ),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    expect(find.text('নাম লিখুন'), findsOneWidget);

    await tester.enterText(find.byType(TextField).first, 'Karim');
    await tester.pumpAndSettle();
    expect(find.text('নাম লিখুন'), findsNothing);

    await tester.ensureVisible(find.byIcon(Icons.arrow_back));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.arrow_back), warnIfMissed: true);
    await tester.pumpAndSettle();
    expect(find.text('পরিবর্তন সংরক্ষণ হয়নি, বের হবেন?'), findsOneWidget);
    await tester.tap(find.text('থাকুন'));
    await tester.pumpAndSettle();
    expect(find.text('মেম্বার যুক্ত করুন'), findsOneWidget);
  });

  test('retry backs off and succeeds on third try', () async {
    var attempts = 0;
    final delays = <Duration>[];
    final value = await withRetry(() async {
      attempts++;
      if (attempts < 3) throw StateError('flaky');
      return 42;
    }, sleeper: (d) async => delays.add(d));
    expect(value, 42);
    expect(attempts, 3);
    expect(delays, [
      const Duration(milliseconds: 400),
      const Duration(milliseconds: 800),
    ]);
  });

  test('avatar validation: type and 5MB size, Bengali errors', () {
    expect(
      AvatarValidation.validate(byteCount: 1000, extension: 'jpg'),
      isNull,
    );
    expect(
      AvatarValidation.validate(byteCount: 1000, extension: 'pdf'),
      contains('শুধু ছবি'),
    );
    expect(
      AvatarValidation.validate(
        byteCount: AvatarValidation.maxBytes + 1,
        extension: 'png',
      ),
      contains('5 MB'),
    );
  });

  test('error log records locally', () async {
    await ErrorLog.record(StateError('boom'), StackTrace.current);
    final rows = await ErrorLog.read();
    expect(rows, hasLength(1));
    expect(rows.single, contains('boom'));
  });

  testWidgets('history delete warns first, then waits for undo window', (
    tester,
  ) async {
    final repository = _HistoryRepository();
    final controller = AccountsController(repository);
    await tester.pumpWidget(
      MaterialApp(
        home: HistoryScreen(
          mess: const Mess(
            id: 'mock-mess',
            name: 'mess mela',
            myRole: MessRole.manager,
          ),
          accountsController: controller,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('বাজার — rafi'), findsOneWidget);

    // Warning popup first: cancel keeps the entry.
    await tester.tap(find.byIcon(Icons.delete_outline));
    await tester.pumpAndSettle();
    expect(find.text('মুছে ফেলবেন?'), findsOneWidget);
    await tester.tap(find.text('বাতিল'));
    await tester.pumpAndSettle();
    expect(find.text('বাজার — rafi'), findsOneWidget);
    expect(repository.addCalls, 0);

    // Confirm: hidden with undo snackbar.
    await tester.tap(find.byIcon(Icons.delete_outline));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'মুছে ফেলুন'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 400));
    // Jelly melt collapses it (still in tree, height ~0),
    // but not deleted yet; undo regrows it.
    expect(tester.getSize(find.byType(JellyDelete).first).height, lessThan(2));
    expect(find.text('ফিরিয়ে আনুন'), findsOneWidget);
    expect(repository.addCalls, 0);
    await tester.tap(find.text('ফিরিয়ে আনুন'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 900));
    expect(find.text('বাজার — rafi'), findsOneWidget);
    expect(
      tester.getSize(find.byType(JellyDelete).first).height,
      greaterThan(40),
    );
    expect(repository.addCalls, 0);
  });
  testWidgets('login scenic header + google sign-in button', (tester) async {
    tester.view.physicalSize = const Size(1080, 2600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final repository = MockAuthRepository();
    await tester.pumpWidget(
      MaterialApp(
        home: LoginScreen(controller: AuthController(repository)),
        routes: {
          '/dashboard': (_) =>
              const Scaffold(body: Center(child: Text('ড্যাশবোর্ড'))),
        },
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(AuthScenicHeader), findsOneWidget);
    expect(find.text('Google দিয়ে চালিয়ে যান'), findsOneWidget);
    await tester.tap(find.text('Google দিয়ে চালিয়ে যান'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(repository.googleSignInCalls, 1);
    expect(find.text('Google login শীঘ্রই যুক্ত হচ্ছে'), findsNothing);
    expect(find.text('ড্যাশবোর্ড'), findsOneWidget);
  });
}

class _HistoryRepository extends MockAccountsRepository {
  @override
  Future<List<AccountEntry>> history(
    String messId,
    DateTime month, {
    String? periodId,
  }) async => const [
    AccountEntry(
      id: 'e1',
      table: 'bazar_entries',
      title: 'বাজার',
      amount: 500,
      date: '2026-12-05',
      memberName: 'rafi',
    ),
  ];
}
