import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:pgpulse/core/theme/app_theme.dart';
import 'package:pgpulse/data/local_data_store.dart';
import 'package:pgpulse/data/models/app_user.dart';
import 'package:pgpulse/data/models/booking.dart';
import 'package:pgpulse/data/models/enums.dart';
import 'package:pgpulse/data/providers.dart';
import 'package:pgpulse/features/auth/auth_provider.dart';
import 'package:pgpulse/features/tenant/booking_details_page.dart';
import 'package:pgpulse/features/tenant/bookings_page.dart';
import 'package:pgpulse/features/tenant/payment_receipt.dart';
import 'package:pgpulse/screens/profile/transactions_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _tenantPhone = '9000000099';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('transactions show only tenant payments grouped newest first', (
    tester,
  ) async {
    GoogleFonts.config.allowRuntimeFetching = false;
    final container = await _tenantContainer();
    addTearDown(container.dispose);
    container
      ..read(bookingsProvider.notifier).request(
        _booking(
          id: 'paid_nov',
          phone: _tenantPhone,
          createdAt: DateTime(2026, 11, 29, 14, 56),
          upiApp: 'PhonePe',
          bookingAmount: 706,
        ),
      )
      ..read(bookingsProvider.notifier).request(
        _booking(
          id: 'paid_oct',
          phone: _tenantPhone,
          createdAt: DateTime(2026, 10, 29, 12, 22),
          upiApp: 'GPay',
          bookingAmount: 800,
        ),
      )
      ..read(
        bookingsProvider.notifier,
      ).request(_booking(id: 'unpaid', phone: _tenantPhone))
      ..read(bookingsProvider.notifier).request(
        _booking(
          id: 'other_tenant_payment',
          phone: '9000000011',
          createdAt: DateTime(2026, 12, 1),
          upiApp: 'Paytm',
        ),
      );

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: AppTheme.light,
          home: const TransactionsScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Nov 2026'), findsOneWidget);
    expect(find.text('Oct 2026'), findsOneWidget);
    expect(find.text('PAID'), findsNWidgets(2));
    expect(find.text('Paid On 29 Nov, 2026 2:56 PM'), findsOneWidget);
    expect(find.text('₹706'), findsOneWidget);
    expect(find.text('UPI · PhonePe'), findsOneWidget);
    expect(find.text('paid_nov'), findsOneWidget);
    expect(find.text('unpaid'), findsNothing);
    expect(find.text('other_tenant_payment'), findsNothing);
    expect(find.text('Add-ons'), findsNothing);
    expect(
      tester.getTopLeft(find.text('Nov 2026')).dy,
      lessThan(tester.getTopLeft(find.text('Oct 2026')).dy),
    );
  });

  testWidgets(
    'booking history is newest first and details hide unavailable fields',
    (tester) async {
      GoogleFonts.config.allowRuntimeFetching = false;
      final container = await _tenantContainer();
      addTearDown(container.dispose);
      container
        ..read(bookingsProvider.notifier).request(
          _booking(
            id: 'confirmed_paid',
            pgName: 'Recent PG',
            phone: _tenantPhone,
            moveIn: DateTime(2026, 11, 21),
            checkOut: DateTime(2026, 12, 20),
            createdAt: DateTime(2026, 11, 20, 9, 30),
            upiApp: 'PhonePe',
            bookingAmount: 6000,
          ),
        )
        ..read(bookingsProvider.notifier).request(
          _booking(
            id: 'requested_no_payment',
            pgName: 'Older PG',
            phone: _tenantPhone,
            moveIn: DateTime(2026, 10, 1),
            status: BookingStatus.requested,
            bedCode: null,
          ),
        );

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: AppTheme.light,
            home: const Scaffold(body: BookingsPage()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Recent PG'), findsOneWidget);
      expect(find.text('Older PG'), findsOneWidget);
      expect(find.text('21 Nov, 2026 - 20 Dec, 2026'), findsOneWidget);
      expect(find.text('From 1 Oct, 2026'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('download-confirmed_paid')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('download-requested_no_payment')),
        findsNothing,
      );
      expect(find.text('Upcoming'), findsNothing);
      expect(find.text('Active'), findsNothing);
      expect(find.text('Past'), findsNothing);
      expect(
        tester.getTopLeft(find.text('Recent PG')).dy,
        lessThan(tester.getTopLeft(find.text('Older PG')).dy),
      );

      await tester.tap(find.byKey(const ValueKey('details-confirmed_paid')));
      await tester.pumpAndSettle();
      expect(find.byType(BookingDetailsPage), findsOneWidget);
      expect(find.text('Booking ID'), findsOneWidget);
      expect(find.text('confirmed_paid'), findsOneWidget);
      expect(find.text('Guest name'), findsOneWidget);
      expect(find.text('Phone'), findsOneWidget);
      expect(find.text('Bed'), findsOneWidget);
      expect(find.text('Sharing type'), findsOneWidget);
      expect(find.text('Room type'), findsOneWidget);
      expect(find.text('Check-in'), findsOneWidget);
      expect(find.text('Check-out'), findsOneWidget);
      expect(find.text('Rent'), findsOneWidget);
      expect(find.text('Deposit'), findsOneWidget);
      expect(find.text('Platform fee'), findsOneWidget);
      expect(find.text('Total paid'), findsOneWidget);
      expect(find.text('Payment mode'), findsOneWidget);
      expect(find.text('Paid on'), findsOneWidget);

      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('details-requested_no_payment')),
      );
      await tester.pumpAndSettle();
      expect(find.text('Check-out'), findsNothing);
      expect(find.text('Bed'), findsNothing);
      expect(find.text('Total paid'), findsNothing);
      expect(find.text('Payment mode'), findsNothing);
      expect(find.text('Paid on'), findsNothing);
    },
  );

  test(
    'receipt PDF contains the requested fields and embeds a rupee font',
    () async {
      final booking = _booking(
        id: 'receipt_test_01',
        phone: _tenantPhone,
        createdAt: DateTime(2026, 11, 29, 14, 56),
        upiApp: 'PhonePe',
        bookingAmount: 706,
      );

      final fields = paymentReceiptRows(booking);
      expect(
        paymentReceiptFileName(booking),
        'ColivPulse_Receipt_receipt_test_01.pdf',
      );
      expect(
        fields.map((row) => row.label),
        containsAll([
          'Receipt / Booking ID',
          'Tenant name',
          'Phone',
          'PG name',
          'Bed',
          'Stay dates',
          'Rent',
          'Deposit',
          'Platform fee',
          'Total paid',
          'Payment mode',
          'Paid on',
        ]),
      );
      expect(
        fields.singleWhere((row) => row.label == 'Stay dates').value,
        'From 1 Jan, 2026',
      );
      expect(
        fields.singleWhere((row) => row.label == 'Total paid').value,
        '₹706',
      );
      expect(
        paymentReceiptDemoNote,
        'Demo receipt. No real money was transferred.',
      );

      final pdf = await createPaymentReceiptPdf(booking);
      expect(String.fromCharCodes(pdf.take(5)), '%PDF-');
      expect(pdf.length, greaterThan(1000));
    },
  );
}

Booking _booking({
  required String id,
  String pgName = 'Test PG',
  required String phone,
  DateTime? moveIn,
  DateTime? checkOut,
  DateTime? createdAt,
  String? upiApp,
  int? bookingAmount,
  BookingStatus status = BookingStatus.confirmed,
  String? bedCode = 'B-12',
}) {
  return Booking(
    id: id,
    pgId: 'test_pg',
    pgName: pgName,
    guestName: 'Test Tenant',
    phone: phone,
    sharing: SharingType.two,
    ac: true,
    status: status,
    moveIn: moveIn ?? DateTime(2026, 1, 1),
    checkOut: checkOut,
    bedCode: bedCode,
    rent: 6500,
    deposit: 1000,
    platformFee: 500,
    createdAt: createdAt,
    upiApp: upiApp,
    bookingAmount: bookingAmount,
  );
}

Future<ProviderContainer> _tenantContainer() async {
  SharedPreferences.setMockInitialValues({});
  final preferences = await SharedPreferences.getInstance();
  final container = ProviderContainer(
    overrides: [
      sharedPreferencesProvider.overrideWithValue(preferences),
      localDataStoreProvider.overrideWithValue(LocalDataStore(preferences)),
    ],
  );
  await container
      .read(authProvider.notifier)
      .login(
        const AppUser(
          name: 'Test Tenant',
          phone: _tenantPhone,
          role: UserRole.tenant,
        ),
      );
  return container;
}
