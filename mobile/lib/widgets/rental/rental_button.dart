import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';

enum RentalButtonVariant { primary, rentNow, outline }

class RentalButton extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;
  final RentalButtonVariant variant;
  final IconData? icon;

  const RentalButton({
    super.key,
    required this.label,
    this.onPressed,
    this.variant = RentalButtonVariant.primary,
    this.icon,
  });

  @override
  Widget build(BuildContext context) {
    if (variant == RentalButtonVariant.outline) {
      final style = OutlinedButton.styleFrom(
        minimumSize: const Size(0, AppTheme.buttonHeightCompact),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        backgroundColor: AppTheme.surface,
        foregroundColor: AppTheme.textPrimary,
        side: const BorderSide(color: AppTheme.border, width: 1.2),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppTheme.radiusSm),
        ),
      );
      if (icon != null) {
        return OutlinedButton.icon(
          onPressed: onPressed,
          icon: Icon(icon, size: 17),
          label: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
          style: style,
        );
      }
      return OutlinedButton(
        onPressed: onPressed,
        style: style,
        child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
      );
    }

    final bg = variant == RentalButtonVariant.rentNow
        ? AppTheme.rentNowGreen
        : AppTheme.primaryGreen;

    return ElevatedButton(
      onPressed: onPressed,
      style: ElevatedButton.styleFrom(
        backgroundColor: bg,
        foregroundColor: Colors.white,
        minimumSize: const Size.fromHeight(AppTheme.buttonHeight),
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppTheme.radius),
        ),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[Icon(icon, size: 18), const SizedBox(width: 8)],
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }
}
