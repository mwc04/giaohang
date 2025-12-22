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
  Timer? _trackingTimer;
  int? _currentOrderId;
  int? _currentShipperId;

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
      print('📍 LocationProvider: Đang lấy vị trí hiện tại...');

      bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        throw Exception('Vui lòng bật dịch vụ vị trí');
      }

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

      Position position = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.bestForNavigation,
        timeLimit: Duration(seconds: 10),
      );

      _currentLocation = LatLng(position.latitude, position.longitude);

      print('📍 LocationProvider: Đã lấy vị trí: $_currentLocation');

      notifyListeners();
      return _currentLocation!;
    } catch (e) {
      print('❌ LocationProvider: Lỗi lấy vị trí: $e');
      throw Exception('Không thể lấy vị trí: $e');
    }
  }

  /// Cập nhật vị trí hiện tại
  Future<void> updateCurrentLocation() async {
    try {
      Position position = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.bestForNavigation,
        timeLimit: Duration(seconds: 5),
      );

      _currentLocation = LatLng(position.latitude, position.longitude);

      print('📍 LocationProvider: Cập nhật vị trí: $_currentLocation');

      notifyListeners();
    } catch (e) {
      print('⚠️ LocationProvider: Lỗi cập nhật vị trí: $e');
      // Vẫn thông báo cho listener biết có lỗi
      notifyListeners();
    }
  }

  /// Chọn vị trí trên bản đồ
  Future<void> selectLocation(LatLng location) async {
    _selectedLocation = location;
    notifyListeners();
  }

  // ============ ROUTE METHODS ============

  Future<void> calculateRoute(LatLng start, LatLng end) async {
    try {
      _routePoints = await _osrmService.getRoute(start, end);
      notifyListeners();
    } catch (e) {
      print('❌ Lỗi tính đường đi: $e');
      _routePoints = [start, end];
      notifyListeners();
    }
  }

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

  void clearRoute() {
    _routePoints.clear();
    notifyListeners();
  }

  // ============ ADDRESS METHODS ============

  Future<List<Address>> searchAddress(String query) async {
    return await _nominatimService.searchAddress(query);
  }

  Future<Address> getAddressFromCoordinates(LatLng location) async {
    return await _nominatimService.getAddressFromCoordinates(
      location.latitude,
      location.longitude,
    );
  }

  Future<Address?> getOrderAddress(int orderId) async {
    return await _nominatimService.getOrderAddress(orderId);
  }

  Future<Map<String, dynamic>> updateOrderAddress(
    int orderId,
    Address address,
  ) async {
    return await _nominatimService.updateOrderWithAddress(orderId, address);
  }

  // ============ SHIPPING METHODS ============

  Future<double> calculateOrderDistance(int orderId) async {
    return await _nominatimService.calculateDistanceFromRestaurant(orderId);
  }

  Future<double> calculateShippingFee(int orderId) async {
    return await _nominatimService.calculateShippingFeeForOrder(orderId);
  }

  double calculateShippingFeeForAddress(Address address) {
    final distance = _calculateDistance(
      NominatimService.restaurantLat,
      NominatimService.restaurantLng,
      address.latitude,
      address.longitude,
    );
    return _calculateShippingFee(distance);
  }

  bool canDeliverToAddress(Address address) {
    return _nominatimService.isInDeliveryArea(
      address.latitude,
      address.longitude,
    );
  }

  Future<bool> canDeliverOrder(int orderId) async {
    return await _nominatimService.canDeliverOrder(orderId);
  }

  LatLng getRestaurantLocation() {
    return _nominatimService.getRestaurantLocation();
  }

  // ============ TRACKING METHODS ============

  /// Shipper: Bắt đầu tracking đơn hàng
  Future<void> startOrderTracking({
    required int orderId,
    required int shipperId,
  }) async {
    if (_isTracking) {
      print('⚠️ Đã tracking rồi, không làm gì');
      return;
    }

    print(
      '🚀 LocationProvider: Bắt đầu tracking đơn hàng $orderId cho shipper $shipperId',
    );

    _isTracking = true;
    _currentOrderId = orderId;
    _currentShipperId = shipperId;

    try {
      // Lấy vị trí hiện tại lần đầu
      await getCurrentLocation();

      if (_currentLocation != null) {
        // Lưu vào local database
        await _dbHelper.addTrackingLocation(
          orderId: orderId,
          shipperId: shipperId,
          latitude: _currentLocation!.latitude,
          longitude: _currentLocation!.longitude,
        );

        // Gửi lên Firebase cho realtime
        await _firebaseTracker.updateShipperLocation(
          shipperId: shipperId.toString(),
          location: _currentLocation!,
          orderId: orderId.toString(),
        );

        print('📍 LocationProvider: Đã lưu vị trí đầu tiên');
      }

      // Bắt đầu cập nhật vị trí định kỳ
      _startPeriodicTracking();

      notifyListeners();
      print('✅ LocationProvider: Tracking đã bắt đầu');
    } catch (e) {
      print('❌ LocationProvider: Lỗi bắt đầu tracking: $e');
      _isTracking = false;
      _currentOrderId = null;
      _currentShipperId = null;
    }
  }

  /// Shipper: Cập nhật vị trí định kỳ
  void _startPeriodicTracking() {
    // Hủy timer cũ nếu có
    _trackingTimer?.cancel();

    print('⏰ LocationProvider: Bắt đầu timer tracking mỗi 5 giây');

    // Tạo timer mới
    _trackingTimer = Timer.periodic(Duration(seconds: 5), (timer) async {
      if (!_isTracking) {
        print('🛑 Timer dừng vì _isTracking = false');
        timer.cancel();
        return;
      }

      print('⏰ LocationProvider: Timer tick - Cập nhật vị trí...');

      try {
        // Cập nhật vị trí hiện tại
        await updateCurrentLocation();

        if (_currentLocation != null &&
            _currentOrderId != null &&
            _currentShipperId != null) {
          print('📍 LocationProvider: Timer - Vị trí mới: $_currentLocation');

          // Lưu vào local database
          await _dbHelper.addTrackingLocation(
            orderId: _currentOrderId!,
            shipperId: _currentShipperId!,
            latitude: _currentLocation!.latitude,
            longitude: _currentLocation!.longitude,
          );

          // Gửi lên Firebase
          await _firebaseTracker.updateShipperLocation(
            shipperId: _currentShipperId!.toString(),
            location: _currentLocation!,
            orderId: _currentOrderId!.toString(),
          );

          print('✅ LocationProvider: Đã cập nhật và thông báo vị trí mới');
        }
      } catch (e) {
        print('⚠️ LocationProvider: Lỗi trong timer tracking: $e');
      }
    });
  }

  /// Customer: Theo dõi shipper realtime
  Stream<LatLng?> listenToShipperLocation(String shipperId) {
    return _firebaseTracker.listenToShipperLocation(shipperId);
  }

  /// Shipper: Dừng tracking
  void stopTracking() {
    print('🛑 LocationProvider: Dừng tracking');

    _isTracking = false;
    _currentOrderId = null;
    _currentShipperId = null;

    _trackingTimer?.cancel();
    _trackingTimer = null;

    notifyListeners();
    print('✅ LocationProvider: Đã dừng tracking');
  }

  /// Lấy lịch sử tracking của đơn hàng
  Future<List<Map<String, dynamic>>> getTrackingHistory(int orderId) async {
    return await _dbHelper.getTrackingLocations(orderId);
  }

  // ============ UTILITY METHODS ============

  List<Address> getPopularHanoiLocations() {
    return _nominatimService.getPopularHanoiLocations();
  }

  bool isAddressInHanoi(Address address) {
    return _nominatimService.isAddressInHanoi(address);
  }

  Future<void> updateShippingFeeByDistance(int orderId) async {
    await _nominatimService.updateShippingFeeByDistance(orderId);
  }

  Future<double> calculateOrderTotal(int orderId) async {
    return await _nominatimService.calculateOrderTotal(orderId);
  }

  /// Reset tất cả state
  void reset() {
    _currentLocation = null;
    _selectedLocation = null;
    _routePoints.clear();
    _isTracking = false;
    _currentOrderId = null;
    _currentShipperId = null;

    _trackingTimer?.cancel();
    _trackingTimer = null;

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

  // ============ PRIVATE METHODS ============

  double _calculateDistance(
    double lat1,
    double lon1,
    double lat2,
    double lon2,
  ) {
    const R = 6371e3;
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

  double _calculateShippingFee(double distanceMeters) {
    if (distanceMeters <= 3000) return 15000.0;
    if (distanceMeters <= 5000) return 20000.0;
    if (distanceMeters <= 7000) return 25000.0;
    return 30000.0;
  }
}
