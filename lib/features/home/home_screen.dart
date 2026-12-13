import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/services/cloud_service.dart';
import '../../core/services/history_service.dart';
import '../../core/services/settings_service.dart';
import '../../core/services/tts_service.dart';
import '../../core/services/voice_command_service.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/eye_logo.dart';
import '../../core/widgets/feature_tile.dart';
import '../auth/auth_service.dart';
import '../detect/detect_screen.dart';
import '../history/history_screen.dart';
import '../ocr/ocr_screen.dart';
import '../settings/settings_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  static bool _welcomed = false;
  bool _listening = false;
  String _status = 'Tap the microphone and say a command.';

  @override
  void initState() {
    super.initState();
    CloudService.instance.saveUserProfile();
    HistoryService.instance.syncFromCloud();
    if (!_welcomed) {
      _welcomed = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        TtsService.instance.speak(
            'Welcome to AccessVision AI. Choose Detect, Read Text, '
                'or tap the microphone for voice commands.');
      });
    }
  }

  void _open(Widget page) =>
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));

  Future<void> _voice() async {
    if (_listening) return;
    if (!SettingsService.instance.voiceCommands) {
      TtsService.instance.speak('Voice commands are turned off in settings.');
      return;
    }
    await TtsService.instance.stop();
    HapticFeedback.mediumImpact();
    setState(() {
      _listening = true;
      _status = 'Listening...';
    });
    final result = await VoiceCommandService.instance.listenOnce();
    if (!mounted) return;
    setState(() => _listening = false);

    if (result.error != null) {
      setState(() => _status = result.error!);
      TtsService.instance.speak(result.error!);
      return;
    }
    if (!result.heard) {
      const m = 'I did not hear anything. Tap the microphone and try again.';
      setState(() => _status = m);
      TtsService.instance.speak(m);
      return;
    }

    setState(() => _status = 'Heard: "${result.text}"');
    switch (VoiceCommandService.parse(result.text)) {
      case VoiceIntent.detect:
      case VoiceIntent.resume:
        _open(const DetectScreen());
      case VoiceIntent.describe:
        _open(const DetectScreen(describeOnStart: true));
      case VoiceIntent.read:
        _open(const OcrScreen());
      case VoiceIntent.history:
        _open(const HistoryScreen());
      case VoiceIntent.settings:
        _open(const SettingsScreen());
      case VoiceIntent.repeat:
        TtsService.instance.repeat();
      default:
        TtsService.instance.speak(
            'I heard ${result.text}. Try: detect, describe, read text, '
                'history, or settings.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final name =
        AuthService.instance.currentUser?.displayName?.split(' ').first;

    return Scaffold(
      appBar: AppBar(
        title: const Text('AccessVision AI'),
        actions: [
          IconButton(
            tooltip: 'Settings',
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => _open(const SettingsScreen()),
          ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: ListView(
              padding: const EdgeInsets.all(20),
              children: [
                // Greeting
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: AppColors.teal,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(
                    children: [
                      const ExcludeSemantics(
                          child: EyeLogo(width: 84, scan: 0.5)),
                      const SizedBox(width: 18),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Semantics(
                              header: true,
                              child: Text(
                                name == null || name.isEmpty
                                    ? 'Hello!'
                                    : 'Hello, $name',
                                style: const TextStyle(
                                    fontSize: 26,
                                    fontWeight: FontWeight.w700,
                                    color: Colors.white),
                              ),
                            ),
                            const SizedBox(height: 4),
                            const Text('Ready to describe your surroundings.',
                                style: TextStyle(
                                    fontSize: 16, color: Colors.white70)),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),

                // Primary action
                Semantics(
                  button: true,
                  label: 'Start detecting surroundings',
                  child: ExcludeSemantics(
                    child: FilledButton.icon(
                      onPressed: () => _open(const DetectScreen()),
                      icon: const Icon(Icons.visibility_rounded, size: 30),
                      label: const Text('Start Detecting'),
                      style: FilledButton.styleFrom(
                        minimumSize: const Size.fromHeight(68),
                        backgroundColor: AppColors.accent,
                        foregroundColor: Colors.black,
                        textStyle: const TextStyle(
                            fontSize: 20, fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 20),

                FeatureTile(
                  icon: Icons.record_voice_over_rounded,
                  title: 'Describe',
                  subtitle: 'One-tap summary of what is around you',
                  onTap: () => _open(const DetectScreen(describeOnStart: true)),
                ),
                const SizedBox(height: 12),
                FeatureTile(
                  icon: Icons.text_snippet_rounded,
                  title: 'Read Text',
                  subtitle: 'Signs, labels and papers read aloud',
                  onTap: () => _open(const OcrScreen()),
                ),
                const SizedBox(height: 12),
                FeatureTile(
                  icon: Icons.history_rounded,
                  title: 'History',
                  subtitle: 'Past scans and alerts',
                  onTap: () => _open(const HistoryScreen()),
                ),
                const SizedBox(height: 12),
                FeatureTile(
                  icon: Icons.tune_rounded,
                  title: 'Settings',
                  subtitle: 'Voice, sensitivity, haptics',
                  onTap: () => _open(const SettingsScreen()),
                ),
                const SizedBox(height: 20),

                // Voice command card
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Semantics(
                          liveRegion: true,
                          child: Text(_status,
                              style: const TextStyle(
                                  fontSize: 16,
                                  height: 1.3,
                                  color: AppColors.textMuted)),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Semantics(
                        button: true,
                        label: _listening
                            ? 'Listening'
                            : 'Voice command. Double tap, then speak.',
                        child: ExcludeSemantics(
                          child: Material(
                            color:
                            _listening ? AppColors.accent : AppColors.teal,
                            shape: const CircleBorder(),
                            child: InkWell(
                              customBorder: const CircleBorder(),
                              onTap: _listening ? null : _voice,
                              child: SizedBox(
                                width: 64,
                                height: 64,
                                child: Icon(
                                  _listening
                                      ? Icons.hearing_rounded
                                      : Icons.mic_rounded,
                                  size: 32,
                                  color:
                                  _listening ? Colors.black : Colors.white,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),

                // Safety note
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppColors.accent.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(Icons.info_outline_rounded,
                          color: AppColors.textPrimary),
                      SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'An assistive tool only. It does not replace a white '
                              'cane, guide dog or human help. Distances are '
                              'approximate.',
                          style: TextStyle(
                              fontSize: 14,
                              height: 1.3,
                              color: AppColors.textPrimary),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
