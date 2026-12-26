import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../data/rental_mock_data.dart';
import '../../theme/app_theme.dart';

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
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: SizedBox(
        width: 66,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                color: selected ? AppTheme.primaryGreen : category.tint,
                shape: BoxShape.circle,
                border: Border.all(
                  color: selected ? AppTheme.primaryGreen : AppTheme.border,
                  width: selected ? 2 : 1,
                ),
              ),
              child: Icon(
                _iconFor(category.id),
                size: 24,
                color: selected ? Colors.white : AppTheme.primaryGreen,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              isHindi ? category.labelHi : category.labelEn,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                color: selected ? AppTheme.primaryGreen : AppTheme.textPrimary,
              ),
            ),
          ],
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
