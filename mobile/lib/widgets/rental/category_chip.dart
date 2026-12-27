import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../data/rental_mock_data.dart';
import '../../theme/app_theme.dart';
import 'equipment_photo.dart';

/// Pill-shaped equipment category chip inspired by the earthy reference chips,
/// displaying a small equipment photo/icon badge and full readable label.
class CategoryChip extends StatelessWidget {
  final RentalCategory category;
  final bool selected;
  final bool isHindi;
  final VoidCallback onTap;

  const CategoryChip({
    super.key,
    required this.category,
    required this.selected,
    required this.isHindi,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final asset = EquipmentPhoto.assetPathFor(category.id);
    return Material(
      color: selected ? AppTheme.primaryGreen : AppTheme.surface,
      borderRadius: BorderRadius.circular(AppTheme.radiusPill),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppTheme.radiusPill),
        child: Container(
          constraints: const BoxConstraints(minHeight: 44),
          padding: const EdgeInsets.fromLTRB(5, 5, 14, 5),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppTheme.radiusPill),
            border: Border.all(
              color: selected ? AppTheme.primaryGreen : AppTheme.border,
              width: selected ? 1.5 : 1,
            ),
            boxShadow: selected
                ? null
                : const [
                    BoxShadow(
                      color: Color(0x0A141813),
                      blurRadius: 6,
                      offset: Offset(0, 2),
                    ),
                  ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 34,
                height: 34,
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(
                  color: selected
                      ? Colors.white.withValues(alpha: 0.2)
                      : category.tint,
                  shape: BoxShape.circle,
                ),
                child: asset != null
                    ? Image.asset(
                        asset,
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => Icon(
                          _iconFor(category.id),
                          size: 18,
                          color: selected
                              ? Colors.white
                              : AppTheme.primaryGreen,
                        ),
                      )
                    : Icon(
                        _iconFor(category.id),
                        size: 18,
                        color: selected ? Colors.white : AppTheme.primaryGreen,
                      ),
              ),
              const SizedBox(width: 8),
              Text(
                isHindi ? category.labelHi : category.labelEn,
                maxLines: 1,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: selected ? Colors.white : AppTheme.textPrimary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  IconData _iconFor(String id) {
    switch (id) {
      case 'tractors':
        return LucideIcons.tractor;
      case 'harvesters':
        return LucideIcons.wheat;
      case 'rotavators':
        return LucideIcons.cog;
      case 'cultivators':
        return LucideIcons.wrench;
      case 'seed_drills':
        return LucideIcons.sprout;
      case 'sprayers':
        return LucideIcons.droplets;
      default:
        return LucideIcons.tractor;
    }
  }
}
