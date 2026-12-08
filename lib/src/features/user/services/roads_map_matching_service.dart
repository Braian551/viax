import 'package:viax/src/global/services/google_location_api.dart';
import 'package:latlong2/latlong.dart';

class RoadsMapMatchingService {
  const RoadsMapMatchingService();

  Future<LatLng?> snapLastPoint(List<LatLng> points) async {
    if (points.isEmpty) return null;

    final path = points
        .take(5)
        .map((p) => '${p.latitude},${p.longitude}')
        .join('|');

    final response = await GoogleLocationApi.query('roads', {'path': path});
    final decoded = response.json;
    if (!response.success || decoded == null) return null;
    final pointsList = decoded['snappedPoints'];
    if (pointsList is! List || pointsList.isEmpty) return null;

    final last = pointsList.last;
    if (last is! Map<String, dynamic>) return null;
    final loc = last['location'];
    if (loc is! Map<String, dynamic>) return null;

    final lat = (loc['latitude'] as num?)?.toDouble();
    final lng = (loc['longitude'] as num?)?.toDouble();
    if (lat == null || lng == null) return null;

    return LatLng(lat, lng);
  }
}
