import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../mock_data.dart';
import '../models.dart';
import '../../core/services/session_service.dart';
import 'repository_helpers.dart';

// --- CHAT MODELS ---
class ChatMessage {
  final String id;
  final String channelId;
  final String senderId;
  final String senderName;
  final String content;
  final DateTime createdAt;

  ChatMessage({
    required this.id,
    required this.channelId,
    required this.senderId,
    required this.senderName,
    required this.content,
    required this.createdAt,
  });
}

class ChatChannel {
  final String id;
  final String? name; // null/empty for DMs
  final bool isGroup;
  final List<String> memberIds;
  final ChatMessage? lastMessage;
  final int unreadCount;

  ChatChannel({
    required this.id,
    this.name,
    required this.isGroup,
    required this.memberIds,
    this.lastMessage,
    this.unreadCount = 0,
  });

  ChatChannel copyWith({
    String? name,
    bool? isGroup,
    List<String>? memberIds,
    ChatMessage? lastMessage,
    int? unreadCount,
  }) {
    return ChatChannel(
      id: id,
      name: name ?? this.name,
      isGroup: isGroup ?? this.isGroup,
      memberIds: memberIds ?? this.memberIds,
      lastMessage: lastMessage ?? this.lastMessage,
      unreadCount: unreadCount ?? this.unreadCount,
    );
  }
}

// --- REPOSITORY PROVIDER ---
final chatRepositoryProvider = Provider<ChatRepository?>((ref) {
  final companyId = companyIdFromSession(ref.watch(sessionProvider));
  if (companyId == null) return null;
  return SupabaseChatRepository(
    supabase: supabaseClient,
    companyId: companyId,
  );
});

final chatChannelsStreamProvider = StreamProvider.family<List<ChatChannel>, String>((ref, memberId) {
  final repo = ref.watch(chatRepositoryProvider);
  if (repo == null || memberId.isEmpty) return Stream.value([]);
  return repo.watchChannels(memberId);
});

final unreadMessagesCountProvider = Provider.family<int, String>((ref, memberId) {
  final channelsAsync = ref.watch(chatChannelsStreamProvider(memberId));
  return channelsAsync.when(
    data: (channels) => channels.fold<int>(0, (sum, c) => sum + c.unreadCount),
    error: (_, __) => 0,
    loading: () => 0,
  );
});

// --- REPOSITORY INTERFACE ---
abstract class ChatRepository {
  Stream<List<ChatChannel>> watchChannels(String currentMemberId);
  Stream<List<ChatMessage>> watchMessages(String channelId);
  Future<void> sendMessage(String channelId, String senderId, String senderName, String content);
  Future<ChatChannel> getOrCreateDirectMessageChannel(String memberId1, String memberId2);
  Future<void> markMessagesAsRead(String channelId, String memberId);
}

// --- MOCK REPOSITORY IMPLEMENTATION ---
class MockChatRepository implements ChatRepository {
  static final List<ChatChannel> _channels = [
    ChatChannel(
      id: 'c1',
      name: 'MSC Fantasia Group',
      isGroup: true,
      memberIds: ['m1', 'm2', 'm3'],
      unreadCount: 2,
    ),
    ChatChannel(
      id: 'c2',
      name: null,
      isGroup: false,
      memberIds: ['m1', 'm2'],
      unreadCount: 0,
    ),
  ];

  static final List<ChatMessage> _messages = [
    ChatMessage(
      id: 'msg1',
      channelId: 'c1',
      senderId: 'm1',
      senderName: 'Gérard (Patron)',
      content: 'Bonjour à tous, le MSC Fantasia vient de s\'amarrer.',
      createdAt: DateTime.now().subtract(const Duration(hours: 3)),
    ),
    ChatMessage(
      id: 'msg2',
      channelId: 'c1',
      senderId: 'm3',
      senderName: 'Bruno (Employé)',
      content: 'Bien reçu, je débute les contrôles complexes.',
      createdAt: DateTime.now().subtract(const Duration(hours: 2)),
    ),
    ChatMessage(
      id: 'msg3',
      channelId: 'c2',
      senderId: 'm1',
      senderName: 'Gérard (Patron)',
      content: 'Yacine, as-tu fini les vérifications sur le MSC Fantasia ?',
      createdAt: DateTime.now().subtract(const Duration(minutes: 45)),
    ),
  ];

  static final _channelsController = StreamController<List<ChatChannel>>.broadcast();
  static final Map<String, StreamController<List<ChatMessage>>> _messageControllers = {};

  MockChatRepository() {
    for (int i = 0; i < _channels.length; i++) {
      final ch = _channels[i];
      final chMsgs = _messages.where((m) => m.channelId == ch.id).toList();
      if (chMsgs.isNotEmpty) {
        chMsgs.sort((a, b) => b.createdAt.compareTo(a.createdAt));
        _channels[i] = ch.copyWith(lastMessage: chMsgs.first);
      }
    }
  }

  @override
  Stream<List<ChatChannel>> watchChannels(String currentMemberId) {
    Timer.run(() {
      final userChannels = _channels.where((c) => c.memberIds.contains(currentMemberId)).toList();
      _channelsController.add(userChannels);
    });
    return _channelsController.stream.map((list) {
      return list.where((c) => c.memberIds.contains(currentMemberId)).toList();
    });
  }

  @override
  Stream<List<ChatMessage>> watchMessages(String channelId) {
    if (!_messageControllers.containsKey(channelId)) {
      _messageControllers[channelId] = StreamController<List<ChatMessage>>.broadcast();
    }
    final ctrl = _messageControllers[channelId]!;
    
    Timer.run(() {
      final chMsgs = _messages.where((m) => m.channelId == channelId).toList();
      chMsgs.sort((a, b) => a.createdAt.compareTo(b.createdAt));
      ctrl.add(chMsgs);
    });
    
    return ctrl.stream;
  }

  @override
  Future<void> sendMessage(String channelId, String senderId, String senderName, String content) async {
    final newMsg = ChatMessage(
      id: 'msg_${DateTime.now().millisecondsSinceEpoch}',
      channelId: channelId,
      senderId: senderId,
      senderName: senderName,
      content: content,
      createdAt: DateTime.now(),
    );
    _messages.add(newMsg);

    final idx = _channels.indexWhere((c) => c.id == channelId);
    if (idx != -1) {
      _channels[idx] = _channels[idx].copyWith(
        lastMessage: newMsg,
        unreadCount: 0,
      );
    }

    _channelsController.add(List.from(_channels));

    if (_messageControllers.containsKey(channelId)) {
      final chMsgs = _messages.where((m) => m.channelId == channelId).toList();
      chMsgs.sort((a, b) => a.createdAt.compareTo(b.createdAt));
      _messageControllers[channelId]!.add(chMsgs);
    }
  }

  @override
  Future<ChatChannel> getOrCreateDirectMessageChannel(String memberId1, String memberId2) async {
    for (final c in _channels) {
      if (!c.isGroup && c.memberIds.contains(memberId1) && c.memberIds.contains(memberId2)) {
        return c;
      }
    }

    final newChan = ChatChannel(
      id: 'c_${DateTime.now().millisecondsSinceEpoch}',
      name: null,
      isGroup: false,
      memberIds: [memberId1, memberId2],
      unreadCount: 0,
    );

    _channels.add(newChan);
    _channelsController.add(List.from(_channels));
    return newChan;
  }

  @override
  Future<void> markMessagesAsRead(String channelId, String memberId) async {}
}

class SupabaseChatRepository implements ChatRepository {
  final SupabaseClient supabase;
  final String companyId;

  static final Map<String, String> _memberNamesCache = {};

  SupabaseChatRepository({required this.supabase, required this.companyId});

  Future<void> _primeMemberCache() async {
    if (_memberNamesCache.isNotEmpty) return;
    try {
      final data = await supabase
          .from('members')
          .select('id, name')
          .eq('company_id', companyId);
      for (var row in (data as List)) {
        _memberNamesCache[row['id'] as String] = row['name'] as String;
      }
    } catch (_) {}
  }

  @override
  Stream<List<ChatChannel>> watchChannels(String currentMemberId) {
    return supabase
        .from('chat_channels')
        .stream(primaryKey: ['id'])
        .eq('company_id', companyId)
        .asyncMap((channelsRows) async {
          await _primeMemberCache();
          final List<ChatChannel> result = [];

          for (var channelRow in channelsRows) {
            final channelId = channelRow['id'] as String;
            final isGroup = channelRow['type'] == 'group';

            // ── FILTER: skip DM channels where current member is not a participant ──
            if (!isGroup) {
              final memberA = channelRow['member_a_id'] as String?;
              final memberB = channelRow['member_b_id'] as String?;
              if (memberA != currentMemberId && memberB != currentMemberId) {
                continue;
              }
            }
            
            List<String> memberIds = [];
            if (isGroup) {
              final memRes = await supabase
                  .from('members')
                  .select('id')
                  .eq('company_id', companyId)
                  .eq('active', true);
              memberIds = (memRes as List).map((m) => m['id'] as String).toList();
            } else {
              memberIds = [
                channelRow['member_a_id'] as String,
                channelRow['member_b_id'] as String,
              ];
            }

            ChatMessage? lastMsg;
            final msgData = await supabase
                .from('chat_messages')
                .select()
                .eq('channel_id', channelId)
                .order('created_at', ascending: false)
                .limit(1)
                .maybeSingle();
            
            if (msgData != null) {
              final senderId = msgData['sender_id'] as String;
              final senderName = _memberNamesCache[senderId] ?? 'Inconnu';

              lastMsg = ChatMessage(
                id: msgData['id'] as String,
                channelId: channelId,
                senderId: senderId,
                senderName: senderName,
                content: msgData['text'] as String,
                createdAt: DateTime.parse(msgData['created_at'] as String).toLocal(),
              );
            }

            int unreadCount = 0;
            try {
              final countRes = await supabase
                  .from('chat_messages')
                  .select('id')
                  .eq('channel_id', channelId)
                  .neq('sender_id', currentMemberId)
                  .not('read_by', 'cs', '{$currentMemberId}')
                  .count(CountOption.exact);
              unreadCount = countRes.count;
            } catch (_) {}

            String? name = channelRow['name'] as String?;
            if (!isGroup) {
              final otherId = memberIds.firstWhere((id) => id != currentMemberId, orElse: () => '');
              if (otherId.isNotEmpty) {
                name = _memberNamesCache[otherId];
              }
            }

            result.add(ChatChannel(
              id: channelId,
              name: name,
              isGroup: isGroup,
              memberIds: memberIds,
              lastMessage: lastMsg,
              unreadCount: unreadCount,
            ));
          }
          return result;
        });
  }

  @override
  Stream<List<ChatMessage>> watchMessages(String channelId) {
    return supabase
        .from('chat_messages')
        .stream(primaryKey: ['id'])
        .eq('channel_id', channelId)
        .order('created_at')
        .asyncMap((rows) async {
          await _primeMemberCache();
          final List<ChatMessage> list = [];
          for (var row in rows) {
            final senderId = row['sender_id'] as String;
            final senderName = _memberNamesCache[senderId] ?? 'Inconnu';

            list.add(ChatMessage(
              id: row['id'] as String,
              channelId: channelId,
              senderId: senderId,
              senderName: senderName,
              content: row['text'] as String,
              createdAt: DateTime.parse(row['created_at'] as String).toLocal(),
            ));
          }
          return list;
        });
  }

  @override
  Future<void> sendMessage(String channelId, String senderId, String senderName, String content) async {
    try {
      await supabase.from('chat_messages').insert({
        'channel_id': channelId,
        'sender_id': senderId,
        'text': content,
        'read_by': [senderId],
      });

      // Fetch channel details to know who to notify
      final chanRes = await supabase
          .from('chat_channels')
          .select()
          .eq('id', channelId)
          .maybeSingle();

      if (chanRes != null) {
        final isGroup = chanRes['type'] == 'group';
        final List<String> recipients = [];

        if (isGroup) {
          final membersRes = await supabase
              .from('members')
              .select('id')
              .eq('company_id', companyId)
              .eq('active', true)
              .neq('id', senderId);
          for (var m in (membersRes as List)) {
            recipients.add(m['id'] as String);
          }
        } else {
          final memberA = chanRes['member_a_id'] as String;
          final memberB = chanRes['member_b_id'] as String;
          final otherId = memberA == senderId ? memberB : memberA;
          recipients.add(otherId);
        }

        for (final rId in recipients) {
          final body = {
            'member_id': rId,
            'title': isGroup ? '${chanRes['name'] ?? 'Groupe'}' : senderName,
            'body': content,
            'data': {
              'click_action': 'FLUTTER_NOTIFICATION_CLICK',
              'channel_id': channelId,
              'type': 'chat',
            },
          };
          if (kDebugMode) {
            debugPrint('[EDGE FUNCTION] [CHAT] Invoking send-push body: $body');
          }
          try {
            final response = await supabase.functions.invoke('send-push', body: body);
            if (kDebugMode) {
              debugPrint('[EDGE FUNCTION] [CHAT] Response status: ${response.status}');
              debugPrint('[EDGE FUNCTION] [CHAT] Response body: ${response.data}');
            }
          } catch (e, stack) {
            // ignore: avoid_print
            print('[EDGE FUNCTION] [CHAT] Exception invoking send-push: $e');
            // ignore: avoid_print
            print('Stack trace:\n$stack');
            rethrow;
          }
        }
      }
    } on PostgrestException catch (e) {
      throw AppException('Erreur base de données: ${e.message}');
    } catch (e) {
      throw AppException('Erreur de connexion. Vérifiez votre réseau.');
    }
  }

  @override
  Future<ChatChannel> getOrCreateDirectMessageChannel(String memberId1, String memberId2) async {
    try {
      final channelId = await supabase.rpc('get_or_create_direct_channel', params: {
        'p_company_id': companyId,
        'p_member_a': memberId1,
        'p_member_b': memberId2,
      }) as String;

      await _primeMemberCache();
      final otherName = _memberNamesCache[memberId2] ?? 'Inconnu';

      return ChatChannel(
        id: channelId,
        name: otherName,
        isGroup: false,
        memberIds: [memberId1, memberId2],
      );
    } on PostgrestException catch (e) {
      throw AppException('Erreur base de données: ${e.message}');
    } catch (e) {
      throw AppException('Erreur de connexion. Vérifiez votre réseau.');
    }
  }

  @override
  Future<void> markMessagesAsRead(String channelId, String memberId) async {
    try {
      await supabase.rpc('mark_messages_read', params: {
        'p_channel_id': channelId,
        'p_member_id': memberId,
      });
    } catch (_) {}
  }
}
