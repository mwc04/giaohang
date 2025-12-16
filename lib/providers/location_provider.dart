// lib/providers/location_provider.dart
import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import '../services/nominatim_service.dart';
import '../services/osrm_service.dart';
import '../services/firebase_tracker.dart';
import '../database/database_helper.dart';
import '../models/address_model.dart';

class LocationProvider extends ChangeNotifier {
  // State
  LatLng? _currentLocation;
  LatLng? _selectedLocation;
  List<LatLng> _routePoints = [];
  bool _isTracking = false;

  // Services
  final NominatimService _nominatimService = NominatimService();
  final OSRMService _osrmService = OSRMService();
  final FirebaseTracker _firebaseTracker = FirebaseTracker();
  final DatabaseHelper _dbHelper = DatabaseHelper();

  // Getters
  LatLng? get currentLocation => _currentLocation;
  LatLng? get selectedLocation => _selectedLocation;
  List<LatLng> get routePoints => _routePoints;
  bool get isTracking => _isTracking;

  // ============ LOCATION METHODS ============

  /// Lấy vị trí hiện tại của thiết bị
  Future<LatLng> getCurrentLocation() async {
    try {
      // Kiểm tra dịch vụ vị trí
      bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        throw Exception('Vui lòng bật dịch vụ vị trí');
      }

      // Kiểm tra quyền
      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
        if (permission == LocationPermission.denied) {
          throw Exception('Quyền truy cập vị trí bị từ chối');
        }
      }

      if (permission == LocationPermission.deniedForever) {
        throw Exception('Quyền truy cập vị trí bị từ chối vĩnh viễn');
      }

      // Lấy vị trí
      Position position = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.best,
      );

      _currentLocation = LatLng(position.latitude, position.longitude);
      notifyListeners();

      return _currentLocation!;
    } catch (e) {
      print('❌ Lỗi lấy vị trí: $e');
      throw Exception('Không thể lấy vị trí: $e');
    }
  }

  /// Chọn vị trí trên bản đồ
  Future<void> selectLocation(LatLng location) async {
    _selectedLocation = location;
    notifyListeners();
  }

  // ============ ROUTE METHODS ============

  /// Tính toán đường đi giữa 2 điểm
  Future<void> calculateRoute(LatLng start, LatLng end) async {
    try {
      _routePoints = await _osrmService.getRoute(start, end);
      notifyListeners();
    } catch (e) {
      print('❌ Lỗi tính đường đi: $e');
      _routePoints = [start, end]; // Fallback: đường thẳng
      notifyListeners();
    }
  }

  /// Tính đường đi từ cửa hàng đến địa chỉ đơn hàng
  Future<List<LatLng>> calculateOrderRoute(int orderId) async {
    try {
      final address = await _nominatimService.getOrderAddress(orderId);
      if (address == null) return [];

      final restaurantLocation = _nominatimService.getRestaurantLocation();
      return await _osrmService.getRoute(
        restaurantLocation,
        LatLng(address.latitude, address.longitude),
      );
    } catch (e) {
      print('❌ Lỗi tính đường đi đơn hàng: $e');
      return [];
    }
  }

  /// Xóa đường đi
  void clearRoute() {
    _routePoints.clear();
    notifyListeners();
  }

  // ============ ADDRESS METHODS ============

  /// Tìm kiếm địa chỉ
  Future<List<Address>> searchAddress(String query) async {
    return await _nominatimService.searchAddress(query);
  }

  /// Lấy địa chỉ từ tọa độ
  Future<Address> getAddressFromCoordinates(LatLng location) async {
    return await _nominatimService.getAddressFromCoordinates(
      location.latitude,
      location.longitude,
    );
  }

  /// Lấy địa chỉ đơn hàng
  Future<Address?> getOrderAddress(int orderId) async {
    return await _nominatimService.getOrderAddress(orderId);
  }

  /// Cập nhật địa chỉ cho đơn hàng
  Future<Map<String, dynamic>> updateOrderAddress(
    int orderId,
    Address address,
  ) async {
    return await _nominatimService.updateOrderWithAddress(orderId, address);
  }

  // ============ SHIPPING METHODS ============

  /// Tính khoảng cách từ cửa hàng
  Future<double> calculateOrderDistance(int orderId) async {
    return await _nominatimService.calculateDistanceFromRestaurant(orderId);
  }

  /// Tính tiền ship cho đơn hàng
  Future<double> calculateShippingFee(int orderId) async {
    return await _nominatimService.calculateShippingFeeForOrder(orderId);
  }

  /// Tính tiền ship theo địa chỉ (SỬA LẠI Ở ĐÂY)
  double calculateShippingFeeForAddress(Address address) {
    // Tính khoảng cách
    final distance = _calculateDistance(
      NominatimService.restaurantLat,
      NominatimService.restaurantLng,
      address.latitude,
      address.longitude,
    );

    // Tính phí ship
    return _calculateShippingFee(distance);
  }

  /// Kiểm tra có giao được đến địa chỉ không
  bool canDeliverToAddress(Address address) {
    return _nominatimService.isInDeliveryArea(
      address.latitude,
      address.longitude,
    );
  }

  /// Kiểm tra đơn hàng có giao được không
  Future<bool> canDeliverOrder(int orderId) async {
    return await _nominatimService.canDeliverOrder(orderId);
  }

  /// Lấy tọa độ cửa hàng
  LatLng getRestaurantLocation() {
    return _nominatimService.getRestaurantLocation();
  }

  // ============ TRACKING METHODS ============

  /// Shipper: Bắt đầu tracking đơn hàng
  Future<void> startOrderTracking({
    required int orderId,
    required int shipperId,
  }) async {
    _isTracking = true;

    // Lấy vị trí hiện tại
    final location = await getCurrentLocation();

    // Lưu vào local database
    await _dbHelper.addTrackingLocation(
      orderId: orderId,
      shipperId: shipperId,
      latitude: location.latitude,
      longitude: location.longitude,
    );

    // Gửi lên Firebase cho realtime
    await _firebaseTracker.updateShipperLocation(
      shipperId: shipperId.toString(),
      location: location,
      orderId: orderId.toString(),
    );

    // Bắt đầu cập nhật vị trí định kỳ
    _startPeriodicTracking(orderId, shipperId);

    notifyListeners();
  }

  /// Shipper: Cập nhật vị trí định kỳ
  void _startPeriodicTracking(int orderId, int shipperId) {
    Timer.periodic(Duration(seconds: 10), (timer) async {
      if (!_isTracking) {
        timer.cancel();
        return;
      }

      try {
        final location = await getCurrentLocation();

        // Lưu vào local
        await _dbHelper.addTrackingLocation(
          orderId: orderId,
          shipperId: shipperId,
          latitude: location.latitude,
          longitude: location.longitude,
        );

        // Gửi lên Firebase
        await _firebaseTracker.updateShipperLocation(
          shipperId: shipperId.toString(),
          location: location,
          orderId: orderId.toString(),
        );
      } catch (e) {
        print('❌ Lỗi cập nhật tracking: $e');
      }
    });
  }

  /// Customer: Theo dõi shipper realtime
  Stream<LatLng?> listenToShipperLocation(String shipperId) {
    return _firebaseTracker.listenToShipperLocation(shipperId);
  }

  /// Shipper: Dừng tracking
  void stopTracking() {
    _isTracking = false;
    notifyListeners();
  }

  /// Lấy lịch sử tracking của đơn hàng
  Future<List<Map<String, dynamic>>> getTrackingHistory(int orderId) async {
    return await _dbHelper.getTrackingLocations(orderId);
  }

  // ============ UTILITY METHODS ============

  /// Lấy địa điểm phổ biến ở Hà Nội
  List<Address> getPopularHanoiLocations() {
    return _nominatimService.getPopularHanoiLocations();
  }

  /// Kiểm tra địa chỉ có trong Hà Nội không
  bool isAddressInHanoi(Address address) {
    return _nominatimService.isAddressInHanoi(address);
  }

  /// Cập nhật tiền ship theo khoảng cách
  Future<void> updateShippingFeeByDistance(int orderId) async {
    await _nominatimService.updateShippingFeeByDistance(orderId);
  }

  /// Tính tổng tiền đơn hàng (có ship)
  Future<double> calculateOrderTotal(int orderId) async {
    return await _nominatimService.calculateOrderTotal(orderId);
  }

  /// Reset tất cả state
  void reset() {
    _currentLocation = null;
    _selectedLocation = null;
    _routePoints.clear();
    _isTracking = false;
    notifyListeners();
  }

  /// Format khoảng cách
  String formatDistance(double meters) {
    if (meters < 1000) {
      return '${meters.round()} m';
    } else {
      return '${(meters / 1000).toStringAsFixed(1)} km';
    }
  }

  /// Format tiền
  String formatMoney(double amount) {
    return '${amount.toInt().toString().replaceAllMapped(RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'), (Match m) => '${m[1]}.')} đ';
  }

  // ============ PRIVATE METHODS (COPY TỪ NOMINATIM_SERVICE) ============

  // Copy hàm tính khoảng cách từ nominatim_service.dart
  double _calculateDistance(
    double lat1,
    double lon1,
    double lat2,
    double lon2,
  ) {
    const R = 6371e3; // Earth's radius in meters
    final phi1 = lat1 * pi / 180;
    final phi2 = lat2 * pi / 180;
    final deltaPhi = (lat2 - lat1) * pi / 180;
    final deltaLambda = (lon2 - lon1) * pi / 180;

    final a =
        sin(deltaPhi / 2) * sin(deltaPhi / 2) +
        cos(phi1) * cos(phi2) * sin(deltaLambda / 2) * sin(deltaLambda / 2);
    final c = 2 * atan2(sqrt(a), sqrt(1 - a));

    return R * c;
  }

  // Copy hàm tính phí ship từ nominatim_service.dart
  double _calculateShippingFee(double distanceMeters) {
    // Chính sách ship Hà Nội:
    // - 0-3km: 15,000đ
    // - 3-5km: 20,000đ
    // - 5-7km: 25,000đ
    // - Trên 7km: 30,000đ (giới hạn giao hàng)

    if (distanceMeters <= 3000) return 15000.0;
    if (distanceMeters <= 5000) return 20000.0;
    if (distanceMeters <= 7000) return 25000.0;
    return 30000.0;
  }
}
