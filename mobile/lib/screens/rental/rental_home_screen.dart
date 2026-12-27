import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../data/rental_mock_data.dart';
import '../../services/farmer_api_service.dart';
import '../../services/farmer_speech_service.dart';
import '../../services/farmer_voice_router.dart';
import '../../widgets/rental/voice_command_sheet.dart';
import '../../services/draft_store.dart';
import '../../theme/app_theme.dart';
import '../../widgets/rental/category_chip.dart';
import '../../widgets/rental/equipment_card.dart';
import '../../widgets/rental/info_card.dart';
import '../../widgets/rental/rental_bottom_nav.dart';
import '../../widgets/rental/rental_header.dart';
import 'equipment_details_screen.dart';

class RentalHomeScreen extends StatefulWidget {
  final bool isHindi;
  final VoidCallback onToggleLanguage;
  final VoidCallback? onOpenOperatorMode;
  final FarmerSession? farmerSession;
  final VoidCallback? onSignOut;
  final FarmerApiService? farmerApiService;
  final FarmerSpeechService? speechService;

  const RentalHomeScreen({
    super.key,
    required this.isHindi,
    required this.onToggleLanguage,
    this.onOpenOperatorMode,
    this.farmerSession,
    this.onSignOut,
    this.farmerApiService,
    this.speechService,
  });

  @override
  State<RentalHomeScreen> createState() => _RentalHomeScreenState();
}

class _RentalHomeScreenState extends State<RentalHomeScreen> {
  final TextEditingController _searchCtrl = TextEditingController();
  final PageController _offerPageCtrl = PageController();
  int _navIndex = 0;
  int _offerIndex = 0;
  String? _selectedCategory;
  String _searchQuery = '';
  late final FarmerApiService _apiService;
  late final FarmerSpeechService _speechService;
  List<FarmerBookingModel> _remoteBookings = const [];
  List<RentalEquipment> _fleet = [];
  String _summary = 'Loading fleet…';
  Future<void> _loadFleet(String token) async {
    try {
      final data = await _apiService.fetchFleet(token);
      final items = [
        for (final row in data['items'])
          RentalEquipment.live(
            row,
            (data['acresPerBigha'] as num?)?.toDouble(),
          ),
      ];
      if (mounted) {
        setState(() {
          _fleet = items;
          _summary = "${data['operators']} active operators · Ready / total";
        });
      }
    } catch (_) {
      if (mounted) setState(() => _summary = 'Fleet unavailable · Retry');
    }
  }

  bool _loadingBookings = false;
  String? _bookingsError;

  @override
  void initState() {
    super.initState();
    _apiService = widget.farmerApiService ?? FarmerApiService();
    _speechService = widget.speechService ?? DeviceFarmerSpeechService();
    if (widget.farmerSession?.sessionToken != null) {
      _loadBookings();
    }
  }

  Widget _latestBooking(FarmerBookingModel booking, bool h) {
    final status = switch (booking.status) {
      'requested' => h ? 'प्रतीक्षा सूची' : 'Waitlisted',
      'pending' => h ? 'मंज़ूरी बाकी है' : 'Pending approval',
      'approved' => h ? 'बुकिंग पक्की है' : 'Approved',
      _ => booking.status.replaceAll('_', ' '),
    };
    final start = booking.requestedSlotStart;
    final duration = booking.requestedSlotEnd.difference(start);
    final date = MaterialLocalizations.of(context).formatMediumDate(start);
    final time = TimeOfDay.fromDateTime(start).format(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppTheme.gutter),
      child: InfoCard(
        child: ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(
            LucideIcons.tractor,
            color: AppTheme.primaryGreen,
          ),
          title: Text(
            booking.serviceName,
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
          subtitle: Text(
            '$date · $time · ${duration.inMinutes / 60} h\n'
            '${booking.areaAcres} ${h ? "एकड़" : "acres"} · ${booking.village}\n'
            '${booking.bookingCode} · $status',
          ),
          trailing: const Icon(Icons.chevron_right),
          onTap: () {
            setState(() => _navIndex = 2);
            _loadBookings();
          },
        ),
      ),
    );
  }

  Future<void> _loadBookings() async {
    final token = widget.farmerSession?.sessionToken;
    if (token == null || token.isEmpty) return;
    setState(() {
      _loadingBookings = true;
      _bookingsError = null;
    });
    try {
      _loadFleet(token);
      final rows = await _apiService.fetchBookings(token);
      if (mounted) setState(() => _remoteBookings = rows);
    } on FarmerApiException catch (e) {
      if (mounted) setState(() => _bookingsError = e.message);
    } catch (e) {
      if (mounted) setState(() => _bookingsError = '$e');
    } finally {
      if (mounted) setState(() => _loadingBookings = false);
    }
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    _offerPageCtrl.dispose();
    super.dispose();
  }

  List<RentalEquipment> get _filteredEquipment {
    return (widget.farmerSession?.sessionToken == null
            ? RentalMockData.equipmentList
            : _fleet)
        .where((e) {
          final matchesCat =
              _selectedCategory == null || e.categoryId == _selectedCategory;
          final q = _searchQuery.trim().toLowerCase();
          final matchesSearch =
              q.isEmpty ||
              e.name.toLowerCase().contains(q) ||
              e.categoryId.toLowerCase().contains(q);
          return matchesCat && matchesSearch;
        })
        .toList();
  }

  Future<void> _openEquipment(RentalEquipment equipment) async {
    final createdBooking = await Navigator.of(context)
        .push<RentalBookingRecord>(
          MaterialPageRoute(
            builder: (_) => EquipmentDetailsScreen(
              equipment: equipment,
              isHindi: widget.isHindi,
              farmerSession: widget.farmerSession,
              farmerApiService: _apiService,
            ),
          ),
        );
    if (createdBooking != null && mounted) {
      setState(() => _navIndex = 2);
      await _loadBookings();
    }
  }

  void _openVoiceSheet() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => VoiceCommandSheet(
        isHindi: widget.isHindi,
        speechService: _speechService,
        onNavigate: _handleVoiceNavigation,
        onBrowseEquipment: () => setState(() {
          _selectedCategory = null;
          _searchQuery = '';
          _searchCtrl.clear();
          _navIndex = 1;
        }),
      ),
    );
  }

  void _handleVoiceNavigation(VoiceNavigationResult result) {
    switch (result.intent) {
      case VoiceIntentType.openEquipmentDetails:
        if (result.equipment != null) {
          _openEquipment(result.equipment!);
        }
      case VoiceIntentType.openCategoryList:
        setState(() {
          _selectedCategory = result.categoryId;
          _searchQuery = '';
          _searchCtrl.clear();
          _navIndex = 1;
        });
      case VoiceIntentType.openMyBookings:
        setState(() => _navIndex = 2);
        _loadBookings();
      case VoiceIntentType.needsClarification:
      case VoiceIntentType.unsupported:
      case VoiceIntentType.noMatch:
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final h = widget.isHindi;
    return Scaffold(
      backgroundColor: AppTheme.background,
      body: SafeArea(bottom: false, child: _buildTabBody(h)),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _openVoiceSheet,
        backgroundColor: AppTheme.primaryGreen,
        foregroundColor: Colors.white,
        icon: const Icon(LucideIcons.mic),
        label: Text(
          h ? 'बोलें' : 'Voice',
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
      bottomNavigationBar: RentalBottomNav(
        currentIndex: _navIndex,
        isHindi: h,
        onTap: (i) {
          setState(() => _navIndex = i);
          if (i == 2) _loadBookings();
        },
      ),
    );
  }

  Widget _buildTabBody(bool h) {
    switch (_navIndex) {
      case 1:
        return _buildExploreTab(h);
      case 2:
        return _buildBookingsTab(h);
      case 3:
        return _buildProfileTab(h);
      default:
        return _buildHomeTab(h);
    }
  }

  Widget _buildHomeTab(bool h) {
    final items = _filteredEquipment;
    return Column(
      children: [
        RentalHeader(
          title: 'Dharti Rental',
          location: (widget.farmerSession?.village.isNotEmpty ?? false)
              ? widget.farmerSession!.village
              : RentalMockData.defaultLocation,
          isHindi: h,
          darkHero: true,
          heroImageAsset: 'assets/images/hero_tractor.jpg',
          onToggleLanguage: widget.onToggleLanguage,
          onVoiceTap: _openVoiceSheet,
          searchController: _searchCtrl,
          onSearchChanged: (v) => setState(() => _searchQuery = v),
          onBellTap: () {
            if (widget.farmerSession?.sessionToken != null) {
              setState(() => _navIndex = 2);
              _loadBookings();
              return;
            }
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  widget.farmerSession?.sessionToken != null
                      ? 'My Bookings · मेरी बुकिंग'
                      : h
                      ? 'कोई नई सूचना नहीं है।'
                      : 'Booking #DR-89021 is En Route to your farm.',
                ),
              ),
            );
          },
        ),
        Expanded(
          child: ListView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: const EdgeInsets.only(bottom: AppTheme.fabClearance),
            children: [
              const SizedBox(height: AppTheme.space16),
              if (_remoteBookings.isNotEmpty)
                _latestBooking(_remoteBookings.first, h)
              else if (_bookingsError != null)
                TextButton.icon(
                  onPressed: _loadBookings,
                  icon: const Icon(Icons.refresh),
                  label: Text(
                    h ? 'बुकिंग दोबारा लोड करें' : 'Retry loading bookings',
                  ),
                ),
              if (widget.farmerSession?.sessionToken != null)
                ListTile(
                  title: Text(_summary),
                  trailing: const Icon(Icons.refresh),
                  onTap: _loadBookings,
                ),
              // Browse Categories (equipment-led pill chips)
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppTheme.gutter,
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Flexible(
                      child: Text(
                        h ? 'श्रेणियाँ देखें' : 'Browse Categories',
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: AppTheme.textPrimary,
                        ),
                      ),
                    ),
                    if (_selectedCategory != null)
                      TextButton(
                        onPressed: () =>
                            setState(() => _selectedCategory = null),
                        child: Text(h ? 'सभी देखें' : 'Show All'),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: AppTheme.space8),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(
                  horizontal: AppTheme.gutter,
                ),
                child: Row(
                  children: List.generate(RentalMockData.categories.length, (
                    index,
                  ) {
                    final cat = RentalMockData.categories[index];
                    final selected = _selectedCategory == cat.id;
                    return Padding(
                      padding: EdgeInsets.only(
                        right: index == RentalMockData.categories.length - 1
                            ? 0
                            : AppTheme.space8,
                      ),
                      child: CategoryChip(
                        category: cat,
                        selected: selected,
                        isHindi: h,
                        onTap: () => setState(() {
                          _selectedCategory = selected ? null : cat.id;
                        }),
                      ),
                    );
                  }),
                ),
              ),
              const SizedBox(height: AppTheme.space20),
              // Popular Near You
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppTheme.gutter,
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Flexible(
                      child: Text(
                        h ? 'आपके पास लोकप्रिय' : 'Popular Near You',
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: AppTheme.textPrimary,
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: () => setState(() => _navIndex = 1),
                      child: Text(h ? 'सभी देखें' : 'See All'),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppTheme.space8),
              if (items.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(AppTheme.gutter),
                  child: InfoCard(
                    child: Column(
                      children: [
                        const Icon(
                          LucideIcons.searchX,
                          size: 36,
                          color: AppTheme.textSecondary,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          h
                              ? 'इस खोज या श्रेणी में कोई उपकरण नहीं मिला।'
                              : 'No equipment matched your filter.',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: AppTheme.textSecondary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 12),
                        OutlinedButton(
                          onPressed: () => setState(() {
                            _selectedCategory = null;
                            _searchQuery = '';
                            _searchCtrl.clear();
                          }),
                          child: Text(h ? 'फ़िल्टर हटाएँ' : 'Reset Filters'),
                        ),
                      ],
                    ),
                  ),
                )
              else
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppTheme.gutter,
                  ),
                  child: IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: List.generate(items.length, (index) {
                        return Padding(
                          padding: EdgeInsets.only(
                            right: index == items.length - 1
                                ? 0
                                : AppTheme.space12,
                          ),
                          child: EquipmentCard(
                            equipment: items[index],
                            isHindi: h,
                            onTap: () => _openEquipment(items[index]),
                          ),
                        );
                      }),
                    ),
                  ),
                ),
              const SizedBox(height: AppTheme.space20),
              if (widget.farmerSession?.sessionToken == null) ...[
                // Seasonal offer banner (compact, below primary equipment discovery)
                SizedBox(
                  height: 118,
                  child: PageView.builder(
                    controller: _offerPageCtrl,
                    itemCount: RentalMockData.offers.length,
                    onPageChanged: (i) => setState(() => _offerIndex = i),
                    itemBuilder: (context, index) {
                      final offer = RentalMockData.offers[index];
                      return Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppTheme.gutter,
                        ),
                        child: _OfferBannerCard(offer: offer, isHindi: h),
                      );
                    },
                  ),
                ),
                const SizedBox(height: AppTheme.space8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: List.generate(RentalMockData.offers.length, (i) {
                    final active = i == _offerIndex;
                    return AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      width: active ? 18 : 6,
                      height: 6,
                      margin: const EdgeInsets.symmetric(horizontal: 3),
                      decoration: BoxDecoration(
                        color: active ? AppTheme.primaryGreen : AppTheme.border,
                        borderRadius: BorderRadius.circular(3),
                      ),
                    );
                  }),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildExploreTab(bool h) {
    final items = _filteredEquipment;
    return Column(
      children: [
        RentalHeader(
          title: h ? 'उपकरण खोजें' : 'Explore Equipment',
          location: (widget.farmerSession?.village.isNotEmpty ?? false)
              ? widget.farmerSession!.village
              : RentalMockData.defaultLocation,
          isHindi: h,
          darkHero: true,
          onToggleLanguage: widget.onToggleLanguage,
          onVoiceTap: _openVoiceSheet,
          searchController: _searchCtrl,
          onSearchChanged: (v) => setState(() => _searchQuery = v),
        ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(
            AppTheme.gutter,
            AppTheme.space12,
            AppTheme.gutter,
            AppTheme.space4,
          ),
          child: Row(
            children: List.generate(RentalMockData.categories.length, (index) {
              final cat = RentalMockData.categories[index];
              final selected = _selectedCategory == cat.id;
              return Padding(
                padding: EdgeInsets.only(
                  right: index == RentalMockData.categories.length - 1
                      ? 0
                      : AppTheme.space8,
                ),
                child: CategoryChip(
                  category: cat,
                  selected: selected,
                  isHindi: h,
                  onTap: () => setState(() {
                    _selectedCategory = selected ? null : cat.id;
                  }),
                ),
              );
            }),
          ),
        ),
        Expanded(
          child: items.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(AppTheme.gutter),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          LucideIcons.searchX,
                          size: 44,
                          color: AppTheme.textSecondary,
                        ),
                        const SizedBox(height: 10),
                        Text(
                          h
                              ? 'इस खोज में कोई उपकरण नहीं मिला।'
                              : 'No equipment matched your filter.',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: AppTheme.textSecondary,
                          ),
                        ),
                        const SizedBox(height: 14),
                        OutlinedButton(
                          onPressed: () => setState(() {
                            _selectedCategory = null;
                            _searchQuery = '';
                            _searchCtrl.clear();
                          }),
                          child: Text(h ? 'फ़िल्टर हटाएँ' : 'Clear Filters'),
                        ),
                      ],
                    ),
                  ),
                )
              : ListView.separated(
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  padding: const EdgeInsets.fromLTRB(
                    AppTheme.gutter,
                    AppTheme.space12,
                    AppTheme.gutter,
                    AppTheme.fabClearance,
                  ),
                  itemCount: items.length,
                  separatorBuilder: (_, _) =>
                      const SizedBox(height: AppTheme.space12),
                  itemBuilder: (context, i) => EquipmentListCard(
                    equipment: items[i],
                    isHindi: h,
                    onTap: () => _openEquipment(items[i]),
                  ),
                ),
        ),
      ],
    );
  }

  Widget _buildBookingsTab(bool h) {
    return Column(
      children: [
        RentalHeader(
          title: h ? 'मेरी बुकिंग' : 'My Bookings',
          isHindi: h,
          darkHero: false,
        ),
        Expanded(
          child: _loadingBookings
              ? const Center(child: CircularProgressIndicator())
              : _bookingsError != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          LucideIcons.cloudOff,
                          size: 44,
                          color: AppTheme.dangerRed,
                        ),
                        const SizedBox(height: 10),
                        Text(
                          _bookingsError!,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: AppTheme.dangerRed,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 14),
                        ElevatedButton.icon(
                          onPressed: _loadBookings,
                          icon: const Icon(Icons.refresh),
                          label: Text(h ? 'पुनः प्रयास करें' : 'Retry'),
                        ),
                      ],
                    ),
                  ),
                )
              : _remoteBookings.isEmpty
              ? RefreshIndicator(
                  onRefresh: _loadBookings,
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(
                      AppTheme.gutter,
                      AppTheme.space24,
                      AppTheme.gutter,
                      AppTheme.fabClearance,
                    ),
                    children: [
                      const SizedBox(height: 48),
                      const Icon(
                        LucideIcons.calendarCheck,
                        size: 52,
                        color: AppTheme.textSecondary,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        h
                            ? 'अभी तक कोई बुकिंग नहीं है।'
                            : 'No bookings yet. Rent equipment to create one.',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 15,
                          color: AppTheme.textSecondary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 16),
                      Center(
                        child: FilledButton.icon(
                          onPressed: () => setState(() => _navIndex = 1),
                          icon: const Icon(LucideIcons.search, size: 18),
                          label: Text(h ? 'उपकरण देखें' : 'Browse Equipment'),
                        ),
                      ),
                    ],
                  ),
                )
              : RefreshIndicator(
                  onRefresh: _loadBookings,
                  child: ListView.separated(
                    padding: const EdgeInsets.fromLTRB(
                      AppTheme.gutter,
                      AppTheme.space16,
                      AppTheme.gutter,
                      AppTheme.fabClearance,
                    ),
                    itemCount: _remoteBookings.length,
                    separatorBuilder: (_, _) =>
                        const SizedBox(height: AppTheme.space12),
                    itemBuilder: (context, i) {
                      final b = _remoteBookings[i];
                      return InfoCard(
                        child: Row(
                          children: [
                            Container(
                              width: 46,
                              height: 46,
                              decoration: BoxDecoration(
                                color: AppTheme.primaryGreenSoft,
                                borderRadius: BorderRadius.circular(
                                  AppTheme.radiusSm,
                                ),
                              ),
                              child: const Icon(
                                LucideIcons.truck,
                                color: AppTheme.primaryGreen,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '${b.serviceName} • ${b.bookingCode}',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 14.5,
                                    ),
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    '${b.fieldName}, ${b.village} (${b.areaAcres} ac, ${b.crop})',
                                    style: const TextStyle(
                                      fontSize: 12.5,
                                      color: AppTheme.textSecondary,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    '${b.requestedSlotStart} · ${b.status.toUpperCase()}\n${switch (b.status) {
                                      "approved" => "बुकिंग पक्की है",
                                      "requested" => "प्रतीक्षा सूची",
                                      "pending" => "अनुरोध मिला, मंज़ूरी बाकी है",
                                      _ => "",
                                    }}\n${b.receipt}',
                                    style: const TextStyle(
                                      fontSize: 12,
                                      color: AppTheme.primaryGreen,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
        ),
      ],
    );
  }

  Widget _buildProfileTab(bool h) {
    return Column(
      children: [
        RentalHeader(
          title: h ? 'प्रोफ़ाइल' : 'Profile',
          isHindi: h,
          darkHero: false,
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(
              AppTheme.gutter,
              AppTheme.space16,
              AppTheme.gutter,
              AppTheme.fabClearance,
            ),
            children: [
              InfoCard(
                child: Row(
                  children: [
                    const CircleAvatar(
                      radius: 24,
                      backgroundColor: AppTheme.primaryGreen,
                      child: Icon(LucideIcons.user, color: Colors.white),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            widget.farmerSession?.name.isNotEmpty == true
                                ? widget.farmerSession!.name
                                : (h
                                      ? 'धरती किसान खाता'
                                      : 'Dharti Farmer Account'),
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Text(
                            widget.farmerSession?.village.isNotEmpty == true
                                ? '${widget.farmerSession!.village} • ${widget.farmerSession!.phone}'
                                : RentalMockData.defaultLocation,
                            style: const TextStyle(
                              fontSize: 13,
                              color: AppTheme.textSecondary,
                            ),
                          ),
                          if (widget.farmerSession != null) ...[
                            const SizedBox(height: 6),
                            Chip(
                              label: Text(
                                widget.farmerSession!.verified
                                    ? (h ? 'सत्यापित' : 'Verified')
                                    : (h ? 'असत्यापित' : 'Unverified'),
                              ),
                              backgroundColor: widget.farmerSession!.verified
                                  ? const Color(0xFFECFDF5)
                                  : const Color(0xFFFFFBEB),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              InfoCard(
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(
                    LucideIcons.languages,
                    color: AppTheme.primaryGreen,
                  ),
                  title: Text(
                    h ? 'भाषा (Language)' : 'Language',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: Text(h ? 'हिन्दी' : 'English'),
                  trailing: FilledButton.tonal(
                    onPressed: widget.onToggleLanguage,
                    child: Text(h ? 'English' : 'हिन्दी'),
                  ),
                ),
              ),
              if (widget.onOpenOperatorMode != null) ...[
                const SizedBox(height: 12),
                InfoCard(
                  child: ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(
                      LucideIcons.tractor,
                      color: AppTheme.primaryGreen,
                    ),
                    title: Text(
                      h ? 'ऑपरेटर मॉड्यूल खोलें' : 'Open Operator Module',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    subtitle: Text(
                      h ? 'सौंपे गए काम, डीज़ल और ब्रेकडाउन लॉग' : 'Assigned jobs, meter logs, farmer review & breakdowns',
                    ),
                    trailing: const Icon(LucideIcons.chevronRight),
                    onTap: widget.onOpenOperatorMode,
                  ),
                ),
              ],
              if (widget.onSignOut != null) ...[
                const SizedBox(height: 20),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppTheme.dangerRed,
                    side: const BorderSide(
                      color: AppTheme.dangerRed,
                      width: 1.5,
                    ),
                  ),
                  onPressed: widget.onSignOut,
                  icon: const Icon(LucideIcons.logOut),
                  label: Text(h ? 'लॉगआउट' : 'Sign Out'),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _OfferBannerCard extends StatelessWidget {
  final RentalOffer offer;
  final bool isHindi;

  const _OfferBannerCard({required this.offer, required this.isHindi});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppTheme.radius),
        gradient: const LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: [Color(0xFF164E21), Color(0xFF1F6B2E), Color(0xFF3E7D3B)],
        ),
        boxShadow: AppTheme.softShadow,
      ),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          Expanded(
            flex: 3,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  (isHindi ? offer.titleHi : offer.titleEn).replaceAll(
                    '\n',
                    ' ',
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    height: 1.2,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  isHindi ? offer.highlightHi : offer.highlightEn,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Color(0xFFFDE68A),
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  isHindi ? offer.subtitleHi : offer.subtitleEn,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Color(0xFFE5F2E7),
                    fontSize: 11.5,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Container(
            width: 56,
            height: 56,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(14),
            ),
            child: const Icon(
              LucideIcons.tractor,
              size: 32,
              color: Colors.white,
            ),
          ),
        ],
      ),
    );
  }
}
