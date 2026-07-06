import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../models.dart';
import '../../core/services/session_service.dart';
import 'repository_helpers.dart';

// ignore: unused_import
export '../../core/services/session_service.dart' show AppException;

// ── Providers ─────────────────────────────────────────────────────────────────

final notificationRepositoryProvider = Provider<NotificationRepository?>((ref) {
  final session = ref.watch(sessionProvider);
  if (session == null || session.companyId.isEmpty || session.memberId.isEmpty) {
    return null;
  }
  return SupabaseNotificationRepository(
    supabase: supabaseClient,
    companyId: session.companyId,
    memberId: session.memberId,
  );
});

final unreadNotificationCountProvider = StreamProvider<int>((ref) {
  final repo = ref.watch(notificationRepositoryProvider);
  if (repo == null) return Stream.value(0);
  return repo.watchUnreadCount();
});

final notificationsStreamProvider = StreamProvider<List<AppNotification>>((ref) {
  final repo = ref.watch(notificationRepositoryProvider);
  if (repo == null) return Stream.value([]);
  return repo.watchNotifications();
});

// ── Abstract interface ────────────────────────────────────────────────────────

abstract class NotificationRepository {
  Stream<int> watchUnreadCount();
  Stream<List<AppNotification>> watchNotifications();
  Future<void> markRead(String id);
  Future<void> markAllRead();
  Future<void> createNotification({
    required String companyId,
    String? recipientMemberId,
    String? senderMemberId,
    required String type,
    required String title,
    required String body,
    Map<String, dynamic> data,
  });
}

// ── Supabase implementation ───────────────────────────────────────────────────

class SupabaseNotificationRepository implements NotificationRepository {
  final SupabaseClient supabase;
  final String companyId;
  final String memberId;

  SupabaseNotificationRepository({
    required this.supabase,
    required this.companyId,
    required this.memberId,
  });

  @override
  Stream<int> watchUnreadCount() {
    return supabase
        .from('notifications')
        .stream(primaryKey: ['id'])
        .eq('company_id', companyId)
        .map((rows) {
          return rows.where((row) {
            final recipient = row['recipient_member_id'] as String?;
            final isForMe = recipient == null || recipient == memberId;
            final isUnread = row['read'] as bool? ?? false;
            return isForMe && !isUnread;
          }).length;
        });
  }

  @override
  Stream<List<AppNotification>> watchNotifications() {
    return supabase
        .from('notifications')
        .stream(primaryKey: ['id'])
        .eq('company_id', companyId)
        .order('created_at', ascending: false)
        .map((rows) {
          final filtered = rows.where((row) {
            final recipient = row['recipient_member_id'] as String?;
            return recipient == null || recipient == memberId;
          }).take(50);
          return filtered.map((row) => AppNotification.fromRow(row)).toList();
        });
  }

  @override
  Future<void> markRead(String id) async {
    try {
      await supabase
          .from('notifications')
          .update({'read': true})
          .eq('id', id);
    } on PostgrestException catch (e) {
      throw AppException('Erreur: ${e.message}');
    } catch (_) {
      // Non-fatal — mark-read failures should not crash the UI
    }
  }

  @override
  Future<void> markAllRead() async {
    try {
      // Mark all unread notifications for this member (direct + broadcast)
      await supabase
          .from('notifications')
          .update({'read': true})
          .eq('company_id', companyId)
          .eq('recipient_member_id', memberId)
          .eq('read', false);

      // Also mark broadcast (null recipient) notifications
      await supabase.rpc('mark_broadcast_notifications_read', params: {
        'p_company_id': companyId,
      }).catchError((_) async {
        // Fallback: direct update if RPC not available
        // Supabase Dart client uses .isFilter() for IS NULL
        await supabase
            .from('notifications')
            .update({'read': true})
            .eq('company_id', companyId)
            .filter('recipient_member_id', 'is', 'null')
            .eq('read', false);
      });
    } on PostgrestException catch (_) {
      // Non-fatal
    } catch (_) {
      // Non-fatal
    }
  }

  @override
  Future<void> createNotification({
    required String companyId,
    String? recipientMemberId,
    String? senderMemberId,
    required String type,
    required String title,
    required String body,
    Map<String, dynamic> data = const {},
  }) async {
    try {
      await supabase.from('notifications').insert({
        'company_id': companyId,
        'recipient_member_id': recipientMemberId,
        'sender_member_id': senderMemberId,
        'type': type,
        'title': title,
        'body': body,
        'data': data,
        'read': false,
      });
    } on PostgrestException catch (e) {
      throw AppException('Erreur création notification: ${e.message}');
    } catch (e) {
      throw AppException('Erreur de connexion. Vérifiez votre réseau.');
    }
  }
}
