import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pgpulse/core/utils/formatters.dart';
import 'package:pgpulse/core/widgets/stat_card.dart';
import 'package:pgpulse/data/local_data_store.dart';
import 'package:pgpulse/data/mock_data.dart';
import 'package:pgpulse/data/models/app_user.dart';
import 'package:pgpulse/data/models/enums.dart';
import 'package:pgpulse/data/models/room.dart';
import 'package:pgpulse/data/models/tenant.dart';
import 'package:pgpulse/data/pg_geocoder.dart';
import 'package:pgpulse/data/providers.dart';
import 'package:pgpulse/features/auth/auth_provider.dart';
import 'package:pgpulse/features/owner/owner_home_page.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'support/fake_pg_geocoder.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('dashboard cards show counts and open their filtered lists', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final container = await _ownerContainer();
    addTearDown(container.dispose);

    final pg = container.read(currentOwnerPgProvider);
    final roomIds = container
        .read(roomsProvider)
        .where((room) => room.pgId == pg.id)
        .map((room) => room.id)
        .toSet();
    final beds = container
        .read(ownerBedsProvider)
        .where((bed) => roomIds.contains(bed.roomId))
        .toList();
    final uniqueTenantIds = <String>{};
    final rentRows = [
      for (final row in container.read(rentRowsProvider))
        if (row.tenant.pgId == pg.id && uniqueTenantIds.add(row.tenant.id)) row,
    ];
    final paid = rentRows
        .where((row) => row.status == RentCollectionStatus.paid)
        .length;
    final notPaid = rentRows.length - paid;
    expect(paid, greaterThan(0));

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: Scaffold(body: OwnerHomePage())),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('PG Occupancy'), findsOneWidget);
    expect(find.text('Monthly Rent Collection'), findsOneWidget);
    expect(find.byType(StatCard), findsNWidgets(5));
    expect(
      tester
          .widget<StatCard>(
            find.ancestor(
              of: find.text('Total Beds'),
              matching: find.byType(StatCard),
            ),
          )
          .value,
      '${beds.length}',
    );
    expect(
      tester
          .widget<StatCard>(
            find.ancestor(
              of: find.text('Occupied'),
              matching: find.byType(StatCard),
            ),
          )
          .value,
      '${beds.where((bed) => bed.status != BedStatus.vacant).length}',
    );
    expect(
      tester
          .widget<StatCard>(
            find.ancestor(
              of: find.text('Vacant'),
              matching: find.byType(StatCard),
            ),
          )
          .value,
      '${beds.where((bed) => bed.status == BedStatus.vacant).length}',
    );
    expect(
      tester
          .widget<StatCard>(
            find.ancestor(
              of: find.text('Paid Tenants'),
              matching: find.byType(StatCard),
            ),
          )
          .value,
      '$paid',
    );
    expect(
      tester
          .widget<StatCard>(
            find.ancestor(
              of: find.text('Not Paid Tenants'),
              matching: find.byType(StatCard),
            ),
          )
          .value,
      '$notPaid',
    );

    for (final card in const [
      ('Total Beds', 'Total Beds'),
      ('Occupied', 'Occupied Beds'),
      ('Vacant', 'Vacant Beds'),
      ('Paid Tenants', 'Paid Tenants'),
      ('Not Paid Tenants', 'Not Paid Tenants'),
    ]) {
      await tester.tap(find.text(card.$1).first);
      await tester.pumpAndSettle();
      expect(find.text(card.$2), findsOneWidget);
      expect(find.byTooltip('Back to Owner Dashboard'), findsOneWidget);
      if (card.$1 == 'Paid Tenants' && paid == 0) {
        expect(find.text('No paid tenants'), findsOneWidget);
      } else if (card.$1 == 'Paid Tenants') {
        expect(find.text('Paid'), findsWidgets);
      }
      await tester.tap(find.byTooltip('Back to Owner Dashboard'));
      await tester.pumpAndSettle();
    }

    final row = container
        .read(rentRowsProvider)
        .firstWhere((row) => row.status != RentCollectionStatus.paid);
    container
        .read(rentLedgerProvider.notifier)
        .markPaid(tenantId: row.tenant.id, bedId: row.bed.id, method: 'UPI');
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<StatCard>(
            find.ancestor(
              of: find.text('Paid Tenants'),
              matching: find.byType(StatCard),
            ),
          )
          .value,
      '${paid + 1}',
    );

    await tester.tap(find.text('Paid Tenants'));
    await tester.pumpAndSettle();
    expect(find.text(row.tenant.name), findsOneWidget);
    expect(find.text('Mobile: ${row.tenant.phone}'), findsOneWidget);
    expect(
      find.text('Room ${row.room.number} · Bed ${row.bed.code}'),
      findsOneWidget,
    );
    expect(
      find.text('Monthly rent: ${formatInr(row.tenant.rent)}'),
      findsWidgets,
    );
    await tester.tap(find.byTooltip('Back to Owner Dashboard'));
    await tester.pumpAndSettle();

    container.read(rentLedgerProvider.notifier).shiftMonth(1);
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<StatCard>(
            find.ancestor(
              of: find.text('Paid Tenants'),
              matching: find.byType(StatCard),
            ),
          )
          .value,
      '0',
    );
    expect(
      tester
          .widget<StatCard>(
            find.ancestor(
              of: find.text('Not Paid Tenants'),
              matching: find.byType(StatCard),
            ),
          )
          .value,
      '${rentRows.length}',
    );
  });

  testWidgets('switching the selected PG updates all summary counts', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(420, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final container = await _ownerContainer();
    addTearDown(container.dispose);

    final originalPg = container.read(currentOwnerPgProvider);
    final originalRoomIds = container
        .read(roomsProvider)
        .where((room) => room.pgId == originalPg.id)
        .map((room) => room.id)
        .toSet();
    final originalBedIds = <String>{};
    final originalBeds = [
      for (final bed in container.read(ownerBedsProvider))
        if (originalRoomIds.contains(bed.roomId) && originalBedIds.add(bed.id))
          bed,
    ];
    final originalTenantIds = <String>{};
    final originalRentRows = [
      for (final row in container.read(rentRowsProvider))
        if (row.tenant.pgId == originalPg.id &&
            originalTenantIds.add(row.tenant.id))
          row,
    ];

    final ownerPhone = MockData.ownerPg.ownerId;
    final secondPg = MockData.ownerPg.copyWith(
      id: 'summary_second_pg',
      name: 'Second PG',
      area: 'North',
      ownerId: ownerPhone,
      floors: 1,
      totalBeds: 2,
      bedsAvailable: 2,
    );
    expect(container.read(ownerPgsProvider.notifier).add(secondPg), isTrue);
    final room = Room(
      id: 'summary_second_room',
      pgId: secondPg.id,
      floor: 1,
      number: '201',
      sharing: SharingType.two,
    );
    expect(container.read(roomsProvider.notifier).addRoom(room), isTrue);
    final tenant = Tenant(
      id: 'summary_second_tenant',
      name: 'Second PG Tenant',
      phone: '9000000099',
      rent: 7000,
      ebShare: 0,
      checkIn: DateTime(2026, 11, 1),
      bedId: '${room.id}A',
      pgId: secondPg.id,
    );
    expect(
      container.read(ownerBedsProvider.notifier).assignTenant(tenant),
      isTrue,
    );
    container
        .read(rentLedgerProvider.notifier)
        .markPaid(tenantId: tenant.id, bedId: tenant.bedId, method: 'UPI');

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: Scaffold(body: OwnerHomePage())),
      ),
    );
    await tester.pumpAndSettle();
    _expectCardValue(tester, 'Total Beds', '2');
    _expectCardValue(tester, 'Occupied', '1');
    _expectCardValue(tester, 'Vacant', '1');
    _expectCardValue(tester, 'Paid Tenants', '1');
    _expectCardValue(tester, 'Not Paid Tenants', '0');

    await tester.tap(find.byTooltip('Switch PG'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(MockData.ownerPg.name).last);
    await tester.pumpAndSettle();
    expect(find.text(MockData.ownerPg.name), findsOneWidget);
    final originalOccupied = originalBeds
        .where((bed) => bed.status != BedStatus.vacant)
        .length;
    final originalPaid = originalRentRows
        .where((row) => row.status == RentCollectionStatus.paid)
        .length;
    _expectCardValue(tester, 'Total Beds', '${originalBeds.length}');
    _expectCardValue(tester, 'Occupied', '$originalOccupied');
    _expectCardValue(
      tester,
      'Vacant',
      '${originalBeds.length - originalOccupied}',
    );
    _expectCardValue(tester, 'Paid Tenants', '$originalPaid');
    _expectCardValue(
      tester,
      'Not Paid Tenants',
      '${originalRentRows.length - originalPaid}',
    );
  });

  testWidgets('rent counts use the authenticated owner PG', (tester) async {
    tester.view.physicalSize = const Size(420, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final container = await _ownerContainer();
    addTearDown(container.dispose);

    final otherOwnerPg = MockData.ownerPg.copyWith(
      id: 'another_owners_pg',
      name: 'Another Owner PG',
      ownerId: '9000000098',
    );
    expect(container.read(ownerPgsProvider.notifier).add(otherOwnerPg), isTrue);
    expect(container.read(currentOwnerPgProvider).id, MockData.ownerPg.id);
    expect(container.read(rentRowsProvider), isEmpty);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: Scaffold(body: OwnerHomePage())),
      ),
    );
    await tester.pumpAndSettle();

    final ledger = container.read(rentLedgerProvider);
    final correctPgRows = rentRowsForPg(
      pgId: MockData.ownerPg.id,
      ledger: ledger,
      rooms: container.read(roomsProvider),
      beds: container.read(ownerBedsProvider),
      tenants: container.read(tenantsProvider),
    );
    expect(correctPgRows, isNotEmpty);
    final correctPgPaid = correctPgRows
        .where((row) => row.status == RentCollectionStatus.paid)
        .length;
    _expectCardValue(tester, 'Paid Tenants', '$correctPgPaid');
    _expectCardValue(
      tester,
      'Not Paid Tenants',
      '${correctPgRows.length - correctPgPaid}',
    );
  });
}

void _expectCardValue(WidgetTester tester, String label, String value) {
  expect(
    tester
        .widget<StatCard>(
          find.ancestor(of: find.text(label), matching: find.byType(StatCard)),
        )
        .value,
    value,
  );
}

Future<ProviderContainer> _ownerContainer() async {
  SharedPreferences.setMockInitialValues({});
  final preferences = await SharedPreferences.getInstance();
  final store = LocalDataStore(preferences);
  final phone = MockData.ownerPg.ownerId;
  final container = ProviderContainer(
    overrides: [
      sharedPreferencesProvider.overrideWithValue(preferences),
      localDataStoreProvider.overrideWithValue(store),
      pgGeocoderProvider.overrideWithValue(FakePgGeocoder()),
    ],
  );
  await container
      .read(authProvider.notifier)
      .login(AppUser(name: 'Owner', phone: phone, role: UserRole.owner));
  return container;
}
