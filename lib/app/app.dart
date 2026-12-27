import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/config/supabase_config.dart';
import '../core/constants/app_constants.dart';
import '../features/accounts/data/supabase_accounts_repository.dart';
import '../features/accounts/domain/accounts.dart';
import '../features/accounts/presentation/accounts_controller.dart';
import '../features/auth/data/supabase_auth_repository.dart';
import '../features/auth/domain/auth_repository.dart';
import '../features/auth/presentation/auth_controller.dart';
import '../features/mess/data/supabase_mess_repository.dart';
import '../features/mess/domain/mess_repository.dart';
import '../features/mess/presentation/mess_controller.dart';
import 'routes/app_routes.dart';
import 'theme/app_theme.dart';

/// Root widget of the Mil Adda app.
///
/// Dependency injection happens here, in one place: repositories
/// are created once and handed to their controllers, which the
/// routes pass into the screens. Tests can inject mock
/// repositories through the constructor.
///
/// NOTE: the default repositories are the pending Supabase
/// implementations, so real login and mess operations are not
/// available yet and the app says so honestly instead of
/// pretending they worked.
class MilAddaApp extends StatefulWidget {
  const MilAddaApp({
    super.key,
    this.authRepository,
    this.messRepository,
    this.accountsRepository,
  });

  /// Optional repository overrides, used by tests and previews.
  final AuthRepository? authRepository;
  final MessRepository? messRepository;
  final AccountsRepository? accountsRepository;

  @override
  State<MilAddaApp> createState() => _MilAddaAppState();
}

class _MilAddaAppState extends State<MilAddaApp> {
  late final AuthController _authController = AuthController(
    widget.authRepository ?? const SupabaseAuthRepository(),
  );
  late final MessController _messController = MessController(
    widget.messRepository ?? const SupabaseMessRepository(),
  );
  late final AccountsController _accountsController = AccountsController(
    widget.accountsRepository ?? const SupabaseAccountsRepository(),
  );

  @override
  void dispose() {
    _authController.dispose();
    _messController.dispose();
    _accountsController.dispose();
    super.dispose();
  }

  String _initialRoute() {
    final platformRoute =
        WidgetsBinding.instance.platformDispatcher.defaultRouteName;
    final joinAt = platformRoute.indexOf('/join/');
    if (joinAt >= 0) {
      return platformRoute.substring(joinAt);
    }
    return AppRoutes.splash;
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: AppConstants.appNameBn,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      // An invite link (miladda://join/CODE) wins over everything;
      // otherwise a signed-in user goes straight to the dashboard.
      initialRoute: _initialRoute(),
      onGenerateInitialRoutes: (initialRoute) {
        final signedIn =
            SupabaseConfig.initialized &&
            Supabase.instance.client.auth.currentSession != null;
        final next = initialRoute == AppRoutes.splash
            ? (signedIn ? AppRoutes.dashboard : AppRoutes.welcome)
            : initialRoute;
        return [
          AppRoutes.onGenerateRoute(
            _authController,
            _messController,
            _accountsController,
          )(RouteSettings(name: initialRoute, arguments: next)),
        ];
      },
      onGenerateRoute: AppRoutes.onGenerateRoute(
        _authController,
        _messController,
        _accountsController,
      ),
    );
  }
}
