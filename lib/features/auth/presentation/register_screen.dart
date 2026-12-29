import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../app/routes/app_routes.dart';
import '../../../app/theme/app_colors.dart';
import '../../../core/constants/app_spacing.dart';
import '../../../core/motion.dart';
import '../../../core/pending_invite.dart';
import '../../../core/utils/validators.dart';
import '../../../core/widgets/widgets.dart';
import 'auth_controller.dart';
import 'auth_header.dart';
import 'auth_error_banner.dart';
import 'password_field.dart';

/// New account registration form.
class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key, required this.controller});

  final AuthController controller;

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmController = TextEditingController();

  bool _googleStarted = false;
  bool _navigatingAfterAuth = false;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_handleAuthChange);
  }

  void _handleAuthChange() {
    if (!_googleStarted ||
        _navigatingAfterAuth ||
        widget.controller.currentUser == null) {
      return;
    }
    _navigatingAfterAuth = true;
    Future<void>.microtask(_navigateAfterAuth);
  }

  Future<void> _navigateAfterAuth() async {
    final next = await PendingInvite.routeAfterLogin(AppRoutes.dashboard);
    if (!mounted) return;
    Navigator.of(context).pushNamedAndRemoveUntil(next, (route) => false);
  }

  Future<void> _submitGoogle() async {
    FocusScope.of(context).unfocus();
    _googleStarted = true;
    final launched = await widget.controller.signInWithGoogle();
    if (!launched) _googleStarted = false;
  }

  @override
  void dispose() {
    widget.controller.removeListener(_handleAuthChange);
    _nameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) {
      return;
    }
    FocusScope.of(context).unfocus();
    final success = await widget.controller.signUp(
      name: _nameController.text,
      email: _emailController.text,
      password: _passwordController.text,
    );
    if (!mounted) {
      return;
    }
    if (success) {
      final next = await PendingInvite.routeAfterLogin(AppRoutes.dashboard);
      if (!mounted) return;
      Navigator.of(context).pushNamedAndRemoveUntil(next, (route) => false);
      return;
    }
    final notice = widget.controller.noticeMessage;
    if (notice != null) {
      widget.controller.clearNotice();
      unawaited(
        showAppDialog<void>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            icon: const Icon(
              Icons.check_circle,
              color: AppColors.success,
              size: 56,
            ),
            title: const Text(
              'অ্যাকাউন্ট তৈরি হয়েছে',
              textAlign: TextAlign.center,
            ),
            content: const Text(
              'আপনার Gmail-এ একটা confirm mail গেছে। '
              'ওই mail-এর link-এ tap করে অ্যাকাউন্ট confirm করুন, '
              'তারপর লগইন করুন।',
              textAlign: TextAlign.center,
            ),
            actionsAlignment: MainAxisAlignment.center,
            actions: [
              FilledButton(
                onPressed: () {
                  Navigator.of(dialogContext).pop();
                  Navigator.of(context).pushReplacementNamed(AppRoutes.login);
                },
                child: const Text('লগইন করুন'),
              ),
            ],
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      body: ListenableBuilder(
        listenable: widget.controller,
        builder: (context, _) {
          final controller = widget.controller;
          return Column(
            children: [
              Stack(
                children: [
                  const AuthScenicHeader(height: 200),
                  if (Navigator.of(context).canPop())
                    Positioned(
                      top: MediaQuery.of(context).padding.top + 10,
                      left: 14,
                      child: Material(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(14),
                        child: IconButton(
                          tooltip: 'পেছনে',
                          icon: const Icon(
                            Icons.arrow_back,
                            color: AppColors.textBlack,
                          ),
                          onPressed: () => Navigator.of(context).pop(),
                        ),
                      ),
                    ),
                ],
              ),
              Expanded(
                child: SingleChildScrollView(
                  padding: EdgeInsets.fromLTRB(
                    AppSpacing.screenPadding,
                    AppSpacing.xl,
                    AppSpacing.screenPadding,
                    AppSpacing.screenPadding +
                        MediaQuery.viewInsetsOf(context).bottom,
                  ),
                  child: Form(
                    autovalidateMode: AutovalidateMode.onUserInteraction,
                    key: _formKey,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          'অ্যাকাউন্ট খুলুন',
                          style: textTheme.headlineSmall,
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: AppSpacing.sm),
                        Text(
                          'কয়েক সেকেন্ডেই আপনার মেসের হিসাব শুরু করুন।',
                          style: textTheme.bodyMedium,
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: AppSpacing.xxxl),
                        if (controller.errorMessage != null) ...[
                          AuthErrorBanner(message: controller.errorMessage!),
                          const SizedBox(height: AppSpacing.lg),
                        ],
                        AppTextField(
                          label: 'পুরো নাম',
                          hint: 'আপনার নাম',
                          controller: _nameController,
                          prefixIcon: Icons.person_outline,
                          keyboardType: TextInputType.name,
                          textInputAction: TextInputAction.next,
                          enabled: !controller.isLoading,
                          validator: (value) =>
                              Validators.required(value, fieldName: 'নাম'),
                        ),
                        const SizedBox(height: AppSpacing.lg),
                        AppTextField(
                          label: 'ইমেইল',
                          hint: 'you@example.com',
                          controller: _emailController,
                          prefixIcon: Icons.email_outlined,
                          keyboardType: TextInputType.emailAddress,
                          textInputAction: TextInputAction.next,
                          enabled: !controller.isLoading,
                          validator: Validators.email,
                        ),
                        const SizedBox(height: AppSpacing.lg),
                        PasswordField(
                          label: 'পাসওয়ার্ড',
                          controller: _passwordController,
                          textInputAction: TextInputAction.next,
                          enabled: !controller.isLoading,
                          validator: Validators.password,
                        ),
                        const SizedBox(height: AppSpacing.lg),
                        PasswordField(
                          label: 'পাসওয়ার্ড নিশ্চিত করুন',
                          controller: _confirmController,
                          textInputAction: TextInputAction.done,
                          enabled: !controller.isLoading,
                          validator: (value) => Validators.confirmPassword(
                            value,
                            password: _passwordController.text,
                          ),
                          onSubmitted: (_) => _submit(),
                        ),
                        const SizedBox(height: AppSpacing.xxl),
                        AppPrimaryButton(
                          label: 'অ্যাকাউন্ট তৈরি করুন',
                          isLoading: controller.isGoogleLoading,
                          onPressed: _submit,
                        ),
                        const SizedBox(height: AppSpacing.xl),
                        const AuthDivider(),
                        const SizedBox(height: AppSpacing.xl),
                        GoogleSignInButton(
                          enabled: !controller.isLoading,
                          isLoading: controller.isGoogleLoading,
                          onPressed: _submitGoogle,
                        ),
                        const SizedBox(height: AppSpacing.xl),
                        Wrap(
                          alignment: WrapAlignment.center,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              'আগেই অ্যাকাউন্ট আছে?',
                              style: textTheme.bodyMedium,
                            ),
                            TextButton(
                              onPressed: controller.isLoading
                                  ? null
                                  : () {
                                      final navigator = Navigator.of(context);
                                      if (navigator.canPop()) {
                                        navigator.pop();
                                      } else {
                                        navigator.pushReplacementNamed(
                                          AppRoutes.login,
                                        );
                                      }
                                    },
                              child: const Text('লগইন করুন'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
