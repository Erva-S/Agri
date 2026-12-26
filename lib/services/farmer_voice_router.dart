import '../data/rental_mock_data.dart';

enum VoiceIntentType {
  /// Exactly one equipment match found — open its EquipmentDetailsScreen.
  openEquipmentDetails,

  /// Multiple matches found (or category match) — open Explore filtered to it.
  openCategoryList,

  /// Open My Bookings tab (`_navIndex = 2`).
  openMyBookings,

  /// Farmer said something generic like "मशीन चाहिए" / "machine chahiye".
  needsClarification,

  /// Known request that the current app/catalogue does not yet support
  /// (e.g., water pump, bills/dues).
  unsupported,

  /// No recognized alias or empty phrase.
  noMatch,
}

class VoiceNavigationResult {
  final VoiceIntentType intent;
  final String recognizedText;
  final String? categoryId;
  final RentalEquipment? equipment;
  final List<RentalEquipment> matches;
  final String messageEn;
  final String messageHi;

  const VoiceNavigationResult({
    required this.intent,
    required this.recognizedText,
    this.categoryId,
    this.equipment,
    this.matches = const [],
    required this.messageEn,
    required this.messageHi,
  });

  String message({required bool isHindi}) => isHindi ? messageHi : messageEn;
}

/// Deterministic, allowlisted voice-intent parser for the Farmer module.
/// Maps English, Hindi (Devanagari), and mixed Hinglish phrases to real
/// catalogue records and existing screens. Never auto-confirms bookings or
/// payments.
class FarmerVoiceRouter {
  const FarmerVoiceRouter._();

  static const List<String> _bookingAliases = [
    'my booking',
    'my bookings',
    'show booking',
    'show bookings',
    'booking status',
    'मेरी बुकिंग',
    'बुकिंग दिखाओ',
    'बुकिंग देखो',
    'बुकिंग बताओ',
    'बुकिंग',
    'meri booking',
    'booking dikhao',
  ];

  static const List<String> _billAliases = [
    'my bill',
    'show bill',
    'bills',
    'dues',
    'khata',
    'payment due',
    'मेरा बिल',
    'बिल दिखाओ',
    'बिल',
    'बकाया',
    'खाता',
    'mera bill',
    'bill dikhao',
  ];

  static const List<String> _waterPumpAliases = [
    'water pump',
    'pump',
    'pani ka pump',
    'paani ka pump',
    'पानी का पंप',
    'पंप',
    'मोटर पंप',
  ];

  static const List<String> _genericMachineAliases = [
    'machine chahiye',
    'equipment chahiye',
    'need a machine',
    'rent a machine',
    'show machine',
    'मशीन चाहिए',
    'मशीन',
    'उपकरण चाहिए',
    'उपकरण',
    'साधन चाहिए',
  ];

  /// Ordered equipment aliases: specific models first, then categories.
  /// Easy to extend as new machines are added to the catalogue.
  static const Map<String, List<String>> _modelAliases = {
    '44444444-4444-4444-4444-444444444401': [
      'mahindra',
      'arjun',
      '555',
      'महिंद्रा',
      'अर्जुन',
    ],
    '44444444-4444-4444-4444-444444444403': [
      'john deere',
      'deere',
      '5050',
      'जॉन डियर',
    ],
    '44444444-4444-4444-4444-444444444402': ['shaktiman', 'शक्तिमान'],
    '44444444-4444-4444-4444-444444444405': ['kartar', '4000', 'करतार'],
    '44444444-4444-4444-4444-444444444404': ['national', 'नेशनल'],
  };

  static const Map<String, List<String>> _categoryAliases = {
    'seed_drills': [
      'seed drill',
      'seeddrill',
      'seeder',
      'sowing machine',
      'सीड ड्रिल',
      'सीडड्रिल',
      'बुवाई मशीन',
      'बोनी मशीन',
      'seed drill chahiye',
    ],
    'harvesters': [
      'harvester',
      'combine harvester',
      'combine',
      'हार्वेस्टर',
      'कंबाइन',
      'कटाई मशीन',
      'harvester dikhao',
    ],
    'rotavators': [
      'rotavator',
      'rotavater',
      'rotovator',
      'रोटावेटर',
      'रोटाभेटर',
    ],
    'cultivators': [
      'cultivator',
      'कल्टीवेटर',
      'जुताई मशीन',
    ],
    'sprayers': [
      'sprayer',
      'spray machine',
      'स्प्रेयर',
      'दवा छिड़कने',
    ],
    'tractors': [
      'tractor',
      'tracter',
      'ट्रैक्टर',
      'ट्रेक्टर',
      'tractor chahiye',
      'tractor kiraye',
    ],
  };

  static bool _matchesAny(String normalized, List<String> aliases) {
    return aliases.any((a) => normalized.contains(a));
  }

  /// Resolves a recognized spoken phrase against the real [catalogue].
  static VoiceNavigationResult resolve(
    String rawText, {
    List<RentalEquipment> catalogue = RentalMockData.equipmentList,
  }) {
    final cleaned = rawText.trim();
    if (cleaned.isEmpty) {
      return const VoiceNavigationResult(
        intent: VoiceIntentType.noMatch,
        recognizedText: '',
        messageEn: "We didn't catch that. Tap the mic and try again.",
        messageHi: 'आवाज़ स्पष्ट नहीं सुनाई दी। माइक दबाकर फिर से बोलें।',
      );
    }

    final text = cleaned.toLowerCase();

    // 1. Allowlisted account screens.
    if (_matchesAny(text, _bookingAliases)) {
      return VoiceNavigationResult(
        intent: VoiceIntentType.openMyBookings,
        recognizedText: cleaned,
        messageEn: 'Opening My Bookings.',
        messageHi: 'आपकी बुकिंग खोल रहे हैं।',
      );
    }

    if (_matchesAny(text, _billAliases)) {
      return VoiceNavigationResult(
        intent: VoiceIntentType.unsupported,
        recognizedText: cleaned,
        messageEn:
            'Bills & dues screen is not available yet. You can check your bookings in My Bookings.',
        messageHi:
            'बिल और बकाया स्क्रीन अभी उपलब्ध नहीं है। आप मेरी बुकिंग देख सकते हैं।',
      );
    }

    // 2. Specific model match (e.g., "Mahindra tractor" → exact item).
    for (final entry in _modelAliases.entries) {
      if (_matchesAny(text, entry.value)) {
        final match = catalogue.where((e) => e.id == entry.key).toList();
        if (match.length == 1) {
          return VoiceNavigationResult(
            intent: VoiceIntentType.openEquipmentDetails,
            recognizedText: cleaned,
            categoryId: match.first.categoryId,
            equipment: match.first,
            matches: match,
            messageEn: 'Opening ${match.first.name}.',
            messageHi: '${match.first.name} खोल रहे हैं।',
          );
        }
      }
    }

    // 3. Water pump (explicitly asked in requirements; not in current catalogue).
    if (_matchesAny(text, _waterPumpAliases)) {
      return VoiceNavigationResult(
        intent: VoiceIntentType.unsupported,
        recognizedText: cleaned,
        messageEn:
            'Water pumps are not in the catalogue right now. Browse available equipment instead.',
        messageHi:
            'पानी का पंप अभी सूची में उपलब्ध नहीं है। कृपया अन्य उपकरण देखें।',
      );
    }

    // 4. Category match against real catalogue records.
    for (final entry in _categoryAliases.entries) {
      if (_matchesAny(text, entry.value)) {
        final matches =
            catalogue.where((e) => e.categoryId == entry.key).toList();
        if (matches.isEmpty) {
          return VoiceNavigationResult(
            intent: VoiceIntentType.unsupported,
            recognizedText: cleaned,
            categoryId: entry.key,
            messageEn:
                'No equipment is currently listed in that category. Browse all equipment instead.',
            messageHi:
                'इस श्रेणी में अभी कोई उपकरण उपलब्ध नहीं है। सभी उपकरण देखें।',
          );
        }
        if (matches.length == 1) {
          return VoiceNavigationResult(
            intent: VoiceIntentType.openEquipmentDetails,
            recognizedText: cleaned,
            categoryId: entry.key,
            equipment: matches.first,
            matches: matches,
            messageEn: 'Opening ${matches.first.name}.',
            messageHi: '${matches.first.name} खोल रहे हैं।',
          );
        }
        return VoiceNavigationResult(
          intent: VoiceIntentType.openCategoryList,
          recognizedText: cleaned,
          categoryId: entry.key,
          matches: matches,
          messageEn:
              'Found ${matches.length} options. Choose the equipment you want.',
          messageHi: '${matches.length} विकल्प मिले। अपनी पसंद का उपकरण चुनें।',
        );
      }
    }

    // 5. Generic phrase like "मशीन चाहिए".
    if (_matchesAny(text, _genericMachineAliases)) {
      return VoiceNavigationResult(
        intent: VoiceIntentType.needsClarification,
        recognizedText: cleaned,
        messageEn:
            'Which equipment do you need? Try saying Tractor, Seed Drill, or Harvester.',
        messageHi:
            'आपको कौन सा उपकरण चाहिए? जैसे ट्रैक्टर, सीड ड्रिल या हार्वेस्टर बोलें।',
      );
    }

    // 6. Unmatched phrase.
    return VoiceNavigationResult(
      intent: VoiceIntentType.noMatch,
      recognizedText: cleaned,
      messageEn:
          'No matching equipment found. Try saying Tractor, Harvester, Seed Drill, or My Bookings.',
      messageHi:
          'कोई मिलता हुआ उपकरण नहीं मिला। ट्रैक्टर, हार्वेस्टर, सीड ड्रिल या मेरी बुकिंग बोलें।',
    );
  }
}
