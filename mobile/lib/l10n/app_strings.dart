import 'package:flutter/widgets.dart';

/// Lightweight English + simple Hindi localization ready for future ARB expansion.
class AppStrings {
  final Locale locale;

  const AppStrings(this.locale);

  bool get isHindi => locale.languageCode == 'hi';

  static AppStrings of(BuildContext context) {
    return Localizations.of<AppStrings>(context, AppStrings) ??
        const AppStrings(Locale('en'));
  }

  static const LocalizationsDelegate<AppStrings> delegate =
      _AppStringsDelegate();

  String t(String en, String hi) => isHindi ? hi : en;

  // App & Auth
  String get appTitle => t('Dharti Operator', 'धरती ऑपरेटर');
  String get signInTitle => t('Operator Sign In', 'ऑपरेटर लॉगिन');
  String get signInSubtitle => t(
    'Sign in with the account created by Dharti Agri staff.',
    'धरती एग्री स्टाफ द्वारा बनाए गए खाते से लॉगिन करें।',
  );
  String get email => t('Email', 'ईमेल');
  String get password => t('Password', 'पासवर्ड');
  String get signIn => t('Sign In', 'लॉगिन करें');
  String get signOut => t('Sign Out', 'लॉगआउट');
  String get demoModeBadge => t('Seeded Demo Mode', 'डेमो डेटा मोड');
  String get liveModeBadge => t('Live Mode', 'लाइव मोड');

  // Navigation
  String get navHome => t('Home', 'होम');
  String get navJobs => t('Jobs', 'काम');
  String get navEarnings => t('Earnings', 'कमाई');
  String get navProfile => t('Profile', 'प्रोफ़ाइल');

  // Tabs
  String get tabToday => t('Due', 'आज तक');
  String get tabUpcoming => t('Upcoming', 'आने वाले');
  String get tabCompleted => t('Completed', 'पूरे हुए');

  // Status labels
  String statusLabel(String status) {
    switch (status) {
      case 'assigned':
        return t('Assigned', 'सौंपा गया');
      case 'in_progress':
        return t('In Progress', 'चालू है');
      case 'awaiting_farmer_confirmation':
        return t('Awaiting Farmer Confirmation', 'किसान पुष्टि बाकी');
      case 'completed':
        return t('Completed', 'पूरा हुआ');
      case 'paused':
        return t('Paused', 'रुका हुआ');
      case 'cancelled':
        return t('Cancelled', 'रद्द');
      default:
        return status;
    }
  }

  String billingUnitLabel(String unit) => unit == 'hourly'
      ? t('Hourly', 'प्रति घंटा')
      : t('Per Acre', 'प्रति एकड़');

  String syncStatusLabel(String state) {
    switch (state) {
      case 'saved':
        return t('Saved', 'सहेजा गया');
      case 'pending':
        return t('Pending', 'बाकी है');
      case 'failed':
        return t('Failed', 'विफल');
      default:
        return state;
    }
  }

  // Common actions
  String get startJob => t('Start Job', 'काम शुरू करें');
  String get logDowntime => t('Log downtime', 'रुकावट दर्ज करें');
  String get logFuel => t('Log diesel', 'डीज़ल भरना दर्ज करें');
  String get finishJob => t('Finish Job', 'काम पूरा करें');
  String get reportBreakdown => t('Report Breakdown', 'खराबी रिपोर्ट करें');
  String get reviewWithFarmer => t('Farmer Review', 'किसान समीक्षा');
  String get callFarmer => t('Call Farmer', 'किसान को कॉल करें');
  String get retry => t('Retry', 'पुनः प्रयास करें');
  String get submit => t('Submit', 'जमा करें');
  String get cancel => t('Cancel', 'रद्द करें');
  String get confirm => t('Confirm Work', 'काम की पुष्टि करें');
  String get requestCorrection => t('Request Correction', 'सुधार मांगें');
  String get takePhoto => t('Take Photo', 'फोटो लें');
  String get choosePhoto => t('Choose from Gallery', 'गैलरी से चुनें');

  // Job detail labels
  String get farmerDetails => t('Farmer Details', 'किसान विवरण');
  String get fieldDetails => t('Field Details', 'खेत विवरण');
  String get equipment => t('Assigned Equipment', 'सौंपी गई मशीनें');
  String get workSummary => t('Work Log', 'काम का विवरण');
  String get scheduledSlot => t('Scheduled Slot', 'निर्धारित समय');
  String get area => t('Area', 'क्षेत्रफल');
  String get acres => t('acres', 'एकड़');
  String get crop => t('Crop', 'फसल');
  String get billingUnit => t('Billing Unit', 'बिलिंग इकाई');
  String get latestMeter => t('Latest Meter', 'अंतिम मीटर रीडिंग');
  String get startMeter => t('Start Hour Meter', 'शुरू मीटर रीडिंग');
  String get endMeter => t('End Hour Meter', 'अंत मीटर रीडिंग');
  String get meterHours => t('Meter Hours', 'मीटर घंटे');
  String get loggedDowntime => t('Logged Downtime', 'दर्ज रुकावट');
  String get billableNote => t(
    'Elapsed time includes pauses. Staff review billable hours separately.',
    'कुल समय में काम रुकने का समय भी शामिल है। बिल के घंटे स्टाफ अलग से जाँचता है।',
  );
  String get breakdownReportedBanner => t(
    'Breakdown reported. Waiting for staff clearance or reassignment.',
    'खराबी रिपोर्ट कर दी गई है। स्टाफ की जांच या री-असाइनमेंट की प्रतीक्षा है।',
  );

  // Farmer review screen
  String get farmerReviewTitle =>
      t('Farmer Review & Confirmation', 'किसान समीक्षा और पुष्टि');
  String get farmerReviewHint => t(
    'Please show this screen to the farmer and confirm the completed work details.',
    'कृपया यह स्क्रीन किसान को दिखाएं और पूरे किए गए काम के विवरण की पुष्टि करें।',
  );
  String get confirmedVersionLabel => t('Revision Version', 'संस्करण');
  String get correctionReasonHint =>
      t('Describe what needs to be corrected', 'क्या सुधार चाहिए लिखें');

  // Empty / Error states
  String get noJobsFound =>
      t('No jobs in this list.', 'इस सूची में कोई काम नहीं है।');
  String get permissionDenied => t(
    'Permission denied. You can only access jobs assigned to your operator account.',
    'अनुमति नहीं है। आप केवल अपने सौंपे गए काम ही देख या बदल सकते हैं।',
  );
  String get loadError => t('Could not load jobs.', 'काम लोड नहीं हो सके।');
}

class _AppStringsDelegate extends LocalizationsDelegate<AppStrings> {
  const _AppStringsDelegate();

  @override
  bool isSupported(Locale locale) =>
      locale.languageCode == 'en' || locale.languageCode == 'hi';

  @override
  Future<AppStrings> load(Locale locale) async => AppStrings(locale);

  @override
  bool shouldReload(covariant LocalizationsDelegate<AppStrings> old) => false;
}
