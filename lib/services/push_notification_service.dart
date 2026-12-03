import 'dart:convert';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:http/http.dart' as http;
import '../config/app_config.dart';

@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  try {
    await Firebase.initializeApp();
  } catch (_) {}
}

class PushNotificationService {
  PushNotificationService._();
  static final PushNotificationService instance = PushNotificationService._();

  final FlutterLocalNotificationsPlugin _localNotifications =
      FlutterLocalNotificationsPlugin();

  bool _initialized = false;
  String? _currentUserId;

  static const AndroidNotificationChannel _androidChannel =
      AndroidNotificationChannel(
    'buddy_high_importance',
    'Buddy Notifications',
    description: 'Notifications for meetups, messages, and updates.',
    importance: Importance.high,
  );

  static FirebaseOptions get _webFirebaseOptions => FirebaseOptions(
        apiKey: AppConfig.firebaseWebApiKey,
        authDomain: AppConfig.firebaseWebAuthDomain,
        projectId: AppConfig.firebaseWebProjectId,
        storageBucket: AppConfig.firebaseWebStorageBucket,
        messagingSenderId: AppConfig.firebaseWebMessagingSenderId,
        appId: AppConfig.firebaseWebAppId,
      );

  /// Initialize Firebase & local notifications. Safe to call even if Firebase
  /// config files are not yet added (logs and returns gracefully).
  Future<void> initialize() async {
    if (_initialized) return;
    try {
      if (kIsWeb) {
        if (AppConfig.firebaseWebApiKey.isEmpty ||
            AppConfig.firebaseWebAppId.isEmpty) {
          debugPrint('PushNotificationService: Web Firebase config missing in .env');
          return;
        }
        await Firebase.initializeApp(options: _webFirebaseOptions);
      } else {
        await Firebase.initializeApp();
      }
    } catch (e) {
      debugPrint('PushNotificationService: Firebase.initializeApp skipped: $e');
      return;
    }

    FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);

    if (!kIsWeb) {
      const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
      const initSettings = InitializationSettings(android: androidInit);
      await _localNotifications.initialize(initSettings);

      await _localNotifications
          .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>()
          ?.createNotificationChannel(_androidChannel);
    }

    // Show foreground notifications on Android
    FirebaseMessaging.onMessage.listen((RemoteMessage message) {
      final notification = message.notification;
      if (notification == null) return;
      if (!kIsWeb) {
        _localNotifications.show(
          notification.hashCode,
          notification.title,
          notification.body,
          NotificationDetails(
            android: AndroidNotificationDetails(
              _androidChannel.id,
              _androidChannel.name,
              channelDescription: _androidChannel.description,
              importance: Importance.high,
              priority: Priority.high,
              icon: '@mipmap/ic_launcher',
            ),
          ),
        );
      }
    });

    FirebaseMessaging.instance.onTokenRefresh.listen((newToken) {
      if (_currentUserId != null) {
        _saveTokenToSupabase(_currentUserId!, newToken);
      }
    });

    _initialized = true;
  }

  /// Request permission and register the device's FCM token for [userId].
  Future<void> registerUser(String userId, {String? webVapidKey}) async {
    _currentUserId = userId;
    if (!_initialized) {
      await initialize();
      if (!_initialized) return;
    }

    try {
      final messaging = FirebaseMessaging.instance;
      final settings = await messaging.requestPermission(
        alert: true,
        badge: true,
        sound: true,
      );
      if (settings.authorizationStatus == AuthorizationStatus.denied) {
        return;
      }

      final token = await messaging.getToken(
        vapidKey: kIsWeb ? (webVapidKey ?? AppConfig.firebaseWebVapidKey) : null,
      );
      if (token != null && token.isNotEmpty) {
        await _saveTokenToSupabase(userId, token);
      }
    } catch (e) {
      debugPrint('PushNotificationService: registerUser error: $e');
    }
  }

  Future<void> _saveTokenToSupabase(String userId, String token) async {
    try {
      final url = Uri.parse(
        '${AppConfig.supabaseUrl}/rest/v1/user_fcm_tokens?on_conflict=user_id,token',
      );
      await http.post(
        url,
        headers: {
          'apikey': AppConfig.supabaseAnonKey,
          'Authorization': 'Bearer ${AppConfig.supabaseAnonKey}',
          'Content-Type': 'application/json',
          'Prefer': 'resolution=merge-duplicates',
        },
        body: jsonEncode({
          'user_id': userId,
          'token': token,
          'platform': kIsWeb ? 'web' : defaultTargetPlatform.name,
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        }),
      );
    } catch (e) {
      debugPrint('PushNotificationService: _saveTokenToSupabase error: $e');
    }
  }
}
