import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pgpulse/data/local_data_store.dart';
import 'package:pgpulse/data/mock_data.dart';
import 'package:pgpulse/data/models/app_user.dart';
import 'package:pgpulse/data/models/booking.dart';
import 'package:pgpulse/data/models/enums.dart';
import 'package:pgpulse/data/providers.dart';
import 'package:pgpulse/features/auth/auth_provider.dart';
import 'package:pgpulse/features/tenant/pg_detail_page.dart';
import 'package:pgpulse/features/tenant/rent_payment_details_page.dart';
import 'package:pgpulse/features/tenant/tenant_experience.dart';
import 'package:pgpulse/screens/home/home_screen.dart';
import 'package:pgpulse/screens/my_stay/my_stay_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('My Stay Pay rent opens rent payment details', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    final container = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(preferences),
        localDataStoreProvider.overrideWithValue(LocalDataStore(preferences)),
      ],
    );
    addTearDown(container.dispose);
    await container
        .read(authProvider.notifier)
        .login(const AppUser(name: 'Arun', phone: '2', role: UserRole.tenant));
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
            idStatus: 'Checked',
          ),
        );

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: Scaffold(body: MyStayScreen())),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Confirmed'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Pay rent'));
    await tester.pumpAndSettle();

    expect(find.text('Rent payment details'), findsOneWidget);
    expect(find.text('Current amount payable'), findsOneWidget);
  });

  testWidgets('Tenant Home Pay rent opens rent payment details', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    final container = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(preferences),
        localDataStoreProvider.overrideWithValue(LocalDataStore(preferences)),
        listingsProvider.overrideWith((ref) => const []),
      ],
    );
    addTearDown(container.dispose);
    await container
        .read(authProvider.notifier)
        .login(const AppUser(name: 'Arun', phone: '2', role: UserRole.tenant));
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
            idStatus: 'Checked',
          ),
        );
    final today = DateTime.now();
    final booking = Booking(
      id: 'test_current_stay',
      pgId: 'pg_guindy',
      pgName: 'Test PG',
      guestName: 'Arun',
      phone: '2',
      sharing: SharingType.two,
      ac: false,
      status: BookingStatus.requested,
      moveIn: DateTime(today.year, today.month, 1),
      checkOut: DateTime(today.year, today.month + 1, 1),
      bedCode: 'B1',
      rent: 9000,
    );
    expect(container.read(bookingsProvider.notifier).request(booking), isTrue);
    expect(
      container.read(bookingsProvider.notifier).approve(booking.id),
      isTrue,
    );
    expect(
      container
          .read(bookingsProvider.notifier)
          .recordPayment(booking.id, 'GPay'),
      isTrue,
    );

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: Scaffold(body: HomeScreen())),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.widgetWithText(FilledButton, 'Pay rent'));
    await tester.pumpAndSettle();

    expect(find.text('Rent payment details'), findsOneWidget);
    expect(find.text('Current amount payable'), findsOneWidget);
    expect(find.text('Room — · Bed B1'), findsOneWidget);
  });

  testWidgets(
    'Tenant Home shows recently viewed PGs instead of saved and recommended sections',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final preferences = await SharedPreferences.getInstance();
      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(preferences),
          localDataStoreProvider.overrideWithValue(LocalDataStore(preferences)),
        ],
      );
      addTearDown(container.dispose);
      final pg = MockData.listings.first;

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(home: Scaffold(body: HomeScreen())),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Recently Viewed PGs'), findsNothing);
      expect(find.text('Recommended for you'), findsNothing);
      expect(find.text('Saved PGs'), findsNothing);
      expect(
        find.text('PGs you open while browsing will appear here.'),
        findsNothing,
      );

      Navigator.of(tester.element(find.byType(HomeScreen))).push<void>(
        MaterialPageRoute<void>(builder: (_) => PgDetailPage(pgId: pg.id)),
      );
      await tester.pumpAndSettle();
      expect(container.read(recentlyViewedPgsProvider), [pg.id]);

      Navigator.of(tester.element(find.byType(PgDetailPage))).pop();
      await tester.pumpAndSettle();
      await tester.drag(find.byType(ListView).first, const Offset(0, -1600));
      await tester.pumpAndSettle();
      expect(find.text('Recently Viewed PGs'), findsOneWidget);
      expect(find.text(pg.name), findsOneWidget);

      await container.read(localDataStoreProvider).flush();
      final restored = ProviderContainer(
        overrides: [
          localDataStoreProvider.overrideWithValue(LocalDataStore(preferences)),
        ],
      );
      addTearDown(restored.dispose);
      expect(restored.read(recentlyViewedPgsProvider), [pg.id]);
    },
  );

  testWidgets('mock UPI selection does not mark rent as paid', (tester) async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final stay = MockData.bookings.firstWhere(
      (booking) => booking.id == 'bkg_arun_active',
    );

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          home: RentPaymentDetailsPage(stay: stay, tenantName: 'Arun'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Current amount payable'), findsOneWidget);
    await tester.tap(find.text('Continue to Pay'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Mock UPI payment. No money moves.'), findsOneWidget);
    await tester.tap(find.text('Pay ₹6,500'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 800));
    await tester.pumpAndSettle();

    expect(find.textContaining('No payment was processed'), findsOneWidget);
    expect(container.read(rentLedgerProvider).marks, isEmpty);
  });
}
