import 'dart:async';

import 'widgets/compact_snackbar.dart';

import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';

import 'motion.dart';

import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';

import '../app/theme/app_colors.dart';
import 'network_error.dart';
import 'widgets/confirm_dialog.dart';

/// Current app version. Keep in sync with pubspec.yaml
/// (`version: 1.0.3+5`).
const String appVersion = '1.0.31';
const int appVersionCode = 33;

const String _versionJsonUrl = 'https://miladda.rayhanabedin.tech/version.json';

class AppUpdateInfo {
  const AppUpdateInfo({
    required this.version,
    required this.versionCode,
    required this.apkUrl,
    this.notes = '',
  });

  factory AppUpdateInfo.fromJson(Map<String, dynamic> json) {
    return AppUpdateInfo(
      version: '${json['version'] ?? ''}',
      versionCode: (json['versionCode'] as num?)?.toInt() ?? 0,
      apkUrl: '${json['apkUrl'] ?? ''}',
      notes: '${json['notes'] ?? ''}',
    );
  }

  final String version;
  final int versionCode;
  final String apkUrl;
  final String notes;

  bool get isNewer =>
      versionCode > appVersionCode ||
      (versionCode == appVersionCode &&
          compareVersions(version, appVersion) > 0);
}

/// Only our own hosts may supply an update APK, even if
/// version.json were ever tampered with.
bool isTrustedApkUrl(String url) {
  final uri = Uri.tryParse(url);
  if (uri == null || uri.scheme != 'https') return false;
  if (uri.host == 'miladda.rayhanabedin.tech') return true;
  return uri.host == 'github.com' &&
      uri.path.startsWith('/saif728086-stack/MealKhata/releases/download/');
}

/// Compares dotted version strings: 1 if [a] > [b], -1 if
/// [a] < [b], 0 when equal. Missing parts count as 0.
int compareVersions(String a, String b) {
  List<int> parts(String v) => v
      .split('.')
      .map((p) => int.tryParse(p.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0)
      .toList();
  final pa = parts(a);
  final pb = parts(b);
  final len = pa.length > pb.length ? pa.length : pb.length;
  for (var i = 0; i < len; i++) {
    final x = i < pa.length ? pa[i] : 0;
    final y = i < pb.length ? pb[i] : 0;
    if (x != y) return x > y ? 1 : -1;
  }
  return 0;
}

String _bnDigits(Object value) {
  const bn = ['0', '1', '2', '3', '4', '5', '6', '7', '8', '9'];
  return '$value'.replaceAllMapped(
    RegExp(r'[0-9]'),
    (m) => bn[int.parse(m.group(0)!)],
  );
}

Future<AppUpdateInfo?> _fetchLatest() async {
  final response = await http
      .get(Uri.parse(_versionJsonUrl))
      .timeout(const Duration(seconds: 10));
  if (response.statusCode != 200) return null;
  final decoded = jsonDecode(utf8.decode(response.bodyBytes));
  if (decoded is! Map<String, dynamic>) return null;
  final info = AppUpdateInfo.fromJson(decoded);
  return isTrustedApkUrl(info.apkUrl) ? info : null;
}

/// Checks for a newer version. Automatic checks fail silently
/// (offline, no update); a manual check from profile/drawer
/// always tells the user the result.
bool _updateCheckRunning = false;

Future<void> checkForAppUpdate(
  BuildContext context, {
  bool manual = false,
}) async {
  if (_updateCheckRunning) return;
  _updateCheckRunning = true;
  try {
    await _checkForAppUpdate(context, manual: manual);
  } finally {
    _updateCheckRunning = false;
  }
}

Future<void> _checkForAppUpdate(
  BuildContext context, {
  bool manual = false,
}) async {
  AppUpdateInfo? info;
  try {
    info = await _fetchLatest();
  } catch (e) {
    if (manual && context.mounted) {
      showCompactSnackBar(
        context,
        message: isNetworkError(e)
            ? networkErrorMessage
            : 'আপডেট চেক করা যায়নি। আবার চেষ্টা করুন।',
      );
    }
    return;
  }
  if (!context.mounted) return;
  if (info == null || !info.isNewer) {
    if (manual) {
      showCompactSnackBar(context, message: 'সর্বশেষ version-ই আছে');
    }
    return;
  }
  final detail = [
    'Version ${info.version}',
    if (info.notes.trim().isNotEmpty) info.notes.trim(),
  ].join('\n');
  final yes = await showConfirmDialog(
    context,
    icon: Icons.system_update_outlined,
    title: 'নতুন আপডেট এসেছে',
    detail: detail,
    warning: 'আপডেট app-এর ভিতরেই download হয়ে install হবে।',
    cancelLabel: 'পরে',
    confirmLabel: 'আপডেট করুন',
  );
  if (!yes || !context.mounted) return;
  await _downloadAndInstall(context, info);
}

Future<void> _downloadAndInstall(
  BuildContext context,
  AppUpdateInfo info,
) async {
  final progress = ValueNotifier<double?>(null);
  var cancelled = false;
  unawaited(
    showAppDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => PopScope(
        canPop: false,
        child: Dialog(
          backgroundColor: AppColors.background,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(28),
          ),
          insetPadding: const EdgeInsets.symmetric(
            horizontal: 28,
            vertical: 24,
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 28, 24, 24),
            child: ValueListenableBuilder<double?>(
              valueListenable: progress,
              builder: (context, value, _) => Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 64,
                    height: 64,
                    decoration: const BoxDecoration(
                      color: AppColors.primarySoft,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.download_outlined,
                      color: AppColors.primary,
                      size: 30,
                    ),
                  ),
                  const SizedBox(height: 18),
                  const Text(
                    'আপডেট download হচ্ছে',
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      color: AppColors.textBlack,
                    ),
                  ),
                  const SizedBox(height: 16),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: LinearProgressIndicator(
                      value: value,
                      minHeight: 10,
                      backgroundColor: AppColors.primarySoft,
                      color: AppColors.primary,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    value == null
                        ? 'শুরু হচ্ছে…'
                        : '${_bnDigits((value * 100).round())}%',
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textBlack,
                    ),
                  ),
                  const SizedBox(height: 18),
                  SizedBox(
                    width: double.infinity,
                    height: 48,
                    child: OutlinedButton(
                      onPressed: () {
                        cancelled = true;
                        Navigator.of(dialogContext).pop();
                      },
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.textBlack,
                        backgroundColor: Colors.white,
                        side: const BorderSide(color: AppColors.border),
                        minimumSize: const Size(0, 48),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                      child: const Text(
                        'বাতিল',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );

  String? error;
  File? apkFile;
  try {
    final dir =
        await getExternalStorageDirectory() ??
        await getApplicationDocumentsDirectory();
    apkFile = File('${dir.path}/mil-adda-update.apk');
    final request = http.Request('GET', Uri.parse(info.apkUrl));
    final response = await http.Client()
        .send(request)
        .timeout(const Duration(seconds: 30));
    if (response.statusCode != 200) {
      throw HttpException('HTTP ${response.statusCode}');
    }
    final total = response.contentLength ?? 0;
    var received = 0;
    final sink = apkFile.openWrite();
    try {
      await for (final chunk in response.stream) {
        if (cancelled) break;
        received += chunk.length;
        sink.add(chunk);
        if (total > 0) progress.value = received / total;
      }
    } finally {
      await sink.close();
    }
    if (cancelled) {
      await apkFile.delete().catchError((_) => apkFile!);
      return;
    }
    if (total > 0 && received < total) {
      throw const HttpException('incomplete download');
    }
  } catch (e) {
    error = isNetworkError(e)
        ? networkErrorMessage
        : 'আপডেট download হয়নি। আবার চেষ্টা করুন।';
  }

  if (!context.mounted) return;
  Navigator.of(context, rootNavigator: true).pop(); // progress dialog
  if (error != null || apkFile == null) {
    showCompactSnackBar(context, message: error ?? 'আপডেট হয়নি');
    return;
  }

  final result = await OpenFilex.open(
    apkFile.path,
    type: 'application/vnd.android.package-archive',
  );
  if (!context.mounted) return;
  if (result.type != ResultType.done) {
    showCompactSnackBar(
      context,
      message:
          'Install শুরু করা যায়নি। Phone-এর Settings থেকে '
          'মিল আড্ডা app-কে "অজানা app install" অনুমতি দিয়ে আবার চেষ্টা করুন।',
      duration: const Duration(seconds: 6),
    );
  }
}
