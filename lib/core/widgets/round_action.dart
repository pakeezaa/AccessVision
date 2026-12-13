import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

enum RoundActionStyle { primary, secondary, accent }

/// A circular icon button with a short label underneath.
/// 64 px circle = comfortable tap target.
class RoundAction extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final RoundActionStyle style;
  final bool dark; // true when drawn on a dark background (label turns white)

  const RoundAction({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.style = RoundActionStyle.secondary,
    this.dark = false,
  });

  @override
  Widget build(BuildContext context) {
    Color bg;
    Color fg;
    BorderSide side = BorderSide.none;
    switch (style) {
      case RoundActionStyle.primary:
        bg = AppColors.teal;
        fg = Colors.white;
        break;
      case RoundActionStyle.accent:
        bg = AppColors.accent;
        fg = Colors.black;
        break;
      case RoundActionStyle.secondary:
        bg = AppColors.surface;
        fg = AppColors.teal;
        side = const BorderSide(color: AppColors.teal, width: 1.4);
        break;
    }
    final disabled = onTap == null;

    return Semantics(
      button: true,
      enabled: !disabled,
      label: label,
      child: ExcludeSemantics(
        child: Opacity(
          opacity: disabled ? 0.45 : 1,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Material(
                color: bg,
                shape: CircleBorder(side: side),
                child: InkWell(
                  customBorder: const CircleBorder(),
                  onTap: onTap,
                  child: SizedBox(
                    width: 64,
                    height: 64,
                    child: Icon(icon, size: 30, color: fg),
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                label,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: dark ? Colors.white : AppColors.textPrimary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
