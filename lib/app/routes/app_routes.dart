import 'package:material_ui/material_ui.dart';

import '../../features/dashboard/presentation/dashboard_screen.dart';

/// Named routes for MealKhata.
///
/// New screens get one route name here and one case in [onGenerateRoute],
/// so navigation stays in a single, easy-to-find place.
abstract final class AppRoutes {
  static const String dashboard = '/';

  static Route<dynamic> onGenerateRoute(RouteSettings settings) {
    switch (settings.name) {
      case dashboard:
      default:
        return MaterialPageRoute<void>(
          settings: settings,
          builder: (_) => const DashboardScreen(),
        );
    }
  }
}
