import 'package:material_ui/material_ui.dart';

import '../../../app/theme/app_colors.dart';
import '../../../core/utils/bangla_date.dart';
import '../../accounts/domain/accounts.dart';

/// Home dashboard bazar-duty banner for today.
///
/// The assignee gets a big orange/peach card
/// (`আজ আপনার বাজার আছে` + date); everyone else sees one small
/// line (`আজ বাজার: <name>`). No duty today = no banner at all.
class BazarDutyBanner extends StatelessWidget {
  const BazarDutyBanner({
    super.key,
    required this.duties,
    required this.currentUserId,
    this.onTap,
  });

  final List<BazarDuty> duties;
  final String? currentUserId;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    if (duties.isEmpty) return const SizedBox.shrink();
    final mine = duties.where((d) => d.userId == currentUserId).toList();
    final others = duties.where((d) => d.userId != currentUserId).toList();

    if (mine.isEmpty) {
      // Small line for everyone who is not on duty.
      return Material(
        color: AppColors.primarySoft,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Row(
              children: [
                const Icon(
                  Icons.shopping_basket_outlined,
                  size: 18,
                  color: AppColors.primaryDark,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'আজ বাজার: '
                    '${others.map((d) => d.displayName).join(', ')}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textBlack,
                    ),
                  ),
                ),
                const Icon(Icons.chevron_right, size: 18),
              ],
            ),
          ),
        ),
      );
    }

    final duty = mine.first;
    final note = duty.note?.trim();
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFFFFEDD5), AppColors.primarySoft],
            ),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: AppColors.primaryLight),
          ),
          child: Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: const BoxDecoration(
                  color: AppColors.primary,
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: const Icon(
                  Icons.shopping_basket_outlined,
                  size: 24,
                  color: Colors.white,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'আজ আপনার বাজার আছে',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        color: AppColors.textBlack,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      formatBanglaDate(duty.date),
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: AppColors.primaryDark,
                      ),
                    ),
                    if (note != null && note.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        note,
                        style: const TextStyle(
                          fontSize: 13,
                          color: AppColors.textBlack,
                        ),
                      ),
                    ],
                    if (others.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        'আজ বাজার: '
                        '${others.map((d) => d.displayName).join(', ')}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: AppColors.textBlack,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const Icon(Icons.chevron_right, color: AppColors.primaryDark),
            ],
          ),
        ),
      ),
    );
  }
}
