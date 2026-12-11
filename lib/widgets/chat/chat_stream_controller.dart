import 'dart:async';
import 'package:flutter/foundation.dart';
import '../../core/motion/app_motion.dart';

/// Buffers incoming AI tokens and flushes updates at ~40ms cadence via [ValueNotifier]s.
class ChatStreamController {
  final Duration flushInterval;

  final ValueNotifier<String> text = ValueNotifier<String>('');
  final ValueNotifier<bool> isStreaming = ValueNotifier<bool>(false);
  final ValueNotifier<bool> isThinking = ValueNotifier<bool>(false);
  final ValueNotifier<String?> error = ValueNotifier<String?>(null);

  final StringBuffer _pendingBuffer = StringBuffer();
  StreamSubscription<String>? _subscription;
  Timer? _flushTimer;
  Timer? _syntheticTimer;
  VoidCallback? _onCompleted;
  bool _cancelled = false;

  ChatStreamController({this.flushInterval = AppMotion.streamFlush});

  /// Streams tokens from an arbitrary [Stream<String>].
  void startStream(
    Stream<String> tokenStream, {
    VoidCallback? onFirstToken,
    VoidCallback? onCompleted,
  }) {
    _reset();
    _onCompleted = onCompleted;
    isStreaming.value = true;
    isThinking.value = true;

    _startFlushTimer();
    var emittedFirst = false;

    _subscription = tokenStream.listen(
      (chunk) {
        if (_cancelled || chunk.isEmpty) return;
        if (!emittedFirst) {
          emittedFirst = true;
          isThinking.value = false;
          onFirstToken?.call();
        }
        _pendingBuffer.write(chunk);
      },
      onError: (Object err) {
        if (_cancelled) return;
        _flushPending();
        _stopTimersAndSub();
        isThinking.value = false;
        isStreaming.value = false;
        error.value = err.toString().replaceFirst('Exception: ', '');
      },
      onDone: () {
        if (_cancelled) return;
        _flushPending();
        _stopTimersAndSub();
        isThinking.value = false;
        isStreaming.value = false;
        _onCompleted?.call();
      },
      cancelOnError: true,
    );
  }

  /// Adapts a Future response from existing non-SSE APIs into ~40ms batched chunks.
  Future<void> startFromFuture(
    Future<String> Function() request, {
    VoidCallback? onFirstToken,
    VoidCallback? onCompleted,
    bool instant = false,
  }) async {
    _reset();
    _onCompleted = onCompleted;
    isStreaming.value = true;
    isThinking.value = true;

    try {
      final fullResponse = await request();
      if (_cancelled) return;

      isThinking.value = false;
      onFirstToken?.call();

      if (instant || fullResponse.isEmpty) {
        text.value = fullResponse;
        isStreaming.value = false;
        _onCompleted?.call();
        return;
      }

      // Emit batched word-group chunks on the 40ms cadence instead of per-token setState
      final tokens = _splitIntoBatches(fullResponse);
      var idx = 0;
      _syntheticTimer = Timer.periodic(flushInterval, (timer) {
        if (_cancelled) {
          timer.cancel();
          return;
        }
        if (idx >= tokens.length) {
          timer.cancel();
          isStreaming.value = false;
          _onCompleted?.call();
          return;
        }
        text.value = '${text.value}${tokens[idx]}';
        idx++;
      });
    } catch (err) {
      if (_cancelled) return;
      isThinking.value = false;
      isStreaming.value = false;
      error.value = err.toString().replaceFirst('Exception: ', '');
    }
  }

  /// Immediately stops generation while preserving partial text already flushed.
  void stop() {
    if (!isStreaming.value && !isThinking.value) return;
    _cancelled = true;
    _flushPending();
    _stopTimersAndSub();
    isThinking.value = false;
    isStreaming.value = false;
  }

  List<String> _splitIntoBatches(String input) {
    final wordMatches = RegExp(r'\S+\s*').allMatches(input).toList();
    if (wordMatches.isEmpty) return [input];

    final step = wordMatches.length > 90 ? 4 : 2;
    final batches = <String>[];
    final current = StringBuffer();
    var count = 0;

    for (final m in wordMatches) {
      current.write(m.group(0));
      count++;
      if (count >= step) {
        batches.add(current.toString());
        current.clear();
        count = 0;
      }
    }
    if (current.isNotEmpty) {
      batches.add(current.toString());
    }
    return batches;
  }

  void _startFlushTimer() {
    _flushTimer = Timer.periodic(flushInterval, (_) => _flushPending());
  }

  void _flushPending() {
    if (_pendingBuffer.isEmpty) return;
    final chunk = _pendingBuffer.toString();
    _pendingBuffer.clear();
    text.value = '${text.value}$chunk';
  }

  void _stopTimersAndSub() {
    _flushTimer?.cancel();
    _flushTimer = null;
    _syntheticTimer?.cancel();
    _syntheticTimer = null;
    _subscription?.cancel();
    _subscription = null;
  }

  void _reset() {
    _cancelled = false;
    _pendingBuffer.clear();
    _stopTimersAndSub();
    text.value = '';
    error.value = null;
    isThinking.value = false;
    isStreaming.value = false;
  }

  void dispose() {
    _cancelled = true;
    _stopTimersAndSub();
    text.dispose();
    isStreaming.dispose();
    isThinking.dispose();
    error.dispose();
  }
}
