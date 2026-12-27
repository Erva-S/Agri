import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../theme/app_theme.dart';

class RentalBottomNav extends StatelessWidget {
  final int currentIndex;
  final bool isHindi;
  final ValueChanged<int> onTap;

  const RentalBottomNav({
    super.key,
    required this.currentIndex,
    required this.isHindi,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final items = [
      (LucideIcons.house, isHindi ? 'होम' : 'Home'),
      (LucideIcons.search, isHindi ? 'खोजें' : 'Explore'),
      (LucideIcons.calendarCheck, isHindi ? 'मेरी बुकिंग' : 'My Bookings'),
      (LucideIcons.user, isHindi ? 'प्रोफ़ाइल' : 'Profile'),
    ];

    return Container(
      decoration: const BoxDecoration(
        color: AppTheme.surface,
        border: Border(top: BorderSide(color: AppTheme.border)),
      ),
      child: SafeArea(
        top: false,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 64),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
            child: Row(
              children: List.generate(items.length, (i) {
                final active = i == currentIndex;
                final color = active
                    ? AppTheme.primaryGreen
                    : AppTheme.textSecondary;
                return Expanded(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(AppTheme.radiusSm),
                    onTap: () => onTap(i),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: active
                                  ? AppTheme.primaryGreenSoft
                                  : Colors.transparent,
                              borderRadius: BorderRadius.circular(
                                AppTheme.radiusPill,
                              ),
                            ),
                            child: Icon(items[i].$1, size: 21, color: color),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            items[i].$2,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: active
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                              color: color,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              }),
            ),
          ),
        ),
      ),
    );
  }
}
