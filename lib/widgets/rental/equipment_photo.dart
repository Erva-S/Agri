import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Crisp offline-safe visual machinery artwork matching the field photos in
/// the reference screenshot (no external image URL dependency).
class EquipmentPhoto extends StatelessWidget {
  final String categoryId;
  final double height;
  final BorderRadius? borderRadius;

  const EquipmentPhoto({
    super.key,
    required this.categoryId,
    this.height = 120,
    this.borderRadius,
  });

  @override
  Widget build(BuildContext context) {
    final style = _styleFor(categoryId);
    final child = Container(
      height: height,
      width: double.infinity,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [style.skyTop, style.skyBottom, style.fieldColor],
          stops: const [0.0, 0.56, 0.57],
        ),
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned(
            bottom: 0,
            left: 0,
            right: 0,
            height: height * 0.43,
            child: Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [style.fieldColor, style.soilColor],
                ),
              ),
            ),
          ),
          Positioned(
            right: 14,
            top: 10,
            child: Container(
              width: 28,
              height: 28,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.4),
                shape: BoxShape.circle,
              ),
            ),
          ),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: style.machineColor.withValues(alpha: 0.94),
              borderRadius: BorderRadius.circular(18),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x33000000),
                  blurRadius: 10,
                  offset: Offset(0, 4),
                ),
              ],
            ),
            child: Icon(style.icon, size: height * 0.34, color: Colors.white),
          ),
        ],
      ),
    );

    if (borderRadius != null) {
      return ClipRRect(borderRadius: borderRadius!, child: child);
    }
    return child;
  }

  _PhotoStyle _styleFor(String category) {
    switch (category) {
      case 'harvesters':
        return const _PhotoStyle(
          skyTop: Color(0xFFDCEEF8),
          skyBottom: Color(0xFFF3F8FC),
          fieldColor: Color(0xFF7CB342),
          soilColor: Color(0xFF558B2F),
          machineColor: Color(0xFFD97706),
          icon: LucideIcons.wheat,
        );
      case 'rotavators':
        return const _PhotoStyle(
          skyTop: Color(0xFFD7EAF8),
          skyBottom: Color(0xFFF1F7FB),
          fieldColor: Color(0xFF689F38),
          soilColor: Color(0xFF5D4037),
          machineColor: Color(0xFFC62828),
          icon: LucideIcons.cog,
        );
      case 'seed_drills':
        return const _PhotoStyle(
          skyTop: Color(0xFFE0F2FE),
          skyBottom: Color(0xFFF0F9FF),
          fieldColor: Color(0xFF7CB342),
          soilColor: Color(0xFF6D4C41),
          machineColor: Color(0xFF1F6B2E),
          icon: LucideIcons.sprout,
        );
      default:
        return const _PhotoStyle(
          skyTop: Color(0xFFD6E9F8),
          skyBottom: Color(0xFFEEF6FC),
          fieldColor: Color(0xFF66BB6A),
          soilColor: Color(0xFF4E342E),
          machineColor: Color(0xFFB91C1C),
          icon: LucideIcons.tractor,
        );
    }
  }
}

class _PhotoStyle {
  final Color skyTop;
  final Color skyBottom;
  final Color fieldColor;
  final Color soilColor;
  final Color machineColor;
  final IconData icon;

  const _PhotoStyle({
    required this.skyTop,
    required this.skyBottom,
    required this.fieldColor,
    required this.soilColor,
    required this.machineColor,
    required this.icon,
  });
}
