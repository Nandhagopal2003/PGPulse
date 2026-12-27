import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:pgpulse/data/mock_data.dart';
import 'package:pgpulse/data/models/enums.dart';
import 'package:pgpulse/data/models/pg.dart';
import 'package:pgpulse/data/models/pg_listing.dart';
import 'package:pgpulse/data/pg_geocoder.dart';
import 'package:pgpulse/data/providers.dart';
import 'package:pgpulse/features/tenant/explore_page.dart';
import 'package:pgpulse/features/tenant/explore_query.dart';

import 'support/fake_pg_geocoder.dart';

void main() {
  late GeolocatorPlatform previousLocationPlatform;

  setUp(() {
    previousLocationPlatform = GeolocatorPlatform.instance;
    GeolocatorPlatform.instance = _DeniedLocationPlatform();
  });

  tearDown(() {
    GeolocatorPlatform.instance = previousLocationPlatform;
  });

  test('explore filters by area, sharing, food and budget', () {
    final listings = MockData.listings;
    final guindy = const ExploreQuery(area: 'Guindy');
    expect(listings.where(guindy.matches).map((pg) => pg.name), [
      'Guindy Gate PG',
    ]);

    final fourSharing = const ExploreQuery(sharing: {SharingType.four});
    expect(listings.where(fourSharing.matches).single.area, 'OMR');

    final noFood = const ExploreQuery(food: false);
    expect(listings.where(noFood.matches).single.name, 'Guindy Gate PG');

    final women = const ExploreQuery(gender: PgGender.women);
    expect(listings.where(women.matches).length, 2);

    final tight = const ExploreQuery(maxBudget: 5000);
    expect(listings.where(tight.matches), isEmpty);

    expect(bedsAvailableLabel(2), '2 beds available');
    expect(bedsAvailableLabel(1), '1 bed available');
  });

  test('Wi-Fi availability filters distinguish available and unavailable', () {
    final wifiPg = MockData.listings.first.copyWith(amenities: const ['Wi-Fi']);
    final noWifiPg = MockData.listings.last.copyWith(amenities: const []);
    expect(const ExploreQuery(wifiAvailable: true).matches(wifiPg), isTrue);
    expect(const ExploreQuery(wifiAvailable: false).matches(noWifiPg), isTrue);
    expect(const ExploreQuery(wifiAvailable: false).matches(wifiPg), isFalse);
    expect(const ExploreQuery(wifiAvailable: true).matches(noWifiPg), isFalse);
  });

  test('furnishing filter distinguishes fully and semi-furnished listings', () {
    final fullyFurnishedPg = MockData.listings.first.copyWith(
      amenities: const ['Fully Furnished'],
    );
    final semiFurnishedPg = MockData.listings.last.copyWith(
      amenities: const ['Semi-Furnished'],
    );
    const fullyFurnished = ExploreQuery(
      furnishing: FurnishingPreference.fullyFurnished,
    );
    const semiFurnished = ExploreQuery(
      furnishing: FurnishingPreference.semiFurnished,
    );
    expect(fullyFurnished.matches(fullyFurnishedPg), isTrue);
    expect(fullyFurnished.matches(semiFurnishedPg), isFalse);
    expect(semiFurnished.matches(semiFurnishedPg), isTrue);
    expect(semiFurnished.matches(fullyFurnishedPg), isFalse);
  });

  test('reset clears Wi-Fi and furnishing filters', () {
    const query = ExploreQuery(
      wifiAvailable: false,
      furnishing: FurnishingPreference.fullyFurnished,
    );
    final cleared = query.clearedSheet();
    expect(cleared.wifiAvailable, isNull);
    expect(cleared.furnishing, isNull);
  });

  test('available-only query excludes full PGs', () {
    final available = MockData.listings.first;
    final full = available.copyWith(bedsAvailable: 0);
    const query = ExploreQuery(availableOnly: true);

    expect(query.matches(available), isTrue);
    expect(query.matches(full), isFalse);
    expect(query.clearedSheet().availableOnly, isFalse);
  });

  test('only live listings are exposed for discovery', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    expect(
      container
          .read(pgListingsProvider)
          .any((listing) => listing.pg.id == MockData.pendingPg.id),
      isTrue,
    );
    expect(
      container
          .read(listingsProvider)
          .any((pg) => pg.id == MockData.pendingPg.id),
      isFalse,
    );
  });

  testWidgets('filter sheet applies Wi-Fi and furnishing selections', (
    tester,
  ) async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: Scaffold(body: ExplorePage())),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Filters'));
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ListView).last, const Offset(0, -600));
    await tester.pumpAndSettle();
    expect(find.text('Wi-Fi'), findsOneWidget);
    expect(find.text('Furnishing'), findsOneWidget);
    expect(find.text('Fully Furnished'), findsOneWidget);
    expect(find.text('Semi-Furnished'), findsOneWidget);

    await tester.tap(find.text('Available'));
    await tester.ensureVisible(find.text('Semi-Furnished'));
    await tester.tap(find.text('Semi-Furnished'));
    await tester.tap(find.text('Apply'));
    await tester.pumpAndSettle();

    final filters = container.read(exploreAmenityFiltersProvider);
    expect(filters.wifiAvailable, isTrue);
    expect(filters.furnishing, FurnishingPreference.semiFurnished);
  });

  testWidgets('Discover is map-only and maps listings at PG coordinates', (
    tester,
  ) async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: Scaffold(body: ExplorePage())),
      ),
    );
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.byType(FlutterMap), findsOneWidget);
    expect(find.text('List'), findsNothing);
    expect(find.text('Map'), findsNothing);
    expect(find.text('Browse list'), findsNothing);
    final bookings = container.read(bookingsProvider);
    final visibleListings = [
      for (final pg in container.read(listingsProvider))
        pg.copyWith(bedsAvailable: listedBeds(pg, bookings)),
    ].where(const ExploreQuery(availableOnly: true).matches);
    final ambatturCount = visibleListings
        .where((pg) => pg.area == 'Ambattur')
        .length;
    expect(ambatturCount, 2);
    final coordinateListingCount = visibleListings
        .where((pg) => pg.latitude != null && pg.longitude != null)
        .length;
    final pgMarkers = find.byWidgetPredicate(
      (widget) =>
          widget is Semantics &&
          widget.properties.label?.endsWith(', PG location') == true,
    );
    expect(pgMarkers, findsNWidgets(coordinateListingCount));
    expect(find.text('PG'), findsNWidgets(coordinateListingCount));

    final markerTapTarget = find.descendant(
      of: pgMarkers.first,
      matching: find.byType(InkWell),
    );
    await tester.tapAt(tester.getCenter(markerTapTarget));
    await tester.pump();
    expect(find.text('View Details'), findsOneWidget);
  });

  testWidgets('saved PGs without coordinates are geocoded and persisted', (
    tester,
  ) async {
    const location = LatLng(12.9001, 80.2001);
    final geocoder = FakePgGeocoder(result: location);
    final container = ProviderContainer(
      overrides: [pgGeocoderProvider.overrideWithValue(geocoder)],
    );
    addTearDown(container.dispose);
    final pg = MockData.listings.first.copyWith(
      id: 'pg_saved_legacy',
      clearCoordinates: true,
    );
    container
        .read(pgListingsProvider.notifier)
        .upsertOwned(pg, status: PgListingStatus.live);
    container.read(savedPgsProvider.notifier).toggle(pg.id);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: Scaffold(body: ExplorePage())),
      ),
    );
    await tester.pump();

    final savedPg = container
        .read(pgListingsProvider)
        .singleWhere((listing) => listing.pg.id == pg.id)
        .pg;
    expect(geocoder.requests, hasLength(1));
    expect(savedPg.latitude, location.latitude);
    expect(savedPg.longitude, location.longitude);
    expect(savedPg.locationLookupAttempted, isTrue);
    expect(
      tester
          .widget<MarkerLayer>(find.byType(MarkerLayer))
          .markers
          .any((marker) => marker.point == location),
      isTrue,
    );
  });

  testWidgets('map and PG preview adapt to phone and wide layouts', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final container = ProviderContainer();
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: Scaffold(body: ExplorePage())),
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));
    await tester.tap(find.byType(TextField));
    await tester.enterText(find.byType(TextField), 'Sri Balaji');
    await tester.pump();
    await tester.tap(find.text("Sri Balaji Men's PG"));
    await tester.pump();
    expect(find.text('View Details'), findsOneWidget);
    expect(tester.takeException(), isNull);

    tester.view.physicalSize = const Size(1440, 900);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byType(FlutterMap), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('saved PGs button filters markers and shows an empty state', (
    tester,
  ) async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: Scaffold(body: ExplorePage())),
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));

    await tester.tap(find.byTooltip('Saved PGs'));
    await tester.pump();
    expect(find.text('No PGs match'), findsOneWidget);
    expect(
      find.text(
        'No saved PGs match these filters. Try adjusting your filters.',
      ),
      findsOneWidget,
    );

    await tester.tap(find.byTooltip('Show all PGs'));
    await tester.pump();
    expect(find.text('No PGs match'), findsNothing);
  });

  testWidgets('unmatched listing areas remain openable from search results', (
    tester,
  ) async {
    final legacyJson = MockData.listings.first.toJson()
      ..remove('latitude')
      ..remove('longitude');
    final pg = Pg.fromJson(legacyJson).copyWith(
      id: 'pg_unknown_area',
      name: 'Northside House',
      area: 'Northside',
    );
    final container = ProviderContainer(
      overrides: [
        listingsProvider.overrideWithValue([pg]),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: Scaffold(body: ExplorePage())),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));

    await tester.enterText(find.byType(TextField), 'Northside');
    await tester.pump();
    expect(find.text('Location unavailable'), findsOneWidget);

    await tester.tap(find.text('Northside House'));
    await tester.pump();
    expect(find.text('View Details'), findsOneWidget);
    expect(find.text('Location unavailable'), findsOneWidget);
  });

  testWidgets('current location surfaces a denied-permission state', (
    tester,
  ) async {
    final previousPlatform = GeolocatorPlatform.instance;
    GeolocatorPlatform.instance = _DeniedLocationPlatform();
    addTearDown(() => GeolocatorPlatform.instance = previousPlatform);

    final container = ProviderContainer();
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: Scaffold(body: ExplorePage())),
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));

    await tester.tap(find.byTooltip('Current location'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(
      find.text('Location permission is blocked. Enable it in app settings.'),
      findsOneWidget,
    );
  });
}

class _DeniedLocationPlatform extends GeolocatorPlatform {
  @override
  Future<bool> isLocationServiceEnabled() async => true;

  @override
  Future<LocationPermission> checkPermission() async =>
      LocationPermission.deniedForever;
}
