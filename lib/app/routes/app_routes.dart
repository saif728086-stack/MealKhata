import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/config/supabase_config.dart';
import '../../core/widgets/logo_ring_refresh.dart';

import '../../features/auth/presentation/auth_controller.dart';
import '../../features/auth/presentation/forgot_password_screen.dart';
import '../../features/auth/presentation/login_screen.dart';
import '../../features/auth/presentation/register_screen.dart';
import '../../features/dashboard/presentation/dashboard_screen.dart';
import '../../features/mess/presentation/create_mess_screen.dart';
import '../../features/mess/presentation/join_mess_screen.dart';
import '../../features/mess/domain/mess.dart';
import '../../features/mess/presentation/mess_controller.dart';
import '../../features/accounts/presentation/accounts_controller.dart';
import '../../features/accounts/presentation/add_entry_screen.dart';
import '../../features/accounts/presentation/history_report_screens.dart';
import '../../features/accounts/presentation/detailed_account_screen.dart';
import '../../features/community/presentation/community_screens.dart';
import '../../features/auth/presentation/profile_screen.dart';
import '../../features/mess/presentation/manager_panel_screen.dart';
import '../../features/mess/presentation/meal_request_screen.dart';
import '../../features/mess/presentation/mess_members_screen.dart';
import '../../features/mess/presentation/mess_details_screen.dart';
import '../../features/mess/presentation/my_mess_screen.dart';
import '../../core/pending_invite.dart';
import '../../features/splash/presentation/splash_screen.dart';

/// Named routes for Mil Adda.
///
/// New screens get one route name here and one case in [onGenerateRoute],
/// so navigation stays in a single, easy-to-find place. The shared
/// [AuthController] and [MessController] are injected here into
/// their screens.
abstract final class AppRoutes {
  static const String splash = '/splash';

  /// Root route: no welcome page, straight to login.
  static const String home = '/';
  static const String login = '/login';
  static const String register = '/register';
  static const String forgotPassword = '/forgot-password';
  static const String dashboard = '/dashboard';
  static const String myMess = '/my-mess';
  static const String createMess = '/create-mess';
  static const String joinMess = '/join-mess';
  static const String messDetails = '/mess-details';
  static const String managerPanel = '/manager-panel';
  static const String profile = '/profile';
  static const String addEntry = '/add-entry';
  static const String history = '/history';
  static const String report = '/report';
  static const String detailedAccount = '/detailed-account';
  static const String chat = '/chat';
  static const String duty = '/duty';
  static const String notice = '/notice';
  static const String help = '/help';
  static const String notifications = '/notifications';
  static const String mealRequest = '/meal-request';
  static const String messMembers = '/mess-members';

  static Route<dynamic> Function(RouteSettings) onGenerateRoute(
    AuthController authController,
    MessController messController,
    AccountsController accountsController,
  ) {
    return (settings) {
      // Invite link: miladda://join/CODE arrives as route /join/CODE.
      final name = settings.name ?? '';
      if (name.startsWith('/join/')) {
        final code = Uri.decodeComponent(name.substring('/join/'.length));
        // Remember the code first: if the user still has to log in
        // or register (and confirm email), the join continues
        // automatically after login instead of losing the code.
        PendingInvite.save(code);
        // Session restore is async on cold start: wait for it
        // before deciding, or a signed-in user lands on login.
        return MaterialPageRoute<void>(
          settings: settings,
          builder: (_) => _InviteGate(
            code: code,
            authController: authController,
            messController: messController,
          ),
        );
      }
      switch (settings.name) {
        case splash:
          final next = settings.arguments as String? ?? login;
          return PageRouteBuilder<void>(
            settings: settings,
            transitionDuration: Duration.zero,
            pageBuilder: (_, _, _) => SplashScreen(
              nextRoute: next,
              nextBuilder: (_) => next == dashboard
                  ? DashboardScreen(
                      authController: authController,
                      messController: messController,
                      accountsController: accountsController,
                    )
                  : LoginScreen(controller: authController),
            ),
          );
        case login:
          return MaterialPageRoute<void>(
            settings: settings,
            builder: (_) => LoginScreen(controller: authController),
          );
        case register:
          return MaterialPageRoute<void>(
            settings: settings,
            builder: (_) => RegisterScreen(controller: authController),
          );
        case forgotPassword:
          return MaterialPageRoute<void>(
            settings: settings,
            builder: (_) => ForgotPasswordScreen(controller: authController),
          );
        case myMess:
          return MaterialPageRoute<void>(
            settings: settings,
            builder: (_) => MyMessScreen(controller: messController),
          );
        case createMess:
          return MaterialPageRoute<void>(
            settings: settings,
            builder: (_) => CreateMessScreen(controller: messController),
          );
        case joinMess:
          return MaterialPageRoute<void>(
            settings: settings,
            builder: (_) => JoinMessScreen(controller: messController),
          );
        case messDetails:
          return MaterialPageRoute<void>(
            settings: settings,
            builder: (_) => MessDetailsScreen(
              controller: messController,
              mess: settings.arguments! as Mess,
              accountsController: accountsController,
            ),
          );
        case managerPanel:
          return MaterialPageRoute<void>(
            settings: settings,
            builder: (_) => ManagerPanelScreen(
              mess: settings.arguments! as Mess,
              accountsController: accountsController,
              messController: messController,
            ),
          );
        case profile:
          return MaterialPageRoute<void>(
            settings: settings,
            builder: (_) => ProfileScreen(
              authController: authController,
              mess: settings.arguments as Mess?,
            ),
          );
        case addEntry:
          final args = settings.arguments! as (EntryKind, Mess);
          return MaterialPageRoute<void>(
            settings: settings,
            builder: (_) => AddEntryScreen(
              kind: args.$1,
              mess: args.$2,
              accountsController: accountsController,
              messController: messController,
            ),
          );
        case history:
          return MaterialPageRoute<void>(
            settings: settings,
            builder: (_) => HistoryScreen(
              mess: settings.arguments! as Mess,
              accountsController: accountsController,
            ),
          );
        case report:
          return MaterialPageRoute<void>(
            settings: settings,
            builder: (_) => ReportScreen(
              mess: settings.arguments! as Mess,
              accountsController: accountsController,
            ),
          );
        case detailedAccount:
          return MaterialPageRoute<void>(
            settings: settings,
            builder: (_) => DetailedAccountScreen(
              mess: settings.arguments! as Mess,
              accountsController: accountsController,
              messController: messController,
            ),
          );
        case chat:
          return MaterialPageRoute<void>(
            settings: settings,
            builder: (_) => ChatScreen(mess: settings.arguments! as Mess),
          );
        case duty:
          return MaterialPageRoute<void>(
            settings: settings,
            builder: (_) => DutyScreen(
              mess: settings.arguments! as Mess,
              messController: messController,
            ),
          );
        case notice:
          final args = settings.arguments;
          return MaterialPageRoute<void>(
            settings: settings,
            builder: (_) => args is (Mess, String)
                ? NoticeScreen(mess: args.$1, highlightTitle: args.$2)
                : NoticeScreen(mess: args! as Mess),
          );
        case notifications:
          return MaterialPageRoute<void>(
            settings: settings,
            builder: (_) => NotificationsScreen(
              mess: settings.arguments! as Mess,
              accountsController: accountsController,
            ),
          );
        case mealRequest:
          return MaterialPageRoute<void>(
            settings: settings,
            builder: (_) => MealRequestScreen(
              mess: settings.arguments! as Mess,
              controller: messController,
            ),
          );
        case messMembers:
          return MaterialPageRoute<void>(
            settings: settings,
            builder: (_) => MessMembersScreen(
              mess: settings.arguments! as Mess,
              controller: messController,
              accountsController: accountsController,
            ),
          );
        case help:
          return MaterialPageRoute<void>(
            settings: settings,
            builder: (_) => const HelpScreen(),
          );
        case dashboard:
          return MaterialPageRoute<void>(
            settings: settings,
            builder: (_) => DashboardScreen(
              authController: authController,
              messController: messController,
              accountsController: accountsController,
            ),
          );
        case home:
        default:
          return MaterialPageRoute<void>(
            settings: settings,
            builder: (_) => LoginScreen(controller: authController),
          );
      }
    };
  }
}

/// Waits for the restored session, then join or login.
class _InviteGate extends StatefulWidget {
  const _InviteGate({
    required this.code,
    required this.authController,
    required this.messController,
  });

  final String code;
  final AuthController authController;
  final MessController messController;

  @override
  State<_InviteGate> createState() => _InviteGateState();
}

class _InviteGateState extends State<_InviteGate> {
  bool? _signedIn;

  @override
  void initState() {
    super.initState();
    _check();
  }

  Future<void> _check() async {
    var signedIn = widget.authController.currentUser != null;
    if (!signedIn && SupabaseConfig.initialized) {
      final auth = Supabase.instance.client.auth;
      signedIn = auth.currentSession != null;
      if (!signedIn) {
        try {
          final state = await auth.onAuthStateChange.first.timeout(
            const Duration(seconds: 3),
          );
          signedIn = state.session != null;
        } catch (_) {
          signedIn = auth.currentSession != null;
        }
      }
    }
    if (mounted) setState(() => _signedIn = signedIn);
  }

  @override
  Widget build(BuildContext context) {
    final signedIn = _signedIn;
    if (signedIn == null) {
      return const Scaffold(body: Center(child: LogoRingLoading()));
    }
    if (!signedIn) return LoginScreen(controller: widget.authController);
    return JoinMessScreen(
      controller: widget.messController,
      initialCode: widget.code,
    );
  }
}
