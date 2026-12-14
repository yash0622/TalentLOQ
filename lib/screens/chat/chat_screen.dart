import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import '../../core/motion/app_motion.dart';
import '../../core/theme/chat_theme.dart';
import '../../models/models.dart';
import '../../widgets/chat/assistant_message.dart';
import '../../widgets/chat/chat_skeleton_list.dart';
import '../../widgets/chat/chat_stream_controller.dart';
import '../../widgets/chat/composer.dart';
import '../../widgets/chat/message_list.dart';
import '../../widgets/chat/suggestion_chips.dart';
import '../../widgets/chat/user_message_bubble.dart';

/// Reusable Claude-style conversational AI surface coordinating MessageList,
/// buffered streaming, ThinkingIndicator handoff, Composer, and SuggestionChips.
class ChatScreen extends StatefulWidget {
  final List<ChatMessage> messages;
  final bool isLoadingHistory;
  final String emptyTitle;
  final String emptySubtitle;
  final List<String> suggestions;
  final String hintText;
  final Future<ChatMessage?> Function(String prompt) onSendMessage;
  final Stream<String> Function(
    String prompt,
    void Function(ChatMessage resolved) onResolved,
  )? onStreamMessage;
  final ValueChanged<ChatMessage>? onUserMessageAdded;
  final ValueChanged<ChatMessage>? onAssistantMessageCommitted;
  final void Function(ChatMessage message, MessageFeedback feedback)?
      onMessageFeedback;
  final String Function(String raw)? textPreprocessor;
  final Widget? Function(BuildContext context, ChatMessage message)?
      extraContentBuilder;
  final VoidCallback? onAttach;
  final VoidCallback? onTools;

  const ChatScreen({
    super.key,
    required this.messages,
    required this.onSendMessage,
    this.onStreamMessage,
    this.isLoadingHistory = false,
    this.emptyTitle = 'How can I help today?',
    this.emptySubtitle =
        'Ask a question or pick one of the suggestions below to get started.',
    this.suggestions = const [],
    this.hintText = 'Reply to assistant...',
    this.onUserMessageAdded,
    this.onAssistantMessageCommitted,
    this.onMessageFeedback,
    this.textPreprocessor,
    this.extraContentBuilder,
    this.onAttach,
    this.onTools,
  });

  @override
  State<ChatScreen> createState() => ChatScreenState();
}

class ChatScreenState extends State<ChatScreen> {
  final TextEditingController _inputController = TextEditingController();
  final FocusNode _inputFocusNode = FocusNode();
  final GlobalKey<MessageListState<ChatMessage>> _listKey =
      GlobalKey<MessageListState<ChatMessage>>();
  late final ChatStreamController _streamController;

  final Set<String> _pendingEntryIds = <String>{};
  String? _inFlightPrompt;
  ChatMessage? _resolvedBotMessage;
  bool _hasActiveFooter = false;

  @override
  void initState() {
    super.initState();
    _streamController = ChatStreamController();
  }

  @override
  void dispose() {
    _streamController.dispose();
    _inputController.dispose();
    _inputFocusNode.dispose();
    super.dispose();
  }

  void _announce(String message) {
    try {
      SemanticsService.sendAnnouncement(
        View.of(context),
        message,
        Directionality.of(context),
      );
    } catch (_) {}
  }

  /// Triggers sending [prompt] from external domain actions (e.g. dossier cards).
  void sendPrompt(String prompt) => _submitPrompt(prompt);

  Future<void> _submitPrompt(String rawPrompt, {bool appendUserBubble = true}) async {
    final prompt = rawPrompt.trim();
    if (prompt.isEmpty || _streamController.isStreaming.value) return;

    if (appendUserBubble) {
      final userMsg = ChatMessage(
        id: 'user-${DateTime.now().microsecondsSinceEpoch}',
        senderId: 'me',
        senderName: 'You',
        text: prompt,
        time: 'Just now',
        isMe: true,
      );
      _pendingEntryIds.add(userMsg.id);
      widget.onUserMessageAdded?.call(userMsg);
    }

    setState(() {
      _inFlightPrompt = prompt;
      _resolvedBotMessage = null;
      _hasActiveFooter = true;
    });

    _listKey.currentState?.scrollToBottom(animated: true);
    _announce('Assistant is responding');

    final reduceMotion = AppMotion.reduceMotion(context);
    if (widget.onStreamMessage != null) {
      final tokenStream = widget.onStreamMessage!(
        prompt,
        (resolved) => _resolvedBotMessage = resolved,
      );
      _streamController.startStream(
        tokenStream,
        onFirstToken: () {
          _listKey.currentState?.scrollToBottom(animated: false);
        },
        onCompleted: _finalizeStream,
      );
      return;
    }

    await _streamController.startFromFuture(
      () async {
        final bot = await widget.onSendMessage(prompt);
        _resolvedBotMessage = bot;
        if (bot == null) {
          throw Exception('Unable to reach the assistant right now.');
        }
        return widget.textPreprocessor != null
            ? widget.textPreprocessor!(bot.text)
            : bot.text;
      },
      instant: reduceMotion,
      onFirstToken: () {
        _listKey.currentState?.scrollToBottom(animated: false);
      },
      onCompleted: _finalizeStream,
    );
  }

  void _finalizeStream() {
    if (!mounted) return;
    final streamed = _streamController.text.value.trim();
    final err = _streamController.error.value;
    if (err != null) return;

    final committed = _resolvedBotMessage ??
        ChatMessage(
          id: 'bot-${DateTime.now().microsecondsSinceEpoch}',
          senderId: 'assistant',
          senderName: 'Assistant',
          text: streamed,
          time: 'Just now',
          isMe: false,
        );

    if (committed.text.trim().isNotEmpty) {
      widget.onAssistantMessageCommitted?.call(committed);
    }

    setState(() {
      _hasActiveFooter = false;
      _resolvedBotMessage = null;
    });
    _announce('Response complete');
  }

  void _stopStreaming() {
    if (!_streamController.isStreaming.value) return;
    _streamController.stop();
    final partial = _streamController.text.value.trim();
    if (partial.isNotEmpty) {
      final partialMsg = ChatMessage(
        id: 'bot-${DateTime.now().microsecondsSinceEpoch}',
        senderId: 'assistant',
        senderName: 'Assistant',
        text: partial,
        time: 'Just now',
        isMe: false,
      );
      widget.onAssistantMessageCommitted?.call(partialMsg);
    }
    setState(() {
      _hasActiveFooter = false;
      _resolvedBotMessage = null;
    });
    _announce('Response stopped');
  }

  String? _findPrecedingUserPrompt(int assistantIndex) {
    for (var i = assistantIndex - 1; i >= 0; i--) {
      if (widget.messages[i].isMe) {
        return widget.messages[i].text;
      }
    }
    return null;
  }

  Widget _buildActiveFooter() {
    return ListenableBuilder(
      listenable: Listenable.merge([
        _streamController.isThinking,
        _streamController.isStreaming,
        _streamController.text,
        _streamController.error,
      ]),
      builder: (context, _) {
        final thinking = _streamController.isThinking.value;
        final streaming = _streamController.isStreaming.value;
        final text = _streamController.text.value;
        final error = _streamController.error.value;

        return AssistantMessage(
          text: text,
          isThinking: thinking,
          isStreaming: streaming,
          errorText: error,
          onRetry: _inFlightPrompt != null
              ? () => _submitPrompt(_inFlightPrompt!, appendUserBubble: false)
              : null,
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final chatTheme = ChatTheme.of(context);

    final Widget mainBody;
    if (widget.isLoadingHistory) {
      mainBody = const KeyedSubtree(
        key: ValueKey('history-loading'),
        child: ChatHistorySkeleton(),
      );
    } else if (widget.messages.isEmpty && !_hasActiveFooter) {
      mainBody = KeyedSubtree(
        key: const ValueKey('empty-suggestions'),
        child: SuggestionChips(
          title: widget.emptyTitle,
          subtitle: widget.emptySubtitle,
          suggestions: widget.suggestions,
          onSelect: (prompt) => _submitPrompt(prompt),
        ),
      );
    } else {
      mainBody = KeyedSubtree(
        key: const ValueKey('message-list'),
        child: MessageList<ChatMessage>(
          key: _listKey,
          items: widget.messages,
          itemId: (m) => m.id,
          streamingTextListenable: _streamController.text,
          activeFooter: _hasActiveFooter ? _buildActiveFooter() : null,
          itemBuilder: (ctx, msg, index) {
            if (msg.isMe) {
              final animateEntry = _pendingEntryIds.contains(msg.id);
              return UserMessageBubble(
                messageId: msg.id,
                text: msg.text,
                animateEntry: animateEntry,
                onEntryAnimated: () => _pendingEntryIds.remove(msg.id),
                onEdit: (value) {
                  _inputController.text = value;
                  _inputController.selection = TextSelection.collapsed(
                    offset: value.length,
                  );
                  _inputFocusNode.requestFocus();
                },
                onRetry: (value) {
                  final lastMatches = widget.messages.isNotEmpty &&
                      widget.messages.last.isMe &&
                      widget.messages.last.text == value;
                  _submitPrompt(value, appendUserBubble: !lastMatches);
                },
              );
            }

            final display = widget.textPreprocessor != null
                ? widget.textPreprocessor!(msg.text)
                : msg.text;
            final extra = widget.extraContentBuilder?.call(ctx, msg);
            final retryPrompt = _findPrecedingUserPrompt(index);

            return AssistantMessage(
              text: display,
              isThinking: false,
              isStreaming: false,
              extraContent: extra,
              onRegenerate: retryPrompt != null
                  ? () => _submitPrompt(retryPrompt, appendUserBubble: false)
                  : null,
              onFeedbackChanged: widget.onMessageFeedback != null
                  ? (fb) => widget.onMessageFeedback!(msg, fb)
                  : null,
            );
          },
        ),
      );
    }

    return ColoredBox(
      color: chatTheme.background,
      child: Column(
        children: [
          Expanded(
            child: AppAnimatedSwitcher(
              duration: AppMotion.normal,
              child: mainBody,
            ),
          ),
          ValueListenableBuilder<bool>(
            valueListenable: _streamController.isStreaming,
            builder: (context, isGenerating, _) {
              return Composer(
                controller: _inputController,
                focusNode: _inputFocusNode,
                hintText: widget.hintText,
                isGenerating: isGenerating,
                onSend: () => _submitPrompt(_inputController.text),
                onStop: _stopStreaming,
                onAttach: widget.onAttach,
                onTools: widget.onTools,
              );
            },
          ),
        ],
      ),
    );
  }
}
