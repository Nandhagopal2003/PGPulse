import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pgpulse/core/utils/formatters.dart';
import 'package:pgpulse/data/local_data_store.dart';
import 'package:pgpulse/data/models/app_user.dart';
import 'package:pgpulse/data/models/enums.dart';
import 'package:pgpulse/data/models/tenant.dart';
import 'package:pgpulse/data/providers.dart';
import 'package:pgpulse/features/auth/auth_provider.dart';
import 'package:pgpulse/features/owner/add_walkin_page.dart';
import 'package:pgpulse/features/owner/beds_page.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('occupied bed opens tenant details instead of walk-in form', (
    tester,
  ) async {
    _setViewport(tester);
    final setup = await _ownerContainer();
    addTearDown(setup.dispose);
    final tenant = setup.container
        .read(tenantsProvider)
        .firstWhere((item) => item.bedId == '101A');

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: setup.container,
        child: const MaterialApp(home: BedsPage()),
      ),
    );
    await tester.ensureVisible(find.byKey(const ValueKey('bed-101A')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('bed-101A')));
    await tester.pumpAndSettle();

    expect(find.text('Bed A · Room 101'), findsOneWidget);
    expect(find.text('Occupied by'), findsOneWidget);
    expect(find.text(tenant.name), findsWidgets);
    expect(find.text('+91 ${formatPhone(tenant.phone)}'), findsOneWidget);
    expect(find.text('WhatsApp Chat'), findsOneWidget);
    expect(find.text('Call'), findsOneWidget);
    expect(find.text('Rental Amount'), findsOneWidget);
    expect(find.text('Check-in Date'), findsOneWidget);
    expect(find.text('Last Invoice'), findsOneWidget);
    expect(find.text('Occupied'), findsWidgets);
    expect(find.byType(AddWalkinPage), findsNothing);
  });

  testWidgets('vacant bed validates and registers a persisted walk-in', (
    tester,
  ) async {
    _setViewport(tester);
    final setup = await _ownerContainer();
    addTearDown(setup.dispose);
    final availableBefore = setup.container.read(ownerPgProvider).bedsAvailable;
    expect(
      setup.container.read(currentOwnerPgsProvider).map((pg) => pg.id),
      contains('pg_balaji'),
    );
    final walkinBed = setup.container
        .read(ownerBedsProvider)
        .firstWhere((item) => item.id == '104B');
    expect(walkinBed.status, BedStatus.vacant);
    expect(
      setup.container
          .read(roomsProvider)
          .any((room) => room.id == walkinBed.roomId),
      isTrue,
    );

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: setup.container,
        child: const MaterialApp(home: BedsPage()),
      ),
    );
    await tester.ensureVisible(find.byKey(const ValueKey('bed-104B')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('bed-104B')));
    await tester.pumpAndSettle();
    expect(find.byType(AddWalkinPage), findsOneWidget);
    expect(find.text('Add Walkin'), findsOneWidget);
    expect(find.text('Floor 1 · Room 104 · Bed B'), findsOneWidget);
    expect(find.text('This bed is no longer available.'), findsNothing);
    expect(find.byKey(const ValueKey('walkin_first_name')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('walkin_date')));
    await tester.pumpAndSettle();
    expect(find.byType(DatePickerDialog), findsOneWidget);
    await tester.tap(find.text('Cancel').last);
    await tester.pumpAndSettle();

    await tester.tap(find.widgetWithText(FilledButton, 'Add'));
    await tester.pumpAndSettle();
    expect(find.byType(AddWalkinPage), findsOneWidget);
    expect(find.text('Enter the first name.'), findsOneWidget);
    expect(find.text('Enter a valid 10-digit mobile number.'), findsOneWidget);

    await tester.enterText(
      find.byKey(const ValueKey('walkin_first_name')),
      'Asha',
    );
    await tester.enterText(find.byKey(const ValueKey('walkin_mobile')), '123');
    await tester.enterText(
      find.byKey(const ValueKey('walkin_email')),
      'not-an-email',
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Add'));
    await tester.pumpAndSettle();
    expect(find.text('Enter a valid 10-digit mobile number.'), findsOneWidget);
    expect(find.text('Enter a valid email address.'), findsOneWidget);

    await tester.enterText(
      find.byKey(const ValueKey('walkin_mobile')),
      '9876543210',
    );
    await tester.enterText(
      find.byKey(const ValueKey('walkin_email')),
      'asha@example.com',
    );
    await tester.enterText(
      find.byKey(const ValueKey('walkin_last_name')),
      'Kumar',
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Add'));
    await tester.pumpAndSettle();

    expect(find.byType(AddWalkinPage), findsNothing);
    expect(find.text('Walk-in tenant added successfully.'), findsOneWidget);
    final roomCard = find
        .ancestor(of: find.text('Room 104'), matching: find.byType(Container))
        .first;
    expect(
      find.descendant(of: roomCard, matching: find.text('0 vacant')),
      findsOneWidget,
    );
    final bed = setup.container
        .read(ownerBedsProvider)
        .firstWhere((item) => item.id == '104B');
    expect(bed.status, BedStatus.paid);
    expect(bed.tenantId, isNotNull);
    final tenant = setup.container
        .read(tenantsProvider)
        .firstWhere((item) => item.id == bed.tenantId);
    expect(tenant.name, 'Asha Kumar');
    expect(tenant.phone, '9876543210');
    expect(tenant.email, 'asha@example.com');
    expect(tenant.pgId, 'pg_balaji');
    expect(tenant.roomNumber, '104');
    expect(tenant.bedCode, 'B');
    expect(tenant.rent, setup.container.read(ownerPgProvider).priceFrom);
    expect(
      setup.container.read(ownerPgProvider).bedsAvailable,
      availableBefore - 1,
    );

    await setup.store.flush();
    setup.dispose();
    final restarted = ProviderContainer(
      overrides: [localDataStoreProvider.overrideWithValue(setup.store)],
    );
    addTearDown(restarted.dispose);
    final persistedBed = restarted
        .read(ownerBedsProvider)
        .firstWhere((item) => item.id == '104B');
    final persistedTenant = restarted
        .read(tenantsProvider)
        .firstWhere((item) => item.id == persistedBed.tenantId);
    expect(persistedBed.status, BedStatus.paid);
    expect(persistedTenant.name, 'Asha Kumar');
    expect(persistedTenant.email, 'asha@example.com');
    expect(restarted.read(ownerPgProvider).bedsAvailable, availableBefore - 1);
  });

  test('an occupied bed cannot be assigned to a second tenant', () async {
    final setup = await _ownerContainer();
    addTearDown(setup.dispose);
    final before = setup.container.read(tenantsProvider);

    final assigned = setup.container
        .read(ownerBedsProvider.notifier)
        .assignTenant(
          Tenant(
            id: 'duplicate_assignment',
            name: 'Second Tenant',
            phone: '9876543210',
            rent: 7000,
            ebShare: 0,
            checkIn: DateTime.now(),
            bedId: '101A',
            pgId: 'pg_balaji',
          ),
        );

    expect(assigned, isFalse);
    expect(setup.container.read(tenantsProvider), before);
    expect(
      setup.container
          .read(ownerBedsProvider)
          .firstWhere((item) => item.id == '101A')
          .tenantId,
      'tenant_101A',
    );
  });
}

Future<_OwnerSetup> _ownerContainer() async {
  SharedPreferences.setMockInitialValues({});
  final preferences = await SharedPreferences.getInstance();
  final store = LocalDataStore(preferences);
  final container = ProviderContainer(
    overrides: [
      sharedPreferencesProvider.overrideWithValue(preferences),
      localDataStoreProvider.overrideWithValue(store),
    ],
  );
  await container
      .read(authProvider.notifier)
      .login(
        const AppUser(
          name: 'Test Owner',
          phone: '9000000001',
          role: UserRole.owner,
        ),
      );
  return _OwnerSetup(container, store);
}

void _setViewport(WidgetTester tester) {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

class _OwnerSetup {
  _OwnerSetup(this.container, this.store);

  final ProviderContainer container;
  final LocalDataStore store;
  bool _disposed = false;

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    container.dispose();
  }
}
