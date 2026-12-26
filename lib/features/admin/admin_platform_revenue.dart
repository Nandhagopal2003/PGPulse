import 'package:pgpulse/data/models/booking.dart';
import 'package:pgpulse/data/models/pg.dart';
import 'package:pgpulse/features/owner/charges_calculation.dart';
import 'package:pgpulse/features/owner/demo_owner_payments.dart';

enum AdminBillStatus { upcoming, pending, overdue, paid }

extension AdminBillStatusX on AdminBillStatus {
  String get label => switch (this) {
    AdminBillStatus.upcoming => 'Upcoming',
    AdminBillStatus.pending => 'Pending',
    AdminBillStatus.overdue => 'Overdue',
    AdminBillStatus.paid => 'Paid (Demo)',
  };
}

class PgCommissionSummary {
  const PgCommissionSummary({
    required this.pg,
    required this.bookingCount,
    required this.bookingValue,
    required this.commission,
  });

  final Pg pg;
  final int bookingCount;
  final int bookingValue;
  final int commission;
}

class OwnerMonthlyPlatformBill {
  const OwnerMonthlyPlatformBill({
    required this.ownerId,
    required this.ownerName,
    required this.billingMonth,
    required this.pgSummaries,
    required this.payment,
    required this.status,
  });

  final String ownerId;
  final String ownerName;
  final DateTime billingMonth;
  final List<PgCommissionSummary> pgSummaries;
  final DemoOwnerPayment? payment;
  final AdminBillStatus status;

  int get subscription => monthlyPlatformSubscription;
  int get bookingCount =>
      pgSummaries.fold(0, (total, pg) => total + pg.bookingCount);
  int get bookingValue =>
      pgSummaries.fold(0, (total, pg) => total + pg.bookingValue);
  int get commission =>
      pgSummaries.fold(0, (total, pg) => total + pg.commission);
  int get totalPayable => subscription + commission;
  int get amountReceived =>
      payment?.status == DemoPaymentStatus.successful ? payment!.amount : 0;
  bool get hasFailedAttempt => payment?.status == DemoPaymentStatus.failed;
  List<Pg> get pgs => pgSummaries.map((summary) => summary.pg).toList();
}

List<OwnerMonthlyPlatformBill> buildOwnerMonthlyPlatformBills({
  required List<Pg> pgs,
  required List<Booking> bookings,
  required Map<String, DemoOwnerPayment> payments,
  required DateTime billingMonth,
  required DateTime today,
}) {
  final pgsByOwner = <String, List<Pg>>{};
  for (final pg in pgs) {
    pgsByOwner.putIfAbsent(pg.ownerId, () => []).add(pg);
  }

  return [
    for (final entry in pgsByOwner.entries)
      _buildOwnerBill(
        ownerId: entry.key,
        pgs: entry.value,
        bookings: bookings,
        payment:
            payments[DemoOwnerPaymentsNotifier.keyFor(entry.key, billingMonth)],
        billingMonth: billingMonth,
        today: today,
      ),
  ]..sort((a, b) => a.ownerName.compareTo(b.ownerName));
}

OwnerMonthlyPlatformBill _buildOwnerBill({
  required String ownerId,
  required List<Pg> pgs,
  required List<Booking> bookings,
  required DemoOwnerPayment? payment,
  required DateTime billingMonth,
  required DateTime today,
}) {
  final rawPgSummaries = [
    for (final pg in pgs)
      _pgCommissionSummary(
        pg: pg,
        bookings: bookings,
        billingMonth: billingMonth,
      ),
  ]..sort((a, b) => a.pg.name.compareTo(b.pg.name));
  final totalCommission =
      (rawPgSummaries.fold<int>(
                0,
                (total, pgSummary) => total + pgSummary.bookingValue,
              ) /
              100)
          .round();
  final baseCommission = rawPgSummaries.fold<int>(
    0,
    (total, pgSummary) => total + pgSummary.commission,
  );
  var remainingCommission = totalCommission - baseCommission;
  final commissionOrder = [...rawPgSummaries]
    ..sort((a, b) {
      final leftRemainder = a.bookingValue % 100;
      final rightRemainder = b.bookingValue % 100;
      final byRemainder = rightRemainder.compareTo(leftRemainder);
      return byRemainder != 0 ? byRemainder : a.pg.name.compareTo(b.pg.name);
    });
  final extraCommissionPgIds = <String>{};
  for (final pgSummary in commissionOrder) {
    if (remainingCommission == 0) break;
    if (pgSummary.bookingValue % 100 == 0) continue;
    extraCommissionPgIds.add(pgSummary.pg.id);
    remainingCommission--;
  }
  final pgSummaries = [
    for (final pgSummary in rawPgSummaries)
      if (extraCommissionPgIds.contains(pgSummary.pg.id))
        PgCommissionSummary(
          pg: pgSummary.pg,
          bookingCount: pgSummary.bookingCount,
          bookingValue: pgSummary.bookingValue,
          commission: pgSummary.commission + 1,
        )
      else
        pgSummary,
  ];
  final status = payment?.status == DemoPaymentStatus.successful
      ? AdminBillStatus.paid
      : today.isAfter(chargesPaymentDeadline(billingMonth))
      ? AdminBillStatus.overdue
      : today.isBefore(chargesPaymentStart(billingMonth))
      ? AdminBillStatus.upcoming
      : AdminBillStatus.pending;

  return OwnerMonthlyPlatformBill(
    ownerId: ownerId,
    ownerName: pgs.first.ownerName,
    billingMonth: DateTime(billingMonth.year, billingMonth.month),
    pgSummaries: pgSummaries,
    payment: payment,
    status: status,
  );
}

PgCommissionSummary _pgCommissionSummary({
  required Pg pg,
  required List<Booking> bookings,
  required DateTime billingMonth,
}) {
  final successfulBookings = successfulBookingsForMonth(
    bookings: bookings,
    ownerPgIds: {pg.id},
    month: billingMonth,
  );
  final bookingValue = successfulBookings.fold<int>(
    0,
    (total, booking) => total + (booking.bookingAmount ?? booking.total),
  );
  return PgCommissionSummary(
    pg: pg,
    bookingCount: successfulBookings.length,
    bookingValue: bookingValue,
    commission: bookingValue ~/ 100,
  );
}
