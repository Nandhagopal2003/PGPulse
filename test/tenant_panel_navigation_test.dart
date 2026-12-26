import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:pgpulse/data/local_data_store.dart';
import 'package:pgpulse/features/auth/auth_provider.dart';
import 'package:pgpulse/features/tenant/tenant_shell.dart';
import 'package:pgpulse/features/tenant/tenant_tab.dart';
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

  testWidgets('tenant navigation orders Home, My Stay, Discover, Support', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    final container = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(preferences),
        localDataStoreProvider.overrideWithValue(LocalDataStore(preferences)),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: TenantShell()),
      ),
    );
    await tester.pumpAndSettle();

    final destinations = tester
        .widgetList<NavigationDestination>(find.byType(NavigationDestination))
        .map((destination) => destination.label)
        .toList();
    expect(destinations, ['Home', 'My Stay', 'Discover', 'Support']);

    await tester.tap(find.byType(NavigationDestination).at(1));
    await tester.pumpAndSettle();
    expect(container.read(tenantTabProvider), TenantTabIndex.myStay);

    await tester.tap(find.byType(NavigationDestination).at(2));
    await tester.pumpAndSettle();
    expect(container.read(tenantTabProvider), TenantTabIndex.discover);
  });
}

class _DeniedLocationPlatform extends GeolocatorPlatform {
  @override
  Future<LocationPermission> checkPermission() async =>
      LocationPermission.deniedForever;
}
