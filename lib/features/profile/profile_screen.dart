import 'package:flutter/material.dart';

import '../../core/services/history_service.dart';
import '../../core/theme/app_theme.dart';
import '../auth/auth_service.dart';
import '../auth/login_screen.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  Future<void> _signOut() async {
    await HistoryService.instance.clearLocal();
    await AuthService.instance.signOut();
    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const LoginScreen()),
          (_) => false,
    );
  }

  Future<void> _editName() async {
    final user = AuthService.instance.currentUser;
    if (user == null) return;
    final ctrl = TextEditingController(text: user.displayName ?? '');
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: const Text('Your name'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(labelText: 'Full name'),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel')),
          TextButton(
              onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
              child: const Text('Save')),
        ],
      ),
    );
    if (name == null || name.isEmpty) return;
    try {
      await user.updateDisplayName(name);
      await user.reload();
      if (mounted) setState(() {});
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('Could not save the name.')));
      }
    }
  }

  String _method() {
    final ids = AuthService.instance.currentUser?.providerData
        .map((p) => p.providerId)
        .toList() ??
        [];
    if (ids.contains('google.com')) return 'Google';
    if (ids.contains('password')) return 'Email and password';
    return 'Signed in';
  }

  @override
  Widget build(BuildContext context) {
    final user = AuthService.instance.currentUser;
    final name = (user?.displayName?.trim().isNotEmpty ?? false)
        ? user!.displayName!
        : 'Your account';
    final initial = name.isNotEmpty ? name[0].toUpperCase() : '?';

    return SafeArea(
      child: ListenableBuilder(
        listenable: HistoryService.instance,
        builder: (context, _) {
          final items = HistoryService.instance.items;
          int count(String t) => items.where((e) => e.type == t).length;

          return ListView(
            padding: const EdgeInsets.all(20),
            children: [
              // Identity card
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: AppColors.teal,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Column(
                  children: [
                    CircleAvatar(
                      radius: 40,
                      backgroundColor: AppColors.accent,
                      child: Text(initial,
                          style: const TextStyle(
                              fontSize: 34,
                              fontWeight: FontWeight.w700,
                              color: Colors.black)),
                    ),
                    const SizedBox(height: 12),
                    Semantics(
                      header: true,
                      child: Text(name,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                              fontSize: 24,
                              fontWeight: FontWeight.w700,
                              color: Colors.white)),
                    ),
                    const SizedBox(height: 4),
                    Text(user?.email ?? '',
                        style: const TextStyle(
                            fontSize: 16, color: Colors.white70)),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // Stats
              Row(
                children: [
                  _stat('Scenes', count('scene'), Icons.record_voice_over_rounded),
                  const SizedBox(width: 10),
                  _stat('Texts', count('ocr'), Icons.text_snippet_rounded),
                  const SizedBox(width: 10),
                  _stat('Alerts', count('alert'), Icons.warning_amber_rounded),
                ],
              ),
              const SizedBox(height: 16),

              // Details
              Container(
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppColors.border),
                ),
                child: Column(
                  children: [
                    _row(Icons.badge_outlined, 'Name', name, onTap: _editName),
                    const Divider(),
                    _row(Icons.mail_outline_rounded, 'Email',
                        user?.email ?? '-'),
                    const Divider(),
                    _row(Icons.login_rounded, 'Sign-in method', _method()),
                  ],
                ),
              ),
              const SizedBox(height: 24),

              FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: AppColors.error),
                onPressed: _signOut,
                icon: const Icon(Icons.logout_rounded),
                label: const Text('Sign out'),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _stat(String label, int n, IconData icon) => Expanded(
    child: Semantics(
      label: '$n $label',
      child: ExcludeSemantics(
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 14),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppColors.border),
          ),
          child: Column(
            children: [
              Icon(icon, color: AppColors.teal),
              const SizedBox(height: 6),
              Text('$n',
                  style: const TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary)),
              Text(label,
                  style: const TextStyle(
                      fontSize: 14, color: AppColors.textMuted)),
            ],
          ),
        ),
      ),
    ),
  );

  Widget _row(IconData icon, String label, String value,
      {VoidCallback? onTap}) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: [
            Icon(icon, color: AppColors.teal),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label,
                      style: const TextStyle(
                          fontSize: 14, color: AppColors.textMuted)),
                  Text(value,
                      style: const TextStyle(
                          fontSize: 17, color: AppColors.textPrimary)),
                ],
              ),
            ),
            if (onTap != null)
              const Icon(Icons.edit_outlined, color: AppColors.textMuted),
          ],
        ),
      ),
    );
  }
}
