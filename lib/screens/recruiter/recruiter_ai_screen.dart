import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:talentloq/models/models.dart';
import '../../core/navigation/app_route.dart';
import '../../core/theme/chat_theme.dart';
import '../../mock_data/mock_data.dart';
import '../../services/chat_service.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_theme.dart';
import '../../utils/chat_date_util.dart';
import '../../widgets/app_avatar.dart';
import '../../widgets/app_ui.dart';
import '../../widgets/chat/assistant_message.dart';
import '../../widgets/chat/thinking_indicator.dart';
import '../../widgets/skeleton_widgets.dart';
import '../chat/chat_screen.dart';
import 'candidate_detail_screen.dart';

class RecruiterAiScreen extends StatefulWidget {
  final Conversation conversation;
  final VoidCallback onBack;
  final Function(Candidate candidate)? onSelectCandidate;
  final Function(Candidate candidate)? onScheduleCandidate;

  const RecruiterAiScreen({
    super.key,
    required this.conversation,
    required this.onBack,
    this.onSelectCandidate,
    this.onScheduleCandidate,
  });

  @override
  State<RecruiterAiScreen> createState() => _RecruiterAiScreenState();
}

class _RecruiterAiScreenState extends State<RecruiterAiScreen> {
  final List<ChatMessage> _messages = [];
  final ChatService _chatService = ChatService();

  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  final GlobalKey<ChatScreenState> _chatKey = GlobalKey<ChatScreenState>();
  String? _activeSessionId = 'recruiter_ai_bot';
  List<Map<String, dynamic>>? _aiSessions;
  List<String> _suggestions = const [
    'Who are you?',
    'What can you do?',
    'Show placement statistics',
  ];
  bool? _isLoadingSessions;
  String? _loadError;

  bool _isLoadingHistory = true;

  @override
  void initState() {
    super.initState();
    _loadMessages(null, true);
  }

  Future<void> _loadMessages([
    String? sessionId,
    bool showLoading = false,
  ]) async {
    final targetId = sessionId ?? (_activeSessionId ?? 'recruiter_ai_bot');
    if (showLoading) {
      setState(() {
        _isLoadingHistory = true;
        _loadError = null;
        _activeSessionId = targetId;
      });
    } else {
      _activeSessionId = targetId;
    }

    try {
      final history = await _chatService.getMessages(targetId);
      if (mounted) {
        setState(() {
          if (showLoading) {
            _messages
              ..clear()
              ..addAll(history);
            _isLoadingHistory = false;
          } else {
            final existingIds = _messages.map((m) => m.id).toSet();
            for (final m in history) {
              if (existingIds.contains(m.id)) continue;
              final optimisticIdx = m.isMe
                  ? _messages.lastIndexWhere(
                      (existing) =>
                          existing.isMe &&
                          existing.id.startsWith('user-') &&
                          existing.text == m.text,
                    )
                  : -1;
              if (optimisticIdx != -1) {
                existingIds.remove(_messages[optimisticIdx].id);
                _messages[optimisticIdx] = m;
                existingIds.add(m.id);
              } else {
                _messages.add(m);
                existingIds.add(m.id);
              }
            }
          }
          _loadError = null;
        });
      }
    } catch (_) {
      if (mounted && showLoading) {
        setState(() {
          _isLoadingHistory = false;
          _loadError = 'Could not load chat history. Check your connection.';
        });
      }
    }

    if (showLoading) {
      _loadAiSessions();
      _loadSuggestions();
    }
  }

  Future<void> _loadSuggestions() async {
    final loaded = await _chatService.getRecruiterAiSuggestions();
    if (mounted && loaded.isNotEmpty) {
      setState(() => _suggestions = loaded);
    }
  }

  Future<void> _loadAiSessions({bool showLoading = false}) async {
    if (showLoading) {
      setState(() => _isLoadingSessions = true);
    }
    try {
      final sessions = await _chatService.getAiSessions();
      if (mounted) {
        setState(() {
          _aiSessions = sessions;
          _isLoadingSessions = false;
        });
      }
    } catch (_) {
      if (mounted && showLoading) {
        setState(() => _isLoadingSessions = false);
      }
    }
  }

  void _startNewChat() {
    Navigator.of(context).pop();
    final newId = 'recruiter_ai_bot_${DateTime.now().millisecondsSinceEpoch}';
    setState(() {
      _activeSessionId = newId;
      _messages.clear();
      widget.conversation.lastMessage = '';
    });
  }

  void _selectSession(String sessionId) {
    Navigator.of(context).pop();
    if (_activeSessionId != sessionId) {
      _loadMessages(sessionId, true);
    }
  }

  Future<void> _deleteSession(String sessionId) async {
    final theme = Theme.of(context);
    final confirmed = await AppRoute.showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete chat?'),
        content: const Text('Delete this chat session permanently?'),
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
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirmed == true && mounted) {
      await _chatService.clearConversation(sessionId);
      if (mounted) {
        if (_activeSessionId == sessionId) {
          _startNewChat();
        }
        await _loadAiSessions();
      }
    }
  }

  Future<ChatMessage?> _sendPromptToAgent(String prompt) async {
    final targetId = _activeSessionId ?? 'recruiter_ai_bot';
    final result = await _chatService.sendMessage(
      recipientId: 'recruiter_ai_bot',
      text: prompt,
      conversationId: targetId,
      recipientName: 'TalentLOQ Agent',
    );

    if (mounted) {
      if (result != null) {
        final idx = _messages.lastIndexWhere((m) => m.isMe && m.text == prompt);
        if (idx != -1) {
          setState(() => _messages[idx] = result.userMessage);
        }
      }
      _loadAiSessions();
    }
    return result?.botResponse;
  }

  Stream<String> _streamPromptToAgent(
    String prompt,
    void Function(ChatMessage resolved) onResolved,
  ) {
    final targetId = _activeSessionId ?? 'recruiter_ai_bot';
    return _chatService.streamMessage(
      recipientId: 'recruiter_ai_bot',
      text: prompt,
      conversationId: targetId,
      recipientName: 'TalentLOQ Agent',
      onDone: (botMsg) {
        onResolved(botMsg);
        if (mounted) _loadAiSessions();
      },
    );
  }

  Future<void> _showClearChatDialog() async {
    final theme = Theme.of(context);
    final confirmed = await AppRoute.showDialog<bool>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: Row(
          children: [
            Icon(Icons.delete_sweep_rounded, color: theme.colorScheme.error),
            const SizedBox(width: AppSpacing.sm),
            const Expanded(child: Text('Clear chat?')),
          ],
        ),
        content: const Text(
          'Delete all messages in this chat? This cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: theme.colorScheme.error,
              foregroundColor: theme.colorScheme.onError,
            ),
            onPressed: () => Navigator.pop(dialogCtx, true),
            child: const Text('Clear'),
          ),
        ],
      ),
    );

    if (confirmed == true && mounted) {
      final messenger = ScaffoldMessenger.of(context);
      final target = _activeSessionId ?? 'recruiter_ai_bot';
      final ok = await _chatService.clearConversation(target);
      if (mounted) {
        setState(() {
          _messages.clear();
          widget.conversation.lastMessage = '';
          MockData.conversationMessages.remove(widget.conversation.id);
          MockData.conversationMessages.remove('recruiter_ai_bot');
          MockData.conversationMessages.remove(target);
        });
        await _loadAiSessions();
        messenger.showSnackBar(
          SnackBar(
            content: Text(ok ? 'Chat cleared.' : 'Chat cleared locally.'),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    _aiSessions ??= [];
    _activeSessionId ??= 'recruiter_ai_bot';
    _isLoadingSessions ??= false;
    final chatTheme = ChatTheme.of(context);

    return Scaffold(
      key: _scaffoldKey,
      resizeToAvoidBottomInset: false,
      endDrawer: _buildChatHistorySidebar(context),
      backgroundColor: chatTheme.background,
      appBar: _buildAppBar(context),
      body: _loadError != null && _messages.isEmpty && !_isLoadingHistory
          ? ErrorState(
              message: _loadError!,
              onRetry: () => _loadMessages(_activeSessionId, true),
            )
          : ChatScreen(
              key: _chatKey,
              messages: _messages,
              isLoadingHistory: _isLoadingHistory,
              emptyTitle: 'Recruiter assistant',
              emptySubtitle:
                  'Search candidates by skills, CGPA, projects, or internship experience.',
              suggestions: _suggestions,
              hintText: 'Ask about candidates, CGPA, or skills…',
              onAttach: () => _scaffoldKey.currentState?.openEndDrawer(),
              textPreprocessor: _preprocessAgentMarkdown,
              extraContentBuilder: (ctx, msg) {
                final cards = _extractCandidateCards(msg.text);
                if (cards.isEmpty) return null;
                return _buildCandidateCardsList(context, cards);
              },
              onUserMessageAdded: (msg) {
                setState(() => _messages.add(msg));
              },
              onAssistantMessageCommitted: (msg) {
                setState(() {
                  _messages.add(msg);
                  final cleanLast = msg.text
                      .replaceAll(RegExp(r'<!--.*?-->', dotAll: true), '')
                      .replaceAll('**', '')
                      .replaceAll(RegExp(r'\s+'), ' ')
                      .trim();
                  widget.conversation.lastMessage = cleanLast.isNotEmpty
                      ? cleanLast
                      : msg.text;
                  widget.conversation.time = msg.time;
                });
              },
              onMessageFeedback: (msg, fb) {
                final rating = fb == MessageFeedback.thumbsUp
                    ? 'up'
                    : (fb == MessageFeedback.thumbsDown ? 'down' : 'none');
                _chatService.submitFeedback(
                  messageId: msg.id,
                  conversationId: widget.conversation.id,
                  rating: rating,
                );
              },
              onSendMessage: _sendPromptToAgent,
              onStreamMessage: _streamPromptToAgent,
            ),
    );
  }

  PreferredSizeWidget _buildAppBar(BuildContext context) {
    final theme = Theme.of(context);
    final chatTheme = ChatTheme.of(context);
    return AppBar(
      backgroundColor: chatTheme.background,
      leading: IconButton(
        tooltip: 'Back',
        icon: const Icon(Icons.arrow_back_rounded),
        onPressed: widget.onBack,
      ),
      titleSpacing: 0,
      title: Row(
        children: [
          const ChatBrandGlyph(size: 24),
          const SizedBox(width: AppSpacing.sm),
          Flexible(
            child: Text(
              'TalentLOQ Agent',
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleLarge,
            ),
          ),
        ],
      ),
      actions: [
        IconButton(
          tooltip: 'Clear chat',
          icon: const Icon(Icons.delete_sweep_outlined),
          onPressed: _showClearChatDialog,
        ),
        IconButton(
          tooltip: 'Chat history',
          icon: const Icon(Icons.history_rounded),
          onPressed: () => _scaffoldKey.currentState?.openEndDrawer(),
        ),
      ],
    );
  }

  Widget _buildChatHistorySidebar(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final semantics = AppSemanticColors.of(context);
    final width = (MediaQuery.sizeOf(context).width * 0.82).clamp(280.0, 360.0);
    final sessions = _aiSessions ?? const <Map<String, dynamic>>[];
    final activeId = _activeSessionId ?? 'recruiter_ai_bot';
    final isLoading = _isLoadingSessions ?? false;

    return Drawer(
      width: width,
      backgroundColor: scheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.horizontal(left: Radius.circular(20)),
      ),
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.lg,
                AppSpacing.md,
                AppSpacing.sm,
                AppSpacing.md,
              ),
              child: Row(
                children: [
                  Icon(Icons.history_rounded, color: scheme.primary),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Text(
                      'Chat history',
                      style: theme.textTheme.titleLarge,
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close',
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
              child: AppButton.primary(
                label: 'New chat',
                icon: Icons.add_rounded,
                onPressed: _startNewChat,
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
              child: Text(
                'Previous chats',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: semantics.textSecondary,
                ),
              ),
            ),
            const Divider(height: AppSpacing.md),
            Expanded(
              child: isLoading
                  ? ListView.separated(
                      padding: const EdgeInsets.all(AppSpacing.md),
                      itemCount: 4,
                      separatorBuilder: (_, _) =>
                          const SizedBox(height: AppSpacing.sm),
                      itemBuilder: (_, _) => const AppShimmer(
                        child: SkeletonBox(
                          height: 52,
                          borderRadius: AppSpacing.cardRadius,
                        ),
                      ),
                    )
                  : sessions.isEmpty
                  ? const EmptyState(
                      icon: Icons.chat_bubble_outline_rounded,
                      message: 'No previous chats',
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.sm,
                        vertical: AppSpacing.xs,
                      ),
                      itemCount: sessions.length,
                      separatorBuilder: (_, _) =>
                          const SizedBox(height: AppSpacing.xs),
                      itemBuilder: (context, index) {
                        final session = sessions[index];
                        final sid = session['id'] as String? ?? '';
                        final title =
                            session['title'] as String? ?? 'Conversation';
                        final lastMsg = session['last_message'] as String? ?? '';
                        final time = session['time'] as String? ?? '';
                        final isActive =
                            sid == activeId ||
                            (activeId == 'recruiter_ai_bot' &&
                                index == 0 &&
                                sessions.length == 1);

                        return ListTile(
                          selected: isActive,
                          selectedTileColor: scheme.primaryContainer.withValues(
                            alpha: 0.45,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(
                              AppSpacing.cardRadius,
                            ),
                          ),
                          onTap: () => _selectSession(sid),
                          title: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.titleSmall?.copyWith(
                                    color: isActive ? scheme.primary : null,
                                  ),
                                ),
                              ),
                              const SizedBox(width: AppSpacing.xs),
                              Text(
                                formatChatTimestamp(time),
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: semantics.textSecondary,
                                ),
                              ),
                            ],
                          ),
                          subtitle: lastMsg.isNotEmpty
                              ? Text(
                                  lastMsg,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: semantics.textSecondary,
                                  ),
                                )
                              : null,
                          trailing: IconButton(
                            icon: Icon(
                              Icons.delete_outline_rounded,
                              size: 18,
                              color: semantics.textSecondary,
                            ),
                            tooltip: 'Delete chat',
                            onPressed: () => _deleteSession(sid),
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }

  List<Map<String, dynamic>> _extractCandidateCards(String rawText) {
    final cardMatch = RegExp(
      r'<!-- CANDIDATE_CARDS:(.*?) -->',
    ).firstMatch(rawText);
    if (cardMatch == null) return const [];
    final jsonStr = cardMatch.group(1);
    if (jsonStr == null || jsonStr.isEmpty) return const [];
    try {
      final parsed = jsonDecode(jsonStr);
      if (parsed is List) {
        return parsed.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      }
    } catch (_) {}
    return const [];
  }

  String _preprocessAgentMarkdown(String rawText) {
    final cards = _extractCandidateCards(rawText);
    var displayText = rawText
        .replaceAll(RegExp(r'<!-- CANDIDATE_CARDS:.*? -->'), '')
        .trim();
    if (cards.isEmpty) return displayText;

    final candidateNames = cards
        .map((c) => (c['full_name'] ?? '').toString().toLowerCase().trim())
        .where((n) => n.isNotEmpty)
        .toList();
    final lines = displayText.split('\n').where((l) {
      final trimmed = l.trim();
      final lower = trimmed.toLowerCase();
      final isBullet = RegExp(r'^\s*(?:[-*•]|\d+\.)').hasMatch(trimmed);
      if (isBullet && candidateNames.any((name) => lower.contains(name))) {
        return false;
      }
      if (isBullet &&
          (lower.contains('cgpa') ||
              lower.contains('match score') ||
              lower.contains('match'))) {
        return false;
      }
      return !RegExp(
        r'^\s*(?:[-*•]|\d+\.)\s*(?:\*\*)?[^*:\n]+(?:\*\*)?\s*[-–—:,]',
      ).hasMatch(trimmed);
    }).toList();
    displayText = lines.join('\n').trim();
    return displayText.isEmpty
        ? 'Found ${cards.length} matching candidate(s):'
        : displayText;
  }

  Widget _buildCandidateCardsList(
    BuildContext context,
    List<Map<String, dynamic>> cards,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: cards
          .map((cand) => _buildSingleCandidateCard(context, cand))
          .toList(),
    );
  }

  Widget _buildSingleCandidateCard(
    BuildContext context,
    Map<String, dynamic> cand,
  ) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final semantics = AppSemanticColors.of(context);

    final candId = (cand['student_id'] ?? '').toString();
    final name = (cand['full_name'] ?? 'Candidate').toString();
    final cgpa = ((cand['cgpa'] ?? 0.0) as num).toDouble();
    final branch = (cand['branch'] ?? '').toString();
    final matchScore = ((cand['match_score'] ?? 75) as num).toInt();
    final internshipCount = ((cand['internship_count'] ?? 0) as num).toInt();

    final rawSkills =
        (cand['skills'] as List?) ??
        (cand['top_skills'] as List?) ??
        (cand['matched_skills'] as List?) ??
        [];
    final allSkills = rawSkills
        .map((e) => e.toString().trim())
        .where((s) => s.isNotEmpty)
        .toSet()
        .toList();

    final candObj = Candidate(
      id: candId,
      name: name,
      roleTitle: allSkills.isNotEmpty ? allSkills.first : 'Candidate',
      avatarUrl: (cand['avatar_url'] ?? '').toString(),
      location: '',
      experience: '$internshipCount internships',
      education: branch,
      matchScore: matchScore.toDouble(),
      skills: allSkills,
      bio: (cand['summary'] ?? '').toString(),
      status: 'Verified',
      cgpa: cgpa,
    );

    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                AppAvatar(
                  radius: 18,
                  imageUrl: candObj.avatarUrl,
                  fallbackText: name,
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        name,
                        style: theme.textTheme.titleSmall,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        [
                          if (branch.isNotEmpty) branch,
                          '${cgpa.toStringAsFixed(2)} CGPA',
                        ].join(' • '),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: semantics.textSecondary,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            Row(
              children: [
                Expanded(
                  child: AppButton.secondary(
                    label: 'Profile',
                    icon: Icons.person_outline_rounded,
                    onPressed: () => _openCandidateProfile(candObj),
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: AppButton.secondary(
                    label: 'Compare',
                    icon: Icons.compare_arrows_rounded,
                    foregroundColor: scheme.primary,
                    onPressed: () => _chatKey.currentState?.sendPrompt(
                      'Compare $name with the other matching candidates.',
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  void _openCandidateProfile(Candidate candidate) {
    if (widget.onSelectCandidate != null) {
      widget.onSelectCandidate!(candidate);
    } else {
      AppRoute.push(
        context,
        CandidateDetailScreen(
          candidate: candidate,
          onBack: () => Navigator.pop(context),
          onScheduleInterview: () {
            Navigator.pop(context);
            _chatKey.currentState?.sendPrompt(
              'Schedule an interview for ${candidate.name}',
            );
          },
          onSendMessage: () => Navigator.pop(context),
        ),
      );
    }
  }
}
