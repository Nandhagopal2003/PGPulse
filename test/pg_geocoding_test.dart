import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:pgpulse/data/mock_data.dart';
import 'package:pgpulse/data/models/pg_listing.dart';
import 'package:pgpulse/data/pg_geocoder.dart';
import 'package:pgpulse/data/providers.dart';

import 'support/fake_pg_geocoder.dart';

void main() {
  test('Nominatim identifies ColivPulse and rate limits requests', () async {
    final requests = <http.Request>[];
    final requestTimes = <Duration>[];
    final stopwatch = Stopwatch()..start();
    final geocoder = NominatimPgGeocoder(
      client: MockClient((request) async {
        requests.add(request);
        requestTimes.add(stopwatch.elapsed);
        return http.Response(
          jsonEncode([
            {'lat': '12.9', 'lon': '80.2'},
          ]),
          200,
        );
      }),
    );
    addTearDown(geocoder.close);

    await Future.wait([
      geocoder.geocode(address: '18 Mount Road', area: 'Porur'),
      geocoder.geocode(address: '2 South Street', area: 'Guindy'),
    ]);

    expect(requests, hasLength(2));
    expect(
      requests.first.url.queryParameters['q'],
      '18 Mount Road, Porur, Chennai',
    );
    expect(requests.first.headers['user-agent'], contains('ColivPulse'));
    expect(
      (requestTimes[1] - requestTimes[0]).inMilliseconds,
      greaterThanOrEqualTo(1000),
    );
  });

  test('new owner PG is geocoded and coordinates are persisted', () async {
    final geocoder = FakePgGeocoder(result: const LatLng(12.9, 80.2));
    final container = ProviderContainer(
      overrides: [pgGeocoderProvider.overrideWithValue(geocoder)],
    );
    addTearDown(container.dispose);
    container.read(planProvider.notifier).setPlan(PgPlan.pro);
    final pg = MockData.ownerPg.copyWith(
      id: 'pg_geocoding_created',
      name: 'Geocoding PG',
      area: 'Porur',
      address: '18 Mount Road, Porur',
      clearCoordinates: true,
    );

    expect(container.read(ownerPgsProvider.notifier).add(pg), isTrue);
    await container.read(pgLocationLookupProvider).lookup(pg.id);

    final saved = container
        .read(ownerPgsProvider)
        .singleWhere((item) => item.id == pg.id);
    expect(geocoder.requests, [(address: pg.address, area: pg.area)]);
    expect(saved.latitude, 12.9);
    expect(saved.longitude, 80.2);
    expect(saved.locationLookupAttempted, isTrue);
  });

  test('saved PG lookup miss is persisted and not repeated', () async {
    final geocoder = FakePgGeocoder();
    final container = ProviderContainer(
      overrides: [pgGeocoderProvider.overrideWithValue(geocoder)],
    );
    addTearDown(container.dispose);
    final pg = MockData.listings.last.copyWith(
      id: 'pg_saved_without_location',
      area: 'Northside',
      address: 'Unknown address',
      clearCoordinates: true,
    );
    container
        .read(pgListingsProvider.notifier)
        .upsertOwned(pg, status: PgListingStatus.live);
    container.read(savedPgsProvider.notifier).toggle(pg.id);

    final lookup = container.read(pgLocationLookupProvider);
    await lookup.lookup(pg.id);
    await lookup.lookup(pg.id);

    final savedListing = container
        .read(pgListingsProvider)
        .singleWhere((listing) => listing.pg.id == pg.id);
    expect(geocoder.requests, [(address: pg.address, area: pg.area)]);
    expect(savedListing.pg.latitude, isNull);
    expect(savedListing.pg.longitude, isNull);
    expect(savedListing.pg.locationLookupAttempted, isTrue);
  });
}
