import 'dart:async';
import 'package:flutter/material.dart';
import '../core/motion/app_motion.dart';

/// Progressive word-by-word streaming typewriter text widget with a minimal pulsing cursor.
class AiWordStreamText extends StatefulWidget {
  final String fullText;
  final TextStyle? style;
  final Duration wordDuration;
  final VoidCallback? onWordEmitted;
  final VoidCallback? onComplete;

  const AiWordStreamText({
    super.key,
    required this.fullText,
    this.style,
    this.wordDuration = AppMotion.wordTick,
    this.onWordEmitted,
    this.onComplete,
  });

  @override
  State<AiWordStreamText> createState() => _AiWordStreamTextState();
}

class _AiWordStreamTextState extends State<AiWordStreamText> {
  static final RegExp _tokenRegex = RegExp(r'(\S+\s*)');
  late List<String> _tokens;
  int _currentTokenIndex = 0;
  Timer? _timer;
  bool _isFinished = false;
  bool _started = false;

  @override
  void initState() {
    super.initState();
    _tokens = _tokenize(widget.fullText);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (_tokens.isEmpty || AppMotion.reduceMotion(context)) {
      _isFinished = true;
      _currentTokenIndex = _tokens.length;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        widget.onComplete?.call();
      });
    } else {
      _startTimer();
    }
  }

  List<String> _tokenize(String text) {
    final matches = _tokenRegex.allMatches(text);
    final result = matches.map((m) => m.group(0) ?? '').toList();
    return result.isNotEmpty ? result : [text];
  }

  void _startTimer() {
    _timer?.cancel();
    _currentTokenIndex = 0;
    _isFinished = false;

    _timer = Timer.periodic(widget.wordDuration, (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_currentTokenIndex < _tokens.length) {
        final step = (_tokens.length - _currentTokenIndex > 35) ? 2 : 1;
        setState(() {
          _currentTokenIndex = (_currentTokenIndex + step).clamp(0, _tokens.length);
        });
        widget.onWordEmitted?.call();
      } else {
        timer.cancel();
        setState(() {
          _isFinished = true;
        });
        widget.onComplete?.call();
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_isFinished) {
      return Text(widget.fullText, style: widget.style);
    }
    final visibleText = _tokens.take(_currentTokenIndex).join();
    return RichText(
      text: TextSpan(
        children: [
          TextSpan(text: visibleText, style: widget.style),
          WidgetSpan(
            alignment: PlaceholderAlignment.middle,
            child: Container(
              margin: const EdgeInsets.only(left: 2),
              width: 2,
              height: (widget.style?.fontSize ?? 14) * 1.15,
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.primary,
                borderRadius: BorderRadius.circular(1),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
