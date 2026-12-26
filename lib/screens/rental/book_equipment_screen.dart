import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../data/rental_mock_data.dart';
import '../../theme/app_theme.dart';
import '../../widgets/rental/equipment_photo.dart';
import '../../widgets/rental/info_card.dart';
import '../../widgets/rental/rental_button.dart';
import '../../widgets/rental/rental_header.dart';
import 'booking_status_screen.dart';

class BookEquipmentScreen extends StatefulWidget {
  final RentalEquipment equipment;
  final bool isHindi;

  const BookEquipmentScreen({
    super.key,
    required this.equipment,
    required this.isHindi,
  });

  @override
  State<BookEquipmentScreen> createState() => _BookEquipmentScreenState();
}

class _BookEquipmentScreenState extends State<BookEquipmentScreen> {
  DateTime _startDate = DateTime(2026, 10, 12);
  DateTime _endDate = DateTime(2026, 10, 14);
  String _farmLocation = RentalMockData.savedFarmLocations.first;
  String _paymentMethod = 'Cash on Delivery';

  static const int _deliveryFee = 500;

  int get _days => _endDate.difference(_startDate).inDays + 1;
  int get _baseRent => widget.equipment.dailyRateInr * _days;
  int get _totalPayable => _baseRent + _deliveryFee;

  Future<void> _pickDate({required bool isStart}) async {
    final initial = isStart ? _startDate : _endDate;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2026, 1, 1),
      lastDate: DateTime(2028, 12, 31),
    );
    if (picked == null || !mounted) return;
    setState(() {
      if (isStart) {
        _startDate = picked;
        if (_endDate.isBefore(_startDate)) _endDate = _startDate;
      } else {
        _endDate = picked.isBefore(_startDate) ? _startDate : picked;
      }
    });
  }

  Future<void> _changeLocation() async {
    final chosen = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                widget.isHindi ? 'खेत का स्थान चुनें' : 'Select Farm Location',
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 10),
              ...RentalMockData.savedFarmLocations.map(
                (loc) => ListTile(
                  leading: const Icon(
                    LucideIcons.mapPin,
                    color: AppTheme.primaryGreen,
                  ),
                  title: Text(loc),
                  trailing: loc == _farmLocation
                      ? const Icon(Icons.check, color: AppTheme.primaryGreen)
                      : null,
                  onTap: () => Navigator.of(ctx).pop(loc),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (chosen != null && mounted) {
      setState(() => _farmLocation = chosen);
    }
  }

  Future<void> _confirmBooking() async {
    final booking = RentalBookingRecord(
      bookingId: '#DR-89021',
      equipment: widget.equipment,
      startDate: _startDate,
      endDate: _endDate,
      farmLocation: _farmLocation,
      paymentMethod: _paymentMethod,
      deliveryFeeInr: _deliveryFee,
      totalPayableInr: _totalPayable,
      etaMinutes: 25,
      etaDistanceKm: widget.equipment.distanceKm,
      activeStepIndex: 1,
    );

    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) =>
            BookingStatusScreen(booking: booking, isHindi: widget.isHindi),
      ),
    );
    if (mounted) {
      Navigator.of(context).pop(booking);
    }
  }

  @override
  Widget build(BuildContext context) {
    final h = widget.isHindi;
    final eq = widget.equipment;
    final dateFmt = DateFormat('MMM d, yyyy');
    final inrFmt = NumberFormat('#,##,###', 'en_IN');

    return Scaffold(
      backgroundColor: AppTheme.background,
      body: SafeArea(
        child: Column(
          children: [
            RentalHeader(
              title: h ? 'उपकरण बुक करें' : 'Book Equipment',
              trailing: IconButton(
                icon: const Icon(LucideIcons.circleHelp, size: 20),
                onPressed: () {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        h
                            ? 'ऑपरेटर और डिलीवरी सहायता: +91 98260 11101'
                            : 'Booking support: +91 98260 11101',
                      ),
                    ),
                  );
                },
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  // Equipment summary card
                  InfoCard(
                    padding: const EdgeInsets.all(10),
                    child: Row(
                      children: [
                        SizedBox(
                          width: 68,
                          child: EquipmentPhoto(
                            categoryId: eq.categoryId,
                            height: 56,
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                eq.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Row(
                                children: [
                                  const Icon(
                                    Icons.star_rounded,
                                    size: 14,
                                    color: AppTheme.accentAmber,
                                  ),
                                  const SizedBox(width: 3),
                                  Text(
                                    '${eq.rating} (${eq.reviewCount}+)',
                                    style: const TextStyle(
                                      fontSize: 12,
                                      color: AppTheme.textSecondary,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '₹${eq.hourlyRateInr}/hr · ₹${inrFmt.format(eq.dailyRateInr)}/day',
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    h ? 'किराए की तारीख चुनें' : 'Select Rental Dates',
                    style: const TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 8),
                  InfoCard(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: InkWell(
                            onTap: () => _pickDate(isStart: true),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  h ? 'शुरू' : 'Start',
                                  style: const TextStyle(
                                    fontSize: 11,
                                    color: AppTheme.textSecondary,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  dateFmt.format(_startDate),
                                  style: const TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const Icon(
                          LucideIcons.arrowRight,
                          size: 16,
                          color: AppTheme.textSecondary,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          flex: 2,
                          child: InkWell(
                            onTap: () => _pickDate(isStart: false),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  h ? 'समाप्त' : 'End',
                                  style: const TextStyle(
                                    fontSize: 11,
                                    color: AppTheme.textSecondary,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '${dateFmt.format(_endDate)} ($_days ${h ? "दिन" : "Days"})',
                                  style: const TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    h ? 'खेत का स्थान' : 'Delivery Farm Location',
                    style: const TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 8),
                  InfoCard(
                    padding: EdgeInsets.zero,
                    child: Column(
                      children: [
                        ClipRRect(
                          borderRadius: const BorderRadius.vertical(
                            top: Radius.circular(AppTheme.radius - 1),
                          ),
                          child: SizedBox(
                            height: 102,
                            width: double.infinity,
                            child: CustomPaint(
                              painter: _FarmSatelliteMapPainter(),
                              child: const Center(
                                child: Icon(
                                  LucideIcons.mapPin,
                                  size: 32,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.all(10),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      h ? 'खेत:' : 'Farm:',
                                      style: const TextStyle(
                                        fontSize: 11,
                                        color: AppTheme.textSecondary,
                                      ),
                                    ),
                                    Text(
                                      _farmLocation,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              RentalButton(
                                label: h ? 'स्थान बदलें' : 'Change Location',
                                variant: RentalButtonVariant.outline,
                                onPressed: _changeLocation,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  InfoCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          h ? 'भुगतान विवरण' : 'Payment Summary',
                          style: const TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 10),
                        _SummaryRow(
                          label: h
                              ? 'मूल किराया ($_days दिन)'
                              : 'Base Rent ($_days Days)',
                          value: '₹${inrFmt.format(_baseRent)}',
                        ),
                        const SizedBox(height: 6),
                        _SummaryRow(
                          label: h ? 'डिलीवरी और पिकअप' : 'Delivery & Pickup',
                          value: '₹$_deliveryFee',
                        ),
                        const SizedBox(height: 6),
                        _SummaryRow(
                          label: h ? 'ऑपरेटर शुल्क' : 'Operator Charges',
                          value: h ? 'शामिल है' : 'Included',
                        ),
                        const Divider(height: 20),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              h ? 'कुल देय राशि' : 'Total Payable',
                              style: const TextStyle(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            Text(
                              '₹${inrFmt.format(_totalPayable)}',
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    h ? 'भुगतान का तरीका' : 'Payment Method',
                    style: const TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 8),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children:
                          [
                            'Cash on Delivery',
                            'UPI (GPay / PhonePe)',
                            'Net Banking',
                          ].map((method) {
                            final selected = _paymentMethod == method;
                            return Padding(
                              padding: const EdgeInsets.only(right: 8),
                              child: InkWell(
                                borderRadius: BorderRadius.circular(10),
                                onTap: () =>
                                    setState(() => _paymentMethod = method),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 9,
                                  ),
                                  decoration: BoxDecoration(
                                    color: selected
                                        ? const Color(0xFFECFDF5)
                                        : AppTheme.surface,
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border.all(
                                      color: selected
                                          ? AppTheme.primaryGreen
                                          : AppTheme.border,
                                      width: selected ? 1.5 : 1,
                                    ),
                                  ),
                                  child: Text(
                                    method,
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: selected
                                          ? FontWeight.w700
                                          : FontWeight.w500,
                                      color: selected
                                          ? AppTheme.primaryGreen
                                          : AppTheme.textPrimary,
                                    ),
                                  ),
                                ),
                              ),
                            );
                          }).toList(),
                    ),
                  ),
                  const SizedBox(height: 16),
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
              decoration: const BoxDecoration(
                color: AppTheme.surface,
                border: Border(top: BorderSide(color: AppTheme.border)),
              ),
              child: RentalButton(
                label: h
                    ? 'बुकिंग की पुष्टि करें'
                    : 'Confirm & Schedule Booking',
                onPressed: _confirmBooking,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SummaryRow extends StatelessWidget {
  final String label;
  final String value;

  const _SummaryRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Expanded(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 13, color: AppTheme.textSecondary),
          ),
        ),
        const SizedBox(width: 8),
        Text(
          value,
          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
        ),
      ],
    );
  }
}

class _FarmSatelliteMapPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final base = Paint()..color = const Color(0xFF5D7B4A);
    canvas.drawRect(Offset.zero & size, base);

    final plot1 = Paint()..color = const Color(0xFF6E8E57);
    final plot2 = Paint()..color = const Color(0xFF4F693E);
    final plot3 = Paint()..color = const Color(0xFF7FA063);
    canvas.drawRect(
      Rect.fromLTWH(0, 0, size.width * 0.42, size.height * 0.6),
      plot1,
    );
    canvas.drawRect(
      Rect.fromLTWH(size.width * 0.44, 0, size.width * 0.3, size.height * 0.55),
      plot2,
    );
    canvas.drawRect(
      Rect.fromLTWH(
        size.width * 0.3,
        size.height * 0.58,
        size.width * 0.5,
        size.height * 0.42,
      ),
      plot3,
    );

    final road = Paint()
      ..color = const Color(0xFFD6CFC2)
      ..strokeWidth = 3;
    canvas.drawLine(
      Offset(0, size.height * 0.58),
      Offset(size.width, size.height * 0.44),
      road,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
