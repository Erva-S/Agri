import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../data/rental_mock_data.dart';
import '../../services/farmer_api_service.dart';
import '../../services/draft_store.dart';
import '../../theme/app_theme.dart';
import '../../widgets/rental/equipment_photo.dart';
import '../../widgets/rental/info_card.dart';
import '../../widgets/rental/rental_button.dart';
import '../../widgets/rental/rental_header.dart';
import 'book_equipment_screen.dart';

class EquipmentDetailsScreen extends StatefulWidget {
  final RentalEquipment equipment;
  final bool isHindi;
  final FarmerSession? farmerSession;
  final FarmerApiService? farmerApiService;

  const EquipmentDetailsScreen({
    super.key,
    required this.equipment,
    required this.isHindi,
    this.farmerSession,
    this.farmerApiService,
  });

  @override
  State<EquipmentDetailsScreen> createState() => _EquipmentDetailsScreenState();
}

class _EquipmentDetailsScreenState extends State<EquipmentDetailsScreen> {
  bool _favourite = false;

  @override
  Widget build(BuildContext context) {
    final h = widget.isHindi;
    final eq = widget.equipment;

    return Scaffold(
      backgroundColor: AppTheme.background,
      body: SafeArea(
        child: Column(
          children: [
            RentalHeader(
              title: h ? 'उपकरण विवरण' : 'Equipment Details',
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    icon: Icon(
                      _favourite ? Icons.favorite : LucideIcons.heart,
                      color: _favourite
                          ? AppTheme.dangerRed
                          : AppTheme.textPrimary,
                      size: 20,
                    ),
                    onPressed: () => setState(() => _favourite = !_favourite),
                  ),
                  IconButton(
                    icon: const Icon(LucideIcons.share2, size: 20),
                    onPressed: () {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('Shared ${eq.name}')),
                      );
                    },
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.only(bottom: 18),
                children: [
                  EquipmentPhoto(categoryId: eq.categoryId, height: 210),
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFFDCFCE7),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                LucideIcons.badgeCheck,
                                size: 14,
                                color: AppTheme.primaryGreen,
                              ),
                              const SizedBox(width: 5),
                              Flexible(
                                child: Text(
                                  h
                                      ? 'सत्यापित मशीनरी • टॉप रेटेड'
                                      : 'Verified Machinery • Top Rated',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                    color: AppTheme.primaryGreen,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          eq.name,
                          style: const TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w800,
                            color: AppTheme.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          h ? eq.subtitleHi : eq.subtitleEn,
                          style: const TextStyle(
                            fontSize: 13,
                            color: AppTheme.textSecondary,
                          ),
                        ),
                        const SizedBox(height: 14),
                        // Responsive 2x2 Spec grid (prevents squeezing on narrow phones / large text)
                        LayoutBuilder(
                          builder: (context, constraints) {
                            final tileWidth = (constraints.maxWidth - 10) / 2;
                            return Wrap(
                              spacing: 10,
                              runSpacing: 10,
                              children: eq.specs.map((spec) {
                                return SizedBox(
                                  width: tileWidth,
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 12,
                                      horizontal: 12,
                                    ),
                                    decoration: AppTheme.cardDecoration(),
                                    child: Row(
                                      children: [
                                        Container(
                                          width: 34,
                                          height: 34,
                                          decoration: BoxDecoration(
                                            color: AppTheme.primaryGreenSoft,
                                            borderRadius: BorderRadius.circular(
                                              AppTheme.radiusSm,
                                            ),
                                          ),
                                          child: Icon(
                                            _specIcon(spec.iconKey),
                                            size: 18,
                                            color: AppTheme.primaryGreen,
                                          ),
                                        ),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          child: Text(
                                            spec.label.replaceAll('\n', ' '),
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              fontSize: 12.5,
                                              fontWeight: FontWeight.w700,
                                              height: 1.2,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                );
                              }).toList(),
                            );
                          },
                        ),
                        const SizedBox(height: 14),
                        if (eq.unit != null)
                          InfoCard(
                            child: Text(
                              '${eq.tariff} · ${eq.ready}/${eq.count} ready',
                            ),
                          )
                        else
                          // Hourly & Daily Price Box (4-hour minimum on hourly only)
                          InfoCard(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 12,
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      RichText(
                                        text: TextSpan(
                                          style: const TextStyle(
                                            color: AppTheme.textPrimary,
                                          ),
                                          children: [
                                            TextSpan(
                                              text: '₹${eq.hourlyRateInr}',
                                              style: const TextStyle(
                                                fontSize: 20,
                                                fontWeight: FontWeight.w800,
                                              ),
                                            ),
                                            TextSpan(
                                              text: h ? ' / घंटा' : ' / Hour',
                                              style: const TextStyle(
                                                fontSize: 12.5,
                                                color: AppTheme.textSecondary,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        h
                                            ? 'न्यूनतम 4 घंटे की बुकिंग'
                                            : 'Minimum 4 hours booking',
                                        style: const TextStyle(
                                          fontSize: 11,
                                          color: AppTheme.textSecondary,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: AppTheme.background,
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(color: AppTheme.border),
                                  ),
                                  child: Text(
                                    h ? 'या' : 'OR',
                                    style: const TextStyle(
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w700,
                                      color: AppTheme.textSecondary,
                                    ),
                                  ),
                                ),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.end,
                                    children: [
                                      RichText(
                                        text: TextSpan(
                                          style: const TextStyle(
                                            color: AppTheme.textPrimary,
                                          ),
                                          children: [
                                            TextSpan(
                                              text: '₹${eq.dailyRateInr}',
                                              style: const TextStyle(
                                                fontSize: 20,
                                                fontWeight: FontWeight.w800,
                                              ),
                                            ),
                                            TextSpan(
                                              text: h ? ' / दिन' : ' / Day',
                                              style: const TextStyle(
                                                fontSize: 12.5,
                                                color: AppTheme.textSecondary,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        h
                                            ? 'पूरा दिन (8 घंटे)'
                                            : 'Full day rental',
                                        style: const TextStyle(
                                          fontSize: 11,
                                          color: AppTheme.textSecondary,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        const SizedBox(height: 14),
                        Text(
                          h ? eq.descriptionHi : eq.descriptionEn,
                          style: const TextStyle(
                            fontSize: 13.5,
                            color: AppTheme.textSecondary,
                            height: 1.4,
                          ),
                        ),
                        const SizedBox(height: 14),
                        if (eq.unit == null) // Operator Card
                          InfoCard(
                            padding: const EdgeInsets.all(12),
                            child: Row(
                              children: [
                                CircleAvatar(
                                  radius: 22,
                                  backgroundColor: const Color(0xFFDCFCE7),
                                  child: Text(
                                    eq.operatorName.substring(0, 1),
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w800,
                                      color: AppTheme.primaryGreen,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        h ? 'ऑपरेटर:' : 'Operator:',
                                        style: const TextStyle(
                                          fontSize: 11,
                                          color: AppTheme.textSecondary,
                                        ),
                                      ),
                                      Text(
                                        eq.operatorName,
                                        style: const TextStyle(
                                          fontSize: 14.5,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                      Row(
                                        children: [
                                          Text(
                                            '${eq.operatorRating}',
                                            style: const TextStyle(
                                              fontSize: 12,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                          const Icon(
                                            Icons.star_rounded,
                                            size: 14,
                                            color: AppTheme.accentAmber,
                                          ),
                                          Flexible(
                                            child: Text(
                                              ' · ${eq.operatorExperience}',
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                fontSize: 12,
                                                color: AppTheme.textSecondary,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                                const Icon(
                                  LucideIcons.chevronRight,
                                  size: 18,
                                  color: AppTheme.textSecondary,
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            // Fixed Bottom Rent Now Bar
            Container(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
              decoration: const BoxDecoration(
                color: AppTheme.surface,
                border: Border(top: BorderSide(color: AppTheme.border)),
              ),
              child: RentalButton(
                label: 'Rent Now · किराए पर लें',
                variant: RentalButtonVariant.rentNow,
                onPressed: () async {
                  final booking = await Navigator.of(context)
                      .push<RentalBookingRecord>(
                        MaterialPageRoute(
                          builder: (_) => BookEquipmentScreen(
                            equipment: eq,
                            isHindi: h,
                            farmerSession: widget.farmerSession,
                            farmerApiService: widget.farmerApiService,
                          ),
                        ),
                      );
                  if (booking != null && context.mounted) {
                    Navigator.of(context).pop(booking);
                  }
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  IconData _specIcon(String key) {
    switch (key) {
      case 'gauge':
        return LucideIcons.gauge;
      case 'settings':
        return LucideIcons.settings2;
      case 'user':
        return LucideIcons.userCheck;
      case 'fuel':
        return LucideIcons.fuel;
      default:
        return LucideIcons.circleCheck;
    }
  }
}
