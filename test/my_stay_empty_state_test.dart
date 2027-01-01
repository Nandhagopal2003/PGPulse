import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:pgpulse/data/local_data_store.dart';
import 'package:pgpulse/data/models/app_user.dart';
import 'package:pgpulse/data/models/booking.dart';
import 'package:pgpulse/data/models/enums.dart';
import 'package:pgpulse/data/models/leave_request.dart';
import 'package:pgpulse/data/providers.dart';
import 'package:pgpulse/features/auth/auth_provider.dart';
import 'package:pgpulse/features/tenant/tenant_shell.dart';
import 'package:pgpulse/features/tenant/tenant_tab.dart';
import 'package:pgpulse/screens/my_stay/my_stay_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late GeolocatorPlatform previousLocationPlatform;

  setUp(() {
    previousLocationPlatform = GeolocatorPlatform.instance;
    GeolocatorPlatform.instance = _DeniedLocationPlatform();
  });

  tearDown(() {
    GeolocatorPlatform.instance = previousLocationPlatform;
  });

  testWidgets('no booking shows the Explore PGs guide', (tester) async {
    tester.view.physicalSize = const Size(420, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final container = await _tenantContainer(emptyListings: true);
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: TenantShell()),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('My Stay').last);
    await tester.pumpAndSettle();

    expect(find.text('My Stay'), findsNWidgets(2));
    expect(find.text('Your accommodation, all in one place.'), findsOneWidget);
    expect(find.text('Your stay starts here!'), findsOneWidget);
    expect(
      find.text(
        "You haven't booked a PG yet. Find a comfortable place that feels like home.",
      ),
      findsOneWidget,
    );
    expect(find.text('Explore verified PGs.'), findsOneWidget);
    expect(find.text('Choose your preferred room and bed.'), findsOneWidget);
    expect(find.text('Book your stay with ease.'), findsOneWidget);
    expect(find.text('Pay rent'), findsNothing);
    expect(find.text('Requests & Complaints'), findsNothing);

    final exploreButton = find.widgetWithText(FilledButton, 'Explore PGs');
    await tester.ensureVisible(exploreButton);
    await tester.tap(exploreButton);
    await tester.pumpAndSettle();
    expect(container.read(tenantTabProvider), TenantTabIndex.discover);
    expect(find.byType(FlutterMap), findsOneWidget);
  });

  testWidgets('pending booking stays separate from active stay details', (
    tester,
  ) async {
    final container = await _tenantContainer();
    addTearDown(container.dispose);
    container
        .read(bookingsProvider.notifier)
        .request(
          Booking(
            id: 'pending-stay',
            pgId: 'pg_guindy',
            pgName: 'Test PG',
            guestName: 'New Tenant',
            phone: '9000000099',
            sharing: SharingType.two,
            ac: false,
            status: BookingStatus.requested,
            moveIn: DateTime.now(),
            rent: 9000,
          ),
        );

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: Scaffold(body: MyStayScreen())),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Booking pending confirmation'), findsOneWidget);
    expect(find.textContaining('Test PG'), findsOneWidget);
    expect(find.text('Waiting for owner approval'), findsOneWidget);
    expect(find.text('ACTIVE STAY'), findsNothing);
    expect(find.text('Pay rent'), findsNothing);
    expect(find.text('Requests & Complaints'), findsNothing);
  });

  testWidgets('approved booking shows and opens tenant payment', (
    tester,
  ) async {
    final container = await _tenantContainer();
    addTearDown(container.dispose);
    final now = DateTime.now();
    final requested = Booking(
      id: 'pending-first',
      pgId: 'pg_guindy',
      pgName: 'Test PG',
      guestName: 'New Tenant',
      phone: '9000000099',
      sharing: SharingType.two,
      ac: false,
      status: BookingStatus.requested,
      moveIn: now,
      rent: 9000,
      bedCode: 'B1',
      createdAt: now,
    );
    final approved = Booking(
      id: 'approved-payment',
      pgId: 'pg_guindy',
      pgName: 'Test PG',
      guestName: 'New Tenant',
      phone: '9000000099',
      sharing: SharingType.two,
      ac: false,
      status: BookingStatus.requested,
      moveIn: now,
      rent: 9000,
      bedCode: 'B1',
      createdAt: now.subtract(const Duration(minutes: 1)),
    );
    expect(container.read(bookingsProvider.notifier).request(approved), isTrue);
    expect(
      container.read(bookingsProvider.notifier).approve(approved.id),
      isTrue,
    );
    expect(
      container.read(bookingsProvider.notifier).request(requested),
      isTrue,
    );

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: Scaffold(body: MyStayScreen())),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Pay demo amount'), findsOneWidget);
    await tester.tap(find.text('Pay demo amount'));
    await tester.pumpAndSettle();
    expect(find.text('Mock UPI payment. No money moves.'), findsOneWidget);
  });

  testWidgets('old move-out plus new approval shows Pay', (tester) async {
    final container = await _tenantContainer();
    addTearDown(container.dispose);
    final now = DateTime.now();
    container
        .read(bookingsProvider.notifier)
        .request(
          Booking(
            id: 'old-completed',
            pgId: 'pg_guindy',
            pgName: 'Old PG',
            guestName: 'New Tenant',
            phone: '9000000099',
            sharing: SharingType.two,
            ac: false,
            status: BookingStatus.confirmed,
            moveIn: now.subtract(const Duration(days: 30)),
            rent: 9000,
            bedCode: 'B1',
            actualMoveOutAt: now.subtract(const Duration(days: 1)),
          ),
        );
    container
        .read(bookingsProvider.notifier)
        .request(
          Booking(
            id: 'new-approved',
            pgId: 'pg_guindy',
            pgName: 'New PG',
            guestName: 'New Tenant',
            phone: '9000000099',
            sharing: SharingType.two,
            ac: false,
            status: BookingStatus.requested,
            moveIn: now,
            rent: 9000,
            bedCode: 'B2',
            createdAt: now,
          ),
        );
    expect(
      container.read(bookingsProvider.notifier).approve('new-approved'),
      isTrue,
    );

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: Scaffold(body: MyStayScreen())),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Pay demo amount'), findsOneWidget);
  });

  testWidgets('paid booking with unchecked ID shows waiting message', (
    tester,
  ) async {
    final container = await _tenantContainer();
    addTearDown(container.dispose);
    final now = DateTime.now();
    container
        .read(bookingsProvider.notifier)
        .request(
          Booking(
            id: 'paid-unchecked',
            pgId: 'pg_guindy',
            pgName: 'Test PG',
            guestName: 'New Tenant',
            phone: '9000000099',
            sharing: SharingType.two,
            ac: false,
            status: BookingStatus.confirmed,
            approvedAt: now,
            moveIn: now,
            rent: 9000,
            bedCode: 'B1',
            upiApp: 'GPay',
            bookingAmount: 9000,
          ),
        );

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: Scaffold(body: MyStayScreen())),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Payment received'), findsOneWidget);
    expect(find.text('Waiting for owner to check your ID.'), findsOneWidget);
  });

  testWidgets('old rejection is hidden after a new booking', (tester) async {
    final container = await _tenantContainer();
    addTearDown(container.dispose);
    final now = DateTime.now();
    container
        .read(bookingsProvider.notifier)
        .request(
          Booking(
            id: 'old-rejected',
            pgId: 'pg_guindy',
            pgName: 'Old PG',
            guestName: 'New Tenant',
            phone: '9000000099',
            sharing: SharingType.two,
            ac: false,
            status: BookingStatus.cancelled,
            moveIn: now.subtract(const Duration(days: 10)),
            rent: 9000,
            rejectionReason: 'Old reason',
            createdAt: now.subtract(const Duration(days: 2)),
          ),
        );
    container
        .read(bookingsProvider.notifier)
        .request(
          Booking(
            id: 'new-request',
            pgId: 'pg_guindy',
            pgName: 'New PG',
            guestName: 'New Tenant',
            phone: '9000000099',
            sharing: SharingType.two,
            ac: false,
            status: BookingStatus.requested,
            moveIn: now,
            rent: 9000,
            createdAt: now,
          ),
        );

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: Scaffold(body: MyStayScreen())),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('Old reason'), findsNothing);
    expect(find.text('Waiting for owner approval'), findsOneWidget);
  });

  testWidgets('confirmed move-out displays the completed-stay empty state', (
    tester,
  ) async {
    final container = await _tenantContainer();
    addTearDown(container.dispose);
    final now = DateTime.now();
    final booking = Booking(
      id: 'completed-stay',
      pgId: 'pg_guindy',
      pgName: 'Test PG',
      guestName: 'New Tenant',
      phone: '9000000099',
      sharing: SharingType.two,
      ac: false,
      status: BookingStatus.requested,
      moveIn: now,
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
    final request = LeaveRequest(
      id: 'completed-stay-leave',
      pgId: booking.pgId,
      bookingId: booking.id,
      tenantName: booking.guestName,
      tenantPhone: booking.phone,
      bedId: '',
      roomNumber: '201',
      requestedMoveOut: now,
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
      container
          .read(leaveRequestsProvider.notifier)
          .approve(request.id, 'Approved.'),
      isTrue,
    );
    container
        .read(leaveRequestsProvider.notifier)
        .completeDueMoveOuts(request.requestedMoveOut);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: Scaffold(body: MyStayScreen())),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('No Active Stay'), findsOneWidget);
    expect(
      find.text(
        'Your stay has been completed. Explore PGs to find your next stay.',
      ),
      findsOneWidget,
    );
    expect(find.text('ACTIVE STAY'), findsNothing);
  });
}

class _DeniedLocationPlatform extends GeolocatorPlatform {
  @override
  Future<LocationPermission> checkPermission() async =>
      LocationPermission.deniedForever;
}

Future<ProviderContainer> _tenantContainer({bool emptyListings = false}) async {
  SharedPreferences.setMockInitialValues({});
  final preferences = await SharedPreferences.getInstance();
  final overrides = [
    sharedPreferencesProvider.overrideWithValue(preferences),
    localDataStoreProvider.overrideWithValue(LocalDataStore(preferences)),
  ];
  if (emptyListings) {
    overrides.add(listingsProvider.overrideWith((ref) => const []));
  }
  final container = ProviderContainer(overrides: overrides);
  await container
      .read(authProvider.notifier)
      .login(
        const AppUser(
          name: 'New Tenant',
          phone: '9000000099',
          role: UserRole.tenant,
        ),
      );
  return container;
}
