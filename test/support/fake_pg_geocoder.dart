import 'package:latlong2/latlong.dart';
import 'package:pgpulse/data/pg_geocoder.dart';

class FakePgGeocoder implements PgGeocoder {
  FakePgGeocoder({this.result});

  final LatLng? result;
  final requests = <({String address, String area})>[];

  @override
  Future<LatLng?> geocode({
    required String address,
    required String area,
  }) async {
    requests.add((address: address, area: area));
    return result;
  }
}
