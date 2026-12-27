import 'package:material_ui/material_ui.dart';

import '../../../app/routes/app_routes.dart';
import '../../../core/constants/app_spacing.dart';
import '../../../core/widgets/widgets.dart';
import '../domain/mess.dart';

/// Tappable mess summary card; opens the mess details screen.
class MessCard extends StatelessWidget {
  const MessCard({super.key, required this.mess});

  final Mess mess;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return AppCard(
      child: InkWell(
        onTap: () =>
            Navigator.of(context)
                .pushNamed(AppRoutes.messDetails, arguments: mess),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(mess.name, style: textTheme.titleMedium),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    'আপনার ভূমিকা: ${mess.myRole?.labelBn ?? 'সদস্য'}',
                    style: textTheme.bodyMedium,
                  ),
                  if (mess.code != null) ...[
                    const SizedBox(height: AppSpacing.xs),
                    Text('মেস কোড: ${mess.code}', style: textTheme.bodyMedium),
                  ],
                ],
              ),
            ),
            const Icon(Icons.chevron_right),
          ],
        ),
      ),
    );
  }
}
