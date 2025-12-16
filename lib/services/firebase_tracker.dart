// lib/services/firebase_tracker.dart
import 'package:firebase_database/firebase_database.dart';
import 'package:latlong2/latlong.dart';

class FirebaseTracker {
  final DatabaseReference _db = FirebaseDatabase.instance.ref();

  // Shipper cập nhật vị trí
  Future<void> updateShipperLocation({
    required String shipperId,
    required LatLng location,
    String? orderId,
  }) async {
    await _db.child('shippers/$shipperId').update({
      'location': {
        'lat': location.latitude,
        'lng': location.longitude,
        'timestamp': ServerValue.timestamp,
      },
      'status': 'online',
      if (orderId != null) 'currentOrder': orderId,
    });
  }

  // Customer lắng nghe vị trí shipper
  Stream<LatLng?> listenToShipperLocation(String shipperId) {
    return _db.child('shippers/$shipperId/location').onValue.map((event) {
      final data = event.snapshot.value as Map?;
      if (data != null) {
        return LatLng(
          (data['lat'] ?? 0).toDouble(),
          (data['lng'] ?? 0).toDouble(),
        );
      }
      return null;
    });
  }

  // Lấy thông tin shipper theo orderId
  Future<String?> getShipperIdByOrder(String orderId) async {
    final snapshot = await _db.child('order_shipper').child(orderId).get();

    return snapshot.value as String?;
  }

  // Liên kết shipper với order
  Future<void> assignShipperToOrder({
    required String orderId,
    required String shipperId,
  }) async {
    await _db.child('order_shipper/$orderId').set(shipperId);
    await _db.child('shipper_orders/$shipperId/$orderId').set(true);
  }

  // Shipper cập nhật trạng thái đơn hàng
  Future<void> updateOrderStatus({
    required String orderId,
    required String status,
    String? shipperId,
  }) async {
    await _db.child('orders/$orderId').update({
      'status': status,
      'lastUpdate': ServerValue.timestamp,
      if (shipperId != null) 'shipperId': shipperId,
    });
  }

  // Customer lắng nghe trạng thái đơn hàng
  Stream<Map<String, dynamic>?> listenToOrderStatus(String orderId) {
    return _db.child('orders/$orderId').onValue.map((event) {
      final data = event.snapshot.value as Map?;
      return data?.cast<String, dynamic>();
    });
  }

  // Lấy danh sách shipper online
  Future<List<Map<String, dynamic>>> getOnlineShippers() async {
    final snapshot = await _db
        .child('shippers')
        .orderByChild('status')
        .equalTo('online')
        .get();

    final List<Map<String, dynamic>> shippers = [];

    if (snapshot.exists) {
      final data = snapshot.value as Map;
      data.forEach((key, value) {
        shippers.add({'id': key, ...value});
      });
    }

    return shippers;
  }

  // Shipper chuyển trạng thái offline
  Future<void> setShipperOffline(String shipperId) async {
    await _db.child('shippers/$shipperId/status').set('offline');
  }

  // Lưu lịch sử tracking
  Future<void> saveTrackingHistory({
    required String orderId,
    required String shipperId,
    required LatLng location,
  }) async {
    final historyRef = _db.child('tracking_history/$orderId').push();
    await historyRef.set({
      'lat': location.latitude,
      'lng': location.longitude,
      'timestamp': ServerValue.timestamp,
      'shipperId': shipperId,
    });
  }

  // Lấy lịch sử tracking của order
  Future<List<LatLng>> getOrderTrackingHistory(String orderId) async {
    final snapshot = await _db
        .child('tracking_history/$orderId')
        .orderByChild('timestamp')
        .get();

    final List<LatLng> history = [];

    if (snapshot.exists) {
      final data = snapshot.value as Map;
      data.forEach((key, value) {
        final location = value as Map;
        history.add(
          LatLng(
            (location['lat'] ?? 0).toDouble(),
            (location['lng'] ?? 0).toDouble(),
          ),
        );
      });
    }

    return history;
  }
}
