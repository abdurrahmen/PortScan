import 'package:flutter/foundation.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Service to handle system push notifications via Firebase Cloud Messaging (FCM).
/// Registers the device token in Supabase `member_devices` table.
class PushNotificationService {
  PushNotificationService._();

  static final _messaging = FirebaseMessaging.instance;
  static bool _initialized = false;

  /// Initialize Firebase and FCM listeners.
  /// Wraps initialization in a try-catch to prevent app crash if Firebase configuration is missing.
  static Future<void> initialize(SupabaseClient supabase, String companyId, String memberId) async {
    if (_initialized) return;

    try {
      // Initialize Firebase (will look for google-services.json / GoogleService-Info.plist)
      await Firebase.initializeApp();

      // Request notification permissions
      final settings = await _messaging.requestPermission(
        alert: true,
        badge: true,
        sound: true,
      );

      if (settings.authorizationStatus == AuthorizationStatus.authorized) {
        if (kDebugMode) {
          debugPrint('[PUSH] Notification permission granted.');
        }

        // Get the device token
        final token = await _messaging.getToken();
        if (token != null) {
          await registerDeviceToken(supabase, companyId, memberId, token);
        }

        // Listen for token updates
        _messaging.onTokenRefresh.listen((newToken) {
          registerDeviceToken(supabase, companyId, memberId, newToken);
        });

        // Set up foreground notification presentation
        await _messaging.setForegroundNotificationPresentationOptions(
          alert: true,
          badge: true,
          sound: true,
        );

        // Listen for foreground messages
        FirebaseMessaging.onMessage.listen((RemoteMessage message) {
          if (kDebugMode) {
            debugPrint('[PUSH] Foreground message received: ${message.notification?.title}');
          }
        });

        // Listen for background message taps causing app to open
        FirebaseMessaging.onMessageOpenedApp.listen((RemoteMessage message) {
          if (kDebugMode) {
            debugPrint('[PUSH] App opened by notification tap: ${message.data}');
          }
        });

        _initialized = true;
      } else {
        if (kDebugMode) {
          debugPrint('[PUSH] Notification permission denied.');
        }
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[PUSH] Firebase initialization / FCM setup failed: $e');
        debugPrint('[PUSH] Push notifications will not be active.');
      }
    }
  }

  /// Sends the device token to Supabase `member_devices` table.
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
        debugPrint('[PUSH] Token successfully registered in Supabase.');
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[PUSH] Failed to register token in Supabase: $e');
      }
    }
  }
}
