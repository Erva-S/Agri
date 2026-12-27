import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../theme/app_theme.dart';

/// Shared page header used on the equipment-led Home hero and sub-screens.
class RentalHeader extends StatelessWidget {
  final String title;
  final String? location;
  final bool isHindi;
  final VoidCallback? onToggleLanguage;
  final VoidCallback? onBellTap;
  final VoidCallback? onVoiceTap;
  final TextEditingController? searchController;
  final ValueChanged<String>? onSearchChanged;
  final bool darkHero;
  final String? heroImageAsset;
  final Widget? trailing;

  const RentalHeader({
    super.key,
    required this.title,
    this.location,
    this.isHindi = false,
    this.onToggleLanguage,
    this.onBellTap,
    this.onVoiceTap,
    this.searchController,
    this.onSearchChanged,
    this.darkHero = false,
    this.heroImageAsset,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    if (!darkHero) {
      return Container(
        constraints: const BoxConstraints(minHeight: 56),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        decoration: const BoxDecoration(
          color: AppTheme.surface,
          border: Border(bottom: BorderSide(color: AppTheme.border)),
        ),
        child: Row(
          children: [
            if (Navigator.of(context).canPop())
              IconButton(
                icon: const Icon(LucideIcons.arrowLeft, size: 22),
                tooltip: isHindi ? 'वापस' : 'Back',
                onPressed: () => Navigator.of(context).pop(),
              )
            else
              const SizedBox(width: 8),
            Expanded(
              child: Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: AppTheme.textPrimary,
                ),
              ),
            ),
            ?trailing,
          ],
        ),
      );
    }

    final headerContent = Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 21,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.3,
                      ),
                    ),
                    if (location != null) ...[
                      const SizedBox(height: 2),
                      Row(
                        children: [
                          const Icon(
                            LucideIcons.mapPin,
                            size: 13,
                            color: Color(0xFFD9F2DE),
                          ),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Text(
                              location!,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Color(0xFFD9F2DE),
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              if (onToggleLanguage != null)
                Material(
                  color: Colors.white.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(AppTheme.radiusPill),
                  child: InkWell(
                    onTap: onToggleLanguage,
                    borderRadius: BorderRadius.circular(AppTheme.radiusPill),
                    child: Container(
                      constraints: const BoxConstraints(minHeight: 36),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 11,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(
                          AppTheme.radiusPill,
                        ),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.42),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.translate,
                            size: 14,
                            color: Colors.white,
                          ),
                          const SizedBox(width: 5),
                          Text(
                            isHindi ? 'EN' : 'हिन्दी',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              if (onBellTap != null) ...[
                const SizedBox(width: 6),
                IconButton(
                  tooltip: isHindi ? 'सूचनाएँ' : 'Notifications',
                  onPressed: onBellTap,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(
                    minWidth: 40,
                    minHeight: 40,
                  ),
                  icon: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      const Icon(
                        LucideIcons.bell,
                        size: 21,
                        color: Colors.white,
                      ),
                      Positioned(
                        right: -1,
                        top: -1,
                        child: Container(
                          width: 8,
                          height: 8,
                          decoration: const BoxDecoration(
                            color: AppTheme.offerAmber,
                            shape: BoxShape.circle,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
          if (heroImageAsset != null) ...[
            const SizedBox(height: 14),
            Text(
              isHindi
                  ? 'सही मशीन, सही समय पर\nसीधे आपके खेत तक'
                  : 'Reliable farm machines,\nready when you need them',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 16.5,
                fontWeight: FontWeight.w700,
                height: 1.28,
              ),
            ),
          ],
          if (searchController != null) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: Container(
                    constraints: const BoxConstraints(minHeight: 48),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(AppTheme.radius),
                      boxShadow: AppTheme.softShadow,
                    ),
                    child: TextField(
                      controller: searchController,
                      onChanged: onSearchChanged,
                      style: const TextStyle(
                        fontSize: 14,
                        color: AppTheme.textPrimary,
                      ),
                      decoration: InputDecoration(
                        filled: false,
                        hintText: isHindi
                            ? 'ट्रैक्टर, हार्वेस्टर, रोटावेटर खोजें...'
                            : 'Search tractors, harvesters...',
                        hintStyle: const TextStyle(
                          color: AppTheme.textSecondary,
                          fontSize: 13.5,
                        ),
                        prefixIcon: const Icon(
                          LucideIcons.search,
                          size: 19,
                          color: AppTheme.textSecondary,
                        ),
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        contentPadding: const EdgeInsets.symmetric(
                          vertical: 13,
                          horizontal: 4,
                        ),
                      ),
                    ),
                  ),
                ),
                if (onVoiceTap != null) ...[
                  const SizedBox(width: 8),
                  Material(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(AppTheme.radius),
                    child: InkWell(
                      onTap: onVoiceTap,
                      borderRadius: BorderRadius.circular(AppTheme.radius),
                      child: Container(
                        width: 48,
                        height: 48,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(AppTheme.radius),
                          boxShadow: AppTheme.softShadow,
                        ),
                        child: const Icon(
                          LucideIcons.mic,
                          size: 21,
                          color: AppTheme.primaryGreen,
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ],
        ],
      ),
    );

    if (heroImageAsset == null) {
      return Container(color: AppTheme.primaryGreen, child: headerContent);
    }

    return ClipRRect(
      borderRadius: const BorderRadius.vertical(bottom: Radius.circular(22)),
      child: Stack(
        children: [
          Positioned.fill(
            child: Image.asset(
              heroImageAsset!,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) =>
                  Container(color: AppTheme.primaryGreen),
            ),
          ),
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    const Color(0xCC12391A),
                    const Color(0x99164E21),
                    const Color(0xE6143E1C),
                  ],
                ),
              ),
            ),
          ),
          headerContent,
        ],
      ),
    );
  }
}
