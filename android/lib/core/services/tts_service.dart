import 'package:flutter_tts/flutter_tts.dart';

import 'settings_service.dart';

class TtsService {
  TtsService._();
  static final TtsService instance = TtsService._();

  final FlutterTts _tts = FlutterTts();
  String lastMessage = '';

  Future<void> init() async {
    await _tts.setLanguage('en-US');
    await _tts.awaitSpeakCompletion(true);
    await applySettings();
  }

  Future<void> applySettings() async {
    final s = SettingsService.instance;
    await _tts.setSpeechRate(s.speechRate);
    await _tts.setVolume(s.volume);
    await _tts.setPitch(1.0);
  }

  /// Completes when speech finishes (or is stopped). Callers that do not
  /// want to wait should not await it.
  Future<void> speak(String text, {bool remember = true}) async {
    if (remember) lastMessage = text;
    await _tts.stop();
    await _tts.speak(text);
  }

  Future<void> repeat() async {
    if (lastMessage.isEmpty) {
      await speak('Nothing to repeat yet.', remember: false);
    } else {
      await speak(lastMessage);
    }
  }

  Future<void> stop() => _tts.stop();
}