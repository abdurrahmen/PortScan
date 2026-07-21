import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:flutter/foundation.dart';

class PushNotificationService {
  final _messaging = FirebaseMessaging.instance;
  final _localNotifications = FlutterLocalNotificationsPlugin();

  Future<void> initialise(String memberId) async {
    final settings = await _messaging.requestPermission(
      alert: true, badge: true, sound: true,
    );
    if (settings.authorizationStatus != AuthorizationStatus.authorized &&
        settings.authorizationStatus != AuthorizationStatus.provisional) {
      debugPrint('[PUSH] Permission denied');
      return;
    }

    const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
    await _localNotifications.initialize(
      const InitializationSettings(android: androidInit),
    );

    final token = await _messaging.getToken();
    if (token != null) {
      await _saveToken(memberId, token);
    }

    _messaging.onTokenRefresh.listen((newToken) => _saveToken(memberId, newToken));

    FirebaseMessaging.onMessage.listen((message) {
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
  }

  Future<void> _saveToken(String memberId, String token) async {
    try {
      await Supabase.instance.client.from('member_devices').upsert({
        'member_id': memberId,
        'fcm_token': token,
        'platform': defaultTargetPlatform == TargetPlatform.iOS ? 'ios' : 'android',
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      }, onConflict: 'member_id,fcm_token');
      debugPrint('[PUSH] Token saved successfully in Supabase.');
    } catch (e) {
      debugPrint('[PUSH] Failed to save token: $e');
    }
  }

  static Future<void> initialize(
    SupabaseClient supabase,
    String companyId,
    String memberId,
  ) async {
    try {
      final service = PushNotificationService();
      await service.initialise(memberId);
    } catch (e) {
      debugPrint('[PUSH] Static initialize error: $e');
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
            try {
              await supabase.functions.invoke('send-push', body: {
                'member_id': mId,
                'title': 'Navire Complet ! 🎉',
                'body': 'Le navire "$vesselName" est au complet. Tous les contrôles sont terminés.',
                'data': {
                  'click_action': 'FLUTTER_NOTIFICATION_CLICK',
                  'vessel_id': vesselId,
                  'type': 'vessel_completion',
                },
              });
            } catch (e) {
              // ignore: avoid_print
              print('[PUSH] Error sending vessel completion push: $e');
            }
          }
        }
      }
    } catch (e) {
      // ignore: avoid_print
      print('[PUSH] Vessel completion notifier error: $e');
    }
  }
}
