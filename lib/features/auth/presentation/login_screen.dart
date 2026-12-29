import 'package:material_ui/material_ui.dart';

import '../../../app/routes/app_routes.dart';
import '../../../app/theme/app_colors.dart';
import '../../../core/constants/app_spacing.dart';
import '../../../core/pending_invite.dart';
import '../../../core/utils/validators.dart';
import '../../../core/widgets/widgets.dart';
import 'auth_controller.dart';
import 'auth_header.dart';
import 'auth_error_banner.dart';
import 'password_field.dart';

/// Email + password login form.
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key, required this.controller});

  final AuthController controller;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();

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
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) {
      return;
    }
    FocusScope.of(context).unfocus();
    final success = await widget.controller.signIn(
      email: _emailController.text,
      password: _passwordController.text,
    );
    if (success && mounted) {
      // An invite link opened before login continues to the join
      // screen with its code; otherwise straight to the dashboard.
      final next = await PendingInvite.routeAfterLogin(AppRoutes.dashboard);
      if (!mounted) return;
      Navigator.of(context).pushNamedAndRemoveUntil(next, (route) => false);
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
                  const AuthScenicHeader(),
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
                          'আবার স্বাগতম',
                          style: textTheme.headlineSmall,
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: AppSpacing.sm),
                        Text(
                          'আপনার মেসের হিসাবে ঢুকতে লগইন করুন।',
                          style: textTheme.bodyMedium,
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: AppSpacing.xxxl),
                        if (controller.errorMessage != null) ...[
                          AuthErrorBanner(message: controller.errorMessage!),
                          const SizedBox(height: AppSpacing.lg),
                        ],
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
                          textInputAction: TextInputAction.done,
                          enabled: !controller.isLoading,
                          validator: Validators.password,
                          onSubmitted: (_) => _submit(),
                        ),
                        Align(
                          alignment: Alignment.centerRight,
                          child: TextButton(
                            onPressed: controller.isLoading
                                ? null
                                : () =>
                                      Navigator.of(context)
                                          .pushNamed(AppRoutes.forgotPassword),
                            child: const Text('পাসওয়ার্ড ভুলে গেছেন?'),
                          ),
                        ),
                        const SizedBox(height: AppSpacing.sm),
                        AppPrimaryButton(
                          label: 'লগইন করুন',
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
                              'অ্যাকাউন্ট নেই?',
                              style: textTheme.bodyMedium,
                            ),
                            TextButton(
                              onPressed: controller.isLoading
                                  ? null
                                  : () =>
                                        Navigator.of(context)
                                            .pushNamed(AppRoutes.register),
                              child: const Text('নতুন অ্যাকাউন্ট তৈরি করুন'),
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
