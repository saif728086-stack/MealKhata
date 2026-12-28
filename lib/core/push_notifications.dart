import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'config/supabase_config.dart';
import 'error_log.dart';

/// Background FCM handler. Notification messages are shown by
/// Android itself when the app is backgrounded/killed, so only
/// data-only messages need a local notification here (showing
/// both would duplicate the shade entry).
@pragma('vm:entry-point')
Future<void> firebaseBackgroundHandler(RemoteMessage message) async {
  try {
    await Firebase.initializeApp();
    if (message.notification == null) {
      await PushNotifications.showLocal(message);
    }
  } catch (_) {
    // Never crash the background isolate.
  }
}

/// Firebase Cloud Messaging client.
///
/// Token flow: the classic FCM token is saved to
/// profiles.fcm_token (column live since migration 00013) and
/// the send-push Edge Function targets it as `token`.
/// firebase_messaging 17 deprecates getToken/onTokenRefresh in
/// favour of register()/onRegistered, but register() throws on
/// Android unless FID registration is enabled in the manifest
/// and then yields a Firebase Installation ID, which FCM
/// targets as `fid`, not `token` — so the token API is the
/// correct match for the stored column and the function.
/// Sending steps: docs/push-notifications.md.
class PushNotifications {
  PushNotifications._();

  static final FlutterLocalNotificationsPlugin _local =
      FlutterLocalNotificationsPlugin();
  static bool _localReady = false;
  static StreamSubscription<String>? _tokenSub;
  static StreamSubscription<AuthState>? _authSub;
  static String? _lastToken;

  static const AndroidNotificationChannel _channel = AndroidNotificationChannel(
    'mil_adda_default',
    'মিল আড্ডা নোটিফিকেশন',
    description: 'মেসের হিসাব ও আপডেটের নোটিফিকেশন',
    importance: Importance.high,
  );

  static Future<void> init() async {
    try {
      await Firebase.initializeApp();
      FirebaseMessaging.onBackgroundMessage(firebaseBackgroundHandler);
      await _initLocal();
      final messaging = FirebaseMessaging.instance;
      // Android 13+ runtime permission (also iOS).
      await messaging.requestPermission(alert: true, badge: true, sound: true);
      await messaging.setForegroundNotificationPresentationOptions(
        alert: true,
        badge: true,
        sound: true,
      );
      FirebaseMessaging.onMessage.listen(showLocal);
      // ignore: deprecated_member_use
      _tokenSub ??= messaging.onTokenRefresh.listen(saveToken);
      await _fetchAndSaveToken(messaging);
      // Save again after login (token may arrive before auth,
      // and a different user may sign in on this phone).
      if (SupabaseConfig.initialized) {
        _authSub ??= Supabase.instance.client.auth.onAuthStateChange.listen((
          state,
        ) async {
          if (state.session != null) {
            await _fetchAndSaveToken(messaging);
          }
        });
      }
    } catch (e, s) {
      // Push must never block app start (e.g. no Play services).
      ErrorLog.record(e, s);
    }
  }

  static Future<void> _fetchAndSaveToken(FirebaseMessaging messaging) async {
    try {
      // ignore: deprecated_member_use
      final token = await messaging.getToken();
      if (token != null && token.isNotEmpty) {
        await saveToken(token);
      }
    } catch (e, s) {
      ErrorLog.record(e, s);
    }
  }

  static Future<void> _initLocal() async {
    if (_localReady) return;
    const settings = InitializationSettings(
      android: AndroidInitializationSettings('@drawable/ic_launcher'),
    );
    await _local.initialize(settings: settings);
    await _local
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >()
        ?.createNotificationChannel(_channel);
    _localReady = true;
  }

  static Future<void> showLocal(RemoteMessage message) async {
    final notification = message.notification;
    final title = notification?.title ?? message.data['title'] as String?;
    final body = notification?.body ?? message.data['body'] as String?;
    if (title == null && body == null) return;
    await _initLocal();
    final idSource =
        message.data['notification_id'] as String? ?? message.messageId;
    await _local.show(
      id: (idSource?.hashCode ?? message.hashCode) & 0x7fffffff,
      title: title ?? 'মিল আড্ডা',
      body: body ?? '',
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(
          _channel.id,
          _channel.name,
          channelDescription: _channel.description,
          importance: Importance.high,
          priority: Priority.high,
          icon: '@drawable/ic_launcher',
        ),
      ),
    );
  }

  /// Stores the token on the signed-in user's profile.
  /// Signed out = remember it for the post-login save;
  /// offline = no-op (next app start / token refresh retries).
  static Future<void> saveToken(String token) async {
    _lastToken = token;
    if (!SupabaseConfig.initialized) return;
    try {
      final client = Supabase.instance.client;
      final user = client.auth.currentUser;
      if (user == null) return;
      final updated = await client
          .from('profiles')
          .update({'fcm_token': token})
          .eq('id', user.id)
          .select('id');
      if ((updated as List).isEmpty) {
        // No profile row yet: create the minimum row so the
        // token is not lost. On conflict only fcm_token is
        // merged, other columns keep their values.
        await client.from('profiles').upsert({
          'id': user.id,
          'fcm_token': token,
        });
      }
    } catch (_) {
      // Offline or RLS hiccup: retried on next start/login.
    }
  }

  /// Last token seen this run, if any (diagnostics/tests).
  static String? get lastToken => _lastToken;
}
