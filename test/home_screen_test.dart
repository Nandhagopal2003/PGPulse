import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:pgpulse/core/theme/app_colors.dart';
import 'package:pgpulse/data/local_data_store.dart';
import 'package:pgpulse/data/mock_data.dart';
import 'package:pgpulse/data/providers.dart';
import 'package:pgpulse/features/auth/auth_provider.dart';
import 'package:pgpulse/features/tenant/explore_page.dart';
import 'package:pgpulse/features/tenant/explore_query.dart';
import 'package:pgpulse/features/tenant/tenant_tab.dart';
import 'package:pgpulse/screens/home/home_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late GeolocatorPlatform previousLocationPlatform;

  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    previousLocationPlatform = GeolocatorPlatform.instance;
    GeolocatorPlatform.instance = _DeniedLocationPlatform();
  });

  tearDown(() {
    GeolocatorPlatform.instance = previousLocationPlatform;
  });

  testWidgets('Find Your Fit pills select one choice and tap again to clear', (
    tester,
  ) async {
    final container = await _testContainer();
    addTearDown(container.dispose);
    await tester.pumpWidget(_homeHarness(container));

    final men = find.widgetWithText(ChoiceChip, 'Men');
    final women = find.widgetWithText(ChoiceChip, 'Women');
    await tester.tap(men);
    await tester.pump();
    expect(tester.widget<ChoiceChip>(men).selected, isTrue);
    expect(tester.widget<ChoiceChip>(men).selectedColor, AppColors.primary);

    await tester.tap(women);
    await tester.pump();
    expect(tester.widget<ChoiceChip>(men).selected, isFalse);
    expect(tester.widget<ChoiceChip>(women).selected, isTrue);

    await tester.tap(women);
    await tester.pump();
    expect(tester.widget<ChoiceChip>(women).selected, isFalse);
  });

  testWidgets('recent PG without sharing details renders safely', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    final pg = MockData.listings.first.copyWith(sharing: const []);
    final container = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(preferences),
        localDataStoreProvider.overrideWithValue(LocalDataStore(preferences)),
        listingsProvider.overrideWithValue([pg]),
      ],
    );
    addTearDown(container.dispose);
    container.read(recentlyViewedPgsProvider.notifier).record(pg.id);

    await tester.pumpWidget(_homeHarness(container));
    await tester.drag(find.byType(ListView).first, const Offset(0, -1600));
    await tester.pumpAndSettle();

    expect(find.text('Recently Viewed PGs'), findsOneWidget);
    expect(find.text('${pg.area} · Sharing not specified'), findsOneWidget);
  });

  testWidgets('See matching PGs replaces Discover filters and opens Discover', (
    tester,
  ) async {
    final container = await _testContainer();
    addTearDown(container.dispose);
    await tester.pumpWidget(_homeAndDiscoverHarness(container));

    container.read(exploreAreaProvider.notifier).select('OMR');
    container
        .read(exploreAmenityFiltersProvider.notifier)
        .setFilters(
          const ExploreQuery(
            wifiAvailable: true,
            furnishing: FurnishingPreference.semiFurnished,
          ),
        );
    await tester.pump();

    await tester.tap(find.widgetWithText(ChoiceChip, 'Women'));
    await tester.tap(find.widgetWithText(ChoiceChip, '₹6k–9k'));
    await tester.tap(find.widgetWithText(ChoiceChip, 'Single Room'));
    await tester.tap(find.text('See matching PGs'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(container.read(tenantTabProvider), TenantTabIndex.discover);
    expect(container.read(exploreAreaProvider), isNull);
    expect(container.read(exploreAmenityFiltersProvider).wifiAvailable, isNull);
    expect(container.read(exploreAmenityFiltersProvider).furnishing, isNull);

    await tester.tap(find.byTooltip('Filters').last);
    await tester.pumpAndSettle();
    final filtersList = find.byType(ListView).last;
    await tester.drag(filtersList, const Offset(0, -600));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Women'));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Women'))
          .selected,
      isTrue,
    );
    await tester.drag(filtersList, const Offset(0, 800));
    await tester.pumpAndSettle();
    final budget = tester.widget<RangeSlider>(find.byType(RangeSlider));
    expect(budget.values.start, 6000);
    expect(budget.values.end, 8999);

    await tester.drag(filtersList, const Offset(0, -350));
    await tester.pumpAndSettle();
    expect(
      tester.widget<FilterChip>(find.widgetWithText(FilterChip, '1')).selected,
      isTrue,
    );
  });
}

Widget _homeHarness(ProviderContainer container) {
  return UncontrolledProviderScope(
    container: container,
    child: const MaterialApp(home: Scaffold(body: HomeScreen())),
  );
}

Future<ProviderContainer> _testContainer() async {
  SharedPreferences.setMockInitialValues({});
  final preferences = await SharedPreferences.getInstance();
  return ProviderContainer(
    overrides: [
      sharedPreferencesProvider.overrideWithValue(preferences),
      localDataStoreProvider.overrideWithValue(LocalDataStore(preferences)),
    ],
  );
}

Widget _homeAndDiscoverHarness(ProviderContainer container) {
  return UncontrolledProviderScope(
    container: container,
    child: MaterialApp(
      home: Scaffold(
        body: Consumer(
          builder: (context, ref, _) => IndexedStack(
            index: ref.watch(tenantTabProvider) == TenantTabIndex.discover
                ? 1
                : 0,
            children: const [HomeScreen(), ExplorePage()],
          ),
        ),
      ),
    ),
  );
}

class _DeniedLocationPlatform extends GeolocatorPlatform {
  @override
  Future<LocationPermission> checkPermission() async =>
      LocationPermission.deniedForever;
}
