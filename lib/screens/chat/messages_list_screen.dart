import 'package:flutter/material.dart';
import '../../core/motion/app_motion.dart';
import '../../core/navigation/app_route.dart';
import '../../mock_data/mock_data.dart';
import '../../models/models.dart';
import '../../services/auth_service.dart';
import '../../services/chat_service.dart';
import '../../services/drive_service.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_theme.dart';
import '../../utils/chat_date_util.dart';
import '../../widgets/app_avatar.dart';
import '../../widgets/app_ui.dart';
import '../../widgets/skeleton_widgets.dart';

class MessagesListScreen extends StatefulWidget {
  final Function(Conversation) onSelectConversation;
  final bool isRecruiter;

  const MessagesListScreen({
    super.key,
    required this.onSelectConversation,
    this.isRecruiter = false,
  });

  @override
  State<MessagesListScreen> createState() => _MessagesListScreenState();
}

class _MessagesListScreenState extends State<MessagesListScreen> {
  String _searchQuery = '';
  bool _isLoading = false;
  String? _loadError;

  final DriveService _driveService = DriveService();
  final AuthService _authService = AuthService();
  final ChatService _chatService = ChatService();
  final TextEditingController _searchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _fetchBackendNotifications();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _fetchBackendNotifications() async {
    setState(() {
      _isLoading = MockData.conversations.isEmpty;
      _loadError = null;
    });

    try {
      final data = await _authService.getUserNotifications();
      final notifs = (data['notifications'] as List?) ?? [];
      final chats = (data['messages'] as List?) ?? [];

      if (!mounted) return;

      setState(() {
        MockData.conversations.removeWhere(
          (c) =>
              c.partnerName.contains('UCI Placement') ||
              c.lastMessage.contains('UCI Placement'),
        );

        MockData.conversations.removeWhere((c) {
          final name = c.partnerName.toLowerCase();
          final role = c.partnerRole.toLowerCase();
          final id = c.id.toLowerCase();
          return id == 'ai_bot' ||
              id == 'recruiter_ai_bot' ||
              id.endsWith('_ai_bot') ||
              name.contains('ai bot') ||
              name.contains('talent scout') ||
              name.contains('recruiter ai') ||
              name.contains('talentloq ai') ||
              name.contains('talentloq assistant') ||
              name.contains('placement bot') ||
              name.contains('placement copilot') ||
              name.contains('placement assistant') ||
              role.contains('recruitment assistant') ||
              role.contains('placement assistant');
        });

        if (widget.isRecruiter) {
          const botId = 'recruiter_ai_bot';
          const botTitle = 'TalentLOQ Assistant';
          const botRole = 'Recruitment assistant';
          const botMsg = 'Ask about candidates and shortlists.';

          MockData.conversationMessages.putIfAbsent(
            botId,
            () => [
              ChatMessage(
                id: 'welcome_$botId',
                senderId: botId,
                senderName: botTitle,
                text: 'Ask me anything about candidates or open drives.',
                time: 'Active',
                isMe: false,
              ),
            ],
          );

          MockData.conversations.insert(
            0,
            Conversation(
              id: botId,
              partnerName: botTitle,
              partnerRole: botRole,
              avatarUrl: '',
              lastMessage: botMsg,
              time: 'Active',
              unreadCount: 0,
              isOnline: true,
            ),
          );
        }

        var aiMessageUpdated = false;
        for (final item in [...notifs, ...chats]) {
          if (item is! Map) continue;
          final title =
              (item['title'] ?? item['sender_name'] ?? 'Placement office')
                  .toString();
          final rawBody = (item['body'] ?? item['text'] ?? '').toString();
          final id =
              (item['notification_id'] ??
                      item['message_id'] ??
                      'notif-${DateTime.now().millisecondsSinceEpoch}')
                  .toString();

          if (rawBody.isEmpty) continue;
          if (title.contains('UCI Placement') ||
              rawBody.contains('UCI Placement')) {
            continue;
          }
          final itemType = (item['type'] ?? '').toString().toLowerCase();
          if (itemType == 'test_push' ||
              title.toLowerCase().contains('test push') ||
              title.toLowerCase().contains('talentloq test') ||
              rawBody.toLowerCase().contains('talentloq cli')) {
            continue;
          }

          final cleanBody = rawBody
              .replaceAll(RegExp(r'<!--.*?-->', dotAll: true), '')
              .replaceAll('**', '')
              .replaceAll(RegExp(r'\s+'), ' ')
              .trim();
          final body = cleanBody.isNotEmpty ? cleanBody : rawBody;

          final titleLower = title.toLowerCase();
          final idLower = id.toLowerCase();
          final isRecruiterBotMessage =
              idLower.contains('recruiter_ai') ||
              titleLower.contains('talent scout') ||
              titleLower.contains('recruiter ai') ||
              titleLower.contains('talentloq ai') ||
              titleLower.contains('talentloq assistant');
          final isAnyAiMessage =
              isRecruiterBotMessage ||
              idLower.contains('ai_bot') ||
              titleLower.contains('ai bot') ||
              titleLower.contains('placement bot') ||
              titleLower.contains('placement assistant') ||
              titleLower.contains('copilot');

          if (isAnyAiMessage) {
            if (widget.isRecruiter && isRecruiterBotMessage && !aiMessageUpdated) {
              final idx = MockData.conversations.indexWhere(
                (c) => c.id == 'recruiter_ai_bot',
              );
              if (idx != -1 && body.isNotEmpty) {
                if (!body.toLowerCase().contains(
                  "couldn't find that information",
                )) {
                  MockData.conversations[idx].lastMessage = body;
                  MockData.conversations[idx].time = 'Just now';
                  aiMessageUpdated = true;
                }
              }
            }
            continue;
          }

          final convIndex = MockData.conversations.indexWhere(
            (c) =>
                c.id == id ||
                c.partnerName.toLowerCase() == title.toLowerCase() ||
                (c.lastMessage.isNotEmpty && c.lastMessage == body),
          );

          if (convIndex != -1) {
            final conv = MockData.conversations[convIndex];
            conv.lastMessage = body;
            conv.time = 'Just now';
          } else {
            MockData.conversations.add(
              Conversation(
                id: id,
                partnerName: title,
                partnerRole: 'Placement contact',
                avatarUrl: '',
                lastMessage: body,
                time: 'Just now',
                unreadCount: 1,
                isOnline: true,
              ),
            );
          }

          final chatMsgList = MockData.conversationMessages.putIfAbsent(
            id,
            () => [],
          );
          if (chatMsgList.every((m) => m.text != body)) {
            chatMsgList.add(
              ChatMessage(
                id: id,
                senderId: 'recruiter',
                senderName: title,
                text: body,
                time: 'Just now',
                isMe: false,
              ),
            );
          }
        }
        _isLoading = false;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _loadError =
              'Could not refresh messages. Check your connection and try again.';
        });
      }
    }
  }

  Future<void> _startNewConversation() async {
    var realDrives = <dynamic>[];
    var isLoading = true;
    String? modalError;
    var fetchTriggered = false;

    AppRoute.showBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (bottomSheetCtx) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            final theme = Theme.of(context);
            final scheme = theme.colorScheme;
            final semantics = AppSemanticColors.of(context);

            if (!fetchTriggered) {
              fetchTriggered = true;
              _driveService
                  .getPublishedDrives()
                  .then((drives) {
                    if (bottomSheetCtx.mounted) {
                      setModalState(() {
                        realDrives = drives;
                        isLoading = false;
                        modalError = null;
                      });
                    }
                  })
                  .catchError((_) {
                    if (bottomSheetCtx.mounted) {
                      setModalState(() {
                        isLoading = false;
                        modalError = 'Could not load companies.';
                      });
                    }
                  });
            }

            return Container(
              height: MediaQuery.sizeOf(context).height * 0.72,
              decoration: BoxDecoration(
                color: scheme.surface,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(20),
                ),
              ),
              padding: const EdgeInsets.all(AppSpacing.xl),
              child: SafeArea(
                top: false,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(
                      child: Container(
                        width: 40,
                        height: 4,
                        decoration: BoxDecoration(
                          color: scheme.outlineVariant,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'New message',
                            style: theme.textTheme.titleLarge,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        IconButton(
                          tooltip: 'Close',
                          icon: const Icon(Icons.close_rounded),
                          onPressed: () => Navigator.pop(bottomSheetCtx),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.md),
                    AppButton.secondary(
                      label: 'Enter contact name',
                      icon: Icons.edit_outlined,
                      onPressed: () {
                        Navigator.pop(bottomSheetCtx);
                        _showManualNewChatDialog();
                      },
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    const SectionHeader(title: 'Companies'),
                    const SizedBox(height: AppSpacing.sm),
                    Expanded(
                      child: isLoading
                          ? ListView.separated(
                              physics: const NeverScrollableScrollPhysics(),
                              itemCount: 4,
                              separatorBuilder: (_, _) =>
                                  const SizedBox(height: AppSpacing.sm),
                              itemBuilder: (_, _) => const ApplicantRowSkeleton(),
                            )
                          : modalError != null
                          ? ErrorState(
                              message: modalError!,
                              onRetry: () {
                                setModalState(() {
                                  isLoading = true;
                                  modalError = null;
                                  fetchTriggered = false;
                                });
                              },
                            )
                          : realDrives.isNotEmpty
                          ? ListView.separated(
                              itemCount: realDrives.length,
                              separatorBuilder: (_, _) =>
                                  const Divider(height: 1),
                              itemBuilder: (context, index) {
                                final drive = realDrives[index];
                                final compName =
                                    (drive['company_name'] ??
                                            drive['company'] ??
                                            'Company')
                                        .toString();
                                final driveTitle =
                                    (drive['drive_title'] ??
                                            drive['title'] ??
                                            'Placement role')
                                        .toString();
                                final role = '$driveTitle • Hiring team';

                                return ListTile(
                                  contentPadding: const EdgeInsets.symmetric(
                                    vertical: AppSpacing.xs,
                                  ),
                                  leading: AppAvatar(
                                    radius: 20,
                                    imageUrl: '',
                                    fallbackText: compName,
                                  ),
                                  title: Text(
                                    compName,
                                    style: theme.textTheme.titleMedium,
                                  ),
                                  subtitle: Text(
                                    driveTitle,
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: semantics.textSecondary,
                                    ),
                                  ),
                                  trailing: Icon(
                                    Icons.chat_bubble_outline_rounded,
                                    size: 18,
                                    color: scheme.primary,
                                  ),
                                  onTap: () {
                                    Navigator.pop(bottomSheetCtx);
                                    _createAndOpenConversation(compName, role);
                                  },
                                );
                              },
                            )
                          : EmptyState(
                              icon: Icons.business_center_outlined,
                              message: 'No active companies yet',
                              actionLabel: 'Enter contact name',
                              onAction: () {
                                Navigator.pop(bottomSheetCtx);
                                _showManualNewChatDialog();
                              },
                            ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  void _showManualNewChatDialog() {
    final nameController = TextEditingController();
    final roleController = TextEditingController(text: 'Hiring contact');

    AppRoute.showDialog(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: const Text('Start conversation'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameController,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(
                  labelText: 'Name',
                  hintText: 'Company or person name',
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              TextField(
                controller: roleController,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Role',
                  hintText: 'e.g. Recruiter',
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () {
              final name = nameController.text.trim();
              if (name.isEmpty) return;
              final role = roleController.text.trim();
              Navigator.pop(dialogCtx);
              _createAndOpenConversation(
                name,
                role.isNotEmpty ? role : 'Contact',
              );
            },
            child: const Text('Start'),
          ),
        ],
      ),
    ).whenComplete(() {
      nameController.dispose();
      roleController.dispose();
    });
  }

  void _createAndOpenConversation(String name, String role) {
    Conversation? existing;
    try {
      existing = MockData.conversations.firstWhere(
        (c) => c.partnerName.toLowerCase() == name.toLowerCase(),
      );
    } catch (_) {}

    if (existing != null) {
      widget.onSelectConversation(existing);
    } else {
      final newConv = Conversation(
        id: 'conv-${DateTime.now().millisecondsSinceEpoch}',
        partnerName: name,
        partnerRole: role,
        avatarUrl: '',
        lastMessage: 'Conversation started.',
        time: 'Just now',
        unreadCount: 0,
        isOnline: true,
      );

      setState(() {
        MockData.conversations.insert(0, newConv);
      });

      widget.onSelectConversation(newConv);
    }
  }

  Future<void> _showClearAiChatDialog(Conversation conv) async {
    final theme = Theme.of(context);
    final confirmed = await AppRoute.showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Row(
          children: [
            Icon(Icons.delete_outline_rounded, color: theme.colorScheme.error),
            const SizedBox(width: AppSpacing.sm),
            const Expanded(child: Text('Clear chat history?')),
          ],
        ),
        content: const Text(
          'This removes all messages with the assistant and cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: theme.colorScheme.error,
              foregroundColor: theme.colorScheme.onError,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Clear'),
          ),
        ],
      ),
    );

    if (confirmed == true && mounted) {
      final defaultMsg = widget.isRecruiter
          ? 'Ask about candidates and shortlists.'
          : 'Ask about drives, eligibility, or job matches.';

      await _chatService.clearConversation(conv.id);

      setState(() {
        conv.lastMessage = defaultMsg;
        conv.time = 'Active';
        conv.unreadCount = 0;
        MockData.conversationMessages[conv.id] = [];
      });

      if (mounted) {
        AppToast.show(
          context,
          'Chat history cleared.',
          duration: AppMotion.snackMedium,
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final semantics = AppSemanticColors.of(context);
    final hPad = AppSpacing.horizontal(context);

    final rawMatches = MockData.conversations.where((conv) {
      final q = _searchQuery.toLowerCase();
      return conv.partnerName.toLowerCase().contains(q) ||
          conv.partnerRole.toLowerCase().contains(q) ||
          conv.lastMessage.toLowerCase().contains(q);
    }).toList();

    final filteredConversations = <Conversation>[];
    var hasAddedAi = false;

    for (final conv in rawMatches) {
      final name = conv.partnerName.toLowerCase();
      final role = conv.partnerRole.toLowerCase();
      final id = conv.id.toLowerCase();
      final isAnyAi =
          id == 'ai_bot' ||
          id == 'recruiter_ai_bot' ||
          id.endsWith('_ai_bot') ||
          name.contains('ai bot') ||
          name.contains('talent scout') ||
          name.contains('recruiter ai') ||
          name.contains('talentloq ai') ||
          name.contains('talentloq assistant') ||
          name.contains('placement bot') ||
          name.contains('placement assistant') ||
          role.contains('recruitment assistant') ||
          role.contains('placement assistant');

      if (isAnyAi) {
        if (widget.isRecruiter && !hasAddedAi && conv.id == 'recruiter_ai_bot') {
          filteredConversations.add(conv);
          hasAddedAi = true;
        }
      } else {
        filteredConversations.add(conv);
      }
    }

    return Scaffold(
      body: Column(
        children: [
          Container(
            padding: EdgeInsets.fromLTRB(
              hPad,
              AppSpacing.md,
              hPad,
              AppSpacing.md,
            ),
            decoration: BoxDecoration(
              color: theme.appBarTheme.backgroundColor ?? scheme.surface,
              border: Border(bottom: BorderSide(color: scheme.outlineVariant)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _searchController,
                    onChanged: (val) => setState(() => _searchQuery = val),
                    decoration: InputDecoration(
                      hintText: 'Search messages',
                      fillColor: scheme.surface,
                      prefixIcon: Icon(
                        Icons.search_rounded,
                        color: semantics.textSecondary,
                      ),
                      suffixIcon: _searchQuery.isNotEmpty
                          ? IconButton(
                              tooltip: 'Clear search',
                              icon: const Icon(Icons.clear_rounded),
                              onPressed: () {
                                _searchController.clear();
                                setState(() => _searchQuery = '');
                              },
                            )
                          : null,
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                SizedBox(
                  height: AppSpacing.minTapTarget,
                  width: AppSpacing.minTapTarget,
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      padding: EdgeInsets.zero,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(
                          AppSpacing.cardRadius,
                        ),
                      ),
                    ),
                    onPressed: _startNewConversation,
                    child: const Tooltip(
                      message: 'New message',
                      child: Icon(Icons.edit_note_rounded),
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (_loadError != null && MockData.conversations.isNotEmpty)
            Container(
              width: double.infinity,
              color: semantics.errorBg,
              padding: EdgeInsets.symmetric(
                horizontal: hPad,
                vertical: AppSpacing.xs,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      _loadError!,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.error,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: _fetchBackendNotifications,
                    child: const Text('Retry'),
                  ),
                ],
              ),
            ),
          Expanded(
            child: _isLoading && MockData.conversations.isEmpty
                ? ListView.separated(
                    padding: AppSpacing.screen(context),
                    itemCount: 5,
                    separatorBuilder: (_, _) =>
                        const SizedBox(height: AppSpacing.sm),
                    itemBuilder: (_, _) => const ApplicantRowSkeleton(),
                  )
                : _loadError != null && MockData.conversations.isEmpty
                ? ErrorState(
                    message: _loadError!,
                    onRetry: _fetchBackendNotifications,
                  )
                : RefreshIndicator(
                    onRefresh: _fetchBackendNotifications,
                    child: filteredConversations.isNotEmpty
                        ? ListView.separated(
                            padding: const EdgeInsets.fromLTRB(
                              0,
                              AppSpacing.sm,
                              0,
                              AppSpacing.dockClearance,
                            ),
                            itemCount: filteredConversations.length,
                            separatorBuilder: (_, _) => Divider(
                              height: 1,
                              indent: 72,
                              color: scheme.outlineVariant,
                            ),
                            itemBuilder: (context, index) {
                              final conv = filteredConversations[index];
                              final lowerName = conv.partnerName.toLowerCase();
                              final lowerId = conv.id.toLowerCase();
                              final isAiBot =
                                  widget.isRecruiter &&
                                  (lowerId == 'recruiter_ai_bot' ||
                                      lowerName.contains('talentloq assistant') ||
                                      lowerName.contains('talent scout'));
                              final isOffer =
                                  lowerName.contains('offer') ||
                                  lowerName.contains('selection') ||
                                  lowerName.contains('selected') ||
                                  conv.lastMessage.toLowerCase().contains(
                                    'selected',
                                  );
                              final isRound =
                                  !isOffer &&
                                  (lowerName.contains('round') ||
                                      lowerName.contains('advanced') ||
                                      lowerName.contains('interview') ||
                                      conv.lastMessage.toLowerCase().contains(
                                        'passed round',
                                      ));
                              final displayTitle = conv.partnerName
                                  .replaceAll(RegExp(r'^[^\w\s]+'), '')
                                  .trim();

                              return ListTile(
                                onTap: () {
                                  setState(() => conv.unreadCount = 0);
                                  widget.onSelectConversation(conv);
                                },
                                onLongPress: isAiBot
                                    ? () => _showClearAiChatDialog(conv)
                                    : null,
                                contentPadding: EdgeInsets.symmetric(
                                  horizontal: hPad,
                                  vertical: AppSpacing.xs,
                                ),
                                leading: _ConversationLeadingAvatar(
                                  isAiBot: isAiBot,
                                  isOffer: isOffer,
                                  isRound: isRound,
                                  avatarUrl: conv.avatarUrl,
                                  partnerName: conv.partnerName,
                                  isOnline: conv.isOnline,
                                ),
                                title: Row(
                                  children: [
                                    Flexible(
                                      child: Text(
                                        displayTitle.isNotEmpty
                                            ? displayTitle
                                            : conv.partnerName,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: theme.textTheme.titleMedium,
                                      ),
                                    ),
                                    if (isOffer) ...[
                                      const SizedBox(width: AppSpacing.sm),
                                      AppStatusBadge(
                                        label: 'Offer',
                                        foregroundColor: semantics.success,
                                        backgroundColor: semantics.successBg,
                                      ),
                                    ] else if (isRound) ...[
                                      const SizedBox(width: AppSpacing.sm),
                                      AppStatusBadge(
                                        label: 'Update',
                                        foregroundColor: scheme.primary,
                                        backgroundColor:
                                            scheme.primaryContainer,
                                      ),
                                    ] else if (isAiBot) ...[
                                      const SizedBox(width: AppSpacing.sm),
                                      AppStatusBadge(
                                        label: 'Assistant',
                                        foregroundColor:
                                            semantics.textSecondary,
                                        backgroundColor: semantics.mutedSurface,
                                      ),
                                    ],
                                  ],
                                ),
                                subtitle: Padding(
                                  padding: const EdgeInsets.only(top: 2),
                                  child: Text(
                                    conv.lastMessage,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.bodyMedium?.copyWith(
                                      color: conv.unreadCount > 0
                                          ? scheme.onSurface
                                          : semantics.textSecondary,
                                      fontWeight: conv.unreadCount > 0
                                          ? FontWeight.w600
                                          : FontWeight.normal,
                                    ),
                                  ),
                                ),
                                trailing: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      conv.time == 'Always Active' ||
                                              conv.time == 'Active'
                                          ? 'Active'
                                          : formatConversationTime(conv.time),
                                      style: theme.textTheme.bodySmall
                                          ?.copyWith(
                                            color: conv.unreadCount > 0
                                                ? scheme.primary
                                                : semantics.textSecondary,
                                          ),
                                    ),
                                    const SizedBox(height: AppSpacing.xs),
                                    if (conv.unreadCount > 0)
                                      Container(
                                        constraints: const BoxConstraints(
                                          minWidth: 20,
                                          minHeight: 20,
                                        ),
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 6,
                                          vertical: 2,
                                        ),
                                        decoration: BoxDecoration(
                                          color: isOffer
                                              ? semantics.success
                                              : scheme.primary,
                                          borderRadius: BorderRadius.circular(
                                            10,
                                          ),
                                        ),
                                        child: Text(
                                          '${conv.unreadCount}',
                                          style: theme.textTheme.bodySmall
                                              ?.copyWith(
                                                color: scheme.onPrimary,
                                                fontWeight: FontWeight.w600,
                                              ),
                                          textAlign: TextAlign.center,
                                        ),
                                      ),
                                  ],
                                ),
                              );
                            },
                          )
                        : EmptyState(
                            icon: Icons.chat_bubble_outline_rounded,
                            message: _searchQuery.isEmpty
                                ? 'No conversations yet'
                                : 'No matching conversations',
                            subtitle: _searchQuery.isEmpty
                                ? (widget.isRecruiter
                                      ? 'Start a message with a candidate.'
                                      : 'Start a message with a recruiter.')
                                : 'Try a different search term.',
                            actionLabel: _searchQuery.isEmpty
                                ? 'New message'
                                : null,
                            onAction: _searchQuery.isEmpty
                                ? _startNewConversation
                                : null,
                          ),
                  ),
          ),
        ],
      ),
    );
  }
}

class _ConversationLeadingAvatar extends StatelessWidget {
  final bool isAiBot;
  final bool isOffer;
  final bool isRound;
  final String avatarUrl;
  final String partnerName;
  final bool isOnline;

  const _ConversationLeadingAvatar({
    required this.isAiBot,
    required this.isOffer,
    required this.isRound,
    required this.avatarUrl,
    required this.partnerName,
    required this.isOnline,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final semantics = AppSemanticColors.of(context);

    Widget avatar;
    if (isAiBot || isOffer || isRound) {
      final Color bg;
      final Color fg;
      final IconData icon;
      if (isOffer) {
        bg = semantics.successBg;
        fg = semantics.success;
        icon = Icons.workspace_premium_rounded;
      } else if (isRound) {
        bg = scheme.primaryContainer;
        fg = scheme.primary;
        icon = Icons.trending_up_rounded;
      } else {
        bg = scheme.primaryContainer;
        fg = scheme.primary;
        icon = Icons.auto_awesome;
      }

      avatar = Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(color: bg, shape: BoxShape.circle),
        child: Icon(icon, color: fg, size: 22),
      );
    } else {
      avatar = AppAvatar(
        radius: 22,
        imageUrl: avatarUrl,
        fallbackText: partnerName,
      );
    }

    if (!isOnline && !isAiBot && !isOffer && !isRound) return avatar;

    return Stack(
      clipBehavior: Clip.none,
      children: [
        avatar,
        Positioned(
          right: 0,
          bottom: 0,
          child: Container(
            width: 10,
            height: 10,
            decoration: BoxDecoration(
              color: semantics.success,
              shape: BoxShape.circle,
              border: Border.all(color: scheme.surface, width: 1.5),
            ),
          ),
        ),
      ],
    );
  }
}
