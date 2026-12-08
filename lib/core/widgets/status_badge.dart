import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

enum BadgeTone { primary, success, warning, danger, info, neutral }

/// Compact semantic pill badge for user roles and account status.
class StatusBadge extends StatelessWidget {
  const StatusBadge({
    super.key,
    required this.label,
    this.tone = BadgeTone.primary,
    this.icon,
  });

  final String label;
  final BadgeTone tone;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final (fg, bg) = switch (tone) {
      BadgeTone.primary => (
          isDark ? const Color(0xFF5EEAD4) : AppColors.primaryDark,
          isDark
              ? AppColors.primary.withValues(alpha: 0.2)
              : AppColors.primaryLight,
        ),
      BadgeTone.success => (
          isDark ? const Color(0xFF6EE7B7) : AppColors.success,
          isDark
              ? AppColors.success.withValues(alpha: 0.2)
              : AppColors.successLight,
        ),
      BadgeTone.warning => (
          isDark ? const Color(0xFFFCD34D) : AppColors.warning,
          isDark
              ? AppColors.warning.withValues(alpha: 0.2)
              : AppColors.warningLight,
        ),
      BadgeTone.danger => (
          isDark ? const Color(0xFFFCA5A5) : AppColors.danger,
          isDark
              ? AppColors.danger.withValues(alpha: 0.2)
              : AppColors.dangerLight,
        ),
      BadgeTone.info => (
          isDark ? const Color(0xFF7DD3FC) : AppColors.info,
          isDark ? AppColors.info.withValues(alpha: 0.2) : AppColors.infoLight,
        ),
      BadgeTone.neutral => (
          isDark ? AppColors.darkMuted : AppColors.muted,
          isDark
              ? AppColors.darkSurfaceElevated
              : const Color(0xFFEEF3F2),
        ),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: fg.withValues(alpha: 0.25)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 14, color: fg),
            const SizedBox(width: 5),
          ],
          Text(
            label,
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  color: fg,
                  fontWeight: FontWeight.w600,
                ),
          ),
        ],
      ),
    );
  }
}
