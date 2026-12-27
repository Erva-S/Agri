import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../data/rental_mock_data.dart';
import '../../services/farmer_api_service.dart';
import '../../services/draft_store.dart';
import '../../theme/app_theme.dart';
import '../../widgets/rental/equipment_photo.dart';
import '../../widgets/rental/info_card.dart';
import '../../widgets/rental/rental_button.dart';
import '../../widgets/rental/rental_header.dart';
import 'booking_status_screen.dart';

class BookEquipmentScreen extends StatefulWidget {
  final RentalEquipment equipment;
  final bool isHindi;
  final FarmerSession? farmerSession;
  final FarmerApiService? farmerApiService;

  const BookEquipmentScreen({
    super.key,
    required this.equipment,
    required this.isHindi,
    this.farmerSession,
    this.farmerApiService,
  });

  @override
  State<BookEquipmentScreen> createState() => _BookEquipmentScreenState();
}

class _BookEquipmentScreenState extends State<BookEquipmentScreen> {
  final _formKey = GlobalKey<FormState>();
  late final FarmerApiService _service;

  DateTime _startDate = DateTime(2026, 10, 12);
  DateTime _endDate = DateTime(2026, 10, 14);
  String _paymentMethod = 'Cash on Delivery';

  // Saved fields & new field inputs
  List<FarmerFieldModel> _savedFields = const [];
  String? _selectedFieldId;
  bool _useNewField = true;
  final _villageCtrl = TextEditingController();
  final _fieldNameCtrl = TextEditingController();
  final _areaCtrl = TextEditingController();
  final _cropCtrl = TextEditingController();

  bool _submitting = false;
  String? _submitError;

  bool get live => widget.equipment.unit != null;
  bool get daily => widget.equipment.unit == 'day';
  bool _bigha = false;
  int _hour = 6, _hours = 4;
  double get acres => _useNewField
      ? (double.tryParse(_areaCtrl.text) ?? 0) *
            (_bigha ? widget.equipment.bigha! : 1)
      : _savedFields.firstWhere((f) => f.id == _selectedFieldId).areaAcres;
  int get _deliveryFee => live ? 0 : 500;
  DateTime get slot => DateTime.utc(
    _startDate.year,
    _startDate.month,
    _startDate.day,
    _hour,
  ).subtract(const Duration(minutes: 330));

  int get _days => _endDate.difference(_startDate).inDays + 1;
  int get _baseRent => live
      ? (widget.equipment.hourlyRateInr *
                (daily
                    ? _days
                    : widget.equipment.unit == "acre"
                    ? (acres.isFinite ? acres : 0)
                    : _hours))
            .round()
      : widget.equipment.dailyRateInr * _days;
  int get _totalPayable => _baseRent + _deliveryFee;

  @override
  void initState() {
    super.initState();
    _service = widget.farmerApiService ?? FarmerApiService();
    _villageCtrl.text = widget.farmerSession?.village ?? '';
    if (live) {
      _startDate = DateUtils.dateOnly(DateTime.now())
          .add(const Duration(days: 1));
      _endDate = _startDate;
    }
    _loadSavedFields();
  }

  @override
  void dispose() {
    _villageCtrl.dispose();
    _fieldNameCtrl.dispose();
    _areaCtrl.dispose();
    _cropCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadSavedFields() async {
    final token = widget.farmerSession?.sessionToken;
    if (token == null || token.isEmpty) return;
    try {
      final list = await _service.fetchFields(token);
      if (!mounted) return;
      if (list.isNotEmpty) {
        setState(() {
          _savedFields = list;
          _selectedFieldId = list.first.id;
          _useNewField = false;
        });
      }
    } catch (_) {
      // Keep new-field form active if fields could not be fetched.
    }
  }

  Future<void> _pickDate({required bool isStart}) async {
    final initial = isStart ? _startDate : _endDate;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: live
          ? DateUtils.dateOnly(DateTime.now())
          : DateTime(2026, 1, 1),
      lastDate: DateTime.now().add(const Duration(days: 730)),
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

  Future<void> _checkSlot() async {
    final village = _useNewField
        ? _villageCtrl.text.trim()
        : _savedFields.firstWhere((f) => f.id == _selectedFieldId).village;
    final messenger = ScaffoldMessenger.of(context);
    final selected = slot;
    String message;
    try {
      final count = await _service.capacity(
        widget.farmerSession!.sessionToken!,
        widget.equipment.serviceCode,
        selected,
        daily ? _days * 24 : _hours,
        village,
      );
      message = count == 0
          ? 'No free slot · Request to join queue'
          : '$count free · Subject to approval';
    } catch (_) {
      message = 'Check village, dates and connection';
    }
    if (mounted && selected == slot) {
      messenger.showSnackBar(SnackBar(content: Text(message)));
    }
  }

  Future<void> _confirmBooking() async {
    if (_submitting) return;
    setState(() => _submitError = null);
    if (live && (!slot.isAfter(DateTime.now()) || (daily && _days > 30))) {
      setState(() => _submitError = 'Choose a future slot, up to 30 days');
      return;
    }

    if (_useNewField && !(_formKey.currentState?.validate() ?? false)) {
      return;
    }

    final token = widget.farmerSession?.sessionToken;
    String bookingId = '#DR-89021';
    String locationLabel = _useNewField
        ? '${_fieldNameCtrl.text.trim()}, ${_villageCtrl.text.trim()}'
        : _savedFields.firstWhere((f) => f.id == _selectedFieldId).village;

    if (token != null && token.isNotEmpty) {
      setState(() => _submitting = true);
      try {
        final created = await _service.createBooking(
          sessionToken: token,
          fieldId: _useNewField ? null : _selectedFieldId,
          fieldName: _useNewField ? _fieldNameCtrl.text.trim() : null,
          village: _useNewField ? _villageCtrl.text.trim() : null,
          areaAcres: _useNewField ? acres : null,
          crop: _useNewField ? _cropCtrl.text.trim() : null,
          serviceCode: widget.equipment.serviceCode,
          requestedSlotStart: live ? slot : _startDate,
          requestedSlotEnd: live
              ? slot.add(Duration(hours: daily ? _days * 24 : _hours))
              : _endDate.add(const Duration(hours: 18)),
          paymentMethod: _paymentMethod,
          totalPayableInr: _totalPayable.toDouble(),
        );
        bookingId = created.bookingCode;
        locationLabel = '${created.fieldName}, ${created.village}';
      } on FarmerApiException catch (e) {
        if (mounted) {
          setState(() {
            _submitting = false;
            _submitError = e.message;
          });
        }
        return;
      } catch (e) {
        if (mounted) {
          setState(() {
            _submitting = false;
            _submitError = 'Could not save booking: $e';
          });
        }
        return;
      } finally {
        if (mounted) setState(() => _submitting = false);
      }
    }

    final booking = RentalBookingRecord(
      bookingId: bookingId,
      equipment: widget.equipment,
      startDate: _startDate,
      endDate: _endDate,
      farmLocation: locationLabel,
      paymentMethod: _paymentMethod,
      deliveryFeeInr: _deliveryFee,
      totalPayableInr: _totalPayable,
      etaMinutes: 25,
      etaDistanceKm: widget.equipment.distanceKm,
      activeStepIndex: 0,
    );

    if (!mounted) return;
    if (live) {
      Navigator.of(context).pop(booking);
      return;
    }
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
              child: Form(
                key: _formKey,
                child: ListView(
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  padding: AppTheme.screenPadding,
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
                                  live
                                      ? eq.tariff
                                      : '₹${eq.hourlyRateInr}/hr · ₹${inrFmt.format(eq.dailyRateInr)}/day',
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
                          if (!live || daily) ...[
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
                        ],
                      ),
                    ),
                    if (live)
                      Wrap(
                        spacing: 12,
                        children: [
                          DropdownButton<int>(
                            value: _hour,
                            items: [
                              for (int i = 6; i < 20; i++)
                                DropdownMenuItem(
                                  value: i,
                                  child: Text('$i:00 IST'),
                                ),
                            ],
                            onChanged: (v) => setState(() {
                              _hour = v!;
                              _hours = 1;
                            }),
                          ),
                          if (!daily)
                            DropdownButton<int>(
                              value: _hours,
                              items: [
                                for (int i = 1; i <= 20 - _hour; i++)
                                  DropdownMenuItem(
                                    value: i,
                                    child: Text('$i hr'),
                                  ),
                              ],
                              onChanged: (v) => setState(() => _hours = v!),
                            ),
                          if (_useNewField && eq.bigha != null && eq.bigha! > 0)
                            FilterChip(
                              label: Text(
                                'Bigha × ${eq.bigha} = ${acres.toStringAsFixed(2)} ac',
                              ),
                              selected: _bigha,
                              onSelected: (v) => setState(() => _bigha = v),
                            ),
                        ],
                      ),
                    const SizedBox(height: 16),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            h ? 'खेत का विवरण' : 'Delivery Farm Location',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        if (_savedFields.isNotEmpty)
                          TextButton(
                            onPressed: () =>
                                setState(() => _useNewField = !_useNewField),
                            child: Text(
                              _useNewField
                                  ? (h ? 'सहेजे खेत चुनें' : 'Use Saved Field')
                                  : (h ? 'नया खेत जोड़ें' : '+ New Field'),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    InfoCard(
                      child: _useNewField
                          ? Column(
                              children: [
                                TextFormField(
                                  controller: _villageCtrl,
                                  decoration: InputDecoration(
                                    labelText: h ? 'गाँव' : 'Village',
                                  ),
                                  validator: (v) =>
                                      (v == null || v.trim().isEmpty)
                                      ? 'Enter village'
                                      : null,
                                ),
                                const SizedBox(height: 10),
                                TextFormField(
                                  controller: _fieldNameCtrl,
                                  decoration: InputDecoration(
                                    labelText: h ? 'खेत का नाम' : 'Field Name',
                                    hintText: 'e.g. East Canal Plot',
                                  ),
                                  validator: (v) =>
                                      (v == null || v.trim().isEmpty)
                                      ? 'Enter field name'
                                      : null,
                                ),
                                const SizedBox(height: 10),
                                Row(
                                  children: [
                                    Expanded(
                                      child: TextFormField(
                                        controller: _areaCtrl,
                                        onChanged: (_) => setState(() {}),
                                        keyboardType:
                                            const TextInputType.numberWithOptions(
                                              decimal: true,
                                            ),
                                        decoration: InputDecoration(
                                          labelText: _bigha
                                              ? 'Bigha'
                                              : h
                                              ? 'क्षेत्रफल (एकड़)'
                                              : 'Area (Acres)',
                                        ),
                                        validator: (v) {
                                          final a = double.tryParse(
                                            v?.trim() ?? '',
                                          );
                                          if (a == null ||
                                              !a.isFinite ||
                                              a <= 0) {
                                            return 'Valid acres';
                                          }
                                          return null;
                                        },
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: TextFormField(
                                        controller: _cropCtrl,
                                        decoration: InputDecoration(
                                          labelText: h ? 'फसल' : 'Crop',
                                          hintText: 'Wheat',
                                        ),
                                        validator: (v) =>
                                            (v == null || v.trim().isEmpty)
                                            ? 'Enter crop'
                                            : null,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            )
                          : DropdownButtonFormField<String>(
                              initialValue: _selectedFieldId,
                              isExpanded: true,
                              decoration: InputDecoration(
                                labelText: h
                                    ? 'सहेजा गया खेत चुनें'
                                    : 'Saved Field',
                              ),
                              items: _savedFields
                                  .map(
                                    (f) => DropdownMenuItem(
                                      value: f.id,
                                      child: Text(
                                        '${f.name} • ${f.village} (${f.areaAcres} ac, ${f.crop})',
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  )
                                  .toList(),
                              onChanged: (v) =>
                                  setState(() => _selectedFieldId = v),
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
                            label: live
                                ? 'Estimate · ${eq.tariff}'
                                : h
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
                            label: daily
                                ? 'Refundable deposit'
                                : h
                                ? 'ऑपरेटर शुल्क'
                                : 'Operator Charges',
                            value: daily
                                ? '₹1,000'
                                : h
                                ? 'शामिल है'
                                : 'Included',
                          ),
                          if (live)
                            TextButton.icon(
                              onPressed: _checkSlot,
                              icon: const Icon(Icons.schedule),
                              label: Text(h ? 'समय जाँचें' : 'Check slot'),
                            ),
                          const Divider(height: 20),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Expanded(
                                child: Text(
                                  live
                                      ? 'Estimate'
                                      : h
                                      ? 'कुल देय राशि'
                                      : 'Total Payable',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 14.5,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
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
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children:
                          [
                            'Cash on Delivery',
                            'UPI (GPay / PhonePe)',
                            if (live) 'After harvest',
                            if (!live) 'Net Banking',
                          ].map((method) {
                            final selected = _paymentMethod == method;
                            return InkWell(
                              borderRadius: BorderRadius.circular(
                                AppTheme.radiusSm,
                              ),
                              onTap: () =>
                                  setState(() => _paymentMethod = method),
                              child: Container(
                                constraints: const BoxConstraints(
                                  minHeight: 42,
                                ),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 9,
                                ),
                                decoration: BoxDecoration(
                                  color: selected
                                      ? AppTheme.primaryGreenSoft
                                      : AppTheme.surface,
                                  borderRadius: BorderRadius.circular(
                                    AppTheme.radiusSm,
                                  ),
                                  border: Border.all(
                                    color: selected
                                        ? AppTheme.primaryGreen
                                        : AppTheme.border,
                                    width: selected ? 1.5 : 1,
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    if (selected) ...[
                                      const Icon(
                                        LucideIcons.check,
                                        size: 14,
                                        color: AppTheme.primaryGreen,
                                      ),
                                      const SizedBox(width: 5),
                                    ],
                                    Text(
                                      method,
                                      style: TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: selected
                                            ? FontWeight.w700
                                            : FontWeight.w500,
                                        color: selected
                                            ? AppTheme.primaryGreen
                                            : AppTheme.textPrimary,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          }).toList(),
                    ),
                    if (_submitError != null) ...[
                      const SizedBox(height: 12),
                      Text(
                        _submitError!,
                        style: const TextStyle(
                          color: AppTheme.dangerRed,
                          fontWeight: FontWeight.w700,
                          fontSize: 13,
                        ),
                      ),
                    ],
                    const SizedBox(height: 16),
                  ],
                ),
              ),
            ),
            Container(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
              decoration: const BoxDecoration(
                color: AppTheme.surface,
                border: Border(top: BorderSide(color: AppTheme.border)),
              ),
              child: RentalButton(
                label: _submitting
                    ? (h ? 'सहेज रहे हैं…' : 'Scheduling…')
                    : live
                    ? (h ? 'अनुरोध भेजें' : 'Request slot')
                    : (h
                          ? 'बुकिंग की पुष्टि करें'
                          : 'Confirm & Schedule Booking'),
                onPressed: _submitting ? null : _confirmBooking,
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
