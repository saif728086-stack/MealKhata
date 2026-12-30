import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mealkhata/app/theme/app_colors.dart';
import 'package:mealkhata/app/theme/app_theme.dart';
import 'package:mealkhata/core/retry.dart';
import 'package:mealkhata/features/accounts/data/supabase_accounts_repository.dart';
import 'package:mealkhata/features/accounts/domain/accounts.dart';
import 'package:mealkhata/features/accounts/presentation/accounts_controller.dart';
import 'package:mealkhata/features/accounts/presentation/add_entry_screen.dart';
import 'package:mealkhata/features/auth/data/mock_auth_repository.dart';
import 'package:mealkhata/features/auth/presentation/auth_controller.dart';
import 'package:mealkhata/features/dashboard/presentation/dashboard_screen.dart';
import 'package:mealkhata/features/mess/data/mock_mess_repository.dart';
import 'package:mealkhata/features/mess/domain/mess.dart';
import 'package:mealkhata/features/mess/presentation/mess_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Every first-load call hangs forever, like a dead connection
/// where requests never answer (user report 2026-12-28).
class _HangingMessRepository extends MockMessRepository {
  int myMessesCalls = 0;
  int membersCalls = 0;

  @override
  Future<void> claimOfflineMemberships() => Completer<void>().future;

  @override
  Future<List<Mess>> myMesses() {
    myMessesCalls++;
    return Completer<List<Mess>>().future;
  }

  @override
  Future<Mess?> pendingRequest() => Completer<Mess?>().future;

  @override
  Future<List<MessMember>> members(String messId) {
    membersCalls++;
    return Completer<List<MessMember>>().future;
  }
}

/// Mess loads instantly; only the dashboard sections hang.
class _LoadedMessRepository extends _HangingMessRepository {
  @override
  Future<void> claimOfflineMemberships() async {}

  @override
  Future<List<Mess>> myMesses() async => const [
    Mess(id: 'm1', name: 'mess mela', myRole: MessRole.manager),
  ];

  @override
  Future<Mess?> pendingRequest() async => null;
}

class _HangingAccountsRepository extends MockAccountsRepository {
  int summaryCalls = 0;
  int balancesCalls = 0;

  @override
  Future<DashboardSummary> summary(
    String messId,
    DateTime month, {
    String? periodId,
  }) {
    summaryCalls++;
    return Completer<DashboardSummary>().future;
  }

  @override
  Future<List<MemberBalance>> memberBalances(
    String messId,
    DateTime month, {
    String? periodId,
  }) {
    balancesCalls++;
    return Completer<List<MemberBalance>>().future;
  }
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('first-load budget: short first try, longer last try', () {
    // Cold start must not declare false offline after 700ms:
    // the last attempt gets 3s before the error state shows.
    final stage =
        firstLoadAttemptTimeout +
        firstLoadBaseDelay +
        firstLoadLastAttemptTimeout;
    expect(stage, const Duration(milliseconds: 12300));
  });

  testWidgets('hanging claim + mess load reaches error buttons fast', (
    tester,
  ) async {
    final repository = _HangingMessRepository();
    final controller = MessController(repository);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: DashboardScreen(
          authController: AuthController(MockAuthRepository()),
          messController: controller,
          accountsController: AccountsController(MockAccountsRepository()),
        ),
      ),
    );
    await tester.pump();
    // 700ms attempt + 100ms backoff + 3s last attempt, and
    // the hanging claim must not add anything on top. Before
    // that budget ends there is no false offline error.
    await tester.pump(const Duration(milliseconds: 5000));
    await tester.pump();
    expect(find.text('ইন্টারনেট সংযোগ নেই'), findsNothing);
    expect(find.text('তথ্য আনা যায়নি'), findsNothing);
    await tester.pump(const Duration(milliseconds: 7600));
    await tester.pump();
    // A hang/timeout is not "no network": generic title.
    expect(find.text('তথ্য আনা যায়নি'), findsOneWidget);
    expect(find.text('আবার চেষ্টা করুন'), findsOneWidget);
    expect(find.text('সর্বশেষ ডিটেইলস'), findsOneWidget);
    expect(controller.hasLoadedMesses, isTrue);
    expect(repository.myMessesCalls, 2);
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump();
    // Unmount so the live-refresh timer is disposed.
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('summary, balances and members fail in parallel, not serial', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final messRepository = _LoadedMessRepository();
    final messController = MessController(messRepository);
    final accountsRepository = _HangingAccountsRepository();
    final accountsController = AccountsController(accountsRepository);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: DashboardScreen(
          authController: AuthController(MockAuthRepository()),
          messController: messController,
          accountsController: accountsController,
        ),
      ),
    );
    await tester.pump();
    // One parallel stage, not three sequential stages.
    await tester.pump(const Duration(milliseconds: 12400));
    await tester.pump();
    expect(find.text('হিসাব আনা যায়নি'), findsOneWidget);
    expect(accountsController.summaryErrorMessage, isNotNull);
    expect(accountsController.balancesErrorMessage, isNotNull);
    expect(messController.hasLoadedMembers, isTrue);
    expect(accountsRepository.summaryCalls, 2);
    expect(accountsRepository.balancesCalls, 2);
    expect(messRepository.membersCalls, 2);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('disabled entry submit is solid orange, reset form is clean', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: AddEntryScreen(
          kind: EntryKind.expense,
          mess: const Mess(
            id: 'm1',
            name: 'mess mela',
            myRole: MessRole.manager,
          ),
          accountsController: AccountsController(MockAccountsRepository()),
          messController: MessController(MockMessRepository()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    FilledButton submitButton() => tester.widget<FilledButton>(
      find.ancestor(
        of: find.text('খরচ যুক্ত করুন'),
        matching: find.byType(FilledButton),
      ),
    );

    // Solid orange with white text, reason below; tap shows
    // the reason instead of doing nothing.
    expect(submitButton().onPressed, isNotNull);
    expect(
      submitButton().style?.backgroundColor?.resolve({WidgetState.disabled}),
      AppColors.primary,
    );
    expect(
      submitButton().style?.foregroundColor?.resolve({WidgetState.disabled}),
      Colors.white,
    );
    expect(find.text('পরিমাণ দিন'), findsWidgets);
    expect(find.text('সঠিক পরিমাণ দিন'), findsNothing);

    // Save one entry, then আরও যোগ করুন for a fresh form.
    await tester.enterText(find.byType(TextFormField).at(1), '500');
    await tester.pump();
    expect(submitButton().onPressed, isNotNull);
    await tester.ensureVisible(find.text('খরচ যুক্ত করুন'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('খরচ যুক্ত করুন'));
    await tester.pumpAndSettle();
    expect(find.text('হিসাব যোগ হয়েছে'), findsOneWidget);
    await tester.tap(find.text('আরো যোগ করুন'));
    await tester.pumpAndSettle();

    // Fresh form: no validation error on the cleared amount,
    // only the disabled reason under the solid orange button.
    expect(find.text('সঠিক পরিমাণ দিন'), findsNothing);
    expect(
      tester
          .widget<TextFormField>(find.byType(TextFormField).first)
          .controller
          ?.text,
      '',
    );
    expect(submitButton().onPressed, isNotNull);
    expect(find.text('পরিমাণ দিন'), findsWidgets);

    // Validation returns as soon as the user types again.
    await tester.enterText(find.byType(TextFormField).at(1), '0');
    await tester.pump();
    expect(find.text('সঠিক পরিমাণ দিন'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField).at(1), '700');
    await tester.pump();
    expect(find.text('সঠিক পরিমাণ দিন'), findsNothing);
    expect(submitButton().onPressed, isNotNull);
  });
}
