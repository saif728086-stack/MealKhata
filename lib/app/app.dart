import 'package:material_ui/material_ui.dart';

import '../core/constants/app_constants.dart';
import 'routes/app_routes.dart';
import 'theme/app_theme.dart';

/// Root widget of the MealKhata app.
class MealKhataApp extends StatelessWidget {
  const MealKhataApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: AppConstants.appNameBn,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      initialRoute: AppRoutes.dashboard,
      onGenerateRoute: AppRoutes.onGenerateRoute,
    );
  }
}
