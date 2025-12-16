import 'dart:math';
import 'package:latlong2/latlong.dart';

class LocationUtils {
  // Tính khoảng cách giữa 2 điểm (mét) - Haversine formula
  static double calculateDistance(LatLng p1, LatLng p2) {
    const R = 6371e3; // Earth's radius in meters
    final phi1 = p1.latitude * pi / 180; // φ1
    final phi2 = p2.latitude * pi / 180; // φ2
    final deltaPhi = (p2.latitude - p1.latitude) * pi / 180; // Δφ
    final deltaLambda = (p2.longitude - p1.longitude) * pi / 180; // Δλ

    final a =
        sin(deltaPhi / 2) * sin(deltaPhi / 2) +
        cos(phi1) * cos(phi2) * sin(deltaLambda / 2) * sin(deltaLambda / 2);
    final c = 2 * atan2(sqrt(a), sqrt(1 - a));

    return R * c;
  }

  // Tính khoảng cách có định dạng đẹp
  static String formatDistance(double meters) {
    if (meters < 1000) {
      return '${meters.round()} m';
    } else {
      return '${(meters / 1000).toStringAsFixed(1)} km';
    }
  }

  // Tính thời gian di chuyển ước tính (phút)
  static int calculateEstimatedTime(double meters, {String mode = 'driving'}) {
    double speed; // m/s

    switch (mode) {
      case 'walking':
        speed = 1.4; // ~5 km/h
        break;
      case 'cycling':
        speed = 4.2; // ~15 km/h
        break;
      case 'driving':
      default:
        speed = 8.3; // ~30 km/h
        break;
    }

    final seconds = meters / speed;
    return (seconds / 60).ceil();
  }

  // Kiểm tra xem location có hợp lệ không
  static bool isValidLocation(LatLng? location) {
    if (location == null) return false;
    return location.latitude >= -90 &&
        location.latitude <= 90 &&
        location.longitude >= -180 &&
        location.longitude <= 180;
  }

  // Tạo bounding box từ center và radius
  static Map<String, double> createBoundingBox(LatLng center, double radiusKm) {
    final earthRadius = 6371.0; // km

    final latDiff = (radiusKm / earthRadius) * (180 / pi);
    final lngDiff =
        (radiusKm / (earthRadius * cos(center.latitude * pi / 180))) *
        (180 / pi);

    return {
      'minLat': center.latitude - latDiff,
      'maxLat': center.latitude + latDiff,
      'minLng': center.longitude - lngDiff,
      'maxLng': center.longitude + lngDiff,
    };
  }

  // Tính midpoint giữa 2 điểm
  static LatLng calculateMidpoint(LatLng p1, LatLng p2) {
    final lat = (p1.latitude + p2.latitude) / 2;
    final lng = (p1.longitude + p2.longitude) / 2;
    return LatLng(lat, lng);
  }

  // Format tọa độ thành string
  static String formatCoordinates(LatLng location) {
    return '${location.latitude.toStringAsFixed(6)}, ${location.longitude.toStringAsFixed(6)}';
  }

  // Chuyển đổi tiền ship dựa trên khoảng cách
  static double calculateShippingFee(double distanceMeters) {
    const baseFee = 15000.0;
    const baseDistance = 3000.0; // 3km
    const extraFeePerKm = 5000.0;

    if (distanceMeters <= baseDistance) {
      return baseFee;
    }

    final extraKm = (distanceMeters - baseDistance) / 1000;
    return baseFee + (extraKm.ceil() * extraFeePerKm);
  }

  // Tính độ bearing (góc phương vị) từ p1 đến p2
  static double calculateBearing(LatLng p1, LatLng p2) {
    final lat1 = p1.latitude * pi / 180;
    final lat2 = p2.latitude * pi / 180;
    final lng1 = p1.longitude * pi / 180;
    final lng2 = p2.longitude * pi / 180;

    final y = sin(lng2 - lng1) * cos(lat2);
    final x = cos(lat1) * sin(lat2) - sin(lat1) * cos(lat2) * cos(lng2 - lng1);
    final bearing = atan2(y, x);

    return (bearing * 180 / pi + 360) % 360; // Chuyển sang độ
  }

  // Kiểm tra điểm có nằm trong bounding box không
  static bool isPointInBoundingBox(
    LatLng point,
    double minLat,
    double maxLat,
    double minLng,
    double maxLng,
  ) {
    return point.latitude >= minLat &&
        point.latitude <= maxLat &&
        point.longitude >= minLng &&
        point.longitude <= maxLng;
  }

  // Lọc các điểm gần vị trí hiện tại
  static List<LatLng> filterNearbyPoints(
    List<LatLng> points,
    LatLng center,
    double radiusMeters,
  ) {
    return points.where((point) {
      final distance = calculateDistance(center, point);
      return distance <= radiusMeters;
    }).toList();
  }
}
