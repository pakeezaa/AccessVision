import 'package:flutter/material.dart';

import '../../core/services/history_service.dart';
import '../../core/services/tts_service.dart';
import '../../core/theme/app_theme.dart';

class HistoryScreen extends StatelessWidget {
  const HistoryScreen({super.key});

  IconData _icon(String t) => switch (t) {
    'ocr' => Icons.text_snippet_outlined,
    'alert' => Icons.warning_amber_rounded,
    _ => Icons.record_voice_over_outlined,
  };

  String _title(String t) => switch (t) {
    'ocr' => 'Text read',
    'alert' => 'Hazard alert',
    _ => 'Scene summary',
  };

  String _when(DateTime d) {
    final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
    final m = d.minute.toString().padLeft(2, '0');
    final ap = d.hour >= 12 ? 'PM' : 'AM';
    return '${d.day}/${d.month}/${d.year}  $h:$m $ap';
  }

  Future<void> _confirmClear(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: const Text('Clear history?'),
        content: const Text('All saved scans and alerts will be deleted.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Clear')),
        ],
      ),
    );
    if (ok == true) HistoryService.instance.clear();
  }

  @override
  Widget build(BuildContext context) {
    final svc = HistoryService.instance;
    return SafeArea(
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 8, 0),
            child: Row(
              children: [
                Expanded(
                  child: Text('Your scans and alerts',
                      style: Theme.of(context).textTheme.titleMedium),
                ),
                TextButton.icon(
                  onPressed: () => _confirmClear(context),
                  icon: const Icon(Icons.delete_outline),
                  label: const Text('Clear'),
                ),
              ],
            ),
          ),
          Expanded(
            child: ListenableBuilder(
              listenable: svc,
              builder: (context, _) {
                if (svc.items.isEmpty) {
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(28),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.history,
                              size: 72, color: AppColors.border),
                          const SizedBox(height: 12),
                          Text('No history yet',
                              style: Theme.of(context).textTheme.titleMedium),
                          const SizedBox(height: 6),
                          Text('Scene summaries, text reads and hazard alerts '
                              'will appear here.',
                              textAlign: TextAlign.center,
                              style: Theme.of(context).textTheme.bodyMedium),
                        ],
                      ),
                    ),
                  );
                }
                return ListView.separated(
                  padding: const EdgeInsets.all(16),
                  itemCount: svc.items.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 10),
                  itemBuilder: (_, i) {
                    final item = svc.items[i];
                    final isAlert = item.type == 'alert';
                    return Dismissible(
                      key: ValueKey(item.time.toIso8601String() + item.text),
                      direction: DismissDirection.endToStart,
                      background: Container(
                        alignment: Alignment.centerRight,
                        padding: const EdgeInsets.only(right: 20),
                        decoration: BoxDecoration(
                            color: AppColors.error,
                            borderRadius: BorderRadius.circular(12)),
                        child: const Icon(Icons.delete, color: Colors.white),
                      ),
                      onDismissed: (_) => svc.remove(item),
                      child: Semantics(
                        button: true,
                        label:
                        '${_title(item.type)}, ${_when(item.time)}. ${item.text}. Double tap to hear again.',
                        child: ExcludeSemantics(
                          child: Material(
                            color: AppColors.surface,
                            borderRadius: BorderRadius.circular(12),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(12),
                              onTap: () => TtsService.instance.speak(item.text),
                              child: Container(
                                padding: const EdgeInsets.all(14),
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                      color: isAlert
                                          ? AppColors.error
                                          : AppColors.border),
                                ),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Icon(_icon(item.type),
                                        size: 30,
                                        color: isAlert
                                            ? AppColors.error
                                            : AppColors.teal),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                        children: [
                                          Text(_title(item.type),
                                              style: Theme.of(context)
                                                  .textTheme
                                                  .titleMedium),
                                          Text(_when(item.time),
                                              style: const TextStyle(
                                                  fontSize: 14,
                                                  color: AppColors.textMuted)),
                                          const SizedBox(height: 6),
                                          Text(item.text,
                                              maxLines: 3,
                                              overflow: TextOverflow.ellipsis,
                                              style: Theme.of(context)
                                                  .textTheme
                                                  .bodyLarge
                                                  ?.copyWith(fontSize: 16)),
                                        ],
                                      ),
                                    ),
                                    const Icon(Icons.volume_up_outlined,
                                        color: AppColors.textMuted),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
