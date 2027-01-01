import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

final pgGeocoderProvider = Provider<PgGeocoder>((ref) {
  final geocoder = NominatimPgGeocoder();
  ref.onDispose(geocoder.close);
  return geocoder;
});

abstract interface class PgGeocoder {
  Future<LatLng?> geocode({required String address, required String area});
}

class NominatimPgGeocoder implements PgGeocoder {
  NominatimPgGeocoder({http.Client? client})
    : _client = client ?? http.Client();

  static const _minimumRequestInterval = Duration(seconds: 1);
  static const _userAgent =
      'ColivPulse/1.0 (https://github.com/Nandhagopal2003/PGPulse)';

  final http.Client _client;
  Future<void> _requestQueue = Future<void>.value();
  DateTime? _lastRequestCompletedAt;

  @override
  Future<LatLng?> geocode({required String address, required String area}) {
    final result = Completer<LatLng?>();
    _requestQueue = _requestQueue.then((_) async {
      try {
        final lastRequestCompletedAt = _lastRequestCompletedAt;
        if (lastRequestCompletedAt != null) {
          final wait = lastRequestCompletedAt
              .add(_minimumRequestInterval)
              .difference(DateTime.now());
          if (wait > Duration.zero) await Future<void>.delayed(wait);
        }
        result.complete(await _lookup(address: address, area: area));
      } on Exception catch (error, stackTrace) {
        result.completeError(error, stackTrace);
      } finally {
        _lastRequestCompletedAt = DateTime.now();
      }
    });
    return result.future;
  }

  Future<LatLng?> _lookup({
    required String address,
    required String area,
  }) async {
    final query = [
      address.trim(),
      area.trim(),
      'Chennai',
    ].where((part) => part.isNotEmpty).join(', ');
    if (query == 'Chennai') return null;

    final response = await _client.get(
      Uri.https('nominatim.openstreetmap.org', '/search', {
        'q': query,
        'format': 'jsonv2',
        'limit': '1',
      }),
      headers: const {'User-Agent': _userAgent},
    );
    if (response.statusCode != 200) {
      throw http.ClientException(
        'Nominatim returned HTTP ${response.statusCode}.',
        response.request?.url,
      );
    }

    final results = jsonDecode(response.body);
    if (results is! List || results.isEmpty || results.first is! Map) {
      return null;
    }
    final first = results.first as Map;
    final latitudeValue = first['lat'];
    final longitudeValue = first['lon'];
    final latitude = latitudeValue is String || latitudeValue is num
        ? double.tryParse('$latitudeValue')
        : null;
    final longitude = longitudeValue is String || longitudeValue is num
        ? double.tryParse('$longitudeValue')
        : null;
    if (latitude == null ||
        longitude == null ||
        latitude < -90 ||
        latitude > 90 ||
        longitude < -180 ||
        longitude > 180) {
      return null;
    }
    return LatLng(latitude, longitude);
  }

  void close() => _client.close();
}
