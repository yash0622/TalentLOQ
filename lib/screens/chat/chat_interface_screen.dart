import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/motion/app_motion.dart';
import '../../mock_data/mock_data.dart';
import '../../models/models.dart';
import '../../services/chat_service.dart';
import '../../services/token_storage_service.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_theme.dart';
import '../../utils/chat_date_util.dart';
import '../../widgets/app_avatar.dart';
import '../../widgets/app_ui.dart';

class ChatInterfaceScreen extends StatefulWidget {
  final Conversation conversation;
  final VoidCallback onBack;

  const ChatInterfaceScreen({
    super.key,
    required this.conversation,
    required this.onBack,
  });

  @override
  State<ChatInterfaceScreen> createState() => _ChatInterfaceScreenState();
}

class _ChatInterfaceScreenState extends State<ChatInterfaceScreen> {
  late List<ChatMessage> _messages;
  final TextEditingController _inputController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final TokenStorageService _tokenStorage = TokenStorageService();
  final ChatService _chatService = ChatService();

  String _myName = 'Me';
  bool _isSending = false;
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();

  bool get _isOfferConversation {
    final title = widget.conversation.partnerName.toLowerCase();
    return title.contains('offer') ||
        title.contains('selection') ||
        title.contains('selected') ||
        _hasOfferMessage;
  }

  bool get _hasOfferMessage =>
      _messages.any((m) => !m.isMe && _isOfferMessage(m.text));

  bool _isOfferMessage(String text) {
    final lower = text.toLowerCase();
    return (lower.contains('congratulations') || lower.contains('selected')) &&
        (lower.contains('round') ||
            lower.contains('offer') ||
            lower.contains('passed'));
  }

  @override
  void initState() {
    super.initState();
    _messages = List<ChatMessage>.from(
      MockData.conversationMessages[widget.conversation.id] ?? const [],
    );
    _loadData();
  }

  @override
  void dispose() {
    _inputController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    final profile = await _tokenStorage.getStudentProfile();
    final name = profile['full_name'] as String? ?? '';
    if (mounted && name.isNotEmpty) {
      setState(() => _myName = name);
    }

    final targetId = widget.conversation.id;
    if (targetId.isNotEmpty) {
      final backendMsgs = await _chatService.getMessages(targetId);
      if (mounted && backendMsgs.isNotEmpty) {
        setState(() {
          _messages = List<ChatMessage>.from(backendMsgs);
          MockData.conversationMessages[targetId] = backendMsgs;
          final rawLast = backendMsgs.last.text;
          final cleanLast = rawLast
              .replaceAll(RegExp(r'<!--.*?-->', dotAll: true), '')
              .replaceAll('**', '')
              .replaceAll(RegExp(r'\s+'), ' ')
              .trim();
          widget.conversation.lastMessage = cleanLast.isNotEmpty
              ? cleanLast
              : rawLast;
          widget.conversation.time = backendMsgs.last.time;
        });
      }
    }
    _scrollToBottom(animated: false);
  }

  void _scrollToBottom({bool animated = true}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        if (animated) {
          _scrollController.animateTo(
            _scrollController.position.maxScrollExtent + 80,
            duration: AppMotion.duration(context, AppMotion.normal),
            curve: AppMotion.enter,
          );
        } else {
          _scrollController.jumpTo(
            _scrollController.position.maxScrollExtent + 80,
          );
        }
      }
    });
  }

  Future<void> _sendMessage([String? customText]) async {
    final text = (customText ?? _inputController.text).trim();
    if (text.isEmpty || _isSending) return;

    final tempMsg = ChatMessage(
      id: 'msg-${DateTime.now().millisecondsSinceEpoch}',
      senderId: 'me',
      senderName: _myName,
      text: text,
      time: 'Just now',
      isMe: true,
    );

    setState(() {
      _messages.add(tempMsg);
      MockData.conversationMessages[widget.conversation.id] = _messages;
      widget.conversation.lastMessage = text;
      widget.conversation.time = 'Just now';
      _isSending = true;
    });
    _inputController.clear();
    _scrollToBottom();

    try {
      final result = await _chatService.sendMessage(
        recipientId: widget.conversation.id,
        text: text,
        conversationId: widget.conversation.id,
        recipientName: widget.conversation.partnerName,
      );

      if (mounted) {
        setState(() {
          _isSending = false;
          final tempIdx = _messages.indexWhere((m) => m.id == tempMsg.id);
          if (tempIdx != -1 && result != null) {
            _messages[tempIdx] = result.userMessage;
          }
        });
        _scrollToBottom();
      }
    } catch (_) {
      if (mounted) {
        setState(() => _isSending = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text('Could not send message. Check your connection.'),
            backgroundColor: Theme.of(context).colorScheme.error,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      key: _scaffoldKey,
      backgroundColor: scheme.surfaceContainerLowest,
      appBar: _buildAppBar(context),
      body: Column(
        children: [
          Expanded(
            child: _messages.isEmpty
                ? const EmptyState(
                    icon: Icons.chat_bubble_outline_rounded,
                    message: 'No messages yet',
                    subtitle: 'Send a message to start the conversation.',
                  )
                : ListView.builder(
                    controller: _scrollController,
                    padding: AppSpacing.screen(context),
                    itemCount: _messages.length,
                    itemBuilder: (context, index) {
                      if (index == 0) {
                        return Column(
                          children: [
                            _buildDateBadge(context),
                            const SizedBox(height: AppSpacing.md),
                            _buildMessageBubble(context, _messages[0]),
                          ],
                        );
                      }
                      return _buildMessageBubble(context, _messages[index]);
                    },
                  ),
          ),
          if (_hasOfferMessage) _buildOfferQuickReplies(context),
          _buildInputBar(context),
        ],
      ),
    );
  }

  PreferredSizeWidget _buildAppBar(BuildContext context) {
    final theme = Theme.of(context);
    final semantics = AppSemanticColors.of(context);

    return AppBar(
      leading: IconButton(
        tooltip: 'Back',
        icon: const Icon(Icons.arrow_back_rounded),
        onPressed: widget.onBack,
      ),
      titleSpacing: 0,
      title: Row(
        children: [
          _isOfferConversation
              ? Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: semantics.successBg,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.workspace_premium_rounded,
                    color: semantics.success,
                    size: 18,
                  ),
                )
              : AppAvatar(
                  radius: 18,
                  imageUrl: widget.conversation.avatarUrl,
                  fallbackText: widget.conversation.partnerName,
                ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        widget.conversation.partnerName,
                        style: theme.textTheme.titleMedium,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (_isOfferConversation) ...[
                      const SizedBox(width: AppSpacing.xs),
                      Icon(
                        Icons.verified_rounded,
                        size: 16,
                        color: semantics.success,
                      ),
                    ],
                  ],
                ),
                Text(
                  _isOfferConversation ? 'Placement offer' : 'Active',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: semantics.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      actions: [
        IconButton(
          tooltip: 'Refresh',
          icon: const Icon(Icons.refresh_rounded),
          onPressed: _loadData,
        ),
      ],
    );
  }

  Widget _buildDateBadge(BuildContext context) {
    final theme = Theme.of(context);
    final semantics = AppSemanticColors.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
      child: Center(
        child: Text(
          'Today',
          style: theme.textTheme.bodySmall?.copyWith(
            color: semantics.textSecondary,
          ),
        ),
      ),
    );
  }

  Widget _buildOfferQuickReplies(BuildContext context) {
    const replies = [
      'Thank you for the opportunity.',
      'I am excited to join.',
      'When will the offer letter arrive?',
      'Looking forward to the next steps.',
    ];

    return Container(
      height: AppSpacing.minTapTarget,
      margin: const EdgeInsets.only(bottom: AppSpacing.xs),
      child: ListView.separated(
        padding: EdgeInsets.symmetric(
          horizontal: AppSpacing.horizontal(context),
        ),
        scrollDirection: Axis.horizontal,
        itemCount: replies.length,
        separatorBuilder: (_, _) => const SizedBox(width: AppSpacing.sm),
        itemBuilder: (context, index) {
          final reply = replies[index];
          return ActionChip(
            label: Text(reply),
            onPressed: () => _sendMessage(reply),
          );
        },
      ),
    );
  }

  Widget _buildCelebrationCard(BuildContext context, ChatMessage msg) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final semantics = AppSemanticColors.of(context);

    final fullText = msg.text;
    var mainText = fullText;
    String? recruiterNote;
    if (fullText.contains('Recruiter Note:')) {
      final parts = fullText.split('Recruiter Note:');
      mainText = parts[0].trim();
      recruiterNote = parts.length > 1 ? parts[1].trim() : null;
    }

    final companyMatch = RegExp(
      r'SELECTED for\s+([^!\n]+)',
      caseSensitive: false,
    ).firstMatch(fullText);
    final companyName =
        companyMatch?.group(1)?.trim() ??
        widget.conversation.partnerName
            .replaceAll(RegExp(r'[^\w\s]'), '')
            .replaceAll('Offer Selection', '')
            .trim();

    final roundMatch = RegExp(
      r'passed\s+([^!\n]+?)\s+and have been',
      caseSensitive: false,
    ).firstMatch(fullText);
    final roundName = roundMatch?.group(1)?.trim();

    return Align(
      alignment: Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.sizeOf(context).width * 0.92,
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
          child: AppCard(
            borderColor: semantics.success.withValues(alpha: 0.45),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.workspace_premium_rounded,
                      color: semantics.success,
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: Text(
                        'Selection offer',
                        style: theme.textTheme.titleMedium,
                      ),
                    ),
                    AppStatusBadge(
                      icon: Icons.check_circle_rounded,
                      label: 'Selected',
                      foregroundColor: semantics.success,
                      backgroundColor: semantics.successBg,
                    ),
                  ],
                ),
                const Divider(height: AppSpacing.xl),
                Text(mainText, style: theme.textTheme.bodyMedium),
                if (companyName.isNotEmpty ||
                    (roundName != null && roundName.isNotEmpty)) ...[
                  const SizedBox(height: AppSpacing.md),
                  Wrap(
                    spacing: AppSpacing.sm,
                    runSpacing: AppSpacing.sm,
                    children: [
                      if (companyName.isNotEmpty)
                        AppStatusBadge(
                          icon: Icons.business_rounded,
                          label: companyName,
                          foregroundColor: semantics.success,
                          backgroundColor: semantics.successBg,
                        ),
                      if (roundName != null && roundName.isNotEmpty)
                        AppStatusBadge(
                          icon: Icons.task_alt_rounded,
                          label: roundName,
                          foregroundColor: scheme.primary,
                          backgroundColor: scheme.primaryContainer,
                        ),
                    ],
                  ),
                ],
                if (recruiterNote != null && recruiterNote.isNotEmpty) ...[
                  const SizedBox(height: AppSpacing.md),
                  AppCard(
                    color: scheme.surfaceContainerLow,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Recruiter note',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: semantics.textSecondary,
                          ),
                        ),
                        const SizedBox(height: AppSpacing.xs),
                        Text(recruiterNote, style: theme.textTheme.bodyMedium),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: AppSpacing.md),
                Row(
                  children: [
                    Expanded(
                      child: AppButton.secondary(
                        label: 'Reply',
                        icon: Icons.reply_rounded,
                        onPressed: () {
                          _inputController.text =
                              'Thank you! I am excited to accept the offer.';
                        },
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: AppButton.primary(
                        label: 'Acknowledge',
                        backgroundColor: semantics.success,
                        onPressed: () {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: const Text(
                                'Congratulations on your selection!',
                              ),
                              behavior: SnackBarBehavior.floating,
                              backgroundColor: semantics.success,
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.sm),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Placement portal',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: semantics.textSecondary,
                      ),
                    ),
                    Text(
                      formatChatTimestamp(msg.time),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: semantics.textSecondary,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildMessageBubble(BuildContext context, ChatMessage msg) {
    if (!msg.isMe && _isOfferMessage(msg.text)) {
      return _buildCelebrationCard(context, msg);
    }

    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final semantics = AppSemanticColors.of(context);

    final bubbleWidget = Container(
      margin: const EdgeInsets.only(bottom: AppSpacing.sm),
      constraints: BoxConstraints(
        maxWidth: MediaQuery.sizeOf(context).width * 0.84,
      ),
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.lg,
        vertical: AppSpacing.md,
      ),
      decoration: BoxDecoration(
        color: msg.isMe ? scheme.primary : scheme.surface,
        border: msg.isMe ? null : Border.all(color: scheme.outlineVariant),
        borderRadius: BorderRadius.only(
          topLeft: const Radius.circular(AppSpacing.cardRadius),
          topRight: const Radius.circular(AppSpacing.cardRadius),
          bottomLeft: Radius.circular(msg.isMe ? AppSpacing.cardRadius : 4),
          bottomRight: Radius.circular(msg.isMe ? 4 : AppSpacing.cardRadius),
        ),
      ),
      child: Column(
        crossAxisAlignment: msg.isMe
            ? CrossAxisAlignment.end
            : CrossAxisAlignment.start,
        children: [
          if (!msg.isMe &&
              msg.senderName.isNotEmpty &&
              msg.senderName != 'Me') ...[
            Text(
              msg.senderName,
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.primary,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
          ],
          Text(
            msg.text,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: msg.isMe ? scheme.onPrimary : scheme.onSurface,
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                formatChatTimestamp(msg.time),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: msg.isMe
                      ? scheme.onPrimary.withValues(alpha: 0.75)
                      : semantics.textSecondary,
                ),
              ),
              if (msg.isMe) ...[
                const SizedBox(width: AppSpacing.xs),
                Icon(
                  Icons.done_all_rounded,
                  size: 14,
                  color: scheme.onPrimary.withValues(alpha: 0.8),
                ),
              ],
            ],
          ),
        ],
      ),
    );

    return Align(
      alignment: msg.isMe ? Alignment.centerRight : Alignment.centerLeft,
      child: GestureDetector(
        onLongPress: () {
          Clipboard.setData(ClipboardData(text: msg.text));
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Copied to clipboard.'),
              duration: Duration(seconds: 1),
              behavior: SnackBarBehavior.floating,
            ),
          );
        },
        child: bubbleWidget,
      ),
    );
  }

  Widget _buildInputBar(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Container(
      padding: EdgeInsets.fromLTRB(
        AppSpacing.horizontal(context),
        AppSpacing.sm,
        AppSpacing.horizontal(context),
        AppSpacing.md,
      ),
      decoration: BoxDecoration(
        color: scheme.surface,
        border: Border(top: BorderSide(color: scheme.outlineVariant)),
      ),
      child: SafeArea(
        top: false,
        child: Row(
          children: [
            Expanded(
              child: TextField(
                controller: _inputController,
                minLines: 1,
                maxLines: 4,
                textInputAction: TextInputAction.send,
                decoration: const InputDecoration(
                  hintText: 'Type a message…',
                ),
                onSubmitted: (_) => _sendMessage(),
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            SizedBox(
              width: AppSpacing.minTapTarget,
              height: AppSpacing.minTapTarget,
              child: FilledButton(
                style: FilledButton.styleFrom(
                  padding: EdgeInsets.zero,
                  shape: const CircleBorder(),
                ),
                onPressed: _isSending ? null : () => _sendMessage(),
                child: Tooltip(
                  message: 'Send message',
                  child: _isSending
                      ? SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: scheme.onPrimary,
                          ),
                        )
                      : const Icon(Icons.arrow_upward_rounded),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
