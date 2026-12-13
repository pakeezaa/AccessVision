import 'dart:async';

import 'package:flutter/foundation.dart';

import 'voice_command_service.dart';

/// Lets the bottom-navigation shell pass spoken commands to the screen that
/// is currently open (Detect, Read Text), and keeps the shared mic state.
class CommandBus {
  CommandBus._();
  static final CommandBus instance = CommandBus._();

  final StreamController<VoiceIntent> _controller =
  StreamController<VoiceIntent>.broadcast();

  /// A command for a screen that is about to open (it reads it in initState).
  VoiceIntent? pending;

  /// True while the microphone is listening. Detect pauses itself meanwhile.
  final ValueNotifier<bool> listening = ValueNotifier<bool>(false);

  /// Short text shown under the app bar ("Listening...", "Heard: ...").
  final ValueNotifier<String?> status = ValueNotifier<String?>(null);

  Stream<VoiceIntent> get stream => _controller.stream;

  void emit(VoiceIntent intent) => _controller.add(intent);

  VoiceIntent? takePending() {
    final p = pending;
    pending = null;
    return p;
  }
}
