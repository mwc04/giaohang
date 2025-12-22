import 'package:firebase_database/firebase_database.dart';
import 'package:latlong2/latlong.dart';

class FirebaseTracker {
  final DatabaseReference _db = FirebaseDatabase.instance.ref();

  // ================== UTILS ==================

  /// Chuẩn hoá key AN TOÀN TUYỆT ĐỐI cho Firebase path
  /// Chỉ cho phép: a-z A-Z 0-9 _ -
  String _safeKey(dynamic key) {
    if (key == null) return '';
    return key.toString().trim().replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
  }

  bool _isValidKey(String key) => key.isNotEmpty;

  // ================== SHIPPER ==================

  /// Shipper cập nhật vị trí realtime
  Future<void> updateShipperLocation({
    required dynamic shipperId,
    required LatLng location,
    dynamic orderId,
  }) async {
    final sid = _safeKey(shipperId);
    final oid = orderId != null ? _safeKey(orderId) : null;

    if (!_isValidKey(sid)) {
      throw Exception('❌ shipperId không hợp lệ');
    }

    try {
      await _db.child('shippers').child(sid).update({
        'location': {
          'lat': location.latitude,
          'lng': location.longitude,
          'timestamp': ServerValue.timestamp,
        },
        'status': 'online',
        if (oid != null && oid.isNotEmpty) 'currentOrder': oid,
      });
    } catch (e) {
      print('❌ updateShipperLocation error: $e');
    }
  }

  /// Customer / Admin lắng nghe vị trí shipper realtime
  Stream<LatLng?> listenToShipperLocation(dynamic shipperId) {
    final sid = _safeKey(shipperId);

    if (!_isValidKey(sid)) {
      return const Stream.empty();
    }

    return _db.child('shippers').child(sid).child('location').onValue.map((
      event,
    ) {
      final value = event.snapshot.value;
      if (value is! Map) return null;

      final lat = value['lat'];
      final lng = value['lng'];

      if (lat is num && lng is num) {
        return LatLng(lat.toDouble(), lng.toDouble());
      }
      return null;
    });
  }

  /// Shipper chuyển offline
  Future<void> setShipperOffline(dynamic shipperId) async {
    final sid = _safeKey(shipperId);
    if (!_isValidKey(sid)) return;

    try {
      await _db.child('shippers').child(sid).child('status').set('offline');
    } catch (e) {
      print('❌ setShipperOffline error: $e');
    }
  }

  // ================== ORDER ==================

  /// Gán shipper cho đơn hàng
  Future<void> assignShipperToOrder({
    required dynamic orderId,
    required dynamic shipperId,
  }) async {
    final oid = _safeKey(orderId);
    final sid = _safeKey(shipperId);

    if (!_isValidKey(oid) || !_isValidKey(sid)) {
      throw Exception('❌ orderId / shipperId không hợp lệ');
    }

    try {
      await _db.child('order_shipper').child(oid).set(sid);
      await _db.child('shipper_orders').child(sid).child(oid).set(true);
    } catch (e) {
      print('❌ assignShipperToOrder error: $e');
    }
  }

  /// Lấy shipperId theo orderId (AN TOÀN)
  Future<String?> getShipperIdByOrder(dynamic orderId) async {
    final oid = _safeKey(orderId);
    if (!_isValidKey(oid)) return null;

    try {
      final snapshot = await _db.child('order_shipper').child(oid).get();
      if (!snapshot.exists) return null;

      final value = snapshot.value;
      if (value is String || value is int) {
        return _safeKey(value);
      }
      return null;
    } catch (e) {
      print('❌ getShipperIdByOrder error: $e');
      return null;
    }
  }

  /// Shipper cập nhật trạng thái đơn hàng
  Future<void> updateOrderStatus({
    required dynamic orderId,
    required String status,
    dynamic shipperId,
  }) async {
    final oid = _safeKey(orderId);
    if (!_isValidKey(oid)) return;

    try {
      await _db.child('orders').child(oid).update({
        'status': status,
        'lastUpdate': ServerValue.timestamp,
        if (shipperId != null) 'shipperId': _safeKey(shipperId),
      });
    } catch (e) {
      print('❌ updateOrderStatus error: $e');
    }
  }

  /// Customer lắng nghe trạng thái đơn hàng
  Stream<Map<String, dynamic>?> listenToOrderStatus(dynamic orderId) {
    final oid = _safeKey(orderId);
    if (!_isValidKey(oid)) return const Stream.empty();

    return _db.child('orders').child(oid).onValue.map((event) {
      final value = event.snapshot.value;
      if (value is! Map) return null;
      return Map<String, dynamic>.from(value);
    });
  }

  // ================== TRACKING HISTORY ==================

  /// Lưu lịch sử di chuyển shipper
  Future<void> saveTrackingHistory({
    required dynamic orderId,
    required dynamic shipperId,
    required LatLng location,
  }) async {
    final oid = _safeKey(orderId);
    final sid = _safeKey(shipperId);

    if (!_isValidKey(oid) || !_isValidKey(sid)) return;

    try {
      await _db.child('tracking_history').child(oid).push().set({
        'lat': location.latitude,
        'lng': location.longitude,
        'timestamp': ServerValue.timestamp,
        'shipperId': sid,
      });
    } catch (e) {
      print('❌ saveTrackingHistory error: $e');
    }
  }

  /// Lấy lịch sử di chuyển đơn hàng (KHÔNG orderByChild để tránh crash)
  Future<List<LatLng>> getOrderTrackingHistory(dynamic orderId) async {
    final oid = _safeKey(orderId);
    if (!_isValidKey(oid)) return [];

    try {
      final snapshot = await _db.child('tracking_history').child(oid).get();

      final List<LatLng> history = [];

      if (snapshot.exists && snapshot.value is Map) {
        final data = Map<String, dynamic>.from(snapshot.value as Map);

        for (final value in data.values) {
          if (value is Map && value['lat'] is num && value['lng'] is num) {
            history.add(
              LatLng(
                (value['lat'] as num).toDouble(),
                (value['lng'] as num).toDouble(),
              ),
            );
          }
        }
      }
      return history;
    } catch (e) {
      print('❌ getOrderTrackingHistory error: $e');
      return [];
    }
  }

  // ================== QUERY ==================

  /// Lấy danh sách shipper online
  Future<List<Map<String, dynamic>>> getOnlineShippers() async {
    try {
      final snapshot = await _db
          .child('shippers')
          .orderByChild('status')
          .equalTo('online')
          .get();

      final List<Map<String, dynamic>> result = [];

      if (snapshot.exists && snapshot.value is Map) {
        final data = Map<String, dynamic>.from(snapshot.value as Map);
        data.forEach((key, value) {
          if (value is Map) {
            result.add({
              'id': key.toString(),
              ...Map<String, dynamic>.from(value),
            });
          }
        });
      }
      return result;
    } catch (e) {
      print('❌ getOnlineShippers error: $e');
      return [];
    }
  }
}
