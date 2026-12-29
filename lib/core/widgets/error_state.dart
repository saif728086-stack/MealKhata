import 'package:material_ui/material_ui.dart';

import '../../app/theme/app_colors.dart';
import '../constants/app_spacing.dart';
import 'app_secondary_button.dart';

/// Shown when something fails to load, with an optional retry button.
class ErrorState extends StatelessWidget {
  const ErrorState({
    super.key,
    required this.title,
    required this.message,
    this.onRetry,
    this.retryLabel = 'আবার চেষ্টা করুন',
    this.onSecondary,
    this.secondaryLabel,
  });

  final String title;
  final String message;
  final VoidCallback? onRetry;
  final String retryLabel;

  /// Optional second action shown beside retry, same size
  /// (e.g. "সর্বশেষ ডিটেইলস" on the network error state).
  final VoidCallback? onSecondary;
  final String? secondaryLabel;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 72,
          height: 72,
          decoration: BoxDecoration(
            color: AppColors.errorSoft,
            borderRadius: BorderRadius.circular(AppRadius.xl),
          ),
          child: const Icon(
            Icons.error_outline,
            size: 36,
            color: AppColors.error,
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
        Text(title, style: textTheme.titleMedium, textAlign: TextAlign.center),
        const SizedBox(height: AppSpacing.sm),
        Text(message, style: textTheme.bodyMedium, textAlign: TextAlign.center),
        if (onRetry != null) ...[
          const SizedBox(height: AppSpacing.xl),
          if (onSecondary != null && secondaryLabel != null)
            // Stacked full-width: side by side cut the Bengali
            // labels (আবার চেষ্টা করুন / সর্বশেষ ডিটেইলস).
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AppSecondaryButton(
                  label: retryLabel,
                  icon: Icons.refresh,
                  onPressed: onRetry,
                ),
                const SizedBox(height: AppSpacing.md),
                AppSecondaryButton(
                  label: secondaryLabel!,
                  icon: Icons.history,
                  onPressed: onSecondary,
                ),
              ],
            )
          else
            AppSecondaryButton(
              label: retryLabel,
              icon: Icons.refresh,
              onPressed: onRetry,
            ),
        ],
      ],
    );
  }
}
