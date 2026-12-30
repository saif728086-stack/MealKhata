import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import 'widgets/compact_snackbar.dart';

/// Mess invite sharing (Rayhan, 2026-12-31): the invite
/// button used to only copy the link; now it opens the
/// Android share sheet so the link can go straight to
/// WhatsApp/Messenger, with a small copy button beside it
/// for the old copy flow.

String inviteLinkForCode(String code) =>
    'https://miladda.rayhanabedin.tech/join/$code';

/// Text handed to the share sheet: mess name, join link and
/// the mess code (for anyone who would rather type it).
String inviteShareText({required String messName, required String code}) {
  final name = messName.trim();
  return [
    if (name.isNotEmpty)
      'আমাদের মেসে যোগ দিন: $name'
    else
      'আমাদের মেসে যোগ দিন',
    'যোগ দেওয়ার লিংক: ${inviteLinkForCode(code)}',
    'মেস কোড: $code',
  ].join('\n');
}

Future<void> copyInviteLink(BuildContext context, String code) async {
  await Clipboard.setData(ClipboardData(text: inviteLinkForCode(code)));
  if (context.mounted) {
    showCompactSnackBar(context, message: 'লিংক কপি হয়েছে');
  }
}

/// Open the system share sheet with the invite text. If no
/// app can take it (or sharing fails), fall back to copying
/// the link so the invite is never lost.
Future<void> shareInviteLink(
  BuildContext context, {
  required String messName,
  required String code,
}) async {
  try {
    await SharePlus.instance.share(
      ShareParams(
        text: inviteShareText(messName: messName, code: code),
        subject: 'মিল আড্ডা — মেসে যোগ দিন',
      ),
    );
  } catch (_) {
    if (context.mounted) await copyInviteLink(context, code);
  }
}
