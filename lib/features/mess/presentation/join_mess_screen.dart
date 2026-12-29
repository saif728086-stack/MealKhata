import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../app/routes/app_routes.dart';
import '../../../core/constants/app_spacing.dart';
import '../../../core/pending_invite.dart';
import '../../../core/utils/validators.dart';
import '../../../core/widgets/widgets.dart';
import '../../../core/motion.dart';
import 'mess_controller.dart';
import 'mess_error_banner.dart';

/// Join a mess with its invitation code.
///
/// The code format is validated on the device; whether the code
/// exists will be checked by the backend once Supabase is
/// connected. Until then, submitting shows an honest pending
/// message instead of simulating a join.
class JoinMessScreen extends StatefulWidget {
  const JoinMessScreen({super.key, required this.controller, this.initialCode});

  final MessController controller;

  /// Code from an invite link (miladda://join/CODE), prefilled.
  final String? initialCode;

  @override
  State<JoinMessScreen> createState() => _JoinMessScreenState();
}

class _JoinMessScreenState extends State<JoinMessScreen> {
  final _formKey = GlobalKey<FormState>();
  late final _codeController = TextEditingController(
    text: widget.initialCode ?? '',
  );

  @override
  void dispose() {
    _codeController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) {
      return;
    }
    final success = await widget.controller.joinMess(
      code: _codeController.text,
    );
    if (success && mounted) {
      await PendingInvite.clear();
      if (!mounted) return;
      if (widget.controller.resultMess?.isPending ?? false) {
        unawaited(
          showAppDialog<void>(
            context: context,
            builder: (context) => AlertDialog(
              icon: const Icon(
                Icons.hourglass_top_rounded,
                color: Color(0xFFF97316),
                size: 40,
              ),
              title: const Text('অনুরোধ পাঠানো হয়েছে'),
              content: const Text(
                'ম্যানেজারের অনুমোদনের অপেক্ষায়। অনুমোদন হলেই '
                'মেসের হিসাব দেখতে পারবেন।',
              ),
              actions: [
                FilledButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('ঠিক আছে'),
                ),
              ],
            ),
          ).then((_) {
            if (mounted) {
              Navigator.of(context).pushNamedAndRemoveUntil(
                AppRoutes.myMess,
                (route) => route.isFirst,
              );
            }
          }),
        );
        return;
      }
      Navigator.of(context)
          .pushNamedAndRemoveUntil(AppRoutes.myMess, (route) => route.isFirst);
    }
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('মেসে যোগ দিন')),
      body: SafeArea(
        child: ListenableBuilder(
          listenable: widget.controller,
          builder: (context, _) {
            final controller = widget.controller;
            return SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(
                AppSpacing.screenPadding,
                AppSpacing.screenPadding,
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
                    Text('কোড দিয়ে যোগ দিন', style: textTheme.headlineMedium),
                    const SizedBox(height: AppSpacing.sm),
                    Text(
                      'মেসের ম্যানেজারের কাছ থেকে পাওয়া '
                      'কোডটি এখানে লিখুন।',
                      style: textTheme.bodyMedium,
                    ),
                    const SizedBox(height: AppSpacing.xxl),
                    if (controller.errorMessage != null) ...[
                      MessErrorBanner(message: controller.errorMessage!),
                      const SizedBox(height: AppSpacing.lg),
                    ],
                    AppTextField(
                      label: 'মেস কোড',
                      hint: 'যেমন: AB12-CD',
                      prefixIcon: Icons.key_outlined,
                      controller: _codeController,
                      enabled: !controller.isLoading,
                      textInputAction: TextInputAction.done,
                      onSubmitted: (_) => _submit(),
                      validator: Validators.messCode,
                    ),
                    const SizedBox(height: AppSpacing.xxl),
                    AppPrimaryButton(
                      label: 'মেসে যোগ দিন',
                      icon: Icons.group_add_outlined,
                      isLoading: controller.isLoading,
                      onPressed: controller.isLoading ? null : _submit,
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
