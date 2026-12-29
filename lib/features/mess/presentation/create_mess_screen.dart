import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../app/routes/app_routes.dart';
import '../../../core/constants/app_spacing.dart';
import '../../../core/utils/validators.dart';
import '../../../core/widgets/widgets.dart';
import '../../../core/motion.dart';
import 'mess_controller.dart';
import 'mess_error_banner.dart';

/// Create a mess: name required, address and description optional.
///
/// Until Supabase is connected, submitting shows an honest pending
/// message; success is possible only with the mock repository in
/// tests and previews.
class CreateMessScreen extends StatefulWidget {
  const CreateMessScreen({super.key, required this.controller});

  final MessController controller;

  @override
  State<CreateMessScreen> createState() => _CreateMessScreenState();
}

class _CreateMessScreenState extends State<CreateMessScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _addressController = TextEditingController();
  final _descriptionController = TextEditingController();

  @override
  void dispose() {
    _nameController.dispose();
    _addressController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) {
      return;
    }
    final success = await widget.controller.createMess(
      name: _nameController.text,
      address: _addressController.text,
      description: _descriptionController.text,
    );
    if (success && mounted) {
      final mess = widget.controller.resultMess;
      unawaited(
        showAppDialog<void>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            title: const Text('মেস তৈরি হয়েছে'),
            content: Text(
              mess?.code == null
                  ? 'আপনার মেস তৈরি হয়ে গেছে।'
                  : 'মেস কোড: ${mess!.code}\n'
                        'এই কোড দিয়ে অন্যরা মেসে যোগ দিতে পারবে।',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(),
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
    }
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('মেস তৈরি করুন')),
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
                    Text('নতুন মেস', style: textTheme.headlineMedium),
                    const SizedBox(height: AppSpacing.sm),
                    Text(
                      'মেসের নাম দিন। ঠিকানা আর বিবরণ চাইলে দিতে পারেন।',
                      style: textTheme.bodyMedium,
                    ),
                    const SizedBox(height: AppSpacing.xxl),
                    if (controller.errorMessage != null) ...[
                      MessErrorBanner(message: controller.errorMessage!),
                      const SizedBox(height: AppSpacing.lg),
                    ],
                    AppTextField(
                      label: 'মেসের নাম',
                      hint: 'যেমন: বন্ধু মেস',
                      prefixIcon: Icons.home_outlined,
                      controller: _nameController,
                      enabled: !controller.isLoading,
                      textInputAction: TextInputAction.next,
                      validator: Validators.messName,
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    AppTextField(
                      label: 'মেসের ঠিকানা (ঐচ্ছিক)',
                      hint: 'যেমন: কুষ্টিয়া সদর',
                      prefixIcon: Icons.place_outlined,
                      controller: _addressController,
                      enabled: !controller.isLoading,
                      textInputAction: TextInputAction.next,
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    AppTextField(
                      label: 'বিবরণ (ঐচ্ছিক)',
                      hint: 'মেস সম্পর্কে ছোট করে লিখুন',
                      prefixIcon: Icons.notes_outlined,
                      controller: _descriptionController,
                      enabled: !controller.isLoading,
                      textInputAction: TextInputAction.done,
                      onSubmitted: (_) => _submit(),
                    ),
                    const SizedBox(height: AppSpacing.xxl),
                    AppPrimaryButton(
                      label: 'মেস তৈরি করুন',
                      icon: Icons.add_home_outlined,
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
