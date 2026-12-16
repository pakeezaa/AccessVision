import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/services/cloud_service.dart';
import '../../core/services/command_bus.dart';
import '../../core/services/history_service.dart';
import '../../core/services/settings_service.dart';
import '../../core/services/tts_service.dart';
import '../../core/services/voice_command_service.dart';
import '../../core/theme/app_theme.dart';
import '../detect/detect_screen.dart';
import '../history/history_screen.dart';
import '../ocr/ocr_screen.dart';
import '../profile/profile_screen.dart';
import '../settings/settings_screen.dart';

/// Bottom-navigation container. Only the selected tab is built, so the camera
/// is only ever open on Detect or Read Text, never both.
class MainShell extends StatefulWidget {
  const MainShell({super.key});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  static bool _welcomed = false;

  static const _titles = ['Detect', 'Read Text', 'History', 'Settings', 'Profile'];
  static const _announce = [
    'Detect.',
    'Read text. Say capture, or press the capture button.',
    'History.',
    'Settings.',
    'Profile.',
  ];

  final _bus = CommandBus.instance;
  final _tts = TtsService.instance;
  int _index = 0;
  Timer? _statusTimer;

  @override
  void initState() {
    super.initState();
    // Prepare the recogniser a few seconds later, so its permission dialog
    // does not clash with the camera's on first start.
    Future<void>.delayed(const Duration(seconds: 6),
            () => VoiceCommandService.instance.warmUp());
    CloudService.instance.saveUserProfile();
    HistoryService.instance.syncFromCloud();
    if (!_welcomed) {
      _welcomed = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _tts.speak(
            'Welcome to AccessVision AI. Press the microphone at the top and '
                'say detect, read text, history, settings, or profile.',
            remember: false);
      });
    }
  }

  @override
  void dispose() {
    _statusTimer?.cancel();
    _bus.status.value = null;
    super.dispose();
  }

  Widget _page(int i) {
    switch (i) {
      case 0:
        return const DetectScreen();
      case 1:
        return const OcrScreen();
      case 2:
        return const HistoryScreen();
      case 3:
        return const SettingsScreen();
      default:
        return const ProfileScreen();
    }
  }

  void _setStatus(String? text, {bool autoClear = true}) {
    _statusTimer?.cancel();
    _bus.status.value = text;
    if (text != null && autoClear) {
      _statusTimer = Timer(const Duration(seconds: 7), () {
        _bus.status.value = null;
      });
    }
  }

  void _goto(int i, {VoiceIntent? then, bool speak = true}) {
    if (i == _index) {
      if (then != null) _bus.emit(then);
      return;
    }
    _bus.pending = then;
    setState(() => _index = i);
    if (speak) _tts.speak(_announce[i], remember: false);
  }

  // ---- voice ----
  Future<void> _voice() async {
    if (_bus.listening.value) return;
    if (!SettingsService.instance.voiceCommands) {
      _tts.speak('Voice commands are turned off in settings.');
      return;
    }
    // Flag first, so Detect stops talking; then silence the speaker. The mic
    // must not open while the phone is talking or it would hear itself.
    _bus.listening.value = true;
    _setStatus('Listening...', autoClear: false);
    await _tts.stop();
    HapticFeedback.mediumImpact();

    final result = await VoiceCommandService.instance.listenOnce(
      onListening: () {
        // A buzz means "the microphone is open, speak now".
        HapticFeedback.vibrate();
        if (mounted) _setStatus('Speak now...', autoClear: false);
      },
    );
    if (!mounted) return;
    _bus.listening.value = false;

    if (result.error != null) {
      final code = result.code == null ? '' : ' (${result.code})';
      _setStatus('${result.error}$code');
      _tts.speak(result.error!);
      return;
    }
    if (!result.heard) {
      final m = result.soundHeard
          ? 'I heard you but could not understand. Speak clearly, for example '
          '"detect" or "read text", and try again.'
          : 'The microphone is not picking up any sound. Check that it is '
          'not muted or used by another app, hold the phone closer, and '
          'try again.';
      _setStatus(m);
      _tts.speak(m);
      return;
    }
    _setStatus('Heard: "${result.text}"');
    _dispatch(VoiceCommandService.parse(result.text), result.text!);
  }

  void _dispatch(VoiceIntent intent, String heard) {
    switch (intent) {
      case VoiceIntent.detect:
        _goto(0);
      case VoiceIntent.describe:
        _goto(0, then: VoiceIntent.describe, speak: false);
      case VoiceIntent.read:
        if (_index == 1) {
          _bus.emit(VoiceIntent.read);
        } else {
          _goto(1);
        }
      case VoiceIntent.capture:
        _goto(1, then: VoiceIntent.capture, speak: false);
      case VoiceIntent.history:
        _goto(2);
      case VoiceIntent.settings:
        _goto(3);
      case VoiceIntent.profile:
        _goto(4);
      case VoiceIntent.pause:
        if (_index <= 1) {
          _bus.emit(VoiceIntent.pause);
        } else {
          _tts.stop();
        }
      case VoiceIntent.resume:
        if (_index <= 1) {
          _bus.emit(VoiceIntent.resume);
        } else {
          _goto(0);
        }
      case VoiceIntent.repeat:
        if (_index <= 1) {
          _bus.emit(VoiceIntent.repeat);
        } else {
          _tts.repeat();
        }
      default:
        const hint = 'Try: detect, describe, read text, capture, history, '
            'settings, or profile.';
        _setStatus('Heard "$heard". $hint');
        _tts.speak('I heard $heard. $hint');
    }
  }

  // ---- UI ----
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_titles[_index]),
        actions: [
          ValueListenableBuilder<bool>(
            valueListenable: _bus.listening,
            builder: (context, listening, _) => Padding(
              padding: const EdgeInsets.only(right: 10),
              child: Semantics(
                button: true,
                label: listening
                    ? 'Listening'
                    : 'Voice command. Double tap, then speak.',
                child: ExcludeSemantics(
                  child: Material(
                    color: listening ? Colors.white : AppColors.accent,
                    shape: const CircleBorder(),
                    child: InkWell(
                      customBorder: const CircleBorder(),
                      onTap: listening ? null : _voice,
                      child: SizedBox(
                        width: 48,
                        height: 48,
                        child: Icon(
                          listening ? Icons.hearing_rounded : Icons.mic_rounded,
                          size: 28,
                          color: Colors.black,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          ValueListenableBuilder<String?>(
            valueListenable: _bus.status,
            builder: (context, text, _) {
              if (text == null) return const SizedBox.shrink();
              return Semantics(
                liveRegion: true,
                child: Container(
                  width: double.infinity,
                  color: AppColors.tealDark,
                  padding:
                  const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  child: Text(text,
                      style: const TextStyle(
                          fontSize: 15, color: Colors.white)),
                ),
              );
            },
          ),
          Expanded(
            child: KeyedSubtree(key: ValueKey(_index), child: _page(_index)),
          ),
        ],
      ),
      bottomNavigationBar: NavigationBarTheme(
        data: NavigationBarThemeData(
          backgroundColor: AppColors.surface,
          indicatorColor: AppColors.tealSoft,
          height: 68,
          labelTextStyle: WidgetStateProperty.resolveWith((states) =>
              TextStyle(
                fontSize: 13,
                fontWeight: states.contains(WidgetState.selected)
                    ? FontWeight.w700
                    : FontWeight.w500,
                color: states.contains(WidgetState.selected)
                    ? AppColors.teal
                    : AppColors.textMuted,
              )),
          iconTheme: WidgetStateProperty.resolveWith((states) => IconThemeData(
            size: 26,
            color: states.contains(WidgetState.selected)
                ? AppColors.teal
                : AppColors.textMuted,
          )),
        ),
        child: NavigationBar(
          selectedIndex: _index,
          onDestinationSelected: (i) => _goto(i, speak: false),
          destinations: const [
            NavigationDestination(
              icon: Icon(Icons.visibility_outlined),
              selectedIcon: Icon(Icons.visibility_rounded),
              label: 'Detect',
            ),
            NavigationDestination(
              icon: Icon(Icons.text_snippet_outlined),
              selectedIcon: Icon(Icons.text_snippet_rounded),
              label: 'Read',
            ),
            NavigationDestination(
              icon: Icon(Icons.history_rounded),
              selectedIcon: Icon(Icons.history_rounded),
              label: 'History',
            ),
            NavigationDestination(
              icon: Icon(Icons.tune_outlined),
              selectedIcon: Icon(Icons.tune_rounded),
              label: 'Settings',
            ),
            NavigationDestination(
              icon: Icon(Icons.person_outline_rounded),
              selectedIcon: Icon(Icons.person_rounded),
              label: 'Profile',
            ),
          ],
        ),
      ),
    );
  }
}
