import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pgpulse/data/mock_data.dart';
import 'package:pgpulse/data/models/booking.dart';
import 'package:pgpulse/data/models/enums.dart';
import 'package:pgpulse/features/admin/admin_platform_revenue.dart';
import 'package:pgpulse/features/owner/demo_owner_payments.dart';

void main() {
  test('per-PG commission rounding sums to one owner-level invoice', () {
    final pgs = [
      MockData.ownerPg.copyWith(id: 'pg_first', name: 'First PG'),
      MockData.ownerPg.copyWith(id: 'pg_second', name: 'Second PG'),
    ];
    final bills = buildOwnerMonthlyPlatformBills(
      pgs: pgs,
      bookings: [
        _booking(id: 'PGP-49', pgId: 'pg_first', bookingAmount: 49),
        _booking(id: 'PGP-51', pgId: 'pg_second', bookingAmount: 51),
      ],
      payments: const {},
      billingMonth: DateTime(2026, 11),
      today: DateTime(2026, 12, 8),
    );

    expect(bills, hasLength(1));
    expect(bills.single.subscription, 999);
    expect(bills.single.bookingValue, 100);
    expect(bills.single.commission, 1);
    expect(bills.single.totalPayable, 1000);
    expect(
      bills.single.pgSummaries.fold<int>(
        0,
        (total, pg) => total + pg.commission,
      ),
      bills.single.commission,
    );
  });

  test('demo outcomes sync to admin totals without duplicate bill records', () {
    final pgs = [
      MockData.ownerPg.copyWith(id: 'pg_first', name: 'First PG'),
      MockData.ownerPg.copyWith(id: 'pg_second', name: 'Second PG'),
    ];
    final ownerId = pgs.first.ownerId;
    final billingMonth = DateTime(2026, 11);
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final notifier = container.read(demoOwnerPaymentsProvider.notifier);

    final firstAttempt = notifier.selectMethod(
      ownerId: ownerId,
      billingMonth: billingMonth,
      amount: 1000,
      method: DemoPaymentMethod.googlePay,
      pgNames: const ['First PG', 'Second PG'],
    );
    final secondAttempt = notifier.selectMethod(
      ownerId: ownerId,
      billingMonth: billingMonth,
      amount: 1000,
      method: DemoPaymentMethod.phonePe,
      pgNames: const ['First PG', 'Second PG'],
    );
    expect(
      secondAttempt.transactionReference,
      firstAttempt.transactionReference,
    );
    expect(container.read(demoOwnerPaymentsProvider), hasLength(1));

    final bookings = [
      _booking(id: 'PGP-49', pgId: 'pg_first', bookingAmount: 49),
      _booking(id: 'PGP-51', pgId: 'pg_second', bookingAmount: 51),
    ];
    notifier.setOutcome(
      ownerId: ownerId,
      billingMonth: billingMonth,
      status: DemoPaymentStatus.failed,
    );
    var bill = buildOwnerMonthlyPlatformBills(
      pgs: pgs,
      bookings: bookings,
      payments: container.read(demoOwnerPaymentsProvider),
      billingMonth: billingMonth,
      today: DateTime(2026, 12, 8),
    ).single;
    expect(bill.amountReceived, 0);
    expect(bill.status, AdminBillStatus.pending);
    expect(bill.hasFailedAttempt, isTrue);

    notifier.setOutcome(
      ownerId: ownerId,
      billingMonth: billingMonth,
      status: DemoPaymentStatus.successful,
    );
    bill = buildOwnerMonthlyPlatformBills(
      pgs: pgs,
      bookings: bookings,
      payments: container.read(demoOwnerPaymentsProvider),
      billingMonth: billingMonth,
      today: DateTime(2026, 12, 8),
    ).single;
    expect(bill.status, AdminBillStatus.paid);
    expect(bill.amountReceived, bill.totalPayable);
    expect(
      bill.payment?.transactionReference,
      firstAttempt.transactionReference,
    );
  });
}

Booking _booking({
  required String id,
  required String pgId,
  required int bookingAmount,
}) => Booking(
  id: id,
  pgId: pgId,
  pgName: pgId,
  guestName: 'Tenant',
  phone: '9000000000',
  sharing: SharingType.one,
  ac: false,
  status: BookingStatus.confirmed,
  moveIn: DateTime(2026, 12, 1),
  rent: bookingAmount,
  createdAt: DateTime(2026, 11, 20),
  bookingAmount: bookingAmount,
);
