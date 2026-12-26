/// Mock data for Operator Module fields not yet returned by the backend
/// (online toggle defaults, today's earnings/hours summary, incoming rental
/// request card, checklist labels, weekly bar chart, and bank payout totals).
class OperatorMockData {
  static const String partnerLocation = 'Anand, Gujarat • Partner';
  static const String primaryVehicleName = 'Mahindra Arjun 555 DI';
  static const String primaryVehicleReg = 'GJ-23-AB-4502';

  static const int todayEarningsInr = 1850;
  static const double todayHours = 6.5;
  static const int todayJobsDone = 2;

  static const String incomingRequestDistanceKm = '2.8 km';
  static const String incomingFarmerName = 'Rajesh Patel';
  static const String incomingFarmerLocation = 'Ramgarh, Anand';
  static const String incomingEquipment = 'Tractor + 7-ft Rotavator';
  static const String incomingWork = 'Sowing Prep • 3 Days';
  static const String incomingEarnings = '₹4,800 • Fuel Included';

  static const int hourlyRateEstimateInr = 450;

  static const List<({String day, double value})> weeklyBars = [
    (day: 'Mon', value: 0.42),
    (day: 'Tue', value: 0.72),
    (day: 'Wed', value: 0.56),
    (day: 'Thu', value: 0.64),
    (day: 'Fri', value: 0.88),
    (day: 'Sat', value: 0.68),
    (day: 'Sun', value: 0.78),
  ];

  static const Map<
    String,
    ({int totalInr, double hours, int completed, double rating})
  >
  periodStats = {
    'Today': (totalInr: 1850, hours: 6.5, completed: 2, rating: 4.9),
    'This Week': (totalInr: 12400, hours: 32.5, completed: 12, rating: 4.9),
    'Monthly': (totalInr: 46800, hours: 128.0, completed: 44, rating: 4.9),
  };

  static const int transferredToBankInr = 8500;
  static const int pendingPayoutInr = 3900;

  static const List<({String date, String farmer, String sub, int amountInr})>
  recentHistory = [
    (
      date: 'Oct 12',
      farmer: 'Rajesh Patel',
      sub: '6.5 hrs • ₹2,925',
      amountInr: 2925,
    ),
    (
      date: 'Oct 10',
      farmer: 'Vikram Singh',
      sub: '8.0 hrs • ₹3,600',
      amountInr: 3600,
    ),
    (
      date: 'Oct 08',
      farmer: 'Harpreet S.',
      sub: '12.0 hrs • ₹5,400',
      amountInr: 5400,
    ),
  ];
}
