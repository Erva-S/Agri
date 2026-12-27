import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../data/rental_mock_data.dart';
import '../../theme/app_theme.dart';
import 'equipment_photo.dart';

/// Compact vertical equipment card for horizontal carousels on Farmer Home.
/// Uses clear visual hierarchy: photo + availability pill, equipment name,
/// prominent rate/unit, and operator/distance info.
class EquipmentCard extends StatelessWidget {
  final RentalEquipment equipment;
  final bool isHindi;
  final VoidCallback onTap;

  const EquipmentCard({
    super.key,
    required this.equipment,
    required this.isHindi,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    if (equipment.unit != null) {
      return _LiveCard(equipment, onTap);
    }
    final inr = NumberFormat('#,##,###', 'en_IN');
    return Container(
      width: 224,
      decoration: AppTheme.cardDecoration(),
      clipBehavior: Clip.antiAlias,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Stack(
                children: [
                  EquipmentPhoto(categoryId: equipment.categoryId, height: 124),
                  Positioned(
                    left: 8,
                    top: 8,
                    child: _AvailabilityPill(isHindi: isHindi),
                  ),
                  Positioned(
                    right: 8,
                    bottom: 8,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xCC141813),
                        borderRadius: BorderRadius.circular(
                          AppTheme.radiusPill,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.star_rounded,
                            size: 13,
                            color: AppTheme.offerAmber,
                          ),
                          const SizedBox(width: 2),
                          Text(
                            equipment.rating.toStringAsFixed(1),
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: Colors.white,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      equipment.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.textPrimary,
                        height: 1.25,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      crossAxisAlignment: WrapCrossAlignment.end,
                      spacing: 6,
                      children: [
                        Text(
                          '₹${equipment.hourlyRateInr}/${isHindi ? 'घंटा' : 'hr'}',
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            color: AppTheme.primaryGreen,
                          ),
                        ),
                        Text(
                          '₹${inr.format(equipment.dailyRateInr)}/${isHindi ? 'दिन' : 'day'}',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: AppTheme.textSecondary,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        const Icon(
                          LucideIcons.mapPin,
                          size: 12,
                          color: AppTheme.textSecondary,
                        ),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            isHindi
                                ? '${equipment.distanceKm} किमी • ऑपरेटर सहित'
                                : '${equipment.distanceKm} km • With Operator',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 11.5,
                              color: AppTheme.textSecondary,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Full-width horizontal equipment card for the Explore list.
class EquipmentListCard extends StatelessWidget {
  final RentalEquipment equipment;
  final bool isHindi;
  final VoidCallback onTap;

  const EquipmentListCard({
    super.key,
    required this.equipment,
    required this.isHindi,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    if (equipment.unit != null) {
      return _LiveCard(equipment, onTap);
    }
    final inr = NumberFormat('#,##,###', 'en_IN');
    return Container(
      decoration: AppTheme.cardDecoration(),
      clipBehavior: Clip.antiAlias,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Stack(
                  children: [
                    EquipmentPhoto(
                      categoryId: equipment.categoryId,
                      width: 104,
                      height: 104,
                      borderRadius: BorderRadius.circular(AppTheme.radiusSm),
                    ),
                    Positioned(
                      left: 6,
                      bottom: 6,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xCC141813),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.star_rounded,
                              size: 12,
                              color: AppTheme.offerAmber,
                            ),
                            const SizedBox(width: 2),
                            Text(
                              equipment.rating.toStringAsFixed(1),
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: Colors.white,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _AvailabilityPill(isHindi: isHindi),
                      const SizedBox(height: 6),
                      Text(
                        equipment.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w800,
                          color: AppTheme.textPrimary,
                          height: 1.25,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Wrap(
                        spacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.end,
                        children: [
                          Text(
                            '₹${equipment.hourlyRateInr}/${isHindi ? 'घंटा' : 'hr'}',
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                              color: AppTheme.primaryGreen,
                            ),
                          ),
                          Text(
                            '₹${inr.format(equipment.dailyRateInr)}/${isHindi ? 'दिन' : 'day'}',
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: AppTheme.textSecondary,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 5),
                      Row(
                        children: [
                          const Icon(
                            LucideIcons.mapPin,
                            size: 12,
                            color: AppTheme.textSecondary,
                          ),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Text(
                              isHindi
                                  ? '${equipment.distanceKm} किमी दूर • ऑपरेटर सहित'
                                  : '${equipment.distanceKm} km away • With Operator',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 11.5,
                                color: AppTheme.textSecondary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _AvailabilityPill extends StatelessWidget {
  final bool isHindi;

  const _AvailabilityPill({required this.isHindi});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: AppTheme.primaryGreenSoft,
        borderRadius: BorderRadius.circular(AppTheme.radiusPill),
        border: Border.all(
          color: AppTheme.primaryGreen.withValues(alpha: 0.25),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: const BoxDecoration(
              color: AppTheme.primaryGreen,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              isHindi ? 'उपलब्ध' : 'Available',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w700,
                color: AppTheme.primaryGreen,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _LiveCard extends StatelessWidget {
  final RentalEquipment equipment;
  final VoidCallback onTap;
  const _LiveCard(this.equipment, this.onTap);
  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 224,
      child: Card(
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              EquipmentPhoto(categoryId: equipment.categoryId, height: 92),
              Padding(
                padding: const EdgeInsets.all(8),
                child: Column(
                  children: [
                    Text(
                      equipment.name,
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    Text(
                      equipment.tariff,
                      style: const TextStyle(
                        color: AppTheme.primaryGreen,
                        fontSize: 17,
                      ),
                    ),
                    Text(
                      '${equipment.ready}/${equipment.count} ready · Check slot',
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
