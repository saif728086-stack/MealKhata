import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'config/supabase_config.dart';
import 'error_log.dart';

/// Background FCM handler. Notification messages are shown by
/// Android itself when the app is backgrounded/killed; this
/// covers data messages by showing a local notification.
@pragma('vm:entry-point')
Future<void> firebaseBackgroundHandler(RemoteMessage message) async {
  try {
    await Firebase.initializeApp();
    await PushNotifications.showLocal(message);
  } catch (_) {
    // Never crash the background isolate.
  }
}

/// Firebase Cloud Messaging client.
///
/// Client-ready only: sending needs a server credential
/// (Firebase service account) in a Supabase Edge Function.
/// See docs/push-notifications.md. The token is stored on
/// profiles.fcm_token (migration 00013); if that column does
/// not exist yet the save is skipped silently.
class PushNotifications {
  PushNotifications._();

  static final FlutterLocalNotificationsPlugin _local =
      FlutterLocalNotificationsPlugin();
  static bool _localReady = false;
  static StreamSubscription<String>? _tokenSub;
  static StreamSubscription<AuthState>? _authSub;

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
      _tokenSub ??= messaging.onRegistered.listen(saveToken);
      await messaging.register();
      // Save again after login (token may arrive before auth).
      if (SupabaseConfig.initialized) {
        _authSub ??= Supabase.instance.client.auth.onAuthStateChange.listen((
          state,
        ) async {
          if (state.session != null) {
            // Re-register so onRegistered fires and token saves
            // under the now signed-in user.
            await messaging.register();
          }
        });
      }
    } catch (e, s) {
      // Push must never block app start (e.g. no Play services).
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
    await _local.show(
      id: message.hashCode & 0x7fffffff,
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
  /// Guarded: missing column / offline / signed out = no-op.
  static Future<void> saveToken(String token) async {
    if (!SupabaseConfig.initialized) return;
    try {
      final client = Supabase.instance.client;
      final user = client.auth.currentUser;
      if (user == null) return;
      await client
          .from('profiles')
          .update({'fcm_token': token})
          .eq('id', user.id);
    } catch (_) {
      // Column may not exist until migration 00013 runs.
    }
  }
}
