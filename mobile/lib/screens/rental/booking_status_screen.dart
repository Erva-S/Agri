import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../data/rental_mock_data.dart';
import '../../theme/app_theme.dart';
import '../../widgets/rental/info_card.dart';
import '../../widgets/rental/rental_button.dart';
import '../../widgets/rental/rental_header.dart';
import '../../widgets/rental/status_timeline.dart';

class BookingStatusScreen extends StatelessWidget {
  final RentalBookingRecord booking;
  final bool isHindi;

  const BookingStatusScreen({
    super.key,
    required this.booking,
    required this.isHindi,
  });

  Future<void> _callOperator(BuildContext context) async {
    final uri = Uri(scheme: 'tel', path: booking.equipment.operatorPhone);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri);
    } else if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Calling ${booking.equipment.operatorName} (${booking.equipment.operatorPhone})',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final h = isHindi;
    final eq = booking.equipment;

    return Scaffold(
      backgroundColor: AppTheme.background,
      body: SafeArea(
        child: Column(
          children: [
            RentalHeader(
              title: h
                  ? 'बुकिंग स्थिति • ID: ${booking.bookingId}'
                  : 'Booking Status • ID: ${booking.bookingId}',
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.only(bottom: 16),
                children: [
                  // Map banner (no overlapping fixed-height cards at large text sizes)
                  SizedBox(
                    height: 168,
                    child: CustomPaint(
                      painter: _RouteMapPainter(),
                      child: Stack(
                        children: [
                          Positioned(
                            left: 88,
                            bottom: 36,
                            child: Container(
                              padding: const EdgeInsets.all(7),
                              decoration: BoxDecoration(
                                color: AppTheme.primaryGreen,
                                borderRadius: BorderRadius.circular(10),
                                boxShadow: AppTheme.softShadow,
                              ),
                              child: const Icon(
                                LucideIcons.tractor,
                                size: 20,
                                color: Colors.white,
                              ),
                            ),
                          ),
                          Positioned(
                            right: 80,
                            top: 42,
                            child: Container(
                              padding: const EdgeInsets.all(7),
                              decoration: const BoxDecoration(
                                color: AppTheme.primaryGreen,
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(
                                LucideIcons.mapPin,
                                size: 18,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      AppTheme.gutter,
                      AppTheme.space12,
                      AppTheme.gutter,
                      0,
                    ),
                    child: Column(
                      children: [
                        InfoCard(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 12,
                          ),
                          child: Row(
                            children: [
                              Container(
                                width: 40,
                                height: 40,
                                decoration: BoxDecoration(
                                  color: AppTheme.primaryGreenSoft,
                                  borderRadius: BorderRadius.circular(
                                    AppTheme.radiusSm,
                                  ),
                                ),
                                child: const Icon(
                                  LucideIcons.truck,
                                  size: 20,
                                  color: AppTheme.primaryGreen,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      h
                                          ? 'आपके खेत के रास्ते में'
                                          : 'En Route to Your Farm',
                                      style: const TextStyle(
                                        fontSize: 14.5,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      h
                                          ? '${booking.etaMinutes} मिनट में पहुँच रहा है • ${booking.etaDistanceKm} किमी दूर'
                                          : 'Arriving in ${booking.etaMinutes} mins • ${booking.etaDistanceKm} km away',
                                      style: const TextStyle(
                                        fontSize: 12.5,
                                        color: AppTheme.textSecondary,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: AppTheme.space12),
                        InfoCard(
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            children: [
                              Row(
                                children: [
                                  CircleAvatar(
                                    radius: 22,
                                    backgroundColor: AppTheme.primaryGreenSoft,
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
                                          eq.operatorName,
                                          style: const TextStyle(
                                            fontSize: 15,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                        Row(
                                          children: [
                                            Text(
                                              '${eq.operatorRating}',
                                              style: const TextStyle(
                                                fontSize: 12.5,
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
                                ],
                              ),
                              const SizedBox(height: 12),
                              Row(
                                children: [
                                  Expanded(
                                    child: RentalButton(
                                      label: h ? 'कॉल करें' : 'Call Operator',
                                      icon: LucideIcons.phone,
                                      variant: RentalButtonVariant.outline,
                                      onPressed: () => _callOperator(context),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: RentalButton(
                                      label: h ? 'संदेश' : 'Message',
                                      icon: LucideIcons.messageSquare,
                                      variant: RentalButtonVariant.outline,
                                      onPressed: () {
                                        ScaffoldMessenger.of(
                                          context,
                                        ).showSnackBar(
                                          SnackBar(
                                            content: Text(
                                              'Messaging ${eq.operatorName}...',
                                            ),
                                          ),
                                        );
                                      },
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
                  const SizedBox(height: AppTheme.space16),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: StatusTimeline(
                      steps: [
                        TimelineStepData(
                          title: h
                              ? 'बुकिंग की पुष्टि (9:00 AM)'
                              : 'Booking Confirmed (9:00 AM)',
                          isDone: true,
                        ),
                        TimelineStepData(
                          title: h
                              ? 'रवाना और रास्ते में (9:30 AM) — सक्रिय'
                              : 'Dispatched & En Route (9:30 AM) — Active',
                          isActive: true,
                        ),
                        TimelineStepData(
                          title: h ? 'खेत पर काम चालू' : 'Working at Farm',
                        ),
                        TimelineStepData(
                          title: h
                              ? 'काम पूरा और हैंडओवर'
                              : 'Work Completed & Handover',
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
              decoration: const BoxDecoration(
                color: AppTheme.surface,
                border: Border(top: BorderSide(color: AppTheme.border)),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  RentalButton(
                    label: h ? 'ऑपरेटर को कॉल करें' : 'Call Operator',
                    icon: LucideIcons.phone,
                    onPressed: () => _callOperator(context),
                  ),
                  const SizedBox(height: 6),
                  TextButton(
                    onPressed: () {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text(
                            'Dharti Support Desk: +91 1800-120-3456',
                          ),
                        ),
                      );
                    },
                    style: TextButton.styleFrom(
                      minimumSize: const Size(0, 32),
                      foregroundColor: AppTheme.textSecondary,
                    ),
                    child: Text(
                      h ? 'मदद चाहिए? सहायता' : 'Need Help? Support',
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RouteMapPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = const Color(0xFFE7EDE0),
    );

    final park = Paint()..color = const Color(0xFFD6E4CB);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(20, 30, size.width * 0.35, size.height * 0.45),
        const Radius.circular(14),
      ),
      park,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(
          size.width * 0.55,
          size.height * 0.25,
          size.width * 0.38,
          size.height * 0.5,
        ),
        const Radius.circular(14),
      ),
      park,
    );

    final roadPaint = Paint()
      ..color = Colors.white
      ..strokeWidth = 6
      ..style = PaintingStyle.stroke;
    canvas.drawLine(
      Offset(0, size.height * 0.72),
      Offset(size.width, size.height * 0.4),
      roadPaint,
    );
    canvas.drawLine(
      Offset(size.width * 0.35, 0),
      Offset(size.width * 0.65, size.height),
      roadPaint,
    );

    final routePath = Path()
      ..moveTo(116, 150)
      ..quadraticBezierTo(size.width * 0.5, 130, size.width - 102, 102);
    canvas.drawPath(
      routePath,
      Paint()
        ..color = AppTheme.primaryGreen
        ..strokeWidth = 3.5
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
