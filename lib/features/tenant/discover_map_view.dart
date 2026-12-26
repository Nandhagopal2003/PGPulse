import 'dart:async';

import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, kIsWeb, TargetPlatform;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:pgpulse/core/theme/app_colors.dart';
import 'package:pgpulse/core/utils/formatters.dart';
import 'package:pgpulse/data/models/pg.dart';
import 'package:pgpulse/features/tenant/explore_query.dart';

const discoverAreas = ['Ambattur', 'OMR', 'Thoraipakkam', 'Tambaram', 'Guindy'];

const _chennaiCenter = LatLng(13.0800915, 80.2807978);

const discoverAreaCenters = <String, LatLng>{
  'ambattur': LatLng(13.1055654, 80.1639586),
  'omr': LatLng(12.9177529, 80.2306568),
  'thoraipakkam': LatLng(12.9501929, 80.2407096),
  'tambaram': LatLng(12.9245279, 80.1150525),
  'guindy': LatLng(13.0087095, 80.2203646),
};

LatLng? discoverAreaCenter(String area) =>
    discoverAreaCenters[area.trim().toLowerCase()];

bool _hasCoordinates(Pg pg) {
  final latitude = pg.latitude;
  final longitude = pg.longitude;
  return latitude != null &&
      longitude != null &&
      latitude >= -90 &&
      latitude <= 90 &&
      longitude >= -180 &&
      longitude <= 180;
}

LatLng? _locationForPg(Pg pg) {
  if (_hasCoordinates(pg)) return LatLng(pg.latitude!, pg.longitude!);
  if (pg.latitude != null || pg.longitude != null) return null;
  return discoverAreaCenter(pg.area);
}

class DiscoverMapView extends StatefulWidget {
  const DiscoverMapView({
    super.key,
    required this.listings,
    this.isActive = true,
    required this.savedPgIds,
    required this.savedOnly,
    required this.onSavedOnlyChanged,
    required this.selectedArea,
    required this.onAreaSelected,
    required this.searchController,
    required this.onSearchChanged,
    required this.filtersActive,
    required this.onOpenFilters,
    required this.onSavePg,
    required this.onOpenPg,
  });

  final List<Pg> listings;
  final bool isActive;
  final Set<String> savedPgIds;
  final bool savedOnly;
  final ValueChanged<bool> onSavedOnlyChanged;
  final String? selectedArea;
  final ValueChanged<String?> onAreaSelected;
  final TextEditingController searchController;
  final ValueChanged<String> onSearchChanged;
  final bool filtersActive;
  final VoidCallback onOpenFilters;
  final ValueChanged<Pg> onSavePg;
  final ValueChanged<Pg> onOpenPg;

  @override
  State<DiscoverMapView> createState() => _DiscoverMapViewState();
}

class _DiscoverMapViewState extends State<DiscoverMapView>
    with WidgetsBindingObserver {
  late final PageController _cardController;
  late final FocusNode _searchFocus;
  late final StreamController<void> _tileReset;
  late MapController _mapController;
  List<String>? _selectedPgIds;
  LatLng? _currentLocation;
  (LatLng, double)? _pendingMove;
  bool _mapReady = false;
  bool _tileError = false;
  bool _locating = false;
  bool _hasRequestedLocation = false;
  int _mapGestureRevision = 0;
  bool _returningFromSettings = false;
  bool _showSearchResults = false;
  bool _offerLocationSettings = false;
  String? _locationMessage;
  int _selectedPage = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _cardController = PageController();
    _searchFocus = FocusNode()..addListener(_handleSearchFocus);
    _tileReset = StreamController<void>.broadcast();
    _mapController = MapController();
    if (widget.isActive) _requestLocationAfterFirstFrame();
  }

  @override
  void didUpdateWidget(covariant DiscoverMapView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selectedArea != widget.selectedArea) {
      final area = widget.selectedArea;
      _moveMap(
        area == null
            ? _chennaiCenter
            : discoverAreaCenter(area) ?? _chennaiCenter,
        area == null ? 11 : 14,
      );
    }
    if (!oldWidget.isActive && widget.isActive && !_hasRequestedLocation) {
      _requestLocationAfterFirstFrame();
    }
    if (oldWidget.listings.map((pg) => pg.id).join('|') !=
        widget.listings.map((pg) => pg.id).join('|')) {
      _selectedPage = 0;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _cardController.hasClients) {
          _cardController.jumpToPage(0);
        }
      });
    }
  }

  @override
  void dispose() {
    _searchFocus
      ..removeListener(_handleSearchFocus)
      ..dispose();
    WidgetsBinding.instance.removeObserver(this);
    _cardController.dispose();
    _mapController.dispose();
    _tileReset.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final coordinateListings = widget.listings
        .where(_hasCoordinates)
        .toList(growable: false);
    final groupedListings = _groupListingsByArea(
      widget.listings.where((pg) => !_hasCoordinates(pg)),
    );
    final markers = <Marker>[
      for (final pg in coordinateListings)
        Marker(
          point: LatLng(pg.latitude!, pg.longitude!),
          width: 48,
          height: 48,
          child: _AreaMarker(
            area: pg.area,
            count: 1,
            approximate: false,
            onTap: () => _showPgs([pg]),
          ),
        ),
      for (final entry in groupedListings.entries)
        Marker(
          point: discoverAreaCenter(entry.key)!,
          width: 190,
          height: 70,
          child: _AreaMarker(
            area: entry.key,
            count: entry.value.length,
            approximate: true,
            onTap: () => _showPgs(entry.value),
          ),
        ),
      if (_currentLocation case final location?)
        Marker(
          point: location,
          width: 42,
          height: 42,
          child: const _CurrentLocationMarker(),
        ),
    ];
    final selectedPgs = _selectedPgs;
    final showSearchResults =
        _showSearchResults &&
        _searchFocus.hasFocus &&
        widget.listings.isNotEmpty;
    final hasUnmappedListings = widget.listings.any(
      (pg) => _locationForPg(pg) == null,
    );
    final hasMappedListings =
        coordinateListings.isNotEmpty || groupedListings.isNotEmpty;

    return LayoutBuilder(
      builder: (context, constraints) {
        final selectedCardHeight = constraints.maxWidth < 400 ? 232.0 : 186.0;
        return Stack(
          fit: StackFit.expand,
          children: [
            FlutterMap(
              mapController: _mapController,
              options: MapOptions(
                initialCenter: widget.selectedArea == null
                    ? _chennaiCenter
                    : discoverAreaCenter(widget.selectedArea!) ??
                          _chennaiCenter,
                initialZoom: widget.selectedArea == null ? 11 : 14,
                minZoom: 8,
                maxZoom: 19,
                onMapReady: _handleMapReady,
                onPositionChanged: (_, hasGesture) {
                  if (hasGesture) _mapGestureRevision++;
                },
              ),
              children: [
                TileLayer(
                  urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                  userAgentPackageName: 'com.pgpulse.pgpulse',
                  maxNativeZoom: 19,
                  reset: _tileReset.stream,
                  errorTileCallback: _handleTileError,
                ),
                MarkerLayer(markers: markers),
                RichAttributionWidget(
                  alignment: AttributionAlignment.bottomLeft,
                  attributions: const [
                    TextSourceAttribution('© OpenStreetMap contributors'),
                  ],
                ),
              ],
            ),
            SafeArea(
              child: Stack(
                children: [
                  Positioned(
                    top: 8,
                    left: 12,
                    right: 12,
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 860),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            _SearchBar(
                              controller: widget.searchController,
                              focusNode: _searchFocus,
                              filtersActive: widget.filtersActive,
                              onChanged: (value) {
                                widget.onSearchChanged(value);
                                setState(
                                  () => _showSearchResults = value
                                      .trim()
                                      .isNotEmpty,
                                );
                              },
                              onTap: () =>
                                  setState(() => _showSearchResults = true),
                              onClear: _clearSearch,
                              onFilters: widget.onOpenFilters,
                            ),
                            const SizedBox(height: 10),
                            SizedBox(
                              height: 40,
                              child: ListView.separated(
                                scrollDirection: Axis.horizontal,
                                itemCount: discoverAreas.length,
                                separatorBuilder: (_, __) =>
                                    const SizedBox(width: 8),
                                itemBuilder: (context, index) {
                                  final area = discoverAreas[index];
                                  final selected = widget.selectedArea == area;
                                  return ChoiceChip(
                                    label: Text(area),
                                    selected: selected,
                                    showCheckmark: false,
                                    selectedColor: AppColors.primary,
                                    backgroundColor: Colors.white,
                                    labelStyle: TextStyle(
                                      color: selected
                                          ? Colors.white
                                          : AppColors.text,
                                      fontWeight: FontWeight.w600,
                                    ),
                                    onSelected: (_) => widget.onAreaSelected(
                                      selected ? null : area,
                                    ),
                                  );
                                },
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  if (showSearchResults)
                    Positioned(
                      top: 108,
                      left: 12,
                      right: 12,
                      child: Center(
                        child: ConstrainedBox(
                          constraints: BoxConstraints(
                            maxWidth: 860,
                            maxHeight: constraints.maxHeight * 0.42,
                          ),
                          child: _SearchResults(
                            listings: widget.listings,
                            onSelect: _openSearchResult,
                          ),
                        ),
                      ),
                    ),
                  if (!_mapReady)
                    const Center(
                      child: Card(
                        child: Padding(
                          padding: EdgeInsets.symmetric(
                            horizontal: 18,
                            vertical: 12,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              ),
                              SizedBox(width: 12),
                              Text('Loading map...'),
                            ],
                          ),
                        ),
                      ),
                    ),
                  if (!_tileError && widget.listings.isEmpty)
                    Positioned(
                      top: constraints.maxHeight * 0.42,
                      left: 24,
                      right: 24,
                      child: Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 420),
                          child: _MapMessageCard(
                            icon: Icons.search_off,
                            title: 'No PGs match',
                            message: widget.savedOnly
                                ? 'No saved PGs match these filters. Try adjusting your filters.'
                                : 'Try another search, area, or filter.',
                          ),
                        ),
                      ),
                    )
                  else if (!hasMappedListings &&
                      selectedPgs.isEmpty &&
                      !_tileError &&
                      !showSearchResults)
                    Positioned(
                      top: constraints.maxHeight * 0.42,
                      left: 24,
                      right: 24,
                      child: Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 420),
                          child: _MapMessageCard(
                            icon: Icons.location_off_outlined,
                            title: 'Location unavailable',
                            message:
                                'These PGs have no supported area location. '
                                'Search to open a matching PG without a map pin.',
                            actionLabel: 'Show PG results',
                            onAction: () {
                              _searchFocus.requestFocus();
                              setState(() => _showSearchResults = true);
                            },
                          ),
                        ),
                      ),
                    ),
                  if (_tileError)
                    Positioned(
                      top: constraints.maxHeight * 0.32,
                      left: 24,
                      right: 24,
                      child: Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 420),
                          child: _MapMessageCard(
                            icon: Icons.wifi_off_outlined,
                            title: 'Map tiles could not load',
                            message:
                                'Check your connection and try loading the map again.',
                            actionLabel: 'Retry',
                            onAction: _retryTiles,
                          ),
                        ),
                      ),
                    ),
                  if (hasUnmappedListings &&
                      groupedListings.isNotEmpty &&
                      !showSearchResults)
                    Positioned(
                      left: 16,
                      right: 76,
                      bottom: selectedPgs.isEmpty
                          ? 18
                          : selectedCardHeight + 36,
                      child: Align(
                        alignment: Alignment.bottomLeft,
                        child: _LocationUnavailableHint(
                          onTap: () {
                            _searchFocus.requestFocus();
                            setState(() => _showSearchResults = true);
                          },
                        ),
                      ),
                    ),
                  if (selectedPgs.isNotEmpty)
                    Positioned(
                      left: 12,
                      right: 12,
                      bottom: 56,
                      child: Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 720),
                          child: _SelectedPgCarousel(
                            height: selectedCardHeight,
                            controller: _cardController,
                            listings: selectedPgs,
                            savedPgIds: widget.savedPgIds,
                            selectedPage: _selectedPage,
                            onPageChanged: (index) =>
                                setState(() => _selectedPage = index),
                            onClose: () =>
                                setState(() => _selectedPgIds = null),
                            onSave: widget.onSavePg,
                            onOpen: widget.onOpenPg,
                          ),
                        ),
                      ),
                    ),
                  Positioned(
                    right: 16,
                    bottom: selectedPgs.isEmpty ? 20 : selectedCardHeight + 56,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        FloatingActionButton.small(
                          heroTag: 'discover-current-location',
                          tooltip: 'Current location',
                          onPressed: _locating
                              ? null
                              : _centerOnCurrentLocation,
                          backgroundColor: Colors.white,
                          foregroundColor: AppColors.primary,
                          child: _locating
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(Icons.my_location),
                        ),
                        const SizedBox(height: 10),
                        FloatingActionButton.small(
                          heroTag: 'discover-saved-pgs',
                          tooltip: widget.savedOnly
                              ? 'Show all PGs'
                              : 'Saved PGs',
                          onPressed: () =>
                              widget.onSavedOnlyChanged(!widget.savedOnly),
                          backgroundColor: widget.savedOnly
                              ? AppColors.primary
                              : Colors.white,
                          foregroundColor: widget.savedOnly
                              ? Colors.white
                              : AppColors.primary,
                          child: Icon(
                            widget.savedOnly
                                ? Icons.favorite
                                : Icons.favorite_border,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (_locationMessage case final message?)
                    Positioned(
                      left: 12,
                      right: 76,
                      bottom: selectedPgs.isEmpty
                          ? 84
                          : selectedCardHeight + 100,
                      child: Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 640),
                          child: _LocationNotice(
                            message: message,
                            showSettings: _offerLocationSettings,
                            onSettings: _openLocationSettings,
                            onClose: () => setState(() {
                              _locationMessage = null;
                              _offerLocationSettings = false;
                            }),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  List<Pg> get _selectedPgs {
    final ids = _selectedPgIds;
    if (ids == null) return const [];
    final byId = {for (final pg in widget.listings) pg.id: pg};
    return [
      for (final id in ids)
        if (byId[id] case final pg?) pg,
    ];
  }

  Map<String, List<Pg>> _groupListingsByArea(Iterable<Pg> listings) {
    final groups = <String, Map<String, Pg>>{};
    for (final pg in listings) {
      if (_hasCoordinates(pg)) continue;
      if (pg.latitude != null || pg.longitude != null) continue;
      if (discoverAreaCenter(pg.area) == null) continue;
      groups.putIfAbsent(pg.area.trim(), () => {})[pg.id] = pg;
    }
    return {
      for (final entry in groups.entries)
        entry.key: entry.value.values.toList(),
    };
  }

  void _handleMapReady() {
    if (!mounted) return;
    setState(() => _mapReady = true);
    final pending = _pendingMove;
    if (pending != null) {
      _pendingMove = null;
      _mapController.move(pending.$1, pending.$2);
    }
  }

  void _handleTileError(TileImage tile, Object error, StackTrace? stackTrace) {
    if (!mounted || _tileError) return;
    setState(() => _tileError = true);
  }

  void _retryTiles() {
    setState(() => _tileError = false);
    _tileReset.add(null);
  }

  void _moveMap(LatLng center, double zoom) {
    if (_mapReady) {
      _mapController.move(center, zoom);
    } else {
      _pendingMove = (center, zoom);
    }
  }

  void _handleSearchFocus() {
    if (!mounted) return;
    setState(() {
      if (_searchFocus.hasFocus) {
        _showSearchResults = true;
      } else {
        _showSearchResults = false;
      }
    });
  }

  void _clearSearch() {
    widget.searchController.clear();
    widget.onSearchChanged('');
    _searchFocus.unfocus();
  }

  void _openSearchResult(Pg pg) {
    final center = _locationForPg(pg);
    if (center != null) {
      _moveMap(center, 14);
    }
    _showPgs([pg]);
    _searchFocus.unfocus();
  }

  void _showPgs(List<Pg> pgs) {
    setState(() {
      _selectedPgIds = pgs.map((pg) => pg.id).toList();
      _selectedPage = 0;
    });
    if (_cardController.hasClients) {
      _cardController.jumpToPage(0);
    }
  }

  Future<void> _centerOnCurrentLocation() async {
    if (_locating) return;
    _hasRequestedLocation = true;
    final mapGestureRevision = _mapGestureRevision;
    setState(() {
      _locating = true;
      _locationMessage = null;
      _offerLocationSettings = false;
    });
    try {
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }

      if (permission == LocationPermission.denied) {
        _showLocationMessage('Location permission was denied.');
        return;
      }
      if (permission == LocationPermission.deniedForever) {
        _showLocationMessage(
          kIsWeb
              ? 'Location permission is blocked. Allow it in your browser site settings.'
              : 'Location permission is blocked. Enable it in app settings.',
          offerSettings: !kIsWeb,
        );
        return;
      }

      final isAndroid =
          !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
      if (!isAndroid && !await Geolocator.isLocationServiceEnabled()) {
        _showLocationMessage(
          'Location services are turned off.',
          offerSettings: !kIsWeb,
        );
        return;
      }

      final position = await Geolocator.getCurrentPosition(
        locationSettings: LocationSettings(
          accuracy: isAndroid ? LocationAccuracy.high : LocationAccuracy.medium,
          timeLimit: const Duration(seconds: 20),
        ),
      );
      if (!mounted) return;
      final location = LatLng(position.latitude, position.longitude);
      setState(() {
        _currentLocation = location;
        _locationMessage = null;
      });
      if (_mapGestureRevision == mapGestureRevision) _moveMap(location, 15);
    } on LocationServiceDisabledException {
      _showLocationMessage(
        'Location services are turned off.',
        offerSettings: !kIsWeb,
      );
    } on PermissionDeniedException {
      _showLocationMessage('Location permission was denied.');
    } on PermissionDefinitionsNotFoundException {
      _showLocationMessage('Location permission setup is incomplete.');
    } on PermissionRequestInProgressException {
      _showLocationMessage('A location permission request is already active.');
    } on TimeoutException {
      _showLocationMessage(
        "Couldn't determine your location. Please try again.",
      );
    } on PlatformException {
      _showLocationMessage('Current location is unavailable on this device.');
    } on MissingPluginException {
      _showLocationMessage('Current location is not supported on this device.');
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  void _requestLocationAfterFirstFrame() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && widget.isActive && !_hasRequestedLocation) {
        _centerOnCurrentLocation();
      }
    });
  }

  void _showLocationMessage(String message, {bool offerSettings = false}) {
    if (!mounted) return;
    setState(() {
      _locationMessage = message;
      _offerLocationSettings = offerSettings;
    });
  }

  Future<void> _openLocationSettings() async {
    if (kIsWeb) return;
    _returningFromSettings = true;
    try {
      final opened = _locationMessage?.contains('app settings') == true
          ? await Geolocator.openAppSettings()
          : await Geolocator.openLocationSettings();
      if (!opened) _returningFromSettings = false;
    } on PlatformException {
      _returningFromSettings = false;
      _showLocationMessage('Unable to open location settings.');
    } on MissingPluginException {
      _returningFromSettings = false;
      _showLocationMessage(
        'Location settings are not supported on this device.',
      );
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed ||
        !_returningFromSettings ||
        !widget.isActive) {
      return;
    }
    _returningFromSettings = false;
    _centerOnCurrentLocation();
  }
}

class _SearchBar extends StatelessWidget {
  const _SearchBar({
    required this.controller,
    required this.focusNode,
    required this.filtersActive,
    required this.onChanged,
    required this.onTap,
    required this.onClear,
    required this.onFilters,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final bool filtersActive;
  final ValueChanged<String> onChanged;
  final VoidCallback onTap;
  final VoidCallback onClear;
  final VoidCallback onFilters;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      elevation: 6,
      shadowColor: const Color(0x260F172A),
      borderRadius: BorderRadius.circular(18),
      child: Row(
        children: [
          const SizedBox(width: 14),
          const Icon(Icons.search, color: AppColors.textMuted),
          const SizedBox(width: 10),
          Expanded(
            child: TextField(
              controller: controller,
              focusNode: focusNode,
              textInputAction: TextInputAction.search,
              decoration: const InputDecoration(
                hintText: 'Search PG or area',
                border: InputBorder.none,
                isDense: true,
              ),
              onTap: onTap,
              onChanged: onChanged,
            ),
          ),
          if (controller.text.isNotEmpty)
            IconButton(
              tooltip: 'Clear search',
              onPressed: onClear,
              icon: const Icon(Icons.close),
            ),
          IconButton.filled(
            tooltip: 'Filters',
            style: IconButton.styleFrom(
              backgroundColor: AppColors.accent,
              foregroundColor: const Color(0xFF1C1403),
            ),
            onPressed: onFilters,
            icon: Icon(
              Icons.tune,
              color: filtersActive ? AppColors.primary : null,
            ),
          ),
          const SizedBox(width: 8),
        ],
      ),
    );
  }
}

class _SearchResults extends StatelessWidget {
  const _SearchResults({required this.listings, required this.onSelect});

  final List<Pg> listings;
  final ValueChanged<Pg> onSelect;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      elevation: 8,
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: ListView.separated(
        shrinkWrap: true,
        padding: const EdgeInsets.symmetric(vertical: 4),
        itemCount: listings.length,
        separatorBuilder: (_, __) => const Divider(height: 1),
        itemBuilder: (context, index) {
          final pg = listings[index];
          final location = _locationForPg(pg);
          return ListTile(
            leading: const Icon(Icons.apartment_outlined),
            title: Text(pg.name, maxLines: 1, overflow: TextOverflow.ellipsis),
            subtitle: Text(
              location != null
                  ? '${pg.area}${_hasCoordinates(pg) ? '' : ' · Approximate'}'
                  : 'Location unavailable',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            trailing: Text(
              formatInr(pg.priceFrom),
              style: Theme.of(context).textTheme.labelLarge?.copyWith(
                color: AppColors.primary,
                fontWeight: FontWeight.w700,
              ),
            ),
            onTap: () => onSelect(pg),
          );
        },
      ),
    );
  }
}

class _AreaMarker extends StatelessWidget {
  const _AreaMarker({
    required this.area,
    required this.count,
    required this.approximate,
    required this.onTap,
  });

  final String area;
  final int count;
  final bool approximate;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final label = '$area · $count ${count == 1 ? 'PG' : 'PGs'}';
    if (!approximate) {
      return Semantics(
        button: true,
        label: '$label, PG location',
        child: Material(
          color: Colors.white,
          elevation: 5,
          shape: const CircleBorder(),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: onTap,
            child: const SizedBox(
              width: 48,
              height: 48,
              child: Icon(
                Icons.location_on,
                color: AppColors.primary,
                size: 30,
              ),
            ),
          ),
        ),
      );
    }

    return Semantics(
      button: true,
      label: approximate ? '$label, approximate' : '$label, PG location',
      child: Material(
        color: Colors.white,
        elevation: 5,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.location_on,
                  color: AppColors.primary,
                  size: 25,
                ),
                const SizedBox(width: 6),
                Flexible(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: AppColors.text,
                          fontWeight: FontWeight.w700,
                          fontSize: 12,
                        ),
                      ),
                      Text(
                        approximate ? 'Approximate' : 'PG location',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: AppColors.textMuted,
                          fontSize: 10,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SelectedPgCarousel extends StatelessWidget {
  const _SelectedPgCarousel({
    required this.height,
    required this.controller,
    required this.listings,
    required this.savedPgIds,
    required this.selectedPage,
    required this.onPageChanged,
    required this.onClose,
    required this.onSave,
    required this.onOpen,
  });

  final double height;
  final PageController controller;
  final List<Pg> listings;
  final Set<String> savedPgIds;
  final int selectedPage;
  final ValueChanged<int> onPageChanged;
  final VoidCallback onClose;
  final ValueChanged<Pg> onSave;
  final ValueChanged<Pg> onOpen;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      child: Stack(
        children: [
          PageView.builder(
            controller: controller,
            itemCount: listings.length,
            onPageChanged: onPageChanged,
            itemBuilder: (context, index) {
              final pg = listings[index];
              return _SelectedPgCard(
                pg: pg,
                saved: savedPgIds.contains(pg.id),
                onSave: () => onSave(pg),
                onOpen: () => onOpen(pg),
              );
            },
          ),
          Positioned(
            top: 8,
            right: 8,
            child: IconButton.filledTonal(
              tooltip: 'Close PG details',
              visualDensity: VisualDensity.compact,
              onPressed: onClose,
              icon: const Icon(Icons.close, size: 18),
            ),
          ),
          if (listings.length > 1)
            Positioned(
              bottom: 10,
              right: 14,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: AppColors.background,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  '${selectedPage + 1} / ${listings.length}',
                  style: Theme.of(context).textTheme.labelSmall,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _SelectedPgCard extends StatelessWidget {
  const _SelectedPgCard({
    required this.pg,
    required this.saved,
    required this.onSave,
    required this.onOpen,
  });

  final Pg pg;
  final bool saved;
  final VoidCallback onSave;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final location = _locationForPg(pg);
    final imageHeight = MediaQuery.sizeOf(context).width < 400 ? 200.0 : 154.0;
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 2, vertical: 3),
      color: Colors.white,
      elevation: 8,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Row(
          children: [
            Container(
              width: 94,
              height: imageHeight,
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [AppColors.primary, AppColors.primaryDark],
                ),
                borderRadius: BorderRadius.circular(14),
              ),
              child: const Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Image(
                    image: AssetImage('assets/brand/PGPulse_app_icon_512.png'),
                    width: 42,
                    height: 42,
                  ),
                  SizedBox(height: 8),
                  Padding(
                    padding: EdgeInsets.symmetric(horizontal: 6),
                    child: Text(
                      'Photo unavailable',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.white, fontSize: 10),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          pg.name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                      ),
                      IconButton(
                        tooltip: saved ? 'Saved PG' : 'Save PG',
                        visualDensity: VisualDensity.compact,
                        onPressed: onSave,
                        icon: Icon(
                          saved ? Icons.favorite : Icons.favorite_border,
                          color: saved ? AppColors.vacant : AppColors.primary,
                        ),
                      ),
                    ],
                  ),
                  Text(
                    location != null
                        ? '${pg.area}${_hasCoordinates(pg) ? '' : ' · Approximate'}'
                        : 'Location unavailable',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(
                      context,
                    ).textTheme.bodySmall?.copyWith(color: AppColors.textMuted),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${formatInr(pg.priceFrom)} / month',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      color: AppColors.primary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Wrap(
                    spacing: 10,
                    runSpacing: 2,
                    children: [
                      Text(
                        bedsAvailableLabel(pg.bedsAvailable),
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      if (pg.reviewCount > 0 && pg.rating > 0)
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.star,
                              color: AppColors.accent,
                              size: 15,
                            ),
                            const SizedBox(width: 3),
                            Text(
                              '${pg.rating} (${pg.reviewCount})',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ],
                        ),
                    ],
                  ),
                  const Spacer(),
                  Align(
                    alignment: Alignment.centerRight,
                    child: FilledButton(
                      onPressed: onOpen,
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(118, 36),
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                      ),
                      child: const Text('View Details'),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CurrentLocationMarker extends StatelessWidget {
  const _CurrentLocationMarker();

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.blue.withValues(alpha: 0.16),
        shape: BoxShape.circle,
      ),
      alignment: Alignment.center,
      child: Container(
        width: 17,
        height: 17,
        decoration: BoxDecoration(
          color: Colors.blue,
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white, width: 3),
          boxShadow: const [
            BoxShadow(color: Color(0x440F172A), blurRadius: 5, spreadRadius: 1),
          ],
        ),
      ),
    );
  }
}

class _MapMessageCard extends StatelessWidget {
  const _MapMessageCard({
    required this.icon,
    required this.title,
    required this.message,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final String title;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      elevation: 8,
      borderRadius: BorderRadius.circular(18),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: AppColors.primary, size: 30),
            const SizedBox(height: 8),
            Text(title, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 4),
            Text(
              message,
              textAlign: TextAlign.center,
              style: Theme.of(
                context,
              ).textTheme.bodyMedium?.copyWith(color: AppColors.textMuted),
            ),
            if (actionLabel != null && onAction != null) ...[
              const SizedBox(height: 10),
              TextButton(onPressed: onAction, child: Text(actionLabel!)),
            ],
          ],
        ),
      ),
    );
  }
}

class _LocationUnavailableHint extends StatelessWidget {
  const _LocationUnavailableHint({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      elevation: 4,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: const Padding(
          padding: EdgeInsets.symmetric(horizontal: 12, vertical: 9),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.location_off_outlined, size: 16, color: AppColors.due),
              SizedBox(width: 7),
              Flexible(
                child: Text(
                  'Some PG locations unavailable · Search',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 11, color: AppColors.text),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LocationNotice extends StatelessWidget {
  const _LocationNotice({
    required this.message,
    required this.showSettings,
    required this.onSettings,
    required this.onClose,
  });

  final String message;
  final bool showSettings;
  final VoidCallback onSettings;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      elevation: 5,
      borderRadius: BorderRadius.circular(14),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
        child: Row(
          children: [
            const Icon(Icons.location_disabled_outlined, color: AppColors.due),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                message,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
            if (showSettings)
              TextButton(onPressed: onSettings, child: const Text('Settings')),
            IconButton(
              tooltip: 'Dismiss',
              visualDensity: VisualDensity.compact,
              onPressed: onClose,
              icon: const Icon(Icons.close, size: 18),
            ),
          ],
        ),
      ),
    );
  }
}
