import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

enum BannerKind { info, warning, error }

/// A compact message bar with an icon (used for model / voice problems).
class InfoBanner extends StatelessWidget {
  final String message;
  final BannerKind kind;

  const InfoBanner(this.message, {super.key, this.kind = BannerKind.info});

  @override
  Widget build(BuildContext context) {
    Color color;
    IconData icon;
    switch (kind) {
      case BannerKind.error:
        color = AppColors.error;
        icon = Icons.error_outline_rounded;
        break;
      case BannerKind.warning:
        color = const Color(0xFF8A6D00);
        icon = Icons.warning_amber_rounded;
        break;
      case BannerKind.info:
        color = AppColors.tealDark;
        icon = Icons.info_outline_rounded;
        break;
    }
    return Semantics(
      liveRegion: true,
      container: true,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: color.withValues(alpha: 0.6)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: color),
            const SizedBox(width: 10),
            Expanded(
              child: Text(message,
                  style: TextStyle(fontSize: 15, height: 1.3, color: color)),
            ),
          ],
        ),
      ),
    );
  }
}
