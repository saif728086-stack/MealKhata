import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../app/routes/app_routes.dart';
import '../../../core/motion.dart';
import '../../../core/widgets/widgets.dart';
import 'mess_controller.dart';

/// One combined create/join button.
///
/// Rayhan asked for create and join together on a single button
/// instead of two separate buttons. Tapping it opens a small
/// sheet with the two choices.
class MessActionButton extends StatelessWidget {
  const MessActionButton({super.key, required this.controller});

  final MessController controller;

  Future<void> _showChoices(BuildContext context) async {
    final route = await showModalBottomSheet<String>(
      context: context,
      sheetAnimationStyle: instantSheetAnimationStyle(context),
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.add_home_outlined),
              title: const Text('নতুন মেস তৈরি করুন'),
              onTap: () => Navigator.of(sheetContext).pop(AppRoutes.createMess),
            ),
            ListTile(
              leading: const Icon(Icons.group_add_outlined),
              title: const Text('কোড দিয়ে মেসে যোগ দিন'),
              onTap: () => Navigator.of(sheetContext).pop(AppRoutes.joinMess),
            ),
          ],
        ),
      ),
    );
    if (route != null && context.mounted) {
      await Navigator.of(context).pushNamed(route);
    }
  }

  @override
  Widget build(BuildContext context) {
    // One user, one mess: already in a mess means no create/join.
    if (controller.myMesses.isNotEmpty) {
      return const AppCard(
        child: EmptyState(
          icon: Icons.home_outlined,
          title: 'আপনি ইতিমধ্যে একটি মেসে আছেন',
          message: 'একজন একটি মেসেই থাকতে পারবেন।',
        ),
      );
    }
    return AppPrimaryButton(
      label: 'মেস তৈরি করুন / মেসে যোগ দিন',
      icon: Icons.add_home_outlined,
      onPressed: () => unawaited(_showChoices(context)),
    );
  }
}
