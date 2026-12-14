import 'dart:async';
import 'dart:convert';
import 'package:dio/dio.dart';

import '../models/models.dart';
import '../network/api_client.dart';
import '../mock_data/mock_data.dart';

class SendMessageResult {
  final ChatMessage userMessage;
  final ChatMessage? botResponse;

  const SendMessageResult({
    required this.userMessage,
    this.botResponse,
  });
}

class ChatService {
  final ApiClient _apiClient = ApiClient.instance;

  /// Fetch active conversations from backend
  Future<List<Conversation>> getConversations() async {
    try {
      final response = await _apiClient.dio.get('/chat/conversations');
      if (response.statusCode == 200 && response.data is Map) {
        final list = (response.data['conversations'] as List?) ?? [];
        final convs = list.map((item) {
          final m = Map<String, dynamic>.from(item as Map);
          return Conversation(
            id: m['id'] ?? '',
            partnerName: m['candidate_name'] ?? 'Candidate',
            partnerRole: 'Recruiter',
            avatarUrl: '',
            lastMessage: m['last_message'] ?? '',
            time: m['last_message_time'] ?? 'Just now',
            unreadCount: m['unread_count'] ?? 0,
            isOnline: true,
          );
        }).toList();

        if (convs.isNotEmpty) {
          MockData.conversations.clear();
          MockData.conversations.addAll(convs);
          return convs;
        }
      }
    } catch (_) {}
    return MockData.conversations;
  }

  /// Fetch messages for a conversation from backend
  Future<List<ChatMessage>> getMessages(String conversationId) async {
    try {
      final response = await _apiClient.dio.get('/chat/conversations/$conversationId/messages');
      if (response.statusCode == 200 && response.data is Map) {
        final list = (response.data['messages'] as List?) ?? [];
        final msgs = list.map((item) {
          final m = Map<String, dynamic>.from(item as Map);
          return ChatMessage(
            id: m['id'] ?? '',
            senderId: m['sender_id'] ?? '',
            senderName: m['sender_name'] ?? 'User',
            text: m['text'] ?? '',
            time: m['time'] ?? 'Just now',
            isMe: m['is_me'] ?? false,
          );
        }).toList();

        MockData.conversationMessages[conversationId] = msgs;
        return msgs;
      }
    } catch (_) {}
    return MockData.conversationMessages[conversationId] ?? [];
  }

  static bool _isAiBotTarget(String recipientId, String? conversationId) {
    return recipientId == 'recruiter_ai_bot' ||
        (conversationId?.contains('recruiter_ai_bot') ?? false);
  }

  static String? _extractErrorDetail(dynamic data) {
    if (data is Map && data['detail'] != null) {
      final detail = data['detail'].toString().trim();
      if (detail.isNotEmpty) return detail;
    }
    return null;
  }

  String _describeAiChatError(DioException error) {
    final statusCode = error.response?.statusCode;
    final detail = _extractErrorDetail(error.response?.data);
    if (statusCode == 401) {
      return detail ?? 'Session expired. Please sign out and log back in.';
    }
    if (detail != null) return detail;
    if (error.type == DioExceptionType.receiveTimeout) {
      return 'The assistant took too long to respond. Please try again.';
    }
    if (error.type == DioExceptionType.connectionTimeout ||
        error.type == DioExceptionType.connectionError ||
        error.type == DioExceptionType.sendTimeout ||
        error.type == DioExceptionType.unknown) {
      final baseUrl = _apiClient.dio.options.baseUrl;
      return 'Cannot reach server at $baseUrl. '
          'Connect USB (adb reverse tcp:8000 tcp:8000) or run with '
          '--dart-define=API_URL=http://<PC_IP>:8000.';
    }
    return 'Assistant request failed (${statusCode ?? error.type.name}).';
  }

  /// Send chat message via backend API
  Future<SendMessageResult?> sendMessage({
    required String recipientId,
    required String text,
    String? conversationId,
    String? recipientName,
  }) async {
    final isAiBot = _isAiBotTarget(recipientId, conversationId);
    try {
      final payload = <String, dynamic>{
        'recipient_id': recipientId,
        'text': text,
      };
      if (conversationId != null) payload['conversation_id'] = conversationId;
      if (recipientName != null) payload['recipient_name'] = recipientName;

      final response = await _apiClient.dio.post(
        '/chat/messages',
        data: payload,
        options: isAiBot
            ? Options(receiveTimeout: const Duration(seconds: 60))
            : null,
      );
      if (response.statusCode == 201 && response.data is Map) {
        final m = Map<String, dynamic>.from(response.data as Map);
        final newMsg = ChatMessage(
          id: m['id'] ?? 'msg-${DateTime.now().millisecondsSinceEpoch}',
          senderId: m['sender_id'] ?? 'me',
          senderName: m['sender_name'] ?? 'Me',
          text: m['text'] ?? text,
          time: 'Just now',
          isMe: true,
        );

        ChatMessage? botMsg;
        if (m['bot_response'] is Map) {
          final b = Map<String, dynamic>.from(m['bot_response'] as Map);
          botMsg = ChatMessage(
            id: b['id'] ?? 'msg-${DateTime.now().millisecondsSinceEpoch}',
            senderId: b['sender_id'] ?? 'bot',
            senderName: b['sender_name'] ?? 'Assistant',
            text: b['text'] ?? '',
            time: 'Just now',
            isMe: false,
          );
        }

        final targetConvId = conversationId ?? m['conversation_id'];
        if (targetConvId != null) {
          final list = MockData.conversationMessages.putIfAbsent(targetConvId, () => []);
          if (list.isEmpty || list.last.text != text || !list.last.isMe) {
            list.add(newMsg);
          }
          if (botMsg != null) {
            list.add(botMsg);
          }
        }

        return SendMessageResult(userMessage: newMsg, botResponse: botMsg);
      }
      if (isAiBot) {
        final detail = _extractErrorDetail(response.data);
        throw Exception(
          detail ?? 'Unexpected response from assistant (${response.statusCode}).',
        );
      }
    } on DioException catch (e) {
      if (isAiBot) {
        throw Exception(_describeAiChatError(e));
      }
    } catch (e) {
      if (isAiBot) rethrow;
    }

    final fallbackMsg = ChatMessage(
      id: 'msg-${DateTime.now().millisecondsSinceEpoch}',
      senderId: 'me',
      senderName: 'Me',
      text: text,
      time: 'Just now',
      isMe: true,
    );
    if (conversationId != null) {
      final list = MockData.conversationMessages.putIfAbsent(conversationId, () => []);
      if (list.isEmpty || list.last.text != text || !list.last.isMe) {
        list.add(fallbackMsg);
      }
    }
    return SendMessageResult(userMessage: fallbackMsg);
  }

  /// Streams AI tokens over Server-Sent Events (POST /chat/messages/stream).
  Stream<String> streamMessage({
    required String recipientId,
    required String text,
    String? conversationId,
    String? recipientName,
    void Function(ChatMessage botMessage)? onDone,
  }) async* {
    try {
      final payload = <String, dynamic>{
        'recipient_id': recipientId,
        'text': text,
      };
      if (conversationId != null) payload['conversation_id'] = conversationId;
      if (recipientName != null) payload['recipient_name'] = recipientName;

      final response = await _apiClient.dio.post<ResponseBody>(
        '/chat/messages/stream',
        data: payload,
        options: Options(
          responseType: ResponseType.stream,
          receiveTimeout: const Duration(seconds: 60),
          headers: const {'Accept': 'text/event-stream'},
        ),
      );

      final stream = response.data?.stream;
      if (stream == null) {
        throw Exception('Empty response stream from assistant.');
      }

      final lines = stream
          .cast<List<int>>()
          .transform(utf8.decoder)
          .transform(const LineSplitter());

      await for (final line in lines) {
        if (!line.startsWith('data:')) continue;
        final rawJson = line.substring(5).trim();
        if (rawJson.isEmpty) continue;
        final decoded = jsonDecode(rawJson);
        if (decoded is! Map<String, dynamic>) continue;

        final chunk = decoded['chunk']?.toString();
        if (chunk != null && chunk.isNotEmpty) {
          yield chunk;
        }

        if (decoded['done'] == true) {
          final botMsg = ChatMessage(
            id: decoded['id']?.toString() ??
                'msg-${DateTime.now().millisecondsSinceEpoch}',
            senderId: decoded['sender_id']?.toString() ?? 'recruiter_ai_bot',
            senderName: decoded['sender_name']?.toString() ?? 'Talent Scout',
            text: decoded['text']?.toString() ?? '',
            time: 'Just now',
            isMe: false,
          );
          final targetConvId =
              conversationId ?? decoded['conversation_id']?.toString();
          if (targetConvId != null && botMsg.text.isNotEmpty) {
            MockData.conversationMessages
                .putIfAbsent(targetConvId, () => [])
                .add(botMsg);
          }
          onDone?.call(botMsg);
        }
      }
    } on DioException catch (e) {
      throw Exception(_describeAiChatError(e));
    }
  }

  /// Delete/clear all messages in a conversation
  Future<bool> clearConversation(String conversationId) async {
    try {
      final response = await _apiClient.dio.delete('/chat/conversations/$conversationId');
      MockData.conversationMessages.removeWhere(
        (k, _) => k == conversationId || k.contains(conversationId) || conversationId.contains(k),
      );
      return response.statusCode == 200;
    } catch (_) {
      MockData.conversationMessages.removeWhere(
        (k, _) => k == conversationId || k.contains(conversationId) || conversationId.contains(k),
      );
      return false;
    }
  }

  /// Get AI Chat sessions/history
  Future<List<Map<String, dynamic>>> getAiSessions() async {
    try {
      final response = await _apiClient.dio.get('/chat/ai/sessions');
      if (response.statusCode == 200 && response.data is Map) {
        final list = response.data['sessions'] as List?;
        if (list != null) {
          return list.map((e) => Map<String, dynamic>.from(e as Map)).toList();
        }
      }
    } catch (_) {}
    return [];
  }

  /// Fetch database-grounded recruiter assistant prompt suggestions.
  Future<List<String>> getRecruiterAiSuggestions() async {
    try {
      final response = await _apiClient.dio.get('/chat/ai/suggestions');
      if (response.statusCode == 200 && response.data is Map) {
        final raw = response.data['suggestions'] as List?;
        if (raw != null) {
          final parsed = raw
              .map((e) => e.toString().trim())
              .where((s) => s.isNotEmpty)
              .take(4)
              .toList();
          if (parsed.isNotEmpty) return parsed;
        }
      }
    } catch (_) {}
    return const [
      'Who are you?',
      'What can you do?',
      'Show placement statistics',
    ];
  }

  /// Submit thumbs-up / thumbs-down feedback for an AI assistant message.
  Future<bool> submitFeedback({
    required String messageId,
    required String conversationId,
    required String rating,
  }) async {
    try {
      final response = await _apiClient.dio.post(
        '/chat/feedback',
        data: {
          'message_id': messageId,
          'conversation_id': conversationId,
          'rating': rating,
        },
      );
      return response.statusCode == 200;
    } catch (_) {
      return false;
    }
  }
}