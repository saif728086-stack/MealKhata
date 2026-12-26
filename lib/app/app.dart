import 'package:material_ui/material_ui.dart';

import '../core/constants/app_constants.dart';
import '../features/auth/data/supabase_auth_repository.dart';
import '../features/auth/domain/auth_repository.dart';
import '../features/auth/presentation/auth_controller.dart';
import 'routes/app_routes.dart';
import 'theme/app_theme.dart';

/// Root widget of the MealKhata app.
///
/// Dependency injection happens here, in one place: the auth
/// repository is created once and handed to [AuthController],
/// which the routes pass into the auth screens. Tests can inject
/// a mock repository through the constructor.
///
/// NOTE: the default repository is the pending Supabase
/// implementation, so real login is not available yet and the
/// app says so honestly instead of pretending to sign in.
class MealKhataApp extends StatefulWidget {
  const MealKhataApp({super.key, this.authRepository});

  /// Optional repository override, used by tests and previews.
  final AuthRepository? authRepository;

  @override
  State<MealKhataApp> createState() => _MealKhataAppState();
}

class _MealKhataAppState extends State<MealKhataApp> {
  late final AuthController _authController = AuthController(
    widget.authRepository ?? const SupabaseAuthRepository(),
  );

  @override
  void dispose() {
    _authController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: AppConstants.appNameBn,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      initialRoute: AppRoutes.welcome,
      onGenerateRoute: AppRoutes.onGenerateRoute(_authController),
    );
  }
}
