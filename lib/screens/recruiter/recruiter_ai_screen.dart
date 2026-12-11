import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:talentloq/models/models.dart';

import '../../core/navigation/app_route.dart';
import '../../core/theme/chat_theme.dart';
import '../../mock_data/mock_data.dart';
import '../../services/chat_service.dart';
import '../../utils/chat_date_util.dart';
import '../../widgets/chat/assistant_message.dart';
import '../../widgets/chat/thinking_indicator.dart';
import '../../widgets/skeleton_widgets.dart';
import '../chat/chat_screen.dart';
import 'candidate_detail_screen.dart';

/// Recruiter AI Recruitment Intelligence Assistant Screen
/// Implements Hybrid OKF (Objective Knowledge Filtering) + RAG (Retrieval-Augmented Generation)
/// with a luxury, modern SaaS aesthetic inspired by glowing intelligence orbs.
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
  bool? _isLoadingSessions;

  bool _isLoadingHistory = true;

  @override
  void initState() {
    super.initState();
    _loadMessages(null, true);
  }

  Future<void> _loadMessages([String? sessionId, bool showLoading = false]) async {
    final targetId = sessionId ?? (_activeSessionId ?? 'recruiter_ai_bot');
    if (showLoading) {
      setState(() {
        _isLoadingHistory = true;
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
            _messages.clear();
            _messages.addAll(history);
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
        });
      }
    } catch (_) {
      if (mounted && showLoading) {
        setState(() => _isLoadingHistory = false);
      }
    }
    if (showLoading) {
      _loadAiSessions();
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
    final confirmed = await AppRoute.showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Delete Chat', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
        content: const Text('Are you sure you want to delete this chat session?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.redAccent, foregroundColor: Colors.white),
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
      recipientName: 'Talent Scout',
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


  Future<void> _showClearChatDialog() async {
    final confirmed = await AppRoute.showDialog<bool>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Row(
          children: [
            Icon(Icons.delete_sweep_rounded, color: Colors.redAccent, size: 24),
            SizedBox(width: 8),
            Text('Clear Chat', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
          ],
        ),
        content: const Text(
          'Are you sure you want to delete all messages? This cannot be undone.',
          style: TextStyle(fontSize: 14),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.redAccent,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            ),
            onPressed: () => Navigator.pop(dialogCtx, true),
            child: const Text('Delete All'),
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
            content: Text(ok ? 'Chat cleared successfully' : 'Chat cleared locally'),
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
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    final chatTheme = ChatTheme.of(context);

    return Scaffold(
      key: _scaffoldKey,
      resizeToAvoidBottomInset: false,
      endDrawer: _buildChatHistorySidebar(theme, isDark),
      backgroundColor: chatTheme.background,
      appBar: _buildAppBar(theme, isDark),
      body: ChatScreen(
        key: _chatKey,
        messages: _messages,
        isLoadingHistory: _isLoadingHistory,
        emptyTitle: 'What can I help with?',
        emptySubtitle:
            'Search across student resumes, verified CGPA, projects, and match scores in plain English.',
        suggestions: const [
          'Find top Python & FastAPI developers with CGPA > 8.0',
          'Shortlist candidates with AWS & Docker skills',
          'Top 3 fullstack engineering talent with internships',
        ],
        hintText: 'Ask about candidates, GPAs, or skills...',
        onAttach: () => _scaffoldKey.currentState?.openEndDrawer(),
        textPreprocessor: _preprocessAgentMarkdown,
        extraContentBuilder: (ctx, msg) {
          final cards = _extractCandidateCards(msg.text);
          if (cards.isEmpty) return null;
          return _buildCandidateCardsList(cards, isDark);
        },
        onUserMessageAdded: (msg) {
          setState(() {
            _messages.add(msg);
          });
        },
        onAssistantMessageCommitted: (msg) {
          setState(() {
            _messages.add(msg);
            final cleanLast = msg.text
                .replaceAll(RegExp(r'<!--.*?-->', dotAll: true), '')
                .replaceAll('**', '')
                .replaceAll(RegExp(r'\s+'), ' ')
                .trim();
            widget.conversation.lastMessage =
                cleanLast.isNotEmpty ? cleanLast : msg.text;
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
      ),
    );
  }

  PreferredSizeWidget _buildAppBar(ThemeData theme, bool isDark) {
    return AppBar(
      backgroundColor: isDark ? const Color(0xFF131525) : Colors.white,
      elevation: 0,
      scrolledUnderElevation: 0.5,
      leading: IconButton(
        icon: const Icon(Icons.arrow_back_rounded, size: 22),
        onPressed: widget.onBack,
      ),
      titleSpacing: 0,
      title: Row(
        children: [
          const ChatBrandGlyph(size: 24),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              'TalentLOQ Agent',
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.3,
                color: isDark ? Colors.white : const Color(0xFF0F172A),
              ),
            ),
          ),
        ],
      ),
      actions: [
        IconButton(
          tooltip: 'Clear Chat',
          icon: Icon(
            Icons.delete_sweep_outlined,
            size: 20,
            color: isDark ? const Color(0xFFCBD5E1) : const Color(0xFF334155),
          ),
          onPressed: _showClearChatDialog,
        ),
        TextButton.icon(
          onPressed: () => _scaffoldKey.currentState?.openEndDrawer(),
          icon: const Icon(Icons.history_rounded, size: 18),
          label: const Text(
            'History',
            style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
          ),
          style: TextButton.styleFrom(
            foregroundColor: isDark ? const Color(0xFFCBD5E1) : const Color(0xFF334155),
            padding: const EdgeInsets.symmetric(horizontal: 10),
          ),
        ),
        const SizedBox(width: 4),
      ],
    );
  }

  Widget _buildChatHistorySidebar(ThemeData theme, bool isDark) {
    final width = MediaQuery.of(context).size.width * 0.82;
    final clampedWidth = width.clamp(280.0, 360.0);
    final sessions = _aiSessions ?? const <Map<String, dynamic>>[];
    final activeId = _activeSessionId ?? 'recruiter_ai_bot';
    final isLoading = _isLoadingSessions ?? false;

    return Drawer(
      width: clampedWidth,
      backgroundColor: isDark ? const Color(0xFF131525) : Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.only(
          topLeft: Radius.circular(20),
          bottomLeft: Radius.circular(20),
        ),
      ),
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 8, 12),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: const Color(0xFF8B5CF6).withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Icon(Icons.history_rounded, size: 18, color: Color(0xFF8B5CF6)),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    'Chat History',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      letterSpacing: -0.3,
                      color: isDark ? Colors.white : const Color(0xFF0F172A),
                    ),
                  ),
                  const Spacer(),
                  IconButton(
                    tooltip: 'Close',
                    icon: const Icon(Icons.close_rounded, size: 20),
                    color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              child: ElevatedButton.icon(
                onPressed: _startNewChat,
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text(
                  'New Chat',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF8B5CF6),
                  foregroundColor: Colors.white,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(vertical: 13),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
              child: Text(
                'PREVIOUS CHATS',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.8,
                  color: isDark ? const Color(0xFF64748B) : const Color(0xFF94A3B8),
                ),
              ),
            ),
            const Divider(height: 12, thickness: 0.6),
            Expanded(
              child: isLoading
                  ? ListView.separated(
                      padding: const EdgeInsets.all(12),
                      itemCount: 4,
                      separatorBuilder: (_, _) => const SizedBox(height: 8),
                      itemBuilder: (_, _) => const AppShimmer(
                        child: SkeletonBox(height: 52, borderRadius: 10),
                      ),
                    )
                  : sessions.isEmpty
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.chat_bubble_outline_rounded,
                                  size: 36,
                                  color: isDark ? const Color(0xFF334155) : const Color(0xFFCBD5E1),
                                ),
                                const SizedBox(height: 10),
                                Text(
                                  'No previous chats',
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                    color: isDark ? const Color(0xFF64748B) : const Color(0xFF94A3B8),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        )
                      : ListView.separated(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                          itemCount: sessions.length,
                          separatorBuilder: (_, _) => const SizedBox(height: 4),
                          itemBuilder: (context, index) {
                            final session = sessions[index];
                            final sid = session['id'] as String? ?? '';
                            final title = session['title'] as String? ?? 'Conversation';
                            final lastMsg = session['last_message'] as String? ?? '';
                            final time = session['time'] as String? ?? '';
                            final isActive = sid == activeId ||
                                (activeId == 'recruiter_ai_bot' && index == 0 && sessions.length == 1);

                            return InkWell(
                              onTap: () => _selectSession(sid),
                              borderRadius: BorderRadius.circular(10),
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                                decoration: BoxDecoration(
                                  color: isActive
                                      ? (isDark
                                          ? const Color(0xFF8B5CF6).withValues(alpha: 0.18)
                                          : const Color(0xFF8B5CF6).withValues(alpha: 0.1))
                                      : Colors.transparent,
                                  borderRadius: BorderRadius.circular(10),
                                  border: isActive
                                      ? Border.all(
                                          color: const Color(0xFF8B5CF6).withValues(alpha: 0.4),
                                          width: 1,
                                        )
                                      : null,
                                ),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            children: [
                                              Expanded(
                                                child: Text(
                                                  title,
                                                  maxLines: 1,
                                                  overflow: TextOverflow.ellipsis,
                                                  style: TextStyle(
                                                    fontSize: 13,
                                                    fontWeight: isActive ? FontWeight.w700 : FontWeight.w600,
                                                    color: isActive
                                                        ? (isDark ? Colors.white : const Color(0xFF7C3AED))
                                                        : (isDark ? const Color(0xFFE2E8F0) : const Color(0xFF1E293B)),
                                                  ),
                                                ),
                                              ),
                                              const SizedBox(width: 6),
                                              Text(
                                                formatChatTimestamp(time),
                                                style: TextStyle(
                                                  fontSize: 10,
                                                  color: isDark ? const Color(0xFF64748B) : const Color(0xFF94A3B8),
                                                ),
                                              ),
                                            ],
                                          ),
                                          if (lastMsg.isNotEmpty) ...[
                                            const SizedBox(height: 3),
                                            Text(
                                              lastMsg,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                fontSize: 11.5,
                                                color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 4),
                                    IconButton(
                                      icon: Icon(
                                        Icons.delete_outline_rounded,
                                        size: 15,
                                        color: isDark ? const Color(0xFF64748B) : const Color(0xFF94A3B8),
                                      ),
                                      padding: EdgeInsets.zero,
                                      constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                                      tooltip: 'Delete chat',
                                      onPressed: () => _deleteSession(sid),
                                    ),
                                  ],
                                ),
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
    final cardMatch =
        RegExp(r'<!-- CANDIDATE_CARDS:(.*?) -->').firstMatch(rawText);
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
              r'^\s*(?:[-*•]|\d+\.)\s*(?:\*\*)?[^*:\n]+(?:\*\*)?\s*[-–—:,]')
          .hasMatch(trimmed);
    }).toList();
    displayText = lines.join('\n').trim();
    return displayText.isEmpty
        ? 'Found ${cards.length} matching candidate(s):'
        : displayText;
  }

  Widget _buildCandidateCardsList(List<Map<String, dynamic>> cards, bool isDark) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: cards.map((cand) => _buildSingleCandidateCard(cand, isDark)).toList(),
    );
  }

  Widget _buildSingleCandidateCard(Map<String, dynamic> cand, bool isDark) {
    final candId = (cand['student_id'] ?? '').toString();
    final name = (cand['full_name'] ?? 'Candidate').toString();
    final cgpa = ((cand['cgpa'] ?? 0.0) as num).toDouble();
    final branch = (cand['branch'] ?? 'Computer Science & Engineering').toString();
    final matchScore = ((cand['match_score'] ?? 75) as num).toInt();
    final internshipCount = ((cand['internship_count'] ?? 0) as num).toInt();

    final rawSkills = (cand['skills'] as List?) ?? (cand['top_skills'] as List?) ?? (cand['matched_skills'] as List?) ?? [];
    final allSkills = rawSkills.map((e) => e.toString().trim()).where((s) => s.isNotEmpty).toSet().toList();

    final initials = name.trim().split(' ').map((e) => e.isNotEmpty ? e[0].toUpperCase() : '').take(2).join('');

    final candObj = Candidate(
      id: candId,
      name: name,
      roleTitle: allSkills.isNotEmpty ? allSkills.first : 'Engineering Candidate',
      avatarUrl: (cand['avatar_url'] ?? '').toString(),
      location: 'Vadodara, India',
      experience: '$internshipCount Internships',
      education: branch,
      matchScore: matchScore.toDouble(),
      skills: allSkills,
      bio: (cand['summary'] ?? 'Verified candidate from university database.').toString(),
      status: 'Profile Verified',
      cgpa: cgpa,
    );

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF101221) : Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isDark ? const Color(0xFF272C4C) : const Color(0xFFE2E8F0),
          width: 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF1E293B) : const Color(0xFFEEF2FF),
                  shape: BoxShape.circle,
                ),
                child: Center(
                  child: Text(
                    initials,
                    style: TextStyle(
                      color: isDark ? const Color(0xFFC7D2FE) : const Color(0xFF4338CA),
                      fontWeight: FontWeight.bold,
                      fontSize: 12.5,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.bold,
                        color: isDark ? Colors.white : const Color(0xFF0F172A),
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 1),
                    Text(
                      '$branch · ${cgpa.toStringAsFixed(2)} CGPA',
                      style: TextStyle(
                        fontSize: 11,
                        color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    side: BorderSide(
                      color: isDark ? const Color(0xFF373A63) : const Color(0xFFCBD5E1),
                    ),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                  ),
                  icon: const Icon(Icons.person_outline_rounded, size: 14),
                  label: const Text('View Profile', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600)),
                  onPressed: () => _openCandidateProfile(candObj),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    side: const BorderSide(color: Color(0xFF6366F1)),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                  ),
                  icon: const Icon(Icons.compare_arrows_rounded, size: 14, color: Color(0xFF6366F1)),
                  label: const Text('Compare', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: Color(0xFF6366F1))),
                  onPressed: () => _chatKey.currentState?.sendPrompt('Compare $name with the other matching candidates.'),
                ),
              ),
            ],
          ),
        ],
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
            _chatKey.currentState?.sendPrompt('Schedule an interview for ${candidate.name}');
          },
          onSendMessage: () {
            Navigator.pop(context);
          },
        ),
      );
    }
  }
}
