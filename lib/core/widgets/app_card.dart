import 'package:material_ui/material_ui.dart';

/// A simple white rounded card used across MealKhata screens.
///
/// The look comes from the app theme, so every card in the app matches.
class AppCard extends StatelessWidget {
  const AppCard({super.key, required this.child, this.padding});

  final Widget child;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: padding ?? const EdgeInsets.all(20),
        child: child,
      ),
    );
  }
}
