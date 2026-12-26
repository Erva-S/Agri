import 'package:flutter/material.dart';

import '../l10n/app_strings.dart';
import '../theme/app_theme.dart';

class StatusBadge extends StatelessWidget {
  final String status;

  const StatusBadge({super.key, required this.status});

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final style = _styleFor(status);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: style.bg,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: style.fg.withValues(alpha: 0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(style.icon, size: 15, color: style.fg),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              s.statusLabel(status),
              style: TextStyle(
                color: style.fg,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }

  _BadgeStyle _styleFor(String status) {
    switch (status) {
      case 'assigned':
        return const _BadgeStyle(
          bg: Color(0xFFEFF6FF),
          fg: AppTheme.infoBlue,
          icon: Icons.assignment_outlined,
        );
      case 'in_progress':
        return const _BadgeStyle(
          bg: Color(0xFFFFFBEB),
          fg: Color(0xFFB45309),
          icon: Icons.play_circle_outline,
        );
      case 'awaiting_farmer_confirmation':
        return const _BadgeStyle(
          bg: Color(0xFFF3E8FF),
          fg: Color(0xFF6B21A8),
          icon: Icons.how_to_reg_outlined,
        );
      case 'completed':
        return const _BadgeStyle(
          bg: Color(0xFFECFDF5),
          fg: AppTheme.primaryGreen,
          icon: Icons.check_circle_outline,
        );
      case 'paused':
        return const _BadgeStyle(
          bg: Color(0xFFFEF2F2),
          fg: AppTheme.dangerRed,
          icon: Icons.pause_circle_outline,
        );
      default:
        return const _BadgeStyle(
          bg: Color(0xFFF3F4F6),
          fg: AppTheme.textSecondary,
          icon: Icons.info_outline,
        );
    }
  }
}

class SyncStateChip extends StatelessWidget {
  final String state; // 'saved' | 'pending' | 'failed'

  const SyncStateChip({super.key, required this.state});

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    Color fg;
    Color bg;
    IconData icon;
    switch (state) {
      case 'saved':
        fg = AppTheme.primaryGreen;
        bg = const Color(0xFFECFDF5);
        icon = Icons.cloud_done_outlined;
      case 'failed':
        fg = AppTheme.dangerRed;
        bg = const Color(0xFFFEF2F2);
        icon = Icons.error_outline;
      default:
        fg = const Color(0xFFB45309);
        bg = const Color(0xFFFFFBEB);
        icon = Icons.sync_outlined;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: fg.withValues(alpha: 0.3)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: fg),
          const SizedBox(width: 4),
          Text(
            s.syncStatusLabel(state),
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: fg,
            ),
          ),
        ],
      ),
    );
  }
}

class _BadgeStyle {
  final Color bg;
  final Color fg;
  final IconData icon;

  const _BadgeStyle({required this.bg, required this.fg, required this.icon});
}
