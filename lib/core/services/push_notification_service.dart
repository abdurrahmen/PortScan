import 'package:flutter/foundation.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../firebase_options.dart';

/// Background handler — MUST be a top-level function (not a class method).
/// Called when a notification arrives while the app is terminated or in background.
@pragma('vm:entry-point')
Future<void> _firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  // Firebase must be initialized in the background isolate before anything else.
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  if (kDebugMode) {
    debugPrint('[PUSH] Background notification received: ${message.notification?.title}');
  }
}

/// Service to handle system push notifications via Firebase Cloud Messaging (FCM).
/// Registers the device token in Supabase `member_devices` table.
class PushNotificationService {
  PushNotificationService._();

  static final _messaging = FirebaseMessaging.instance;
  static bool _initialized = false;

  /// Initialize Firebase and FCM listeners.
  static Future<void> initialize(
    SupabaseClient supabase,
    String companyId,
    String memberId,
  ) async {
    if (_initialized) return;

    try {
      // Initialize Firebase with the generated options (fixes silent crash)
      await Firebase.initializeApp(
        options: DefaultFirebaseOptions.currentPlatform,
      );

      // Register the background handler (must be called before any other FCM usage)
      FirebaseMessaging.onBackgroundMessage(_firebaseMessagingBackgroundHandler);

      // Request notification permissions
      final settings = await _messaging.requestPermission(
        alert: true,
        badge: true,
        sound: true,
      );

      if (kDebugMode) {
        debugPrint('[PUSH] Permission status: ${settings.authorizationStatus}');
      }

      if (settings.authorizationStatus == AuthorizationStatus.authorized ||
          settings.authorizationStatus == AuthorizationStatus.provisional) {

        // Get the FCM token
        final token = await _messaging.getToken();
        if (kDebugMode) {
          debugPrint('[PUSH] FCM token: ${token?.substring(0, 20)}...');
        }
        if (token != null) {
          await registerDeviceToken(supabase, companyId, memberId, token);
        }

        // Listen for token refreshes
        _messaging.onTokenRefresh.listen((newToken) {
          if (kDebugMode) {
            debugPrint('[PUSH] Token refreshed, re-registering.');
          }
          registerDeviceToken(supabase, companyId, memberId, newToken);
        });

        // Foreground notifications: show as system notification (Android 13+)
        await _messaging.setForegroundNotificationPresentationOptions(
          alert: true,
          badge: true,
          sound: true,
        );

        // Foreground message listener
        FirebaseMessaging.onMessage.listen((RemoteMessage message) {
          if (kDebugMode) {
            debugPrint('[PUSH] Foreground message: ${message.notification?.title}');
          }
        });

        // App opened from notification tap
        FirebaseMessaging.onMessageOpenedApp.listen((RemoteMessage message) {
          if (kDebugMode) {
            debugPrint('[PUSH] Notification tap opened app: ${message.data}');
          }
        });

        // Check if app was launched from a terminated state via notification
        final initialMessage = await _messaging.getInitialMessage();
        if (initialMessage != null && kDebugMode) {
          debugPrint('[PUSH] App launched by notification: ${initialMessage.data}');
        }

        _initialized = true;
        if (kDebugMode) {
          debugPrint('[PUSH] Push notifications initialized successfully.');
        }
      } else {
        if (kDebugMode) {
          debugPrint('[PUSH] Notification permission denied — no push notifications.');
        }
      }
    } on UnsupportedError catch (e) {
      // Platform not configured (e.g. web, desktop) — safe to ignore
      if (kDebugMode) {
        debugPrint('[PUSH] Platform not configured for FCM: $e');
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[PUSH] Firebase init failed: $e');
      }
    }
  }

  /// Register device FCM token in Supabase `member_devices` table.
  static Future<void> registerDeviceToken(
    SupabaseClient supabase,
    String companyId,
    String memberId,
    String token,
  ) async {
    try {
      final platform = kIsWeb
          ? 'web'
          : defaultTargetPlatform == TargetPlatform.iOS
              ? 'ios'
              : defaultTargetPlatform == TargetPlatform.android
                  ? 'android'
                  : 'desktop';

      await supabase.from('member_devices').upsert(
        {
          'member_id': memberId,
          'company_id': companyId,
          'platform': platform,
          'token': token,
          'last_seen_at': DateTime.now().toIso8601String(),
        },
        onConflict: 'member_id, token',
      );

      if (kDebugMode) {
        debugPrint('[PUSH] Token registered in Supabase for $platform.');
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[PUSH] Failed to register token: $e');
      }
    }
  }
}
