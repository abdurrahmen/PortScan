import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/responsive/responsive_layout.dart';
import '../../../core/widgets/ps_app_bar.dart';
import '../../../core/widgets/ps_input.dart';
import '../../../core/widgets/ps_empty_state.dart';
import '../../../data/repositories/chat_repository.dart';
import '../../../data/models.dart';
import '../../../data/repositories/member_repository.dart';
import 'chat_screen.dart';

class ChatListScreen extends ConsumerStatefulWidget {
  final String currentMemberId;

  const ChatListScreen({
    super.key,
    required this.currentMemberId,
  });

  @override
  ConsumerState<ChatListScreen> createState() => _ChatListScreenState();
}

class _ChatListScreenState extends ConsumerState<ChatListScreen> {
  final _searchCtrl = TextEditingController();
  int _activeFilter = 0; // 0: Tous, 1: Directs, 2: Groupes

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final chatRepo = ref.watch(chatRepositoryProvider);

    if (chatRepo == null) {
      return const Scaffold(
        backgroundColor: AppColors.background,
        appBar: PSAppBar(title: 'Discussion WhatsApp'),
        body: Center(child: Text('Session expirée')),
      );
    }

    final search = _searchCtrl.text.toLowerCase();

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: PSAppBar(
        title: 'Discussion WhatsApp',
        actions: [
          IconButton(
            icon: const Icon(LucideIcons.messageSquarePlus),
            onPressed: () => _showNewDMPicker(context, chatRepo),
            tooltip: 'Nouveau message direct',
          ),
        ],
      ),
      body: ResponsiveContent(
        maxWidth: 900,
        padding: EdgeInsets.zero,
        child: Column(
          children: [
            // Search and Filters
            Padding(
              padding: const EdgeInsets.all(AppSpacing.base),
              child: Column(
                children: [
                  PSInput(
                    controller: _searchCtrl,
                    hint: 'Rechercher une discussion...',
                    prefixIcon: const Icon(LucideIcons.search, size: 20),
                    onChanged: (_) => setState(() {}),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Row(
                    children: [
                      _buildFilterChip(0, 'Tous'),
                      const SizedBox(width: AppSpacing.sm),
                      _buildFilterChip(1, 'Directs'),
                      const SizedBox(width: AppSpacing.sm),
                      _buildFilterChip(2, 'Groupes'),
                    ],
                  ),
                ],
              ),
            ),
            const Divider(height: 1),

            // Channels Stream List
            Expanded(
              child: StreamBuilder<List<ChatChannel>>(
                stream: chatRepo.watchChannels(widget.currentMemberId),
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  if (snapshot.hasError) {
                    return Center(
                      child: Text('Erreur: ${snapshot.error}', style: const TextStyle(color: AppColors.error)),
                    );
                  }
                  final channels = snapshot.data ?? [];
                  if (channels.isEmpty) {
                    return _buildEmptyState();
                  }

                  // Filter channels
                  final members = ref.watch(membersStreamProvider).valueOrNull ?? [];
                  final filtered = channels.where((c) {
                    // Type filter
                    if (_activeFilter == 1 && c.isGroup) return false;
                    if (_activeFilter == 2 && !c.isGroup) return false;

                    // Search match
                    final displayName = _getChannelName(c, members).toLowerCase();
                    final lastMessageText = c.lastMessage?.content.toLowerCase() ?? '';
                    return displayName.contains(search) || lastMessageText.contains(search);
                  }).toList();

                  if (filtered.isEmpty) {
                    return _buildEmptyState();
                  }

                  return ListView.separated(
                    itemCount: filtered.length,
                    separatorBuilder: (context, index) => const Divider(height: 1),
                    itemBuilder: (context, index) {
                      final c = filtered[index];
                      return _buildChannelTile(context, c, members);
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFilterChip(int index, String label) {
    final isSelected = _activeFilter == index;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: () => setState(() => _activeFilter = index),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
          decoration: BoxDecoration(
            color: isSelected ? AppColors.primary : AppColors.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: isSelected ? AppColors.primary : AppColors.border,
            ),
          ),
          child: Text(
            label,
            style: AppTypography.caption.copyWith(
              color: isSelected ? Colors.white : AppColors.textSecondary,
              fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
            ),
          ),
        ),
      ),
    );
  }

  String _getChannelName(ChatChannel channel, List<Member> members) {
    if (channel.isGroup) return channel.name ?? 'Groupe';
    
    // Find the other member's name
    final otherId = channel.memberIds.firstWhere((id) => id != widget.currentMemberId, orElse: () => '');
    final member = members.firstWhere((m) => m.id == otherId, orElse: () => Member(id: '', name: 'Utilisateur', role: UserRole.employee));
    return member.name;
  }

  Widget _buildChannelTile(BuildContext context, ChatChannel channel, List<Member> members) {
    final displayName = _getChannelName(channel, members);
    final lastMsg = channel.lastMessage;
    
    // Format timestamp
    String timeStr = '';
    if (lastMsg != null) {
      final diff = DateTime.now().difference(lastMsg.createdAt);
      if (diff.inDays > 0) {
        timeStr = '${diff.inDays}j';
      } else if (diff.inHours > 0) {
        timeStr = '${diff.inHours}h';
      } else {
        timeStr = '${diff.inMinutes}m';
      }
    }

    return ListTile(
      onTap: () {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (context) => ChatScreen(
              channel: channel,
              currentMemberId: widget.currentMemberId,
              channelName: displayName,
            ),
          ),
        );
      },
      leading: CircleAvatar(
        radius: 24,
        backgroundColor: channel.isGroup ? AppColors.primaryLight : Colors.blueGrey.shade100,
        child: Icon(
          channel.isGroup ? LucideIcons.users : LucideIcons.user,
          color: channel.isGroup ? AppColors.primary : Colors.blueGrey.shade700,
          size: 20,
        ),
      ),
      title: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Text(
              displayName,
              style: AppTypography.label.copyWith(color: AppColors.textPrimary),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          if (timeStr.isNotEmpty)
            Text(
              timeStr,
              style: AppTypography.caption.copyWith(color: AppColors.textSecondary),
            ),
        ],
      ),
      subtitle: Row(
        children: [
          Expanded(
            child: Text(
              lastMsg != null 
                ? (channel.isGroup ? '${lastMsg.senderName.split(' ')[0]}: ${lastMsg.content}' : lastMsg.content)
                : 'Aucun message',
              style: AppTypography.body13.copyWith(
                color: channel.unreadCount > 0 ? AppColors.textPrimary : AppColors.textSecondary,
                fontWeight: channel.unreadCount > 0 ? FontWeight.bold : FontWeight.normal,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          if (channel.unreadCount > 0)
            Container(
              margin: const EdgeInsets.only(left: 8),
              padding: const EdgeInsets.all(5),
              decoration: const BoxDecoration(
                color: AppColors.error,
                shape: BoxShape.circle,
              ),
              child: Text(
                channel.unreadCount.toString(),
                style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildEmptyState() {
    return const Center(
      child: PSEmptyState(
        icon: LucideIcons.messageSquare,
        title: 'Aucune discussion trouvée',
        subtitle: 'Les échanges avec les membres de votre équipe apparaîtront ici.',
      ),
    );
  }

  void _showNewDMPicker(BuildContext context, ChatRepository? chatRepo) {
    if (chatRepo == null) return;
    showModalBottomSheet(
      context: context,
      constraints: const BoxConstraints(maxWidth: AppBreakpoints.sheetMaxWidth),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.only(
          topLeft: Radius.circular(AppSpacing.radiusModal),
          topRight: Radius.circular(AppSpacing.radiusModal),
        ),
      ),
      builder: (context) {
        // Exclude current user from DM choices using live membersProvider
        final eligibleMembers = ref.watch(membersStreamProvider).valueOrNull?.where((m) => m.id != widget.currentMemberId).toList() ?? [];

        return Container(
          padding: const EdgeInsets.all(AppSpacing.base),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Nouvelle discussion direct',
                style: AppTypography.heading18.copyWith(color: AppColors.textPrimary),
              ),
              const SizedBox(height: AppSpacing.base),
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 300),
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: eligibleMembers.length,
                  itemBuilder: (context, i) {
                    final m = eligibleMembers[i];
                    return ListTile(
                      leading: CircleAvatar(
                        backgroundColor: AppColors.primarySubtle,
                        child: Text(m.name[0], style: const TextStyle(color: AppColors.primary, fontWeight: FontWeight.bold)),
                      ),
                      title: Text(m.name, style: AppTypography.label.copyWith(color: AppColors.textPrimary)),
                      subtitle: Text(m.role == UserRole.boss ? 'Patron' : 'Employé', style: AppTypography.body13.copyWith(color: AppColors.textSecondary)),
                      onTap: () async {
                        Navigator.pop(context); // Close bottom picker
                        final chan = await chatRepo.getOrCreateDirectMessageChannel(widget.currentMemberId, m.id);
                        if (context.mounted) {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (context) => ChatScreen(
                                channel: chan,
                                currentMemberId: widget.currentMemberId,
                                channelName: m.name,
                              ),
                            ),
                          );
                        }
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
