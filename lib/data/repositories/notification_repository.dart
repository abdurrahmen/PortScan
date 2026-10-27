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

final notificationReadsStreamProvider = StreamProvider<List<String>>((ref) {
  final repo = ref.watch(notificationRepositoryProvider);
  if (repo == null) return Stream.value([]);
  return repo.watchReadNotificationIds();
});

final notificationsRawStreamProvider = StreamProvider<List<AppNotification>>((ref) {
  final repo = ref.watch(notificationRepositoryProvider);
  if (repo == null) return Stream.value([]);
  return repo.watchNotifications();
});

final unreadNotificationCountProvider = StreamProvider<int>((ref) {
  final notifications = ref.watch(notificationsRawStreamProvider).valueOrNull ?? [];
  final readIds = ref.watch(notificationReadsStreamProvider).valueOrNull ?? [];
  final repo = ref.watch(notificationRepositoryProvider);
  if (repo == null) return Stream.value(0);

  final count = notifications.where((n) {
    final recipient = n.recipientMemberId;
    final isForMe = recipient == null || recipient == repo.memberId;
    return isForMe && !readIds.contains(n.id);
  }).length;

  return Stream.value(count);
});

final notificationsStreamProvider = StreamProvider<List<AppNotification>>((ref) {
  final notifications = ref.watch(notificationsRawStreamProvider).valueOrNull ?? [];
  final readIds = ref.watch(notificationReadsStreamProvider).valueOrNull ?? [];

  final resolved = notifications.map((n) {
    return AppNotification(
      id: n.id,
      companyId: n.companyId,
      recipientMemberId: n.recipientMemberId,
      senderMemberId: n.senderMemberId,
      type: n.type,
      title: n.title,
      body: n.body,
      data: n.data,
      read: readIds.contains(n.id),
      createdAt: n.createdAt,
    );
  }).toList();

  return Stream.value(resolved);
});

// ── Abstract interface ────────────────────────────────────────────────────────

abstract class NotificationRepository {
  String get memberId;
  Stream<List<AppNotification>> watchNotifications();
  Stream<List<String>> watchReadNotificationIds();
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
  @override
  final String memberId;

  SupabaseNotificationRepository({
    required this.supabase,
    required this.companyId,
    required this.memberId,
  });

  @override
  Stream<List<String>> watchReadNotificationIds() {
    return supabase
        .from('notification_reads')
        .stream(primaryKey: ['notification_id', 'member_id'])
        .eq('member_id', memberId)
        .map((rows) => rows.map((row) => row['notification_id'] as String).toList());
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
      await supabase.from('notification_reads').insert({
        'notification_id': id,
        'member_id': memberId,
      });
    } on PostgrestException catch (e) {
      if (e.code == '23505') return; // code 23505 is unique_violation, so already read
      throw AppException('Erreur: ${e.message}');
    } catch (_) {
      // Non-fatal
    }
  }

  @override
  Future<void> markAllRead() async {
    try {
      await supabase.rpc('mark_all_notifications_read', params: {
        'p_company_id': companyId,
        'p_member_id': memberId,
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
