import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/routes/app_routes.dart';
import '../../../app/theme/app_colors.dart';
import '../../../core/app_update.dart';
import '../../../core/push_notifications.dart';
import '../../../core/avatar_validation.dart';
import '../../../core/widgets/widgets.dart';
import '../../mess/domain/mess.dart';
import 'auth_controller.dart';
import 'password_field.dart';

/// Profile: who is signed in, their mess and role, and logout.
/// The manager panel lives behind the dashboard menu button.
class ProfileScreen extends StatefulWidget {
  const ProfileScreen({
    super.key,
    required this.authController,
    required this.mess,
  });

  final AuthController authController;
  final Mess? mess;

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  bool _uploading = false;
  String _pushStatus = '…';
  bool _chatMuted = false;

  AuthController get authController => widget.authController;
  Mess? get mess => widget.mess;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      authController.loadAvatarUrl();
      final status = await PushNotifications.savedStatus();
      final muted = await PushNotifications.chatMuted();
      if (mounted) {
        setState(() {
          _pushStatus = status;
          _chatMuted = muted;
        });
      }
    });
  }

  Future<void> _pickPicture() async {
    if (_uploading) return;
    final picked = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      maxWidth: 800,
      maxHeight: 800,
      imageQuality: 85,
    );
    if (picked == null || !mounted) return;
    final name = picked.name;
    final extension = name.contains('.')
        ? name.split('.').last.toLowerCase()
        : 'jpg';
    final originalSize = await picked.length();
    final problem = AvatarValidation.validate(
      byteCount: originalSize,
      extension: extension,
    );
    if (problem != null) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(problem)));
      }
      return;
    }
    setState(() => _uploading = true);
    final bytes = await picked.readAsBytes();
    final ok = await authController.uploadAvatar(bytes, extension);
    if (!mounted) return;
    setState(() => _uploading = false);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          ok
              ? 'ছবি বসানো হয়েছে'
              : (authController.errorMessage ?? 'ছবি বসানো যায়নি'),
        ),
      ),
    );
  }

  Future<void> _changePassword() async {
    final current = TextEditingController();
    final next = TextEditingController();
    final confirm = TextEditingController();
    final formKey = GlobalKey<FormState>();
    var busy = false;
    String? error;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) => StatefulBuilder(
        builder: (sheetContext, setSheet) => Padding(
          padding: EdgeInsets.fromLTRB(
            20,
            20,
            20,
            20 + MediaQuery.viewInsetsOf(sheetContext).bottom,
          ),
          child: Form(
            key: formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'পাসওয়ার্ড পরিবর্তন',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 6),
                const Text('আগে বর্তমান পাসওয়ার্ড দিন, তারপর নতুনটা।'),
                const SizedBox(height: 16),
                PasswordField(
                  label: 'বর্তমান পাসওয়ার্ড',
                  controller: current,
                  enabled: !busy,
                  validator: (v) => (v == null || v.isEmpty)
                      ? 'বর্তমান পাসওয়ার্ড দিন'
                      : null,
                ),
                const SizedBox(height: 12),
                PasswordField(
                  label: 'নতুন পাসওয়ার্ড',
                  controller: next,
                  enabled: !busy,
                  validator: (v) {
                    if (v == null || v.length < 8) {
                      return 'কমপক্ষে 8 অক্ষর হতে হবে';
                    }
                    if (v == current.text) {
                      return 'নতুন পাসওয়ার্ড আগেরটার মতো হতে পারবে না';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 12),
                PasswordField(
                  label: 'নতুন পাসওয়ার্ড আবার দিন',
                  controller: confirm,
                  enabled: !busy,
                  validator: (v) =>
                      v != next.text ? 'দুটো নতুন পাসওয়ার্ড মিলছে না' : null,
                ),
                if (error != null) ...[
                  const SizedBox(height: 12),
                  Text(error!, style: const TextStyle(color: AppColors.error)),
                ],
                const SizedBox(height: 18),
                FilledButton(
                  onPressed: busy
                      ? null
                      : () async {
                          if (!formKey.currentState!.validate()) return;
                          setSheet(() {
                            busy = true;
                            error = null;
                          });
                          final messenger = ScaffoldMessenger.of(context);
                          final ok = await authController.changePassword(
                            currentPassword: current.text,
                            newPassword: next.text,
                          );
                          if (!sheetContext.mounted) return;
                          if (ok) {
                            Navigator.of(sheetContext).pop();
                            messenger.showSnackBar(
                              const SnackBar(
                                content: Text('পাসওয়ার্ড বদলানো হয়েছে'),
                              ),
                            );
                          } else {
                            setSheet(() {
                              busy = false;
                              error =
                                  authController.errorMessage ??
                                  'পাসওয়ার্ড বদলানো যায়নি';
                            });
                          }
                        },
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(54),
                  ),
                  child: busy
                      ? const SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Text('পাসওয়ার্ড বদলান'),
                ),
                TextButton(
                  onPressed: busy
                      ? null
                      : () {
                          Navigator.of(sheetContext).pop();
                          Navigator.of(context)
                              .pushNamed(AppRoutes.forgotPassword);
                        },
                  child: const Text('বর্তমান পাসওয়ার্ড মনে নেই?'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    current.dispose();
    next.dispose();
    confirm.dispose();
  }

  Future<void> _logout(BuildContext context) async {
    final yes = await showConfirmDialog(
      context,
      icon: Icons.logout_rounded,
      iconColor: AppColors.error,
      iconBackground: AppColors.errorSoft,
      title: 'লগআউট করবেন?',
      warning: 'আবার ঢুকতে email ও password দিয়ে login করতে হবে।',
      confirmLabel: 'লগআউট করুন',
      confirmColor: AppColors.error,
    );
    if (!yes) return;
    await authController.signOut();
    if (context.mounted) {
      Navigator.of(context)
          .pushNamedAndRemoveUntil(AppRoutes.login, (route) => false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: authController,
      builder: (context, _) => _build(context),
    );
  }

  Widget _build(BuildContext context) {
    final user = authController.currentUser;
    final name = (user?.name.isNotEmpty ?? false) ? user!.name : 'সদস্য';
    return Scaffold(
      appBar: AppBar(title: const Text('প্রোফাইল')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 24),
        children: [
          Center(
            child: Column(
              children: [
                GestureDetector(
                  onTap: _pickPicture,
                  child: Stack(
                    children: [
                      UserAvatar(
                        name: name,
                        avatarUrl: user?.avatarUrl,
                        radius: 42,
                        backgroundColor: AppColors.primary,
                        foregroundColor: Colors.white,
                      ),
                      Positioned(
                        right: 0,
                        bottom: 0,
                        child: Container(
                          width: 30,
                          height: 30,
                          decoration: BoxDecoration(
                            color: AppColors.primaryDark,
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.white, width: 2),
                          ),
                          child: _uploading
                              ? const Padding(
                                  padding: EdgeInsets.all(7),
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Icon(
                                  Icons.camera_alt,
                                  size: 15,
                                  color: Colors.white,
                                ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                TextButton(
                  onPressed: _uploading ? null : _pickPicture,
                  child: const Text('ছবি বদলান'),
                ),
                const SizedBox(height: 14),
                Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w700,
                    color: AppColors.primaryDark,
                  ),
                ),
                if (user?.email.isNotEmpty ?? false)
                  Text(
                    user!.email,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 14,
                      color: AppColors.textBlack,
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
              onTap: _changePassword,
              child: _row(Icons.lock_outline, 'পাসওয়ার্ড পরিবর্তন', ''),
            ),
          ),
          const SizedBox(height: 14),
          Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: AppColors.border),
            ),
            child: InkWell(
              borderRadius: BorderRadius.circular(20),
              onTap: () => checkForAppUpdate(context, manual: true),
              child: _row(
                Icons.system_update_outlined,
                'আপডেট চেক করুন',
                appVersion,
              ),
            ),
          ),
          const SizedBox(height: 14),
          Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: AppColors.border),
            ),
            child: InkWell(
              borderRadius: BorderRadius.circular(20),
              onTap: () async {
                setState(() => _pushStatus = 'আবার চেষ্টা হচ্ছে…');
                await PushNotifications.init();
                final status = await PushNotifications.savedStatus();
                if (mounted) setState(() => _pushStatus = status);
              },
              child: _row(
                Icons.notifications_outlined,
                'Push notification',
                _pushStatus,
              ),
            ),
          ),
          const SizedBox(height: 14),
          Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: AppColors.border),
            ),
            child: SwitchListTile(
              secondary: Container(
                width: 38,
                height: 38,
                decoration: const BoxDecoration(
                  color: AppColors.primarySoft,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.chat_bubble_outline,
                  size: 19,
                  color: AppColors.primaryDark,
                ),
              ),
              title: const Text(
                'চ্যাট নোটিফিকেশন',
                style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600),
              ),
              subtitle: Text(
                _chatMuted
                    ? 'বন্ধ — চ্যাটের push আসবে না'
                    : 'চালু — চ্যাটে message এলে জানাবে',
                style: const TextStyle(fontSize: 12.5),
              ),
              value: !_chatMuted,
              onChanged: (on) async {
                setState(() => _chatMuted = !on);
                await PushNotifications.setChatMuted(!on);
              },
            ),
          ),
          const SizedBox(height: 24),
          Center(
            child: Text(
              'মিল আড্ডা • সংস্করণ $appVersion',
              style: TextStyle(color: AppColors.textBlack, fontSize: 13),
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
            child: const Text('লগআউট'),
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
          Flexible(
            child: Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.end,
              style: const TextStyle(
                fontSize: 14.5,
                color: AppColors.textBlack,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
