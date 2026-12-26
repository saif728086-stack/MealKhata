import 'package:material_ui/material_ui.dart';

import '../../../core/widgets/widgets.dart';

/// Password input with a show/hide visibility toggle.
class PasswordField extends StatefulWidget {
  const PasswordField({
    super.key,
    required this.label,
    this.controller,
    this.validator,
    this.textInputAction,
    this.onSubmitted,
    this.enabled = true,
  });

  final String label;
  final TextEditingController? controller;
  final String? Function(String?)? validator;
  final TextInputAction? textInputAction;
  final ValueChanged<String>? onSubmitted;
  final bool enabled;

  @override
  State<PasswordField> createState() => _PasswordFieldState();
}

class _PasswordFieldState extends State<PasswordField> {
  bool _obscured = true;

  @override
  Widget build(BuildContext context) {
    return AppTextField(
      label: widget.label,
      controller: widget.controller,
      validator: widget.validator,
      textInputAction: widget.textInputAction,
      onSubmitted: widget.onSubmitted,
      enabled: widget.enabled,
      obscureText: _obscured,
      prefixIcon: Icons.lock_outline,
      suffixIcon: _obscured
          ? Icons.visibility_outlined
          : Icons.visibility_off_outlined,
      suffixLabel: _obscured ? 'পাসওয়ার্ড দেখান' : 'পাসওয়ার্ড লুকান',
      onSuffixPressed: () => setState(() => _obscured = !_obscured),
    );
  }
}
