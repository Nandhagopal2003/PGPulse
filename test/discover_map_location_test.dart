import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:pgpulse/data/mock_data.dart';
import 'package:pgpulse/data/models/pg.dart';
import 'package:pgpulse/features/tenant/discover_map_view.dart';

void main() {
  late GeolocatorPlatform previousLocationPlatform;

  setUp(() {
    previousLocationPlatform = GeolocatorPlatform.instance;
  });

  tearDown(() {
    GeolocatorPlatform.instance = previousLocationPlatform;
  });

  test('legacy PG data without coordinates still loads', () {
    final legacyJson = MockData.listings.first.toJson()
      ..remove('latitude')
      ..remove('longitude');

    final pg = Pg.fromJson(legacyJson);

    expect(pg.latitude, isNull);
    expect(pg.longitude, isNull);
    expect(Pg.fromJson(MockData.listings.first.toJson()).latitude, isNotNull);
  });

  testWidgets('requests permission before location and reports denial', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    final platform = _FakeLocationPlatform()
      ..permission = LocationPermission.denied
      ..permissionResult = LocationPermission.denied;
    GeolocatorPlatform.instance = platform;
    final searchController = TextEditingController();
    addTearDown(searchController.dispose);

    await tester.pumpWidget(_mapHarness(searchController));
    await _pumpUntil(tester, find.text('Location permission was denied.'));

    expect(platform.calls, ['checkPermission', 'requestPermission']);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('waits until Discover is opened before requesting location', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    final platform = _FakeLocationPlatform()
      ..permission = LocationPermission.deniedForever;
    GeolocatorPlatform.instance = platform;
    final searchController = TextEditingController();
    addTearDown(searchController.dispose);

    await tester.pumpWidget(_mapHarness(searchController, isActive: false));
    await tester.pump();
    expect(platform.calls, isEmpty);

    await tester.pumpWidget(_mapHarness(searchController, isActive: true));
    await _pumpUntil(
      tester,
      find.text('Location permission is blocked. Enable it in app settings.'),
    );
    expect(platform.calls, ['checkPermission']);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('denied forever can be rechecked after returning from settings', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    final platform = _FakeLocationPlatform()
      ..permission = LocationPermission.deniedForever;
    GeolocatorPlatform.instance = platform;
    final searchController = TextEditingController();
    addTearDown(searchController.dispose);

    await tester.pumpWidget(_mapHarness(searchController));
    await _pumpUntil(
      tester,
      find.text('Location permission is blocked. Enable it in app settings.'),
    );
    expect(platform.calls, ['checkPermission']);

    platform.permission = LocationPermission.whileInUse;
    await tester.tap(find.text('Settings'));
    await tester.pump();
    expect(platform.openAppSettingsCalls, 1);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await _pumpUntilMarker(tester, const LatLng(12.3456, 78.9101));

    expect(
      platform.calls.where((call) => call == 'checkPermission'),
      hasLength(2),
    );
    expect(platform.getCurrentPositionCalls, 1);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('non-Android checks location services after permission', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    final platform = _FakeLocationPlatform()..locationServicesEnabled = false;
    GeolocatorPlatform.instance = platform;
    final searchController = TextEditingController();
    addTearDown(searchController.dispose);

    await tester.pumpWidget(_mapHarness(searchController));
    await _pumpUntil(tester, find.text('Location services are turned off.'));

    expect(platform.calls, ['checkPermission', 'isLocationServiceEnabled']);
    expect(platform.getCurrentPositionCalls, 0);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('Android location-off result does not retry until tapped', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    final platform = _FakeLocationPlatform()
      ..locationServicesEnabled = false
      ..onGetCurrentPosition = (_) async {
        throw const LocationServiceDisabledException();
      };
    GeolocatorPlatform.instance = platform;
    final searchController = TextEditingController();
    addTearDown(searchController.dispose);

    await tester.pumpWidget(_mapHarness(searchController));
    await _pumpUntil(tester, find.text('Location services are turned off.'));

    expect(platform.calls, ['checkPermission', 'getCurrentPosition']);
    expect(platform.lastLocationSettings?.accuracy, LocationAccuracy.high);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(platform.getCurrentPositionCalls, 1);

    await tester.tap(find.byTooltip('Current location'));
    await _pumpUntil(tester, find.text('Location services are turned off.'));
    expect(platform.getCurrentPositionCalls, 2);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('location timeout shows a retryable notice', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    final platform = _FakeLocationPlatform()
      ..onGetCurrentPosition = (_) async {
        throw TimeoutException('location timed out');
      };
    GeolocatorPlatform.instance = platform;
    final searchController = TextEditingController();
    addTearDown(searchController.dispose);

    await tester.pumpWidget(_mapHarness(searchController));
    await _pumpUntil(
      tester,
      find.text("Couldn't determine your location. Please try again."),
    );

    expect(platform.lastLocationSettings?.accuracy, LocationAccuracy.medium);
    expect(platform.getCurrentPositionCalls, 1);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('Android success uses high accuracy and shows the blue dot', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    final completer = Completer<Position>();
    final platform = _FakeLocationPlatform()
      ..onGetCurrentPosition = (_) => completer.future;
    GeolocatorPlatform.instance = platform;
    final searchController = TextEditingController();
    addTearDown(searchController.dispose);

    await tester.pumpWidget(_mapHarness(searchController));
    await tester.pump();

    expect(platform.getCurrentPositionCalls, 1);
    expect(platform.lastLocationSettings?.accuracy, LocationAccuracy.high);
    expect(
      tester
          .widget<FloatingActionButton>(find.byType(FloatingActionButton).first)
          .onPressed,
      isNull,
    );

    completer.complete(_position);
    await _pumpUntilMarker(tester, const LatLng(12.3456, 78.9101));

    expect(platform.getCurrentPositionCalls, 1);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('location success does not recenter after a user drag', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    final completer = Completer<Position>();
    final platform = _FakeLocationPlatform()
      ..onGetCurrentPosition = (_) => completer.future;
    GeolocatorPlatform.instance = platform;
    final searchController = TextEditingController();
    addTearDown(searchController.dispose);

    await tester.pumpWidget(_mapHarness(searchController));
    await tester.pump();
    final mapController = tester
        .widget<FlutterMap>(find.byType(FlutterMap))
        .mapController!;

    await tester.drag(find.byType(FlutterMap), const Offset(100, 40));
    await tester.pump(const Duration(milliseconds: 500));
    final centerAfterDrag = mapController.camera.center;

    completer.complete(_position);
    await _pumpUntilMarker(tester, const LatLng(12.3456, 78.9101));

    expect(mapController.camera.center, centerAfterDrag);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets(
    'only coordinate PGs get one PG marker and marker tap opens card',
    (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      final platform = _FakeLocationPlatform()
        ..permission = LocationPermission.deniedForever;
      GeolocatorPlatform.instance = platform;
      final searchController = TextEditingController();
      addTearDown(searchController.dispose);
      final legacyJson = MockData.listings.first.toJson()
        ..remove('latitude')
        ..remove('longitude');
      final approximatePg = Pg.fromJson(
        legacyJson,
      ).copyWith(id: 'legacy_pg', name: 'Legacy PG');
      final listings = [MockData.listings.first, approximatePg];

      await tester.pumpWidget(
        _mapHarness(searchController, listings: listings),
      );
      await tester.pump(const Duration(milliseconds: 100));

      final layer = tester.widget<MarkerLayer>(find.byType(MarkerLayer));
      expect(
        layer.markers.any(
          (marker) => marker.point == const LatLng(13.114574, 80.154780),
        ),
        isTrue,
      );
      expect(layer.markers, hasLength(1));
      expect(find.text('PG'), findsOneWidget);
      expect(
        find.byWidgetPredicate(
          (widget) =>
              widget is Semantics &&
              widget.properties.label ==
                  '${MockData.listings.first.name}, PG location',
        ),
        findsOneWidget,
      );
      final marker = tester
          .widget<MarkerLayer>(find.byType(MarkerLayer))
          .markers
          .single;
      expect(marker.width, 40);
      expect(marker.height, 40);

      await tester.tap(find.text('PG'));
      await tester.pump();
      expect(find.text('View Details'), findsOneWidget);
      debugDefaultTargetPlatformOverride = null;
    },
  );
}

Widget _mapHarness(
  TextEditingController searchController, {
  List<Pg> listings = MockData.listings,
  bool isActive = true,
}) {
  return MaterialApp(
    home: Scaffold(
      body: DiscoverMapView(
        listings: listings,
        isActive: isActive,
        savedPgIds: const {},
        savedOnly: false,
        onSavedOnlyChanged: (_) {},
        selectedArea: null,
        onAreaSelected: (_) {},
        searchController: searchController,
        onSearchChanged: (_) {},
        filtersActive: false,
        onOpenFilters: () {},
        onSavePg: (_) {},
        onOpenPg: (_) {},
      ),
    ),
  );
}

Future<void> _pumpUntil(WidgetTester tester, Finder finder) async {
  for (var attempt = 0; attempt < 40 && finder.evaluate().isEmpty; attempt++) {
    await tester.pump(const Duration(milliseconds: 25));
  }
  expect(finder, findsOneWidget);
}

Future<void> _pumpUntilMarker(WidgetTester tester, LatLng point) async {
  for (var attempt = 0; attempt < 40; attempt++) {
    await tester.pump(const Duration(milliseconds: 25));
    final layers = tester.widgetList<MarkerLayer>(find.byType(MarkerLayer));
    if (layers.any(
      (layer) => layer.markers.any((marker) => marker.point == point),
    )) {
      return;
    }
  }
  fail('No marker found at $point');
}

final _position = Position(
  longitude: 78.9101,
  latitude: 12.3456,
  timestamp: DateTime.utc(2026),
  accuracy: 1,
  altitude: 0,
  altitudeAccuracy: 1,
  heading: 0,
  headingAccuracy: 1,
  speed: 0,
  speedAccuracy: 1,
);

class _FakeLocationPlatform extends GeolocatorPlatform {
  LocationPermission permission = LocationPermission.whileInUse;
  LocationPermission permissionResult = LocationPermission.whileInUse;
  bool locationServicesEnabled = true;
  int openAppSettingsCalls = 0;
  int getCurrentPositionCalls = 0;
  LocationSettings? lastLocationSettings;
  final calls = <String>[];
  Future<Position> Function(LocationSettings?)? onGetCurrentPosition;

  @override
  Future<LocationPermission> checkPermission() async {
    calls.add('checkPermission');
    return permission;
  }

  @override
  Future<LocationPermission> requestPermission() async {
    calls.add('requestPermission');
    permission = permissionResult;
    return permissionResult;
  }

  @override
  Future<bool> isLocationServiceEnabled() async {
    calls.add('isLocationServiceEnabled');
    return locationServicesEnabled;
  }

  @override
  Future<Position> getCurrentPosition({LocationSettings? locationSettings}) {
    calls.add('getCurrentPosition');
    getCurrentPositionCalls++;
    lastLocationSettings = locationSettings;
    final onGetCurrentPosition = this.onGetCurrentPosition;
    return onGetCurrentPosition?.call(locationSettings) ??
        Future.value(_position);
  }

  @override
  Future<bool> openAppSettings() async {
    openAppSettingsCalls++;
    return true;
  }
}
