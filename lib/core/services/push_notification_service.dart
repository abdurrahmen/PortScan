import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:flutter/foundation.dart';

@pragma('vm:entry-point')
Future<void> _firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  debugPrint('========== [PUSH BACKGROUND CLIENT RECEIVED] ==========');
  debugPrint('Message ID: ${message.messageId}');
  debugPrint('Sender: ${message.from}');
  debugPrint('Notification Title: ${message.notification?.title}');
  debugPrint('Notification Body: ${message.notification?.body}');
  debugPrint('Data: ${message.data}');
  debugPrint('========================================================');
}

void _logMessagePayload(String trigger, RemoteMessage message) {
  if (kDebugMode) {
    debugPrint('========== [NOTIFICATION RECEPTION: $trigger] ==========');
    debugPrint('Message ID: ${message.messageId}');
    debugPrint('Sender: ${message.from}');
    debugPrint('Notification Title: ${message.notification?.title}');
    debugPrint('Notification Body: ${message.notification?.body}');
    debugPrint('Data: ${message.data}');
    debugPrint('========================================================');
  }
}

class PushNotificationService {
  FirebaseMessaging? _messagingInstance;
  FirebaseMessaging get _messaging => _messagingInstance ??= FirebaseMessaging.instance;
  final _localNotifications = FlutterLocalNotificationsPlugin();

  static bool _initialized = false;
  static int initializeCallCount = 0;

  Future<void> initialise(String memberId, String companyId) async {
    if (_initialized) {
      if (kDebugMode) {
        debugPrint('[PUSH] Already initialized. Skipping initialization to prevent duplicate listeners.');
      }
      return;
    }

    String currentStep = 'initialise() entered';
    if (kDebugMode) {
      debugPrint('[PUSH] Step: $currentStep');
    }

    try {
      currentStep = 'permission request started';
      if (kDebugMode) {
        debugPrint('[PUSH] Step: $currentStep');
      }
      final settings = await _messaging.requestPermission(
        alert: true, badge: true, sound: true,
      );

      currentStep = 'permission status';
      if (kDebugMode) {
        debugPrint('[PUSH] Step: $currentStep. Status: ${settings.authorizationStatus}');
      }
      if (settings.authorizationStatus != AuthorizationStatus.authorized &&
          settings.authorizationStatus != AuthorizationStatus.provisional) {
        debugPrint('[PUSH] Permission denied. Aborting initialization.');
        return;
      }

      currentStep = 'local notification initialization';
      if (kDebugMode) {
        debugPrint('[PUSH] Step: $currentStep');
      }
      const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
      await _localNotifications.initialize(
        const InitializationSettings(android: androidInit),
      );
      if (kDebugMode) {
        debugPrint('[PUSH] Local notifications initialized successfully');
      }

      currentStep = 'FCM token request';
      if (kDebugMode) {
        debugPrint('[PUSH] Step: $currentStep');
      }
      final token = await _messaging.getToken();

      currentStep = 'returned token';
      if (kDebugMode) {
        debugPrint('[PUSH] Step: $currentStep: $token');
      }
      if (token != null) {
        await _saveToken(memberId, companyId, token);
      } else {
        if (kDebugMode) {
          debugPrint('[PUSH] Warning: Returned FCM token is NULL');
        }
      }

      currentStep = 'token refresh listener setup';
      if (kDebugMode) {
        debugPrint('[PUSH] Step: $currentStep');
      }
      _messaging.onTokenRefresh.listen((newToken) {
        if (kDebugMode) {
          debugPrint('[PUSH] Token refreshed: ${newToken.substring(0, newToken.length.clamp(0, 20))}...');
        }
        _saveToken(memberId, companyId, newToken);
      });

      currentStep = 'listener registration';
      if (kDebugMode) {
        debugPrint('[PUSH] Step: $currentStep');
      }

      // 1. Foreground messaging
      FirebaseMessaging.onMessage.listen((message) {
        _logMessagePayload('onMessage', message);
        final notification = message.notification;
        if (notification != null) {
          _localNotifications.show(
            notification.hashCode,
            notification.title,
            notification.body,
            const NotificationDetails(
              android: AndroidNotificationDetails(
                'portscan_default',
                'PortScan',
                importance: Importance.high,
                priority: Priority.high,
              ),
            ),
          );
        }
      });

      // 2. Background messaging
      FirebaseMessaging.onBackgroundMessage(_firebaseMessagingBackgroundHandler);

      // 3. Message opened app
      FirebaseMessaging.onMessageOpenedApp.listen((message) {
        _logMessagePayload('onMessageOpenedApp', message);
      });

      // 4. Initial message
      try {
        final message = await _messaging.getInitialMessage();
        if (message != null) {
          _logMessagePayload('getInitialMessage', message);
        } else {
          if (kDebugMode) {
            debugPrint('[PUSH] getInitialMessage returned null');
          }
        }
      } catch (e, stack) {
        if (kDebugMode) {
          debugPrint('[PUSH] getInitialMessage FAILED at step "$currentStep": $e\n$stack');
        }
        rethrow;
      }

      currentStep = 'initialization completed';
      if (kDebugMode) {
        debugPrint('[PUSH] Step: $currentStep');
      }
      _initialized = true;
    } catch (e, stack) {
      if (kDebugMode) {
        debugPrint('[PUSH] EXCEPTION at step "$currentStep": $e');
        debugPrint('$stack');
      }
      rethrow;
    }
  }

  Future<void> _saveToken(String memberId, String companyId, String token) async {
    final platform = defaultTargetPlatform == TargetPlatform.iOS ? 'ios' : 'android';
    final tokenStart = token.length > 20 ? token.substring(0, 20) : token;

    if (kDebugMode) {
      debugPrint('[PUSH] _saveToken() started.');
      debugPrint('[PUSH]   memberId: $memberId');
      debugPrint('[PUSH]   companyId: $companyId');
      debugPrint('[PUSH]   platform: $platform');
      debugPrint('[PUSH]   FCM Token (Start): $tokenStart');
    }

    if (companyId.isEmpty) {
      throw ArgumentError('[PUSH] companyId is empty. The public.member_devices table requires company_id as NOT NULL!');
    }

    try {
      final dataToInsert = {
        'member_id': memberId,
        'company_id': companyId,
        'fcm_token': token,
        'platform': platform,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      };

      if (kDebugMode) {
        debugPrint('[PUSH] Upserting row: $dataToInsert');
      }

      final response = await Supabase.instance.client
          .from('member_devices')
          .upsert(dataToInsert, onConflict: 'member_id,fcm_token')
          .select();

      if (response == null || response.isEmpty) {
        throw Exception('[PUSH] Upsert complete but database returned empty list. Verification failed.');
      }

      if (kDebugMode) {
        debugPrint('[PUSH] Token saved successfully in Supabase. Returned row: $response');
      }
    } catch (e, stack) {
      if (kDebugMode) {
        debugPrint('[PUSH] Failed to save token:');
        debugPrint('  Exception: $e');
        debugPrint('  Stack trace:\n$stack');
        if (e is PostgrestException) {
          debugPrint('  PostgREST Error message: ${e.message}');
          debugPrint('  PostgREST Error code: ${e.code}');
          debugPrint('  PostgREST Error details: ${e.details}');
          debugPrint('  PostgREST Error hint: ${e.hint}');
        }
      }
      rethrow;
    }
  }

  static Future<void> initialize(
    SupabaseClient supabase,
    String companyId,
    String memberId,
  ) async {
    if (kIsWeb) {
      if (kDebugMode) {
        debugPrint('[PUSH] Push notifications not configured for web.');
      }
      return;
    }
    initializeCallCount++;
    if (kDebugMode) {
      debugPrint('[SESSION LIFE] PushNotificationService.initialize() called (Count: $initializeCallCount)');
      debugPrint('[SESSION LIFE] memberId: $memberId, companyId: $companyId');
    }
    try {
      final service = PushNotificationService();
      await service.initialise(memberId, companyId);
      if (kDebugMode) {
        debugPrint('[SESSION LIFE] PushNotificationService.initialize() finished');
      }
    } catch (e, stack) {
      if (kDebugMode) {
        debugPrint('[SESSION LIFE] PushNotificationService.initialize() FAILED: $e\n$stack');
      }
      rethrow;
    }
  }

  static Future<void> checkAndNotifyVesselCompletion(
    SupabaseClient supabase,
    String companyId,
    String vesselId,
  ) async {
    try {
      final progressData = await supabase
          .from('vessel_progress')
          .select()
          .eq('id', vesselId)
          .maybeSingle();

      if (progressData != null) {
        final totalRecente = progressData['total_recente'] as int? ?? 0;
        final doneRecente = progressData['done_recente'] as int? ?? 0;
        final expectedAncienne = progressData['expected_old_vehicles'] as int? ?? 0;
        final foundAncienne = progressData['found_old_vehicles'] as int? ?? 0;
        final status = progressData['status'] as String? ?? 'active';

        // Check if DB status is completed or metrics correspond to full completion
        if (status == 'completed' || (totalRecente > 0 && doneRecente == totalRecente && foundAncienne >= expectedAncienne)) {
          final vesselName = progressData['name'] as String? ?? 'Navire';

          final companyMembers = await supabase
              .from('members')
              .select('id')
              .eq('company_id', companyId)
              .eq('active', true);

          for (var m in (companyMembers as List)) {
            final mId = m['id'] as String;
            final body = {
              'member_id': mId,
              'title': 'Navire Complet ! 🎉',
              'body': 'Le navire "$vesselName" est au complet. Tous les contrôles sont terminés.',
              'data': {
                'click_action': 'FLUTTER_NOTIFICATION_CLICK',
                'vessel_id': vesselId,
                'type': 'vessel_completion',
              },
            };
            if (kDebugMode) {
              debugPrint('[EDGE FUNCTION] Invoking send-push body: $body');
            }
            try {
              final response = await supabase.functions.invoke('send-push', body: body);
              if (kDebugMode) {
                debugPrint('[EDGE FUNCTION] Response status: ${response.status}');
                debugPrint('[EDGE FUNCTION] Response body: ${response.data}');
              }
            } catch (e, stack) {
              // ignore: avoid_print
              print('[EDGE FUNCTION] Exception invoking send-push: $e');
              // ignore: avoid_print
              print('Stack trace:\n$stack');
              rethrow;
            }
          }
        }
      }
    } catch (e, stack) {
      // ignore: avoid_print
      print('[PUSH] Vessel completion notifier error: $e');
      // ignore: avoid_print
      print('Stack trace:\n$stack');
      rethrow;
    }
  }

  static Future<void> sendNotificationToAllMembers({
    required SupabaseClient supabase,
    required String companyId,
    required String title,
    required String body,
    required Map<String, dynamic> data,
    String? excludeMemberId,
  }) async {
    try {
      final companyMembers = await supabase
          .from('members')
          .select('id')
          .eq('company_id', companyId)
          .eq('active', true);

      for (var m in (companyMembers as List)) {
        final mId = m['id'] as String;
        if (excludeMemberId != null && mId == excludeMemberId) {
          continue;
        }
        final payload = {
          'member_id': mId,
          'title': title,
          'body': body,
          'data': {
            'click_action': 'FLUTTER_NOTIFICATION_CLICK',
            ...data,
          },
        };
        if (kDebugMode) {
          debugPrint('[EDGE FUNCTION] Invoking send-push body: $payload');
        }
        try {
          final response = await supabase.functions.invoke('send-push', body: payload);
          if (kDebugMode) {
            debugPrint('[EDGE FUNCTION] Response status: ${response.status}');
            debugPrint('[EDGE FUNCTION] Response body: ${response.data}');
          }
        } catch (e) {
          // ignore: avoid_print
          print('[EDGE FUNCTION] Exception invoking send-push: $e');
        }
      }
    } catch (e, stack) {
      // ignore: avoid_print
      print('[PUSH] Error in sendNotificationToAllMembers: $e');
      // ignore: avoid_print
      print('Stack trace:\n$stack');
    }
  }
}

