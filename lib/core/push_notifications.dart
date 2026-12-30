import 'dart:ui' show Color;
import 'dart:async';
import 'dart:convert';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'config/supabase_config.dart';
import 'error_log.dart';

import 'package:shared_preferences/shared_preferences.dart';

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
  static bool _started = false;
  static bool _saveSuppressed = false;

  /// Human-readable last push step, shown on the profile
  /// screen so a silent token failure is visible on-device.
  static String status = 'শুরু হয়নি';

  /// Notification tap (push shade or local): data map with
  /// kind/mess_id/title/body. The app sets this to deep-link
  /// to the place the notification is about.
  static void Function(Map<String, dynamic> data)? onTap;

  static void _handleTap(Map<String, dynamic> data) {
    try {
      onTap?.call(data);
    } catch (_) {}
  }

  static Future<void> _setStatus(String value) async {
    status = value;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('push_status', value);
    } catch (_) {}
  }

  static const String chatMutedKey = 'chat_notifications_muted';

  /// Per-user chat mute: local pref (foreground/background
  /// data messages) + profiles.chat_notifications_muted
  /// (server skips chat push entirely; migration 00018).
  static Future<bool> chatMuted() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getBool(chatMutedKey) ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<void> setChatMuted(bool muted) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(chatMutedKey, muted);
    } catch (_) {}
    // Best effort server sync; column arrives with 00018.
    try {
      if (!SupabaseConfig.initialized) return;
      final client = Supabase.instance.client;
      final user = client.auth.currentUser;
      if (user == null) return;
      await client
          .from('profiles')
          .update({'chat_notifications_muted': muted})
          .eq('id', user.id);
    } catch (_) {}
  }

  static Future<String> savedStatus() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getString('push_status') ?? status;
    } catch (_) {
      return status;
    }
  }

  static const AndroidNotificationChannel _channel = AndroidNotificationChannel(
    'mil_adda_default',
    'মিল আড্ডা নোটিফিকেশন',
    description: 'মেসের হিসাব ও আপডেটের নোটিফিকেশন',
    importance: Importance.high,
  );

  static Future<void> init() async {
    if (_started) {
      await ensureTokenSaved();
      return;
    }
    _started = true;
    // Auth listener first: a login during setup must not be
    // missed, and every step below is isolated so one failure
    // (local notifications, permission) cannot stop the token.
    if (SupabaseConfig.initialized) {
      _authSub ??= Supabase.instance.client.auth.onAuthStateChange.listen((
        state,
      ) async {
        if (state.session != null) {
          _saveSuppressed = false;
          await ensureTokenSaved();
        }
      });
    }
    try {
      await Firebase.initializeApp();
    } catch (e, s) {
      await _setStatus('Firebase শুরু হয়নি: $e');
      ErrorLog.record(e, s);
      return;
    }
    try {
      FirebaseMessaging.onBackgroundMessage(firebaseBackgroundHandler);
      FirebaseMessaging.onMessage.listen(showLocal);
      // Shade tap while backgrounded, and cold start from a tap.
      FirebaseMessaging.onMessageOpenedApp.listen(
        (message) => _handleTap(message.data),
      );
      FirebaseMessaging.instance.getInitialMessage().then((message) {
        if (message != null) _handleTap(message.data);
      });
      // ignore: deprecated_member_use
      _tokenSub ??= FirebaseMessaging.instance.onTokenRefresh.listen(saveToken);
    } catch (e, s) {
      ErrorLog.record(e, s);
    }
    // Token before permission/local setup: neither may block it.
    await ensureTokenSaved();
    try {
      await _initLocal();
    } catch (e, s) {
      await _setStatus('Local notification হয়নি: $e');
      ErrorLog.record(e, s);
    }
    try {
      final settings = await FirebaseMessaging.instance.requestPermission(
        alert: true,
        badge: true,
        sound: true,
      );
      await FirebaseMessaging.instance
          .setForegroundNotificationPresentationOptions(
            alert: true,
            badge: true,
            sound: true,
          );
      if (settings.authorizationStatus == AuthorizationStatus.denied) {
        await _setStatus('Notification অনুমতি বন্ধ আছে');
      }
      // Permission dialog can race token registration; retry.
      await ensureTokenSaved();
    } catch (e, s) {
      ErrorLog.record(e, s);
    }
  }

  /// Fetch + save now (app start, login, profile retry).
  static Future<void> ensureTokenSaved() async {
    if (_saveSuppressed) return;
    for (var attempt = 0; attempt < 8; attempt++) {
      try {
        // ignore: deprecated_member_use
        final token = await FirebaseMessaging.instance.getToken().timeout(
          const Duration(seconds: 15),
        );
        if (token == null || token.isEmpty) {
          await _setStatus('Token পাওয়া যায়নি');
        } else if (await saveToken(token)) {
          return;
        }
      } catch (e, s) {
        await _setStatus('Token আনা যায়নি: $e');
        ErrorLog.record(e, s);
      }
      if (attempt < 7) {
        await Future<void>.delayed(Duration(seconds: 2 * (attempt + 1)));
      }
    }
  }

  static Future<void> _initLocal() async {
    if (_localReady) return;
    const settings = InitializationSettings(
      android: AndroidInitializationSettings('@drawable/ic_stat_miladda'),
    );
    await _local.initialize(
      settings: settings,
      onDidReceiveNotificationResponse: (response) {
        final payload = response.payload;
        if (payload == null || payload.isEmpty) return;
        try {
          _handleTap(Map<String, dynamic>.from(jsonDecode(payload) as Map));
        } catch (_) {}
      },
    );
    final launch = await _local.getNotificationAppLaunchDetails();
    final launchPayload = launch?.notificationResponse?.payload;
    if (launch?.didNotificationLaunchApp == true &&
        launchPayload != null &&
        launchPayload.isNotEmpty) {
      try {
        _handleTap(Map<String, dynamic>.from(jsonDecode(launchPayload) as Map));
      } catch (_) {}
    }
    await _local
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >()
        ?.createNotificationChannel(_channel);
    _localReady = true;
  }

  static Future<void> showLocal(RemoteMessage message) async {
    if (message.data['kind'] == 'chat_message' && await chatMuted()) {
      return;
    }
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
      payload: jsonEncode(message.data),
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(
          _channel.id,
          _channel.name,
          channelDescription: _channel.description,
          importance: Importance.high,
          priority: Priority.high,
          icon: '@drawable/ic_stat_miladda',
          color: Color(0xFFF97316),
        ),
      ),
    );
  }

  /// Stores the token on the signed-in user's profile and
  /// verifies the row actually carries it. Returns success.
  static Future<bool> saveToken(String token) async {
    _lastToken = token;
    if (_saveSuppressed) {
      await _setStatus('Logout — notification বন্ধ');
      return false;
    }
    if (!SupabaseConfig.initialized) {
      await _setStatus('Database তৈরি নয়');
      return false;
    }
    try {
      final client = Supabase.instance.client;
      final user = client.auth.currentUser;
      if (user == null) {
        await _setStatus('Login-এর পর token save হবে');
        return false;
      }
      // One phone, one account: claim_fcm_token (migration
      // 00031) also removes this token from any previous
      // account on this phone, so both accounts' push never
      // lands here. Falls back to a plain own-profile update
      // until that migration is live.
      try {
        final claimed = await client.rpc(
          'claim_fcm_token',
          params: {'p_token': token},
        );
        if (claimed == true) {
          await _setStatus('চালু আছে ✓');
          return true;
        }
      } catch (_) {}
      var updated = await client
          .from('profiles')
          .update({'fcm_token': token})
          .eq('id', user.id)
          .select('id, fcm_token');
      if ((updated as List).isEmpty) {
        updated = await client
            .from('profiles')
            .upsert({'id': user.id, 'fcm_token': token})
            .select('id, fcm_token');
      }
      final saved =
          (updated as List).isNotEmpty &&
          (updated.first as Map)['fcm_token'] == token;
      await _setStatus(saved ? 'চালু আছে ✓' : 'Token save যাচাই হয়নি');
      return saved;
    } catch (e, s) {
      await _setStatus('Token save হয়নি: $e');
      ErrorLog.record(e, s);
      return false;
    }
  }

  /// Logout: this device must stop receiving the account's
  /// push. Clear profiles.fcm_token (only if it is this
  /// device's token, so another logged-in phone keeps its
  /// push), invalidate the device token, and suppress any
  /// in-flight token save until the next login. Best effort:
  /// logout itself must never be blocked by this.
  static Future<void> clearTokenOnLogout() async {
    _saveSuppressed = true;
    String? token = _lastToken;
    try {
      // ignore: deprecated_member_use
      token ??= await FirebaseMessaging.instance.getToken().timeout(
        const Duration(seconds: 5),
      );
    } catch (_) {}
    try {
      if (SupabaseConfig.initialized) {
        final client = Supabase.instance.client;
        final user = client.auth.currentUser;
        if (user != null) {
          var query = client
              .from('profiles')
              .update({'fcm_token': null})
              .eq('id', user.id);
          if (token != null && token.isNotEmpty) {
            query = query.eq('fcm_token', token);
          }
          await query;
        }
      }
    } catch (e, s) {
      ErrorLog.record(e, s);
    }
    try {
      // ignore: deprecated_member_use
      await FirebaseMessaging.instance.deleteToken();
    } catch (_) {}
    _lastToken = null;
    await _setStatus('Logout — notification বন্ধ');
  }

  /// Last token seen this run, if any (diagnostics/tests).
  static String? get lastToken => _lastToken;
}
