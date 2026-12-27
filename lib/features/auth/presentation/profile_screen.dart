import 'package:material_ui/material_ui.dart';

import '../../../app/routes/app_routes.dart';
import '../../../app/theme/app_colors.dart';
import '../../mess/domain/mess.dart';
import 'auth_controller.dart';

/// Profile: who is signed in, their mess and role, and logout.
/// The manager panel lives behind the dashboard menu button.
class ProfileScreen extends StatelessWidget {
  const ProfileScreen({
    super.key,
    required this.authController,
    required this.mess,
  });

  final AuthController authController;
  final Mess? mess;

  Future<void> _logout(BuildContext context) async {
    await authController.signOut();
    if (context.mounted) {
      Navigator.of(context)
          .pushNamedAndRemoveUntil(AppRoutes.welcome, (route) => false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = authController.currentUser;
    final name = (user?.name.isNotEmpty ?? false) ? user!.name : 'সদস্য';
    return Scaffold(
      appBar: AppBar(title: const Text('Profile')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 24),
        children: [
          Center(
            child: Column(
              children: [
                CircleAvatar(
                  radius: 42,
                  backgroundColor: AppColors.primary,
                  child: Text(
                    name.characters.first,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 32,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  name,
                  style: const TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w700,
                    color: AppColors.primaryDark,
                  ),
                ),
                if (user?.email.isNotEmpty ?? false)
                  Text(
                    user!.email,
                    style: const TextStyle(
                      fontSize: 14,
                      color: AppColors.textSecondary,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 28),
          Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: AppColors.border),
            ),
            child: Column(
              children: [
                if (user?.email.isNotEmpty ?? false) ...[
                  _row(Icons.mail_outline, 'ইমেইল', user!.email),
                  const Divider(height: 1, indent: 68, endIndent: 16),
                ],
                _row(Icons.home_outlined, 'আমার মেস', mess?.name ?? 'নেই'),
                const Divider(height: 1, indent: 68, endIndent: 16),
                _row(
                  Icons.workspace_premium_outlined,
                  'আমার ভূমিকা',
                  mess?.myRole?.labelBn ?? '—',
                ),
                if (mess?.code != null) ...[
                  const Divider(height: 1, indent: 68, endIndent: 16),
                  _row(Icons.link, 'মেস কোড', mess!.code!),
                ],
              ],
            ),
          ),
          const SizedBox(height: 24),
          Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: AppColors.border),
            ),
            child: InkWell(
              borderRadius: BorderRadius.circular(20),
              onTap: () =>
                  Navigator.of(context).pushNamed(AppRoutes.forgotPassword),
              child: _row(Icons.lock_outline, 'পাসওয়ার্ড পরিবর্তন', ''),
            ),
          ),
          const SizedBox(height: 24),
          const Center(
            child: Text(
              'মিল আড্ডা • সংস্করণ 1.0.0',
              style: TextStyle(color: AppColors.textSecondary, fontSize: 13),
            ),
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: () => _logout(context),
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(56),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
              ),
            ),
            child: const Text('Logout'),
          ),
        ],
      ),
    );
  }

  Widget _row(IconData icon, String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: const BoxDecoration(
              color: AppColors.primarySoft,
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: 19, color: AppColors.primaryDark),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Text(
              label,
              style: const TextStyle(
                fontSize: 14.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Text(
            value,
            style: const TextStyle(
              fontSize: 14.5,
              color: AppColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}
