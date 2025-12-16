import 'dart:convert';
import 'dart:math';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

class OSRMService {
  static const String _baseUrl = 'http://router.project-osrm.org';

  Future<List<LatLng>> getRoute(
    LatLng start,
    LatLng end, {
    String profile = 'driving',
  }) async {
    try {
      final url = Uri.parse(
        '$_baseUrl/route/v1/$profile/'
        '${start.longitude},${start.latitude};'
        '${end.longitude},${end.latitude}'
        '?overview=full&geometries=geojson',
      );

      final response = await http.get(url);

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);

        if (data['code'] == 'Ok') {
          final coordinates = data['routes'][0]['geometry']['coordinates'];
          final List<LatLng> points = [];

          for (var coord in coordinates) {
            points.add(LatLng(coord[1], coord[0]));
          }

          return points;
        }
      }

      // Fallback: đường thẳng nếu API fail
      return [start, end];
    } catch (e) {
      print('Error getting route: $e');
      return [start, end];
    }
  }

  Future<Map<String, dynamic>> getRouteDetails(LatLng start, LatLng end) async {
    final url = Uri.parse(
      '$_baseUrl/route/v1/driving/'
      '${start.longitude},${start.latitude};'
      '${end.longitude},${end.latitude}'
      '?overview=full&geometries=geojson&steps=true',
    );

    final response = await http.get(url);

    if (response.statusCode == 200) {
      final data = jsonDecode(response.body);

      if (data['code'] == 'Ok') {
        final route = data['routes'][0];
        return {
          'distance': route['distance'], // mét
          'duration': route['duration'], // giây
          'distance_km': (route['distance'] / 1000).toStringAsFixed(1),
          'duration_min': (route['duration'] / 60).ceil(),
        };
      }
    }

    // Fallback values
    final distance = _calculateDistance(start, end);
    return {
      'distance': distance,
      'duration': (distance / 200 * 3600).toInt(), // Giả sử 5.5m/s ≈ 20km/h
      'distance_km': (distance / 1000).toStringAsFixed(1),
      'duration_min': ((distance / 200 * 60).ceil()).toString(),
    };
  }

  double _calculateDistance(LatLng p1, LatLng p2) {
    const R = 6371e3; // Bán kính trái đất (m)

    // Đổi tên biến theo chuẩn lowerCamelCase
    final lat1 = p1.latitude * pi / 180;
    final lat2 = p2.latitude * pi / 180;
    final dLat = (p2.latitude - p1.latitude) * pi / 180;
    final dLon = (p2.longitude - p1.longitude) * pi / 180;

    final a =
        sin(dLat / 2) * sin(dLat / 2) +
        cos(lat1) * cos(lat2) * sin(dLon / 2) * sin(dLon / 2);

    final c = 2 * atan2(sqrt(a), sqrt(1 - a));

    return R * c;
  }
}
