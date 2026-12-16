import 'dart:async';

import 'package:flutter/foundation.dart';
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
  capture,
  profile,
  back,
  unknown,
}

/// What came back from one listening attempt.
class VoiceResult {
  /// Recognised words, or null if nothing was heard.
  final String? text;

  /// A short, speakable explanation when listening was not possible.
  final String? error;

  /// Raw recogniser error code (shown on screen to help debugging).
  final String? code;

  /// True if the microphone picked up any change in sound level at all.
  /// False means the mic itself is probably muted, blocked or in use.
  final bool soundHeard;

  const VoiceResult(
      {this.text, this.error, this.code, this.soundHeard = true});

  bool get heard => text != null && text!.trim().isNotEmpty;
}

class VoiceCommandService {
  VoiceCommandService._();
  static final VoiceCommandService instance = VoiceCommandService._();

  final SpeechToText _stt = SpeechToText();
  bool _ready = false;
  String? _lastErrorCode;
  String? _localeId;

  void Function(String status)? _onStatus;
  void Function(String error)? _onError;

  /// Call once at app start: asks for the microphone permission and prepares
  /// the recogniser, so the first press of the mic button answers instantly.
  Future<void> warmUp() async {
    await _ensureReady();
  }

  Future<bool> _ensureReady() async {
    if (_ready) return true;
    try {
      _ready = await _stt.initialize(
        onStatus: (s) {
          debugPrint('STT status: $s');
          _onStatus?.call(s);
        },
        onError: (e) {
          debugPrint('STT error: ${e.errorMsg}');
          _lastErrorCode = e.errorMsg;
          _onError?.call(e.errorMsg);
        },
      );
    } catch (e) {
      debugPrint('STT init failed: $e');
      _ready = false;
    }
    if (_ready && _localeId == null) await _pickLocale();
    return _ready;
  }

  /// Commands are English, so prefer an English recogniser if the phone has one.
  Future<void> _pickLocale() async {
    try {
      final locales = await _stt.locales();
      String? pick;
      for (final want in ['en_US', 'en-US', 'en_GB', 'en-GB', 'en_IN', 'en-IN']) {
        for (final l in locales) {
          if (l.localeId == want) pick = l.localeId;
        }
        if (pick != null) break;
      }
      pick ??= locales
          .map((l) => l.localeId)
          .cast<String?>()
          .firstWhere((id) => id!.toLowerCase().startsWith('en'),
          orElse: () => null);
      _localeId = pick;
      debugPrint('STT locale: $_localeId');
    } catch (e) {
      debugPrint('STT locales failed: $e');
    }
  }

  Future<String> _notReadyMessage() async {
    var hasPerm = true;
    try {
      hasPerm = await _stt.hasPermission;
    } catch (_) {}
    if (!hasPerm) {
      return 'Microphone permission is off. Please allow the microphone '
          'for AccessVision in your phone settings.';
    }
    return 'Speech recognition is not available on this phone. '
        'Please install or enable Speech Services by Google.';
  }

  static const _retryable = {
    'error_busy',
    'error_recognizer_busy',
    'error_client',
    'error_unknown',
  };

  /// Listen for one spoken command. Always completes; never throws.
  /// Retries once by itself when the recogniser was only temporarily busy.
  ///
  /// [onListening] is called each time the microphone is really open (use it
  /// to vibrate, so the user knows when to speak).
  Future<VoiceResult> listenOnce({
    Duration timeout = const Duration(seconds: 8),
    void Function()? onListening,
  }) async {
    if (!await _ensureReady()) {
      return VoiceResult(error: await _notReadyMessage());
    }
    var r = await _attempt(timeout, onListening);
    // Retry only when the recogniser was briefly busy. If the user simply said
    // nothing, answer straight away instead of making them wait twice.
    final transient = r.error != null && _retryable.contains(r.code);
    if (transient) {
      debugPrint('STT retry (${r.code})');
      await cancel();
      await Future<void>.delayed(const Duration(milliseconds: 300));
      final second = await _attempt(timeout, onListening);
      r = VoiceResult(
        text: second.text,
        error: second.error,
        code: second.code,
        soundHeard: r.soundHeard || second.soundHeard,
      );
    }
    return r;
  }

  Future<VoiceResult> _attempt(
      Duration timeout, void Function()? onListening) async {
    try {
      if (_stt.isListening) await _stt.cancel();
    } catch (_) {}
    // Let the speaker release the audio before the microphone opens.
    await Future<void>.delayed(const Duration(milliseconds: 120));

    final completer = Completer<VoiceResult>();
    var words = '';
    var started = false; // true once THIS session reported "listening"
    double minLevel = 100, maxLevel = -100;
    bool soundHeard() => (maxLevel - minLevel) > 1.5;
    Timer? guard;
    Timer? early;

    void finish(VoiceResult r) {
      if (completer.isCompleted) return;
      guard?.cancel();
      early?.cancel();
      _onStatus = null;
      _onError = null;
      completer.complete(r);
    }

    VoiceResult heardOrNothing() => words.trim().isEmpty
        ? VoiceResult(soundHeard: soundHeard())
        : VoiceResult(text: words);

    _onStatus = (status) {
      if (status == 'listening' && !started) {
        started = true;
        onListening?.call();
      }
      // Ignore "done" left over from a previous session. Some phones report
      // "done" slightly before the final result arrives, so wait a moment.
      if (started && (status == 'done' || status == 'notListening')) {
        Future.delayed(const Duration(milliseconds: 250),
                () => finish(heardOrNothing()));
      }
    };
    _onError = (code) {
      if (words.trim().isNotEmpty) {
        finish(heardOrNothing());
      } else if (code == 'error_no_match' ||
          code == 'error_speech_timeout' ||
          code == 'error_no_speech') {
        finish(VoiceResult(soundHeard: soundHeard()));
      } else if (code == 'error_permission' ||
          code == 'error_insufficient_permissions') {
        finish(VoiceResult(
            code: code,
            error: 'Microphone permission is off. Please allow the '
                'microphone in your phone settings.'));
      } else if (code == 'error_network' ||
          code == 'error_network_timeout' ||
          code == 'error_server') {
        finish(VoiceResult(
            code: code,
            error: 'Speech recognition could not reach Google. Check your '
                'internet connection and try again.'));
      } else if (code == 'error_language_not_supported' ||
          code == 'error_language_unavailable') {
        finish(VoiceResult(
            code: code,
            error: 'English speech recognition is not installed on this '
                'phone. Download it in Speech Services by Google settings.'));
      } else {
        finish(VoiceResult(
            code: code,
            error: 'Speech recognition had a problem. Please try again.'));
      }
    };

    guard = Timer(timeout + const Duration(seconds: 2), () {
      _stt.stop();
      finish(heardOrNothing());
    });

    try {
      _lastErrorCode = null;
      await _stt.listen(
        onResult: (r) {
          words = r.recognizedWords;
          if (r.finalResult) {
            finish(heardOrNothing());
          } else if (parse(words) != VoiceIntent.unknown) {
            // A known command was recognised: answer right away instead of
            // waiting for the silence timeout.
            early?.cancel();
            early = Timer(const Duration(milliseconds: 350), () {
              _stt.stop();
              finish(heardOrNothing());
            });
          }
        },
        listenFor: timeout,
        pauseFor: const Duration(seconds: 3),
        localeId: _localeId,
        onSoundLevelChange: (level) {
          if (level < minLevel) minLevel = level;
          if (level > maxLevel) maxLevel = level;
        },
        listenOptions: SpeechListenOptions(
          partialResults: true,
          cancelOnError: true,
        ),
      );
    } catch (e) {
      debugPrint('STT listen failed: $e');
      finish(const VoiceResult(
          error: 'Could not start the microphone. Please try again.'));
    }

    return completer.future;
  }

  Future<void> cancel() async {
    try {
      await _stt.cancel();
    } catch (_) {}
  }

  String? get lastErrorCode => _lastErrorCode;

  static VoiceIntent parse(String? text) {
    final t = (text ?? '').toLowerCase();
    if (t.trim().isEmpty) return VoiceIntent.unknown;
    bool has(List<String> words) => words.any(t.contains);

    if (has(['repeat', 'again', 'say that'])) return VoiceIntent.repeat;
    if (has(['capture', 'take a picture', 'take picture', 'photo', 'snap'])) {
      return VoiceIntent.capture;
    }
    if (has(['pause', 'stop', 'quiet', 'silence'])) return VoiceIntent.pause;
    if (has(['describe', 'around', 'surround', 'scene', 'what do you see',
      'what is in front'])) {
      return VoiceIntent.describe;
    }
    if (has(['history', 'past', 'previous'])) return VoiceIntent.history;
    if (has(['setting', 'option'])) return VoiceIntent.settings;
    if (has(['profile', 'account', 'my name'])) return VoiceIntent.profile;
    if (has(['read', 'text', 'sign', 'label', 'document'])) {
      return VoiceIntent.read;
    }
    if (has(['resume', 'continue', 'start', 'go on'])) return VoiceIntent.resume;
    if (has(['detect', 'scan', 'camera', 'look', 'identify'])) {
      return VoiceIntent.detect;
    }
    if (has(['back', 'home', 'exit', 'close'])) return VoiceIntent.back;
    return VoiceIntent.unknown;
  }
}
