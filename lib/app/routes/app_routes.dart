import 'package:material_ui/material_ui.dart';

import '../../features/auth/presentation/auth_controller.dart';
import '../../features/auth/presentation/forgot_password_screen.dart';
import '../../features/auth/presentation/login_screen.dart';
import '../../features/auth/presentation/register_screen.dart';
import '../../features/auth/presentation/welcome_screen.dart';
import '../../features/dashboard/presentation/dashboard_screen.dart';

/// Named routes for MealKhata.
///
/// New screens get one route name here and one case in [onGenerateRoute],
/// so navigation stays in a single, easy-to-find place. The shared
/// [AuthController] is injected here into the auth screens.
abstract final class AppRoutes {
  static const String welcome = '/';
  static const String login = '/login';
  static const String register = '/register';
  static const String forgotPassword = '/forgot-password';
  static const String dashboard = '/dashboard';

  static Route<dynamic> Function(RouteSettings) onGenerateRoute(
    AuthController authController,
  ) {
    return (settings) {
      switch (settings.name) {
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
        case dashboard:
          return MaterialPageRoute<void>(
            settings: settings,
            builder: (_) => const DashboardScreen(),
          );
        case welcome:
        default:
          return MaterialPageRoute<void>(
            settings: settings,
            builder: (_) => const WelcomeScreen(),
          );
      }
    };
  }
}
