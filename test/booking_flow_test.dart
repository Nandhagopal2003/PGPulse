import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:pgpulse/core/theme/app_theme.dart';
import 'package:pgpulse/data/providers.dart';
import 'package:pgpulse/data/mock_data.dart';
import 'package:pgpulse/features/auth/auth_provider.dart';
import 'package:pgpulse/features/tenant/booking_quote.dart';
import 'package:pgpulse/features/tenant/pg_detail_page.dart';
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
  });

  testWidgets('detail page books a bed through mock UPI', (tester) async {
    GoogleFonts.config.allowRuntimeFetching = false;
    tester.view.physicalSize = const Size(800, 2200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({
      SessionKeys.phone: '9000000002',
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
    expect(find.textContaining('Verified by PGPulse on'), findsOneWidget);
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

    await tester.tap(find.text('Continue to pay'));
    await tester.pumpAndSettle();
    expect(find.text('GPay'), findsOneWidget);
    expect(find.text('PhonePe'), findsOneWidget);
    expect(find.text('Paytm'), findsOneWidget);

    await tester.tap(find.text('PhonePe'));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Pay ₹'));
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 900));
    await tester.pumpAndSettle();

    expect(find.textContaining('PGP-'), findsOneWidget);
    expect(find.text('Go to My Stay'), findsOneWidget);
    expect(find.text('Bed booked'), findsOneWidget);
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
    expect(
      createdBooking.bookingAmount,
      stayQuote(
        monthlyRent: createdBooking.rent,
        moveInDate: createdBooking.moveIn,
      ).rent,
    );
  });
}
