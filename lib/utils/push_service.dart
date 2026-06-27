// lib/services/push_service.dart
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter/foundation.dart';

class PushService {
  static const _kTokenKey = 'fcm_token';

  /// Local notifications (used for Android 13+ permission prompt & foreground banners)
  static final FlutterLocalNotificationsPlugin _fln =
      FlutterLocalNotificationsPlugin();

  /// Default Android channel used for foreground banners (when enabled).
  static const AndroidNotificationChannel _channel = AndroidNotificationChannel(
    'high_importance_channel',
    'High Importance Notifications',
    description: 'Used for important notifications.',
    importance: Importance.max,
  );

  /// Call once at app start/login.
  /// - Initializes local notifications (channel, icon)
  /// - Primes FCM token and keeps it fresh
  static Future<void> init() async {
    debugPrint('[PushService] Starting initialization...');
    
    // Init local notifications (safe to call multiple times)
    const initSettings = InitializationSettings(
      android: AndroidInitializationSettings('@mipmap/ic_launcher'),
    );
    await _fln.initialize(initSettings);
    debugPrint('[PushService] Local notifications initialized');

    // Ensure channel exists on Android
    await _fln
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >()
        ?.createNotificationChannel(_channel);
    debugPrint('[PushService] Notification channel created');

    // Prime token
    debugPrint('[PushService] Requesting FCM token...');
    try {
      final token = await FirebaseMessaging.instance.getToken();
      debugPrint('[PushService] FCM token received: ${token != null ? "YES (${token.length} chars)" : "NULL"}');
      if (token != null && token.isNotEmpty) {
        debugPrint('[PushService] Token: $token');
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(_kTokenKey, token);
        debugPrint('[PushService] Token saved to SharedPreferences');
      } else {
        debugPrint('[PushService] ERROR: Token is null or empty!');
      }
    } catch (e, stackTrace) {
      debugPrint('[PushService] ERROR getting FCM token: $e');
      debugPrint('[PushService] Stack trace: $stackTrace');
    }

    // Keep token fresh
    FirebaseMessaging.instance.onTokenRefresh.listen((newToken) async {
      debugPrint('[PushService] 🔁 FCM token refreshed: $newToken');
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_kTokenKey, newToken);
      if (kDebugMode) {
        // ignore: avoid_print
        print('🔁 FCM token refreshed: $newToken');
      }
    });
    debugPrint('[PushService] Token refresh listener registered');
    debugPrint('[PushService] Initialization complete');
  }

  /// Ask the user for notification permission (Android 13+ & iOS).
  /// Call once after the user lands in the app (e.g., home/login screen).
  static Future<void> requestPermissionsIfNeeded() async {
    debugPrint('[PushService] requestPermissionsIfNeeded() called');
    
    // ANDROID 13+: check & request via FLN wrapper
    final androidFln = _fln
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();

    final enabled =
        await (androidFln?.areNotificationsEnabled() ??
            Future<bool>.value(true));
    debugPrint('[PushService] Android notifications enabled: $enabled');
    
    if (enabled == false) {
      debugPrint('[PushService] Requesting Android notification permission...');
      await androidFln?.requestNotificationsPermission();
    }

    // iOS: system prompt
    debugPrint('[PushService] Requesting iOS notification permission...');
    final iosSettings = await FirebaseMessaging.instance.requestPermission(
      alert: true,
      badge: true,
      sound: true,
    );
    debugPrint('[PushService] iOS permission status: ${iosSettings.authorizationStatus}');

    // iOS: show alerts even when app is in foreground
    await FirebaseMessaging.instance
        .setForegroundNotificationPresentationOptions(
          alert: true,
          badge: true,
          sound: true,
        );
    debugPrint('[PushService] Permission request complete');
  }

  /// Enable showing a banner when an FCM arrives WHILE THE APP IS OPEN.
  /// Call this once (e.g., in your main/home screen's initState) if you want banners in foreground.
  static void enableForegroundBanners() {
    FirebaseMessaging.onMessage.listen((RemoteMessage m) async {
      final n = m.notification;
      if (n == null) return;

      await _fln.show(
        n.hashCode,
        n.title,
        n.body,
        const NotificationDetails(
          android: AndroidNotificationDetails(
            _PushServiceIds.channelId,
            _PushServiceIds.channelName,
            channelDescription: _PushServiceIds.channelDesc,
            importance: Importance.max,
            priority: Priority.high,
          ),
        ),
        payload: (m.data['route'] ?? '').toString(),
      );
    });
  }

  /// Returns stored token if available.
  static Future<String?> getStoredToken() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_kTokenKey);
  }

  /// Ensures we have a token; fetches if missing.
  static Future<String?> ensureToken() async {
    debugPrint('[PushService] ensureToken() called');
    var token = await getStoredToken();
    debugPrint('[PushService] Stored token: ${token != null ? "Found (${token.length} chars)" : "NULL"}');
    if (token == null || token.isEmpty) {
      debugPrint('[PushService] No stored token, fetching new token...');
      try {
        token = await FirebaseMessaging.instance.getToken();
        debugPrint('[PushService] New token fetched: ${token != null ? "YES (${token.length} chars)" : "NULL"}');
        if (token != null && token.isNotEmpty) {
          debugPrint('[PushService] Saving new token: $token');
          final prefs = await SharedPreferences.getInstance();
          await prefs.setString(_kTokenKey, token);
        } else {
          debugPrint('[PushService] ERROR: New token is null or empty!');
        }
      } catch (e, stackTrace) {
        debugPrint('[PushService] ERROR fetching token in ensureToken: $e');
        debugPrint('[PushService] Stack trace: $stackTrace');
      }
    } else {
      debugPrint('[PushService] Using stored token');
    }
    return token;
  }

  static Future<void> saveTokenIfNeeded() async {}
}

/// Keep these IDs centralized (same values as the channel above).
class _PushServiceIds {
  static const channelId = 'high_importance_channel';
  static const channelName = 'High Importance Notifications';
  static const channelDesc = 'Used for important notifications.';
}
