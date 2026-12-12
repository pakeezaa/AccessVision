import 'package:flutter/material.dart';

import '../../core/services/history_service.dart';
import '../../core/services/settings_service.dart';
import '../../core/services/tts_service.dart';
import '../../core/theme/app_theme.dart';
import '../auth/auth_service.dart';
import '../auth/login_screen.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  Future<void> _signOut(BuildContext context) async {
    await HistoryService.instance.clearLocal();
    await AuthService.instance.signOut();
    if (!context.mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const LoginScreen()),
          (_) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = SettingsService.instance;
    final user = AuthService.instance.currentUser;
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: SafeArea(
        child: ListenableBuilder(
          listenable: s,
          builder: (context, _) => ListView(
            padding: const EdgeInsets.all(16),
            children: [
              _card(children: [
                Row(
                  children: [
                    const CircleAvatar(
                      radius: 28,
                      backgroundColor: AppColors.teal,
                      child: Icon(Icons.person, color: Colors.white, size: 30),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(user?.displayName ?? 'Account',
                              style: theme.textTheme.titleMedium),
                          Text(user?.email ?? '',
                              style: theme.textTheme.bodyMedium),
                        ],
                      ),
                    ),
                  ],
                ),
              ]),
              _header('Speech'),
              _card(children: [
                _slider(
                  context,
                  label: 'Speech speed',
                  value: s.speechRate,
                  min: 0.2,
                  max: 1.0,
                  display: '${(s.speechRate * 100).round()}%',
                  onChanged: (v) {
                    s.setSpeechRate(v);
                    TtsService.instance.applySettings();
                  },
                ),
                _slider(
                  context,
                  label: 'Volume',
                  value: s.volume,
                  min: 0.2,
                  max: 1.0,
                  display: '${(s.volume * 100).round()}%',
                  onChanged: (v) {
                    s.setVolume(v);
                    TtsService.instance.applySettings();
                  },
                ),
                const SizedBox(height: 6),
                OutlinedButton.icon(
                  onPressed: () => TtsService.instance.speak(
                      'This is how AccessVision AI will sound.',
                      remember: false),
                  icon: const Icon(Icons.volume_up_outlined),
                  label: const Text('Test voice'),
                ),
              ]),
              _header('Detection'),
              _card(children: [
                _slider(
                  context,
                  label: 'Confidence threshold',
                  value: s.confidence,
                  min: 0.3,
                  max: 0.9,
                  display: '${(s.confidence * 100).round()}%',
                  onChanged: s.setConfidence,
                ),
                Text(
                  'Higher means fewer false alarms but more missed objects. '
                      'Hazards use a slightly lower bar.',
                  style: theme.textTheme.bodyMedium?.copyWith(fontSize: 15),
                ),
              ]),
              _header('Preferences'),
              _card(children: [
                _switch('Haptic alerts', 'Vibrate on hazard warnings',
                    s.haptics, s.setHaptics),
                const Divider(color: AppColors.border),
                _switch('Voice commands', 'Use the microphone button',
                    s.voiceCommands, s.setVoiceCommands),
                const Divider(color: AppColors.border),
                _switch('Save history', 'Keep summaries, text and alerts',
                    s.saveHistory, s.setSaveHistory),
              ]),
              _header('Data'),
              _card(children: [
                OutlinedButton.icon(
                  onPressed: () async {
                    await HistoryService.instance.clear();
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('History cleared.')));
                    }
                  },
                  icon: const Icon(Icons.delete_outline),
                  label: const Text('Clear history'),
                ),
              ]),
              _header('About'),
              _card(children: [
                Text('AccessVision AI', style: theme.textTheme.titleMedium),
                const SizedBox(height: 6),
                Text(
                  'An assistive information tool. It does not replace a white '
                      'cane, a guide dog or human assistance. A phone camera cannot '
                      'guarantee obstacle detection or exact distance, so '
                      'proximity wording is approximate. Text reading currently '
                      'supports English print only. Images are processed on your '
                      'device by default.',
                  style: theme.textTheme.bodyMedium,
                ),
              ]),
              const SizedBox(height: 16),
              FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: AppColors.error),
                onPressed: () => _signOut(context),
                icon: const Icon(Icons.logout),
                label: const Text('Sign out'),
              ),
              const SizedBox(height: 12),
            ],
          ),
        ),
      ),
    );
  }

  Widget _header(String t) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 20, 4, 8),
    child: Semantics(
      header: true,
      child: Text(t.toUpperCase(),
          style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.1,
              color: AppColors.teal)),
    ),
  );

  Widget _card({required List<Widget> children}) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: AppColors.border, width: 1.5),
    ),
    child: Column(
        crossAxisAlignment: CrossAxisAlignment.start, children: children),
  );

  Widget _slider(
      BuildContext context, {
        required String label,
        required double value,
        required double min,
        required double max,
        required String display,
        required ValueChanged<double> onChanged,
      }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(label, style: Theme.of(context).textTheme.bodyLarge),
            Text(display,
                style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    color: AppColors.teal)),
          ],
        ),
        Semantics(
          label: label,
          value: display,
          child: Slider(
            value: value.clamp(min, max),
            min: min,
            max: max,
            onChanged: onChanged,
          ),
        ),
      ],
    );
  }

  Widget _switch(
      String title, String sub, bool value, ValueChanged<bool> onChanged) {
    return SwitchListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(title,
          style: const TextStyle(fontSize: 18, color: AppColors.textPrimary)),
      subtitle: Text(sub,
          style: const TextStyle(fontSize: 15, color: AppColors.textMuted)),
      value: value,
      onChanged: onChanged,
    );
  }
}