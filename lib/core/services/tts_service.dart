import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';

import 'settings_service.dart';

/// Text-to-speech with a few safety rules that matter for this app:
///  * it never interrupts itself with low-priority chatter
///  * it knows when it is speaking (so the mic is not started over it)
///  * it can wait until an utterance has finished (used by the text reader)
class TtsService {
  TtsService._();
  static final TtsService instance = TtsService._();

  final FlutterTts _tts = FlutterTts();

  /// True while the phone is speaking.
  final ValueNotifier<bool> speaking = ValueNotifier<bool>(false);

  bool _ready = false;
  Completer<void>? _done;
  String lastMessage = '';

  /// Set when the speech engine reports a problem (shown in Settings).
  String? error;

  bool get isSpeaking => speaking.value;

  Future<void> init() async {
    if (_ready) return;
    try {
      _tts.setStartHandler(() => speaking.value = true);
      // Only a *natural* finish wakes up a waiting reader. A late "cancelled"
      // event from a sentence we interrupted must never end the next one,
      // otherwise the text reader races through every block and says only
      // the last one.
      _tts.setCompletionHandler(() {
        speaking.value = false;
        _wake();
      });
      _tts.setCancelHandler(() => speaking.value = false);
      _tts.setErrorHandler((dynamic message) {
        error = '$message';
        debugPrint('TTS error: $message');
        speaking.value = false;
        _wake();
      });

      final engines = await _tts.getEngines;
      if (engines is List && engines.isEmpty) {
        error = 'No text-to-speech engine is installed on this phone. '
            'Install "Speech Recognition & Synthesis" from Google.';
      }

      await _tts.setLanguage('en-US');
      await applySettings();
      _ready = true;
    } catch (e) {
      error = 'Speech engine could not start: $e';
      debugPrint('TTS init failed: $e');
    }
  }

  void _wake() {
    final d = _done;
    if (d != null && !d.isCompleted) d.complete();
  }

  Future<void> applySettings() async {
    final s = SettingsService.instance;
    try {
      await _tts.setSpeechRate(s.speechRate);
      await _tts.setVolume(s.volume);
      await _tts.setPitch(1.0);
    } catch (_) {}
  }

  /// Speak [text].
  ///
  /// [interrupt] false means "stay quiet if something is already being said".
  /// [wait] true makes the returned future complete when speech has finished.
  Future<void> speak(
      String text, {
        bool interrupt = true,
        bool remember = true,
        bool wait = false,
      }) async {
    final t = text.trim();
    if (t.isEmpty) return;
    if (remember) lastMessage = t;
    if (!_ready) await init();
    if (!interrupt && speaking.value) return;

    try {
      _wake(); // anyone still waiting on the old sentence stops waiting
      if (speaking.value) await _tts.stop();
      final done = wait ? Completer<void>() : null;
      _done = done;
      await _tts.speak(t);
      if (done != null) {
        // Safety net in case the engine never reports completion.
        final limit = Duration(seconds: 6 + t.length ~/ 5);
        await done.future.timeout(limit, onTimeout: () {});
      }
    } catch (e) {
      error = '$e';
      debugPrint('TTS speak failed: $e');
      speaking.value = false;
      _wake();
    }
  }

  Future<void> repeat() async {
    if (lastMessage.isEmpty) {
      await speak('Nothing to repeat yet.', remember: false);
    } else {
      await speak(lastMessage);
    }
  }

  Future<void> stop() async {
    try {
      await _tts.stop();
    } catch (_) {}
    speaking.value = false;
    _wake();
  }
}
