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
    if (!SettingsService.instance.voiceCommands) {
      TtsService.instance.speak('Voice commands are turned off in settings.');
      return;
    }
    await TtsService.instance.stop();
    HapticFeedback.mediumImpact();
    setState(() => _listening = true);
    final heard = await VoiceCommandService.instance.listenOnce();
    if (!mounted) return;
    setState(() => _listening = false);

    switch (VoiceCommandService.parse(heard)) {
      case VoiceIntent.detect:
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
            'Sorry, I did not catch that. Try: detect, describe, read text, '
                'history, or settings.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final name = AuthService.instance.currentUser?.displayName?.split(' ').first;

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
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Greeting banner
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: AppColors.teal,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Row(
                      children: [
                        const ExcludeSemantics(
                            child: EyeLogo(width: 90, scan: 0.5)),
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
                        icon: const Icon(Icons.visibility, size: 30),
                        label: const Text('Start Detecting'),
                        style: FilledButton.styleFrom(
                            minimumSize: const Size.fromHeight(72)),
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),

                  // Feature grid
                  GridView.count(
                    crossAxisCount: 2,
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    mainAxisSpacing: 14,
                    crossAxisSpacing: 14,
                    childAspectRatio: 0.95,
                    children: [
                      FeatureTile(
                        icon: Icons.record_voice_over_outlined,
                        title: 'Describe',
                        subtitle: 'One-tap scene summary',
                        onTap: () =>
                            _open(const DetectScreen(describeOnStart: true)),
                      ),
                      FeatureTile(
                        icon: Icons.text_snippet_outlined,
                        title: 'Read Text',
                        subtitle: 'Signs, labels, papers',
                        onTap: () => _open(const OcrScreen()),
                      ),
                      FeatureTile(
                        icon: Icons.history,
                        title: 'History',
                        subtitle: 'Past scans and alerts',
                        iconBg: const Color(0xFF00695C),
                        onTap: () => _open(const HistoryScreen()),
                      ),
                      FeatureTile(
                        icon: Icons.tune,
                        title: 'Settings',
                        subtitle: 'Speech, haptics, more',
                        iconBg: const Color(0xFF00695C),
                        onTap: () => _open(const SettingsScreen()),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),

                  // Voice command
                  Semantics(
                    button: true,
                    label: 'Voice command. Double tap, then speak.',
                    child: ExcludeSemantics(
                      child: OutlinedButton.icon(
                        onPressed: _listening ? null : _voice,
                        icon: Icon(_listening ? Icons.hearing : Icons.mic,
                            size: 30),
                        label: Text(_listening ? 'Listening...' : 'Voice Command'),
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),

                  // Safety note
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: AppColors.accent.withOpacity(0.18),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: AppColors.accent, width: 1.5),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(Icons.info_outline,
                            color: AppColors.textPrimary),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'AccessVision AI is an assistive tool. It does not '
                                'replace a white cane, guide dog or human help. '
                                'Distances are approximate.',
                            style: theme.textTheme.bodyLarge
                                ?.copyWith(fontSize: 15),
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
      ),
    );
  }
}