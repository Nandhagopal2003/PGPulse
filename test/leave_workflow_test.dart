import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pgpulse/data/models/enums.dart';
import 'package:pgpulse/data/models/leave_request.dart';
import 'package:pgpulse/data/models/rent_ledger.dart';
import 'package:pgpulse/data/providers.dart';
import 'package:pgpulse/features/tenant/stay_math.dart';
import 'package:pgpulse/screens/my_stay/active_stay_card.dart';

void main() {
  test('actual move-out ends the stay and preserves rent history', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    final booking = container
        .read(bookingsProvider)
        .singleWhere((item) => item.id == 'bkg_arun_active');
    final rentRow = container
        .read(rentRowsProvider)
        .singleWhere((row) => row.tenant.phone == booking.phone);
    container
        .read(rentLedgerProvider.notifier)
        .markPaid(
          tenantId: rentRow.tenant.id,
          bedId: rentRow.bed.id,
          method: 'UPI',
        );
    final ledgerKey = RentLedger.keyFor(
      rentRow.tenant.id,
      container.read(rentLedgerProvider).month,
    );

    final now = DateTime.now();
    final request = LeaveRequest(
      id: 'leave_actual_move_out',
      pgId: booking.pgId,
      bookingId: booking.id,
      tenantName: booking.guestName,
      tenantPhone: booking.phone,
      bedId: rentRow.bed.id,
      roomNumber: rentRow.room.number,
      requestedMoveOut: DateTime(now.year, now.month + 1),
      reason: 'Relocation',
      remarks: '',
      status: LeaveRequestStatus.pending,
      createdAt: now,
      updatedAt: now,
    );
    expect(
      container.read(leaveRequestsProvider.notifier).submit(request),
      isTrue,
    );
    expect(
      container.read(leaveRequestsProvider.notifier).approve(request.id, ''),
      isTrue,
    );
    expect(
      findActiveStay(container.read(bookingsProvider), booking.phone),
      isNotNull,
    );
    expect(
      container
          .read(ownerBedsProvider)
          .singleWhere((bed) => bed.id == rentRow.bed.id)
          .status,
      BedStatus.notice,
    );
    container
        .read(leaveRequestsProvider.notifier)
        .completeDueMoveOuts(request.requestedMoveOut);

    final completedBooking = container
        .read(bookingsProvider)
        .singleWhere((item) => item.id == booking.id);
    expect(completedBooking.actualMoveOutAt, isNotNull);
    expect(completedBooking.pgId, booking.pgId);
    expect(completedBooking.phone, booking.phone);
    expect(bookingWhen(completedBooking, DateTime.now()), BookingWhen.past);
    expect(
      findActiveStay(container.read(bookingsProvider), booking.phone),
      isNull,
    );
    expect(
      container
          .read(ownerBedsProvider)
          .singleWhere((bed) => bed.id == rentRow.bed.id)
          .status,
      BedStatus.vacant,
    );
    expect(
      container
          .read(tenantsProvider)
          .singleWhere((tenant) => tenant.id == rentRow.tenant.id)
          .left,
      isTrue,
    );
    expect(
      container.read(rentLedgerProvider).marks[ledgerKey]?.status,
      RentCollectionStatus.paid,
    );
    expect(
      container.read(leaveRequestsProvider).first.status,
      LeaveRequestStatus.completed,
    );
  });

  test('approved leave keeps bed occupied until requested date', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final now = DateTime(2027, 1, 10);
    final booking = container
        .read(bookingsProvider)
        .singleWhere((item) => item.id == 'bkg_arun_active');
    final rentRow = container
        .read(rentRowsProvider)
        .singleWhere((row) => row.tenant.phone == booking.phone);
    final request = LeaveRequest(
      id: 'leave_notice',
      pgId: booking.pgId,
      bookingId: booking.id,
      tenantName: booking.guestName,
      tenantPhone: booking.phone,
      bedId: rentRow.bed.id,
      roomNumber: rentRow.room.number,
      requestedMoveOut: DateTime(2027, 1, 20),
      reason: 'Relocation',
      remarks: '',
      status: LeaveRequestStatus.pending,
      createdAt: now,
      updatedAt: now,
    );
    expect(
      container.read(leaveRequestsProvider.notifier).submit(request),
      isTrue,
    );
    expect(
      container.read(leaveRequestsProvider.notifier).approve(request.id, ''),
      isTrue,
    );
    expect(
      container
          .read(ownerBedsProvider)
          .singleWhere((bed) => bed.id == rentRow.bed.id)
          .status,
      BedStatus.notice,
    );
    container.read(leaveRequestsProvider.notifier).completeDueMoveOuts(now);
    expect(
      container
          .read(ownerBedsProvider)
          .singleWhere((bed) => bed.id == rentRow.bed.id)
          .status,
      BedStatus.notice,
    );
    container
        .read(leaveRequestsProvider.notifier)
        .completeDueMoveOuts(DateTime(2027, 1, 20));
    expect(
      container
          .read(ownerBedsProvider)
          .singleWhere((bed) => bed.id == rentRow.bed.id)
          .status,
      BedStatus.vacant,
    );
  });
}
