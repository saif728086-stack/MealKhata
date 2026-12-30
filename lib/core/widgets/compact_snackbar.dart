import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../../app/theme/app_colors.dart';
import 'logo_symbol_data.dart';

/// The one snackbar style everywhere (Rayhan, 2026-12-30):
/// cream card, orange border, logo symbol on the left,
/// black text, orange action. No more black thin bar.
void showCompactSnackBar(
  BuildContext context, {
  required String message,
  String? actionLabel,
  VoidCallback? onAction,
  Duration duration = const Duration(seconds: 4),
}) {
  final messenger = ScaffoldMessenger.of(context);
  messenger.hideCurrentSnackBar();
  messenger.showSnackBar(
    buildCompactSnackBar(
      messenger,
      message: message,
      actionLabel: actionLabel,
      onAction: onAction,
      duration: duration,
    ),
  );
}

/// The snackbar itself, for callers holding a messenger
/// across an async gap (sheet closes first, then toast).
SnackBar buildCompactSnackBar(
  ScaffoldMessengerState messenger, {
  required String message,
  String? actionLabel,
  VoidCallback? onAction,
  Duration duration = const Duration(seconds: 4),
}) {
  return SnackBar(
    behavior: SnackBarBehavior.floating,
    duration: duration,
    margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
    padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
    backgroundColor: AppColors.background,
    elevation: 6,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(18),
      side: const BorderSide(color: AppColors.primary, width: 1.4),
    ),
    content: Row(
      children: [
        Image.memory(
          base64Decode(logoSymbolPngBase64),
          width: 38,
          height: 26,
          fit: BoxFit.contain,
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            message,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: AppColors.textBlack,
              fontSize: 14.5,
              fontWeight: FontWeight.w600,
              height: 1.35,
            ),
          ),
        ),
        if (actionLabel != null && onAction != null)
          TextButton(
            onPressed: () {
              messenger.hideCurrentSnackBar();
              onAction();
            },
            style: TextButton.styleFrom(
              foregroundColor: AppColors.primaryDark,
              backgroundColor: AppColors.primarySoft,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              minimumSize: const Size(0, 40),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(999),
              ),
            ),
            child: Text(
              actionLabel,
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
            ),
          ),
      ],
    ),
  );
}
