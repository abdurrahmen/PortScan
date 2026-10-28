import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/responsive/responsive_layout.dart';
import '../../../core/widgets/ps_app_bar.dart';
import '../../../data/repositories/chat_repository.dart';
import '../../../core/services/session_service.dart';

class ChatScreen extends ConsumerStatefulWidget {
  final ChatChannel channel;
  final String currentMemberId;
  final String channelName;

  const ChatScreen({
    super.key,
    required this.channel,
    required this.currentMemberId,
    required this.channelName,
  });

  @override
  ConsumerState<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends ConsumerState<ChatScreen> {
  final _msgCtrl = TextEditingController();
  final _scrollCtrl = ScrollController();
  
  // Local list to support optimistic UI updates immediately
  List<ChatMessage> _optimisticMessages = [];
  bool _showScrollBottomBtn = false;
  StreamSubscription<List<ChatMessage>>? _msgSubscription;

  @override
  void initState() {
    super.initState();
    _scrollCtrl.addListener(_scrollListener);
    
    // Subscribe to repository messages
    final repo = ref.read(chatRepositoryProvider);
    if (repo == null) return;
    _msgSubscription = repo.watchMessages(widget.channel.id).listen((msgs) {
      if (mounted) {
        setState(() {
          // Merge real DB messages with any optimistic messages that haven't arrived yet
          final Map<String, ChatMessage> map = {};
          for (final m in msgs) {
            map[m.id] = m;
          }
          // Only keep optimistic messages that are NOT in the real messages list
          final Map<String, ChatMessage> optMap = {};
          for (final om in _optimisticMessages) {
            // Find if there is a match in real messages (e.g. same content and sent recently)
            final alreadyInReal = msgs.any((m) =>
                m.content == om.content &&
                m.senderId == om.senderId &&
                m.createdAt.difference(om.createdAt).abs().inSeconds < 10);
            if (!alreadyInReal) {
              optMap[om.id] = om;
            }
          }
          
          final combined = [...msgs, ...optMap.values];
          combined.sort((a, b) => a.createdAt.compareTo(b.createdAt));
          
          _optimisticMessages = combined;
        });
        _scrollToBottom(animate: true);
      }
    });

    // Initial scroll after build
    WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToBottom(animate: false));
  }

  void _scrollListener() {
    if (!_scrollCtrl.hasClients) return;
    final maxScroll = _scrollCtrl.position.maxScrollExtent;
    final currentScroll = _scrollCtrl.position.pixels;
    
    // Show button if user scrolled up more than 150 pixels
    final showBtn = maxScroll - currentScroll > 150;
    if (showBtn != _showScrollBottomBtn) {
      setState(() {
        _showScrollBottomBtn = showBtn;
      });
    }
  }

  void _scrollToBottom({required bool animate}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scrollCtrl.hasClients) return;
      final maxScroll = _scrollCtrl.position.maxScrollExtent;
      if (animate) {
        _scrollCtrl.animateTo(
          maxScroll,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      } else {
        _scrollCtrl.jumpTo(maxScroll);
      }
    });
  }

  @override
  void dispose() {
    _msgCtrl.dispose();
    _scrollCtrl.removeListener(_scrollListener);
    _scrollCtrl.dispose();
    _msgSubscription?.cancel();
    super.dispose();
  }

  void _handleSendMessage() async {
    final text = _msgCtrl.text.trim();
    if (text.isEmpty) return;

    _msgCtrl.clear();

    final currentMember = ref.read(sessionProvider);
    final senderName = currentMember?.memberName ?? 'Utilisateur';

    // 1. Optimistic Update (draw locally immediately)
    final optId = 'opt_${DateTime.now().millisecondsSinceEpoch}';
    final optMsg = ChatMessage(
      id: optId,
      channelId: widget.channel.id,
      senderId: widget.currentMemberId,
      senderName: senderName,
      content: text,
      createdAt: DateTime.now(),
    );

    setState(() {
      _optimisticMessages.add(optMsg);
    });
    _scrollToBottom(animate: true);

    // 2. Dispatch to Repository in background
    try {
      final repo = ref.read(chatRepositoryProvider);
      if (repo == null) return;
      await repo.sendMessage(
        widget.channel.id,
        widget.currentMemberId,
        senderName,
        text,
      );
      // 3. Push notifications are triggered automatically on the backend via ChatRepository.
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Échec de l\'envoi : $e'), backgroundColor: AppColors.error),
        );
        setState(() {
          _optimisticMessages.removeWhere((m) => m.id == optId);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF7F9FC), // WhatsApp light grey/blue feel
      appBar: PSAppBar(
        title: widget.channelName,
        showBack: true,
        onBack: () => Navigator.pop(context),
      ),
      body: Stack(
        children: [
          ResponsiveContent(
            maxWidth: 900,
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                // Messages list
                Expanded(
                  child: ListView.builder(
                    controller: _scrollCtrl,
                    padding: const EdgeInsets.symmetric(horizontal: AppSpacing.base, vertical: AppSpacing.lg),
                    itemCount: _optimisticMessages.length,
                    itemBuilder: (context, i) {
                      final msg = _optimisticMessages[i];
                      final isMe = msg.senderId == widget.currentMemberId;
                      
                      // Group messages slightly by date or show name if group channel
                      final showSenderName = widget.channel.isGroup && !isMe;

                      return Align(
                        alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
                        child: Container(
                          margin: const EdgeInsets.only(bottom: 10),
                          constraints: BoxConstraints(
                            maxWidth: (MediaQuery.of(context).size.width * 0.75).clamp(240.0, 520.0),
                          ),
                          decoration: BoxDecoration(
                            color: isMe ? AppColors.primary : Colors.white,
                            borderRadius: BorderRadius.only(
                              topLeft: const Radius.circular(16),
                              topRight: const Radius.circular(16),
                              bottomLeft: isMe ? const Radius.circular(16) : Radius.zero,
                              bottomRight: isMe ? Radius.zero : const Radius.circular(16),
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.04),
                                blurRadius: 4,
                                offset: const Offset(0, 2),
                              ),
                            ],
                          ),
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (showSenderName) ...[
                                Text(
                                  msg.senderName,
                                  style: AppTypography.caption.copyWith(
                                    color: AppColors.primary,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                const SizedBox(height: 3),
                              ],
                              Text(
                                msg.content,
                                style: AppTypography.body14.copyWith(
                                  color: isMe ? Colors.white : AppColors.textPrimary,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Align(
                                alignment: Alignment.bottomRight,
                                child: Text(
                                  '${msg.createdAt.hour.toString().padLeft(2, '0')}:${msg.createdAt.minute.toString().padLeft(2, '0')}',
                                  style: TextStyle(
                                    fontSize: 10,
                                    color: isMe ? Colors.white.withValues(alpha: 0.7) : AppColors.textSecondary,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),

                // Message input area
                Container(
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    border: Border(top: BorderSide(color: AppColors.border)),
                  ),
                  padding: const EdgeInsets.all(12),
                  child: SafeArea(
                    child: Row(
                      children: [
                        Expanded(
                          child: Container(
                            decoration: BoxDecoration(
                              color: const Color(0xFFF1F3F6),
                              borderRadius: BorderRadius.circular(24),
                            ),
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            child: TextField(
                              controller: _msgCtrl,
                              decoration: const InputDecoration(
                                hintText: 'Écrire un message...',
                                border: InputBorder.none,
                                isDense: true,
                              ),
                              style: AppTypography.body14,
                              maxLines: 4,
                              minLines: 1,
                              onSubmitted: (_) => _handleSendMessage(),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        MouseRegion(
                          cursor: SystemMouseCursors.click,
                          child: GestureDetector(
                            onTap: _handleSendMessage,
                            child: Container(
                              padding: const EdgeInsets.all(12),
                              decoration: const BoxDecoration(
                                color: AppColors.primary,
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(LucideIcons.send, color: Colors.white, size: 20),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),

          // Floating Scroll-to-bottom button
          if (_showScrollBottomBtn)
            Positioned(
              bottom: 84,
              right: 16,
              child: MouseRegion(
                cursor: SystemMouseCursors.click,
                child: FloatingActionButton.small(
                  onPressed: () => _scrollToBottom(animate: true),
                  backgroundColor: Colors.white,
                  foregroundColor: AppColors.primary,
                  elevation: 4,
                  child: const Icon(LucideIcons.chevronsDown, size: 20),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
