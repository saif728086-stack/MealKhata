import 'dart:async';
import 'dart:ui';

import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app/app.dart';
import 'core/config/supabase_config.dart';
import 'core/error_log.dart';
import 'core/pending_invite.dart';
import 'core/push_notifications.dart';

Future<void> main() async {
  await runZonedGuarded(() async {
    WidgetsFlutterBinding.ensureInitialized();

    // Local error tracking (see ErrorLog). TODO(sentry): forward
    // to Sentry once Rayhan approves an account/project + DSN.
    FlutterError.onError = (details) {
      FlutterError.presentError(details);
      ErrorLog.record(details.exception, details.stack);
    };
    PlatformDispatcher.instance.onError = (error, stack) {
      ErrorLog.record(error, stack);
      return true;
    };

    if (SupabaseConfig.isConfigured) {
      await Supabase.initialize(
        url: SupabaseConfig.url,
        publishableKey: SupabaseConfig.anonKey,
      );
      SupabaseConfig.initialized = true;
    }
    await PendingInvite.load();
    // Fire-and-forget: push setup must not delay first frame.
    unawaited(PushNotifications.init());
    runApp(const MilAddaApp());
  }, (error, stack) => ErrorLog.record(error, stack));
}
