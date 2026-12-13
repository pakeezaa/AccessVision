import 'dart:async';

import 'package:speech_to_text/speech_to_text.dart';

enum VoiceIntent {
  describe,
  repeat,
  read,
  pause,
  resume,
  history,
  settings,
  detect,
  back,
  unknown,
}

class VoiceCommandService {
  VoiceCommandService._();
  static final VoiceCommandService instance = VoiceCommandService._();

  final SpeechToText _stt = SpeechToText();
  bool _ready = false;

  Future<String?> listenOnce(
      {Duration timeout = const Duration(seconds: 7)}) async {
    if (!_ready) _ready = await _stt.initialize();
    if (!_ready) return null;

    final c = Completer<String?>();
    await _stt.listen(
      onResult: (r) {
        if (r.finalResult && !c.isCompleted) c.complete(r.recognizedWords);
      },
      listenFor: timeout,
      pauseFor: const Duration(seconds: 3),
    );
    Future.delayed(timeout + const Duration(seconds: 1), () {
      if (!c.isCompleted) {
        _stt.stop();
        c.complete(null);
      }
    });
    return c.future;
  }

  static VoiceIntent parse(String? text) {
    final t = (text ?? '').toLowerCase();
    if (t.isEmpty) return VoiceIntent.unknown;
    if (t.contains('repeat') || t.contains('again')) return VoiceIntent.repeat;
    if (t.contains('describe') || t.contains('around') || t.contains('scene')) {
      return VoiceIntent.describe;
    }
    if (t.contains('read') || t.contains('text') || t.contains('sign')) {
      return VoiceIntent.read;
    }
    if (t.contains('pause') || t.contains('stop')) return VoiceIntent.pause;
    if (t.contains('resume') || t.contains('continue') || t.contains('start')) {
      return VoiceIntent.resume;
    }
    if (t.contains('history')) return VoiceIntent.history;
    if (t.contains('setting')) return VoiceIntent.settings;
    if (t.contains('detect') || t.contains('scan') || t.contains('camera')) {
      return VoiceIntent.detect;
    }
    if (t.contains('back') || t.contains('home')) return VoiceIntent.back;
    return VoiceIntent.unknown;
  }
}