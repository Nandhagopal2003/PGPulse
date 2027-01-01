import 'package:pgpulse/data/models/booking.dart';
import 'package:pgpulse/data/models/enums.dart';

DateTime chargesBillingMonth(DateTime date) =>
    DateTime(date.year, date.month - 1);

DateTime nextChargesMonth(DateTime date) => DateTime(date.year, date.month + 1);

DateTime chargesPaymentStart(DateTime billingMonth) {
  final paymentMonth = nextChargesMonth(billingMonth);
  return DateTime(paymentMonth.year, paymentMonth.month, 5);
}

DateTime chargesPaymentDeadline(DateTime billingMonth) {
  final paymentMonth = nextChargesMonth(billingMonth);
  return DateTime(paymentMonth.year, paymentMonth.month, 10);
}

const monthlyPlatformSubscription = 999;

enum OwnerChargeStatus { upcoming, paymentDue, overdue }

extension OwnerChargeStatusX on OwnerChargeStatus {
  String get label => switch (this) {
    OwnerChargeStatus.upcoming => 'Upcoming',
    OwnerChargeStatus.paymentDue => 'Payment Due',
    OwnerChargeStatus.overdue => 'Overdue',
  };
}

OwnerChargeStatus ownerChargeStatus({
  required DateTime today,
  required DateTime billingMonth,
}) {
  final day = DateTime(today.year, today.month, today.day);
  final start = chargesPaymentStart(billingMonth);
  final deadline = chargesPaymentDeadline(billingMonth);
  if (day.isBefore(start)) {
    return OwnerChargeStatus.upcoming;
  }
  if (day.isAfter(deadline)) {
    return OwnerChargeStatus.overdue;
  }
  return OwnerChargeStatus.paymentDue;
}

String? ownerChargeReminderMessage({
  required DateTime today,
  required bool isPaid,
}) {
  if (isPaid) {
    return null;
  }
  return switch (today.day) {
    5 =>
      'Your ColivPulse monthly charges are ready. Please complete your payment.',
    8 => 'Reminder: Your ColivPulse payment is still pending.',
    10 => 'Final reminder: Please complete your ColivPulse payment today.',
    _ when today.day > 10 =>
      'Your ColivPulse charges are overdue. Please complete your payment.',
    _ => null,
  };
}

List<Booking> successfulBookingsForMonth({
  required List<Booking> bookings,
  required Set<String> ownerPgIds,
  required DateTime month,
}) {
  final uniqueIds = <String>{};
  final successful = <Booking>[];
  for (final booking in bookings) {
    final createdAt = booking.createdAt;
    if (createdAt == null ||
        !ownerPgIds.contains(booking.pgId) ||
        !booking.id.startsWith('PGP-') ||
        booking.status != BookingStatus.confirmed ||
        createdAt.year != month.year ||
        createdAt.month != month.month ||
        !uniqueIds.add(booking.id)) {
      continue;
    }
    successful.add(booking);
  }
  return successful;
}

class OwnerChargeSummary {
  const OwnerChargeSummary({
    required this.billingMonth,
    required this.bookingCount,
    required this.bookingValue,
  });

  final DateTime billingMonth;
  final int bookingCount;
  final int bookingValue;

  int get subscription => monthlyPlatformSubscription;
  int get commission => (bookingValue / 100).round();
  int get totalPayable => subscription + commission;
}

OwnerChargeSummary calculateOwnerChargeSummary({
  required List<Booking> bookings,
  required Set<String> ownerPgIds,
  required DateTime billingMonth,
}) {
  final successful = successfulBookingsForMonth(
    bookings: bookings,
    ownerPgIds: ownerPgIds,
    month: billingMonth,
  );
  return OwnerChargeSummary(
    billingMonth: DateTime(billingMonth.year, billingMonth.month),
    bookingCount: successful.length,
    bookingValue: successful.fold<int>(
      0,
      (total, booking) => total + (booking.bookingAmount ?? booking.total),
    ),
  );
}
