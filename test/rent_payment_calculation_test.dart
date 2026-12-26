import 'package:flutter_test/flutter_test.dart';
import 'package:pgpulse/features/tenant/rent_payment_calculation.dart';

void main() {
  test('prorates the joining month with inclusive calendar days', () {
    final rent = calculateRentPayment(
      monthlyRent: 9000,
      joiningDate: DateTime(2026, 12, 15),
      billingMonth: DateTime(2026, 12),
    );

    expect(rent.daysInMonth, 31);
    expect(rent.payableDays, 17);
    expect(rent.amount, 4935);
    expect(rent.isProrated, isTrue);
  });

  test('uses leap-year February day count', () {
    final rent = calculateRentPayment(
      monthlyRent: 9000,
      joiningDate: DateTime(2024, 2, 15),
      billingMonth: DateTime(2024, 2),
    );

    expect(rent.daysInMonth, 29);
    expect(rent.payableDays, 15);
    expect(rent.amount, 4655);
  });

  test('charges full monthly rent from the next billing month', () {
    final rent = calculateRentPayment(
      monthlyRent: 9000,
      joiningDate: DateTime(2026, 12, 15),
      billingMonth: DateTime(2027, 1),
    );

    expect(rent.payableDays, 31);
    expect(rent.amount, 9000);
    expect(rent.isProrated, isFalse);
  });

  test('regular rent is pending through the fifth and overdue afterward', () {
    expect(
      rentPaymentStatus(
        isPaid: false,
        isUpcoming: false,
        dueDate: DateTime(2026, 12, 5),
        today: DateTime(2026, 12, 5, 18),
      ),
      RentPaymentStatus.pending,
    );
    expect(
      rentPaymentStatus(
        isPaid: false,
        isUpcoming: false,
        dueDate: DateTime(2026, 12, 5),
        today: DateTime(2026, 12, 6),
      ),
      RentPaymentStatus.overdue,
    );
  });

  test('paid status takes precedence over overdue or upcoming dates', () {
    expect(
      rentPaymentStatus(
        isPaid: true,
        isUpcoming: false,
        dueDate: DateTime(2026, 12, 5),
        today: DateTime(2026, 12, 20),
      ),
      RentPaymentStatus.paid,
    );
    expect(
      rentPaymentStatus(
        isPaid: false,
        isUpcoming: true,
        dueDate: DateTime(2027, 1, 5),
        today: DateTime(2026, 12, 31),
      ),
      RentPaymentStatus.upcoming,
    );
  });

  test('rent reminders are date-based and stop after payment', () {
    expect(
      rentPaymentReminder(today: DateTime(2026, 12, 1), isPaid: false),
      'Your monthly rent payment is due. Please complete your payment.',
    );
    expect(
      rentPaymentReminder(today: DateTime(2026, 12, 3), isPaid: false),
      'Reminder: Your monthly rent payment is still pending.',
    );
    expect(
      rentPaymentReminder(today: DateTime(2026, 12, 5), isPaid: false),
      'Final reminder: Please pay your rent today.',
    );
    expect(
      rentPaymentReminder(today: DateTime(2026, 12, 6), isPaid: false),
      'Your rent payment is overdue. Please complete your payment.',
    );
    expect(
      rentPaymentReminder(today: DateTime(2026, 12, 3), isPaid: true),
      isNull,
    );
    expect(
      rentPaymentReminder(today: DateTime(2026, 12, 2), isPaid: false),
      isNull,
    );
  });
}
