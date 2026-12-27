import 'package:flutter/material.dart';

/// Mock catalog, offer, rating, distance, payment, and live tracking data
/// for the Dharti Rental Farmer UI where backend fields are not yet present.
///
/// Equipment IDs, names, and operator details align with the real seeded
/// domain in `SeededOperatorRepository` and `supabase/seed.sql`.
class RentalCategory {
  final String id;
  final String labelEn;
  final String labelHi;
  final Color tint;

  const RentalCategory({
    required this.id,
    required this.labelEn,
    required this.labelHi,
    required this.tint,
  });
}

class RentalOffer {
  final String titleEn;
  final String titleHi;
  final String highlightEn;
  final String highlightHi;
  final String subtitleEn;
  final String subtitleHi;
  final String code;

  const RentalOffer({
    required this.titleEn,
    required this.titleHi,
    required this.highlightEn,
    required this.highlightHi,
    required this.subtitleEn,
    required this.subtitleHi,
    required this.code,
  });
}

class EquipmentSpec {
  final String label;
  final String iconKey; // 'gauge' | 'settings' | 'user' | 'fuel'

  const EquipmentSpec({required this.label, required this.iconKey});
}

class RentalEquipment {
  final String id;
  final String serviceCode;
  final String categoryId;
  final String name;
  final String subtitleEn;
  final String subtitleHi;
  final double rating;
  final int reviewCount;
  final int hourlyRateInr;
  final int dailyRateInr;
  final double distanceKm;
  final bool withOperator;
  final String descriptionEn;
  final String descriptionHi;
  final String operatorName;
  final double operatorRating;
  final String operatorExperience;
  final String operatorPhone;
  final String imageUrl;
  final List<EquipmentSpec> specs;

  final String? unit;
  final double? bigha;
  final int count;
  final int ready;
  String get tariff => '₹$hourlyRateInr/$unit';
  factory RentalEquipment.live(Map row, double? factor) {
    final code = row['code'] as String;
    final (name, category) = switch (code) {
      'ROTAVATOR' => ('Tractor + Rotavator', 'rotavators'),
      'TRACTOR_ONLY' => ('Tractor', 'tractors'),
      'SEED_DRILL' => ('Seed Drill', 'seed_drills'),
      'HARVESTER' => ('Combine Harvester', 'harvesters'),
      'REAPER' => ('Straw Reaper', 'reapers'),
      'PUMP' => ('Water Pump', 'tools'),
      'BATTERY' => ('Battery Sprayer', 'tools'),
      _ => (code, 'other'),
    };
    final daily = row['unit'] == 'per_day';
    final price = (row['rate'] as num).toInt();
    final note = daily
        ? '₹1,000 refundable deposit'
        : code == 'ROTAVATOR'
        ? 'Operator and diesel included'
        : code == 'SEED_DRILL'
        ? 'Includes tractor and operator'
        : 'With operator';
    return RentalEquipment(
      id: code,
      serviceCode: code,
      categoryId: category,
      name: name,
      count: row['count'],
      ready: row['ready'],
      bigha: factor,
      unit: daily
          ? 'day'
          : row['unit'] == 'per_acre'
          ? 'acre'
          : 'hr',
      hourlyRateInr: price,
      dailyRateInr: price,
      subtitleEn: note,
      subtitleHi: note,
      descriptionEn: 'Subject to slot approval',
      descriptionHi: 'समय की मंज़ूरी बाकी है',
      rating: 0,
      reviewCount: 0,
      distanceKm: 0,
      withOperator: !daily,
      operatorName: 'Pending',
      operatorRating: 0,
      operatorExperience: '',
      operatorPhone: '',
      imageUrl: '',
      specs: const [],
    );
  }
  const RentalEquipment({
    this.unit,
    this.bigha,
    this.count = 0,
    this.ready = 0,
    required this.id,
    required this.serviceCode,
    required this.categoryId,
    required this.name,
    required this.subtitleEn,
    required this.subtitleHi,
    required this.rating,
    required this.reviewCount,
    required this.hourlyRateInr,
    required this.dailyRateInr,
    required this.distanceKm,
    required this.withOperator,
    required this.descriptionEn,
    required this.descriptionHi,
    required this.operatorName,
    required this.operatorRating,
    required this.operatorExperience,
    required this.operatorPhone,
    required this.imageUrl,
    required this.specs,
  });
}

class RentalBookingRecord {
  final String bookingId;
  final RentalEquipment equipment;
  final DateTime startDate;
  final DateTime endDate;
  final String farmLocation;
  final String paymentMethod;
  final int deliveryFeeInr;
  final int totalPayableInr;
  final int etaMinutes;
  final double etaDistanceKm;
  final int
  activeStepIndex; // 0: Confirmed, 1: Dispatched, 2: Working, 3: Completed

  const RentalBookingRecord({
    required this.bookingId,
    required this.equipment,
    required this.startDate,
    required this.endDate,
    required this.farmLocation,
    required this.paymentMethod,
    required this.deliveryFeeInr,
    required this.totalPayableInr,
    required this.etaMinutes,
    required this.etaDistanceKm,
    required this.activeStepIndex,
  });

  int get days => endDate.difference(startDate).inDays + 1;
}

class RentalMockData {
  static const String defaultLocation = 'Anand, Gujarat';

  static const List<String> savedFarmLocations = [
    'Plot No. 42, Ramgarh, Anand',
    'East Canal Plot, Kheda Kala',
    'Boring Well Field, Pipariya',
    'Highway South Block, Sehore Road',
  ];

  static const List<RentalCategory> categories = [
    RentalCategory(
      id: 'tools',
      labelEn: 'Small Tools',
      labelHi: 'उपकरण',
      tint: Color(0xFFE8F5E9),
    ),
    RentalCategory(
      id: 'reapers',
      labelEn: 'Reapers',
      labelHi: 'रीपर',
      tint: Color(0xFFFFF8E1),
    ),
    RentalCategory(
      id: 'tractors',
      labelEn: 'Tractors',
      labelHi: 'ट्रैक्टर',
      tint: Color(0xFFE8F5E9),
    ),
    RentalCategory(
      id: 'harvesters',
      labelEn: 'Harvesters',
      labelHi: 'हार्वेस्टर',
      tint: Color(0xFFFFF8E1),
    ),
    RentalCategory(
      id: 'rotavators',
      labelEn: 'Rotavators',
      labelHi: 'रोटावेटर',
      tint: Color(0xFFFCE4EC),
    ),
    RentalCategory(
      id: 'cultivators',
      labelEn: 'Cultivators',
      labelHi: 'कल्टीवेटर',
      tint: Color(0xFFE3F2FD),
    ),
    RentalCategory(
      id: 'seed_drills',
      labelEn: 'Seed Drills',
      labelHi: 'सीड ड्रिल',
      tint: Color(0xFFFFF3E0),
    ),
    RentalCategory(
      id: 'sprayers',
      labelEn: 'Sprayers',
      labelHi: 'स्प्रेयर',
      tint: Color(0xFFEDE7F6),
    ),
  ];

  static const List<RentalOffer> offers = [
    RentalOffer(
      titleEn: 'Monsoon Sowing\nSpecial',
      titleHi: 'मानसून बुवाई\nस्पेशल',
      highlightEn: 'Flat 15% Off',
      highlightHi: 'सीधे 15% छूट',
      subtitleEn: 'on Tractors | Code: KISAN15',
      subtitleHi: 'ट्रैक्टर पर | कोड: KISAN15',
      code: 'KISAN15',
    ),
    RentalOffer(
      titleEn: 'Harvest Season\nCombo',
      titleHi: 'कटाई सीजन\nकॉम्बो',
      highlightEn: 'Save ₹500',
      highlightHi: '₹500 बचाएं',
      subtitleEn: 'on Harvesters | Code: HARVEST500',
      subtitleHi: 'हार्वेस्टर पर | कोड: HARVEST500',
      code: 'HARVEST500',
    ),
    RentalOffer(
      titleEn: 'Zero Delivery\nFee',
      titleHi: 'मुफ्त डिलीवरी\nऑफर',
      highlightEn: 'Free Pickup',
      highlightHi: 'मुफ्त पिकअप',
      subtitleEn: 'within 5 km | Code: DHARTI0',
      subtitleHi: '5 किमी तक | कोड: DHARTI0',
      code: 'DHARTI0',
    ),
  ];

  static const List<RentalEquipment> equipmentList = [
    RentalEquipment(
      id: '44444444-4444-4444-4444-444444444401',
      serviceCode: 'TRACTOR_ONLY',
      categoryId: 'tractors',
      name: 'Mahindra Arjun 555 DI (50 HP)',
      subtitleEn: 'Includes Experienced Operator • Fuel option available',
      subtitleHi: 'अनुभवी ऑपरेटर सहित • डीज़ल विकल्प उपलब्ध',
      rating: 4.8,
      reviewCount: 120,
      hourlyRateInr: 450,
      dailyRateInr: 3500,
      distanceKm: 1.5,
      withOperator: true,
      descriptionEn: 'Best for deep tilling, sowing, and heavy haulage. Comes with a trained local operator.',
      descriptionHi: 'गहरी जुताई, बुवाई और भारी ढुलाई के लिए उत्तम। प्रशिक्षित स्थानीय ऑपरेटर के साथ।',
      operatorName: 'Ramesh Kumar',
      operatorRating: 4.9,
      operatorExperience: '5+ yrs experience',
      operatorPhone: '+919826011101',
      imageUrl: 'assets/tractor_mahindra',
      specs: [
        EquipmentSpec(label: '50 HP Power', iconKey: 'gauge'),
        EquipmentSpec(label: '4WD Drive', iconKey: 'settings'),
        EquipmentSpec(label: 'Operator\nIncluded', iconKey: 'user'),
        EquipmentSpec(label: 'Fuel: Diesel', iconKey: 'fuel'),
      ],
    ),
    RentalEquipment(
      id: '44444444-4444-4444-4444-444444444403',
      serviceCode: 'TRACTOR_ONLY',
      categoryId: 'tractors',
      name: 'John Deere 5050 D (50 HP)',
      subtitleEn: 'Includes Experienced Operator • Fuel option available',
      subtitleHi: 'अनुभवी ऑपरेटर सहित • डीज़ल विकल्प उपलब्ध',
      rating: 4.8,
      reviewCount: 120,
      hourlyRateInr: 450,
      dailyRateInr: 3500,
      distanceKm: 1.5,
      withOperator: true,
      descriptionEn: 'High-torque 50 HP tractor ideal for rotavator and seed drill operations in wet or dry soil.',
      descriptionHi: 'रोटावेटर और सीड ड्रिल के लिए शक्तिशाली 50 HP ट्रैक्टर।',
      operatorName: 'Ramesh Yadav',
      operatorRating: 4.9,
      operatorExperience: '6+ yrs experience',
      operatorPhone: '+919826011101',
      imageUrl: 'assets/tractor_jd',
      specs: [
        EquipmentSpec(label: '50 HP Power', iconKey: 'gauge'),
        EquipmentSpec(label: '2WD / Dual', iconKey: 'settings'),
        EquipmentSpec(label: 'Operator\nIncluded', iconKey: 'user'),
        EquipmentSpec(label: 'Fuel: Diesel', iconKey: 'fuel'),
      ],
    ),
    RentalEquipment(
      id: '44444444-4444-4444-4444-444444444402',
      serviceCode: 'ROTAVATOR',
      categoryId: 'rotavators',
      name: 'Shaktiman Rotavator 7ft',
      subtitleEn: 'Includes Tractor Hookup • Per Hour Billing',
      subtitleHi: 'ट्रैक्टर हुकअप सहित • प्रति घंटा बिलिंग',
      rating: 4.7,
      reviewCount: 84,
      hourlyRateInr: 420,
      dailyRateInr: 3200,
      distanceKm: 2.1,
      withOperator: true,
      descriptionEn: 'Heavy-duty 7ft L-blade rotavator for fine seedbed preparation in single pass.',
      descriptionHi:
          'एक ही बार में बारीक मिट्टी तैयार करने के लिए 7 फीट रोटावेटर।',
      operatorName: 'Suresh Patel',
      operatorRating: 4.7,
      operatorExperience: '4+ yrs experience',
      operatorPhone: '+919826011102',
      imageUrl: 'assets/rotavator',
      specs: [
        EquipmentSpec(label: '7 ft Width', iconKey: 'gauge'),
        EquipmentSpec(label: '48 Blades', iconKey: 'settings'),
        EquipmentSpec(label: 'Operator\nIncluded', iconKey: 'user'),
        EquipmentSpec(label: 'PTO Driven', iconKey: 'fuel'),
      ],
    ),
    RentalEquipment(
      id: '44444444-4444-4444-4444-444444444405',
      serviceCode: 'HARVESTER',
      categoryId: 'harvesters',
      name: 'Kartar 4000 Combine Harvester',
      subtitleEn: 'Trained Operator • Wheat & Paddy Ready',
      subtitleHi: 'प्रशिक्षित ऑपरेटर • गेहूँ और धान के लिए',
      rating: 4.9,
      reviewCount: 96,
      hourlyRateInr: 1200,
      dailyRateInr: 9500,
      distanceKm: 3.2,
      withOperator: true,
      descriptionEn: 'Self-propelled combine harvester with low grain loss and high daily acreage output.',
      descriptionHi: 'कम दाने के नुकसान और तेज़ कटाई के लिए कंबाइन हार्वेस्टर।',
      operatorName: 'Ramesh Kumar',
      operatorRating: 4.9,
      operatorExperience: '5+ yrs experience',
      operatorPhone: '+919826011101',
      imageUrl: 'assets/harvester',
      specs: [
        EquipmentSpec(label: '101 HP Engine', iconKey: 'gauge'),
        EquipmentSpec(label: '14 ft Cutter', iconKey: 'settings'),
        EquipmentSpec(label: 'Operator\nIncluded', iconKey: 'user'),
        EquipmentSpec(label: 'Fuel: Diesel', iconKey: 'fuel'),
      ],
    ),
    RentalEquipment(
      id: '44444444-4444-4444-4444-444444444404',
      serviceCode: 'SEED_DRILL',
      categoryId: 'seed_drills',
      name: 'National 9-Tyne Seed Drill',
      subtitleEn: 'Paired with Swaraj 744 FE • Per Acre / Day',
      subtitleHi: 'स्वराज 744 FE के साथ • प्रति एकड़ / दिन',
      rating: 4.6,
      reviewCount: 52,
      hourlyRateInr: 380,
      dailyRateInr: 2900,
      distanceKm: 2.8,
      withOperator: true,
      descriptionEn: 'Precision row-to-row sowing with fertilizer box attachment for wheat, soybean, and gram.',
      descriptionHi:
          'गेहूँ, सोयाबीन और चने की सटीक बुवाई के लिए 9-टाइन सीड ड्रिल।',
      operatorName: 'Suresh Patel',
      operatorRating: 4.7,
      operatorExperience: '4+ yrs experience',
      operatorPhone: '+919826011102',
      imageUrl: 'assets/seed_drill',
      specs: [
        EquipmentSpec(label: '9 Tynes', iconKey: 'gauge'),
        EquipmentSpec(label: 'Seed + Fert', iconKey: 'settings'),
        EquipmentSpec(label: 'Operator\nIncluded', iconKey: 'user'),
        EquipmentSpec(label: 'Tractor Pair', iconKey: 'fuel'),
      ],
    ),
  ];

  static final RentalBookingRecord activeSampleBooking = RentalBookingRecord(
    bookingId: '#DR-89021',
    equipment: equipmentList.first,
    startDate: DateTime(2026, 10, 12),
    endDate: DateTime(2026, 10, 14),
    farmLocation: savedFarmLocations.first,
    paymentMethod: 'Cash on Delivery',
    deliveryFeeInr: 500,
    totalPayableInr: 11000,
    etaMinutes: 25,
    etaDistanceKm: 3.2,
    activeStepIndex: 1,
  );
}
