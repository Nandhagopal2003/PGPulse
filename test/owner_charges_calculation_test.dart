import 'package:flutter_test/flutter_test.dart';
import 'package:pgpulse/data/models/booking.dart';
import 'package:pgpulse/data/models/enums.dart';
import 'package:pgpulse/features/owner/charges_calculation.dart';

void main() {
  test('billing month and payment window cross calendar years correctly', () {
    final january = DateTime(2027, 1, 4);
    final december = chargesBillingMonth(january);

    expect(december, DateTime(2026, 12));
    expect(chargesPaymentStart(december), DateTime(2027, 1, 5));
    expect(chargesPaymentDeadline(december), DateTime(2027, 1, 10));
    expect(nextChargesMonth(january), DateTime(2027, 2));
  });

  test(
    'only unique successful ColivPulse bookings by creation month count',
    () {
      final included = successfulBookingsForMonth(
        bookings: [
          _booking(
            id: 'PGP-confirmed',
            status: BookingStatus.confirmed,
            createdAt: DateTime(2026, 12, 12),
            moveIn: DateTime(2027, 1, 15),
            bookingAmount: 23000,
          ),
          _booking(
            id: 'PGP-confirmed',
            status: BookingStatus.confirmed,
            createdAt: DateTime(2026, 12, 12),
            moveIn: DateTime(2027, 1, 15),
            bookingAmount: 23000,
          ),
          _booking(
            id: 'PGP-pending',
            status: BookingStatus.requested,
            createdAt: DateTime(2026, 12, 16),
          ),
          _booking(
            id: 'PGP-cancelled',
            status: BookingStatus.cancelled,
            createdAt: DateTime(2026, 12, 17),
          ),
          _booking(
            id: 'offline-confirmed',
            status: BookingStatus.confirmed,
            createdAt: DateTime(2026, 12, 18),
          ),
          _booking(
            id: 'PGP-next-month',
            status: BookingStatus.confirmed,
            createdAt: DateTime(2027, 1, 1),
          ),
          _booking(
            id: 'PGP-no-date',
            status: BookingStatus.confirmed,
            createdAt: null,
          ),
          _booking(
            id: 'PGP-other-owner',
            pgId: 'other-pg',
            status: BookingStatus.confirmed,
            createdAt: DateTime(2026, 12, 18),
          ),
        ],
        ownerPgIds: {'owner-pg'},
        month: DateTime(2026, 12),
      );

      expect(included.map((booking) => booking.id), ['PGP-confirmed']);
    },
  );

  test('summary adds subscription and rounded commission consistently', () {
    final summary = calculateOwnerChargeSummary(
      bookings: [
        _booking(
          id: 'PGP-one',
          status: BookingStatus.confirmed,
          createdAt: DateTime(2026, 11, 12),
          bookingAmount: 23000,
        ),
      ],
      ownerPgIds: {'owner-pg'},
      billingMonth: DateTime(2026, 11, 1),
    );

    expect(summary.bookingCount, 1);
    expect(summary.bookingValue, 23000);
    expect(summary.subscription, 999);
    expect(summary.commission, 230);
    expect(summary.totalPayable, 1229);
  });

  test('charge status observes the 5th to 10th payment window', () {
    final billingMonth = DateTime(2026, 11);

    expect(
      ownerChargeStatus(
        today: DateTime(2026, 12, 4),
        billingMonth: billingMonth,
      ),
      OwnerChargeStatus.upcoming,
    );
    expect(
      ownerChargeStatus(
        today: DateTime(2026, 12, 5),
        billingMonth: billingMonth,
      ),
      OwnerChargeStatus.paymentDue,
    );
    expect(
      ownerChargeStatus(
        today: DateTime(2026, 12, 10),
        billingMonth: billingMonth,
      ),
      OwnerChargeStatus.paymentDue,
    );
    expect(
      ownerChargeStatus(
        today: DateTime(2026, 12, 11),
        billingMonth: billingMonth,
      ),
      OwnerChargeStatus.overdue,
    );
  });

  test('reminders match the 5th, 8th, 10th and overdue dates', () {
    expect(
      ownerChargeReminderMessage(today: DateTime(2026, 12, 5), isPaid: false),
      'Your ColivPulse monthly charges are ready. Please complete your payment.',
    );
    expect(
      ownerChargeReminderMessage(today: DateTime(2026, 12, 8), isPaid: false),
      'Reminder: Your ColivPulse payment is still pending.',
    );
    expect(
      ownerChargeReminderMessage(today: DateTime(2026, 12, 10), isPaid: false),
      'Final reminder: Please complete your ColivPulse payment today.',
    );
    expect(
      ownerChargeReminderMessage(today: DateTime(2026, 12, 11), isPaid: false),
      'Your ColivPulse charges are overdue. Please complete your payment.',
    );
    expect(
      ownerChargeReminderMessage(today: DateTime(2026, 12, 8), isPaid: true),
      isNull,
    );
  });
}

Booking _booking({
  required String id,
  String pgId = 'owner-pg',
  required BookingStatus status,
  DateTime? createdAt,
  DateTime? moveIn,
  int? bookingAmount,
}) {
  return Booking(
    id: id,
    pgId: pgId,
    pgName: 'Test PG',
    guestName: 'Guest',
    phone: '9000000000',
    sharing: SharingType.one,
    ac: false,
    status: status,
    moveIn: moveIn ?? DateTime(2026, 12, 15),
    rent: 6500,
    createdAt: createdAt,
    bookingAmount: bookingAmount,
  );
}
