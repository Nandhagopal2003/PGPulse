import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:pgpulse/core/theme/app_theme.dart';
import 'package:pgpulse/data/models/booking.dart';
import 'package:pgpulse/data/models/enums.dart';
import 'package:pgpulse/data/providers.dart';
import 'package:pgpulse/data/mock_data.dart';
import 'package:pgpulse/features/auth/auth_provider.dart';
import 'package:pgpulse/features/tenant/booking_quote.dart';
import 'package:pgpulse/features/tenant/pg_detail_page.dart';
import 'package:pgpulse/features/tenant/tenant_experience.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test(
    'first-month rent uses the move-in-inclusive calendar-month proration',
    () {
      final firstDay = stayQuote(
        monthlyRent: 6000,
        moveInDate: DateTime(2026, 12, 1),
      );
      expect(firstDay.moveInDate, DateTime(2026, 12, 1));
      expect(firstDay.monthEnd, DateTime(2026, 12, 31));
      expect(firstDay.nextBillingDate, DateTime(2027, 1, 1));
      expect(firstDay.occupiedDays, 31);
      expect(firstDay.daysInMonth, 31);
      expect(firstDay.rent, 6000);
      expect(firstDay.total, firstDay.rent);

      final monthEnd = stayQuote(
        monthlyRent: 5800,
        moveInDate: DateTime(2026, 12, 27),
      );
      expect(monthEnd.occupiedDays, 5);
      expect(monthEnd.daysInMonth, 31);
      expect(monthEnd.rent, 935);

      final leapMonth = stayQuote(
        monthlyRent: 9000,
        moveInDate: DateTime(2028, 2, 15),
      );
      expect(leapMonth.monthEnd, DateTime(2028, 2, 29));
      expect(leapMonth.nextBillingDate, DateTime(2028, 3, 1));
      expect(leapMonth.occupiedDays, 15);
      expect(leapMonth.daysInMonth, 29);
      expect(leapMonth.rent, 4655);

      final sameTime = DateTime(2026, 12, 1);
      final firstBookingId = newBookingId(sameTime);
      final secondBookingId = newBookingId(
        sameTime,
        existingIds: [firstBookingId],
      );
      expect(firstBookingId, startsWith('PGP-'));
      expect(secondBookingId, isNot(firstBookingId));
    },
  );

  test('vacant beds are available now and a later bed opens on Dec 1', () {
    final guindy = MockData.listings.where((pg) => pg.id == 'pg_guindy').single;
    final openings = bedOpenings(
      pg: guindy,
      ownerBeds: const [],
      tenants: const [],
      rooms: const [],
      reservedNow: 0,
      today: DateTime(2026, 11, 30),
    );
    expect(openings.map((bed) => bed.availableFrom), [
      null,
      DateTime(2026, 12, 1),
    ]);

    final owner = bedOpenings(
      pg: MockData.ownerPg,
      ownerBeds: MockData.beds,
      tenants: MockData.tenants,
      rooms: MockData.rooms,
      reservedNow: 0,
      today: DateTime(2026, 11, 30),
    );
    expect(owner.where((bed) => bed.availableFrom == null).length, 5);
    expect(
      owner.map((bed) => bed.availableFrom).whereType<DateTime>(),
      containsAll([
        DateTime(2026, 12, 10),
        DateTime(2026, 12, 15),
        DateTime(2026, 12, 20),
      ]),
    );

    expect(
      MockData.bookings.any(
        (booking) => booking.id == 'bkg_arun_next' && booking.phone == '2',
      ),
      isFalse,
    );
  });

  test('notice bed is available from its approved move-out date', () {
    final pg = MockData.ownerPg;
    final noticeBed = MockData.beds
        .where((bed) => bed.status == BedStatus.notice)
        .first;
    final openings = bedOpenings(
      pg: pg,
      ownerBeds: [
        for (final bed in MockData.beds)
          if (bed.id == noticeBed.id) bed else bed,
      ],
      tenants: MockData.tenants,
      rooms: MockData.rooms,
      reservedNow: 0,
      today: DateTime(2026, 11, 30),
    );
    final opening = openings.where((item) => item.code == noticeBed.id).first;
    expect(opening.availableFrom, isNotNull);
  });

  testWidgets('detail page sends a booking request without payment', (
    tester,
  ) async {
    GoogleFonts.config.allowRuntimeFetching = false;
    tester.view.physicalSize = const Size(800, 2200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({
      SessionKeys.phone: '2',
      SessionKeys.name: 'Arun',
      SessionKeys.role: 'tenant',
    });
    final prefs = await SharedPreferences.getInstance();
    final container = ProviderContainer(
      overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
    );
    addTearDown(container.dispose);
    final existingBookingIds = container
        .read(bookingsProvider)
        .map((booking) => booking.id)
        .toSet();
    await container
        .read(tenantExperienceProvider.notifier)
        .saveProfile(
          const TenantProfile(
            fullName: 'Arun',
            preferredCity: 'Chennai',
            accommodation: 'No preference',
            occupation: 'Student',
            roomSharing: 'No preference',
            foodPreference: 'No preference',
            workplaceLocation: 'College',
            photoPath: '/tmp/photo.jpg',
            permanentAddress: 'Chennai',
            emergencyContactName: 'Parent',
            emergencyContactPhone: '9876543210',
            idType: 'Masked Aadhaar',
          ),
        );

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: AppTheme.light,
          home: const PgDetailPage(pgId: 'pg_guindy'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Verified video'), findsOneWidget);
    expect(find.textContaining('Verified by ColivPulse on'), findsOneWidget);
    expect(find.text('Wi-Fi'), findsOneWidget);
    expect(find.text('RO water'), findsOneWidget);
    expect(find.text('Washing machine'), findsOneWidget);
    expect(find.text('Power backup'), findsOneWidget);
    expect(find.text('CCTV'), findsOneWidget);
    expect(find.text('Food menu'), findsOneWidget);
    expect(find.text('Book Bed'), findsOneWidget);

    expect(find.text('Gate timing'), findsOneWidget);
    expect(find.text('Visitors'), findsOneWidget);
    expect(find.text('Notice period'), findsOneWidget);
    expect(find.text('Deposit'), findsOneWidget);
    expect(find.text('Available now'), findsOneWidget);
    expect(find.text('Available from Dec 1'), findsOneWidget);

    await tester.tap(find.text('Book Bed'));
    await tester.pumpAndSettle();

    expect(find.text('Move-in date'), findsOneWidget);
    expect(find.text('Billing period'), findsOneWidget);
    expect(find.text('First-month rent'), findsNWidgets(2));
    expect(find.text('Next month onward'), findsOneWidget);
    expect(find.text('Total payable now'), findsOneWidget);
    expect(find.text('20 days'), findsNothing);
    expect(find.text('30 days'), findsNothing);
    expect(find.text('Deposit'), findsNothing);
    expect(find.text('Platform fee'), findsNothing);
    expect(find.textContaining('days (move-in date included)'), findsOneWidget);

    await tester.tap(find.text('Send booking request'));
    await tester.pumpAndSettle();

    expect(find.textContaining('PGP-'), findsOneWidget);
    expect(find.text('Go to My Stay'), findsOneWidget);
    expect(find.text('Booking request sent'), findsNWidgets(2));
    expect(find.textContaining('No payment was requested'), findsOneWidget);
    final createdBooking = container
        .read(bookingsProvider)
        .firstWhere((booking) => !existingBookingIds.contains(booking.id));
    expect(
      createdBooking.rent,
      MockData.listings.singleWhere((pg) => pg.id == 'pg_guindy').priceFrom,
    );
    expect(createdBooking.checkOut, isNull);
    expect(createdBooking.deposit, 0);
    expect(createdBooking.platformFee, 0);
    expect(createdBooking.status, BookingStatus.requested);
    expect(createdBooking.bookingAmount, isNull);
    expect(createdBooking.upiApp, isNull);
  });

  test('request, approve, reject and double-booking flows', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final container = ProviderContainer(
      overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
    );
    addTearDown(container.dispose);

    final vacantBed = container
        .read(ownerBedsProvider)
        .where((bed) => bed.status == BedStatus.vacant)
        .first;
    final now = DateTime(2026, 12, 29);
    Booking booking(String id, String bedId, {DateTime? createdAt}) => Booking(
      id: id,
      pgId: MockData.ownerPg.id,
      pgName: MockData.ownerPg.name,
      guestName: 'Test Tenant',
      phone: '9999999999',
      sharing: SharingType.two,
      ac: false,
      status: BookingStatus.requested,
      moveIn: now,
      rent: 6000,
      bedCode: bedId,
      createdAt: createdAt ?? now,
    );

    final first = booking(
      'request-1',
      vacantBed.id,
      createdAt: now.subtract(const Duration(minutes: 1)),
    );
    final second = Booking(
      id: 'request-2',
      pgId: MockData.ownerPg.id,
      pgName: MockData.ownerPg.name,
      guestName: 'Second Tenant',
      phone: '8888888888',
      sharing: SharingType.two,
      ac: false,
      status: BookingStatus.requested,
      moveIn: now,
      rent: 6000,
      bedCode: vacantBed.id,
      createdAt: now,
    );
    expect(container.read(bookingsProvider.notifier).request(first), isTrue);
    expect(container.read(bookingsProvider.notifier).request(second), isTrue);
    expect(
      container
          .read(bookingsProvider.notifier)
          .request(booking('request-duplicate', vacantBed.id)),
      isFalse,
    );
    expect(container.read(bookingsProvider.notifier).approve(first.id), isTrue);
    expect(
      container
          .read(bookingsProvider)
          .singleWhere((item) => item.id == first.id)
          .status,
      BookingStatus.approved,
    );
    expect(
      container
          .read(bookingsProvider)
          .singleWhere((item) => item.id == first.id)
          .approvedAt,
      isNotNull,
    );
    expect(
      container
          .read(ownerBedsProvider)
          .singleWhere((bed) => bed.id == vacantBed.id)
          .status,
      BedStatus.vacant,
    );
    expect(
      container
          .read(tenantsProvider)
          .any((tenant) => tenant.bedId == vacantBed.id),
      isFalse,
    );
    expect(
      container.read(bookingsProvider.notifier).approve(second.id),
      isFalse,
    );
    expect(
      container.read(bookingsProvider.notifier).recordPayment(first.id, 'GPay'),
      isTrue,
    );
    final paid = container
        .read(bookingsProvider)
        .singleWhere((item) => item.id == first.id);
    expect(paid.status, BookingStatus.confirmed);
    expect(
      paid.bookingAmount,
      stayQuote(monthlyRent: 6000, moveInDate: now).rent,
    );
    expect(
      container
          .read(bookingsProvider)
          .singleWhere((item) => item.id == second.id)
          .status,
      BookingStatus.cancelled,
    );
    expect(
      container
          .read(bookingsProvider)
          .singleWhere((item) => item.id == second.id)
          .rejectionReason,
      'Bed taken. Choose another bed or PG.',
    );
    expect(
      container
          .read(ownerBedsProvider)
          .singleWhere((bed) => bed.id == vacantBed.id)
          .status,
      BedStatus.paid,
    );
    expect(
      container
          .read(tenantsProvider)
          .any(
            (tenant) =>
                tenant.phone == first.phone && tenant.bedId == vacantBed.id,
          ),
      isTrue,
    );

    final occupiedBed = container
        .read(ownerBedsProvider)
        .where((bed) => bed.status == BedStatus.paid)
        .first;
    final occupiedTenant = container
        .read(tenantsProvider)
        .singleWhere((tenant) => tenant.id == occupiedBed.tenantId);
    final rejectedOnOccupiedBed = booking(
      'request-rejected-on-occupied',
      occupiedBed.id,
    );
    expect(
      container.read(bookingsProvider.notifier).request(rejectedOnOccupiedBed),
      isTrue,
    );
    expect(
      container
          .read(bookingsProvider.notifier)
          .reject(rejectedOnOccupiedBed.id, 'No availability'),
      isTrue,
    );
    expect(
      container
          .read(ownerBedsProvider)
          .singleWhere((bed) => bed.id == occupiedBed.id)
          .status,
      BedStatus.paid,
    );
    expect(
      container
          .read(tenantsProvider)
          .singleWhere((tenant) => tenant.id == occupiedTenant.id)
          .left,
      isFalse,
    );

    final anotherVacantBed = container
        .read(ownerBedsProvider)
        .where((bed) => bed.status == BedStatus.vacant)
        .first;
    final rejected = booking('request-3', anotherVacantBed.id);
    expect(container.read(bookingsProvider.notifier).request(rejected), isTrue);
    expect(
      container
          .read(bookingsProvider.notifier)
          .reject(rejected.id, 'Bed is unavailable'),
      isTrue,
    );
    final rejectedSaved = container
        .read(bookingsProvider)
        .singleWhere((item) => item.id == rejected.id);
    expect(rejectedSaved.status, BookingStatus.cancelled);
    expect(rejectedSaved.rejectionReason, 'Bed is unavailable');
    expect(
      container
          .read(ownerBedsProvider)
          .singleWhere((bed) => bed.id == anotherVacantBed.id)
          .status,
      BedStatus.vacant,
    );

    final expiryBed = container
        .read(ownerBedsProvider)
        .where((bed) => bed.status == BedStatus.vacant)
        .first;
    final expiring = booking('request-expiring', expiryBed.id);
    expect(container.read(bookingsProvider.notifier).request(expiring), isTrue);
    expect(
      container.read(bookingsProvider.notifier).approve(expiring.id),
      isTrue,
    );
    final expiringApprovedAt = container
        .read(bookingsProvider)
        .singleWhere((item) => item.id == expiring.id)
        .approvedAt!;
    container
        .read(bookingsProvider.notifier)
        .expireApproved(expiringApprovedAt.add(const Duration(hours: 7)));
    expect(
      container
          .read(bookingsProvider)
          .singleWhere((item) => item.id == expiring.id)
          .status,
      BookingStatus.expired,
    );
    expect(
      container
          .read(bookingsProvider.notifier)
          .recordPayment(expiring.id, 'GPay'),
      isFalse,
    );
  });
}
