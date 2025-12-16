import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';
import 'package:geolocator/geolocator.dart';
import 'package:firebase_database/firebase_database.dart';

import '../../providers/location_provider.dart';
import '../../services/nominatim_service.dart';
import '../../services/osrm_service.dart';
import '../../database/database_helper.dart';
import '../../models/address_model.dart';
import '../../widgets/map_widget.dart';

class DeliveryTrackingScreen extends StatefulWidget {
  final int orderId;
  final int? shipperId;
  final String? userId;
  final Map<String, dynamic>? orderData;

  const DeliveryTrackingScreen({
    Key? key,
    required this.orderId,
    this.shipperId,
    this.userId,
    this.orderData,
  }) : super(key: key);

  @override
  _DeliveryTrackingScreenState createState() => _DeliveryTrackingScreenState();
}

class _DeliveryTrackingScreenState extends State<DeliveryTrackingScreen> {
  // Services
  late LocationProvider _locationProvider;
  late DatabaseHelper _dbHelper;
  late OSRMService _osrmService;
  late NominatimService _nominatimService;

  // Firebase
  final DatabaseReference _firebaseRef = FirebaseDatabase.instance.ref();
  StreamSubscription? _shipperLocationSubscription;
  StreamSubscription? _orderStatusSubscription;

  // Map data
  List<LatLng> _routePoints = [];
  LatLng? _restaurantLocation;
  LatLng? _customerLocation;
  LatLng? _shipperLocation;
  List<LatLng> _shipperPath = [];

  // Tracking info
  double _estimatedDistance = 0;
  int _estimatedMinutes = 0;
  int _estimatedArrivalMinutes = 0;
  DateTime? _estimatedArrivalTime;

  // Order info
  String _orderStatus = '';
  String _customerName = '';
  String _customerPhone = '';
  String _customerAddress = '';
  String? _firebaseShipperId;
  String? _shipperName = '';

  // UI states
  bool _isLoading = true;
  bool _isTracking = false;
  bool _isShipperView = false;
  bool _isFirebaseConnected = false;
  bool _hasLocationPermission = false;
  bool _usingFallbackData = false;

  Timer? _locationUpdateTimer;
  Timer? _sqliteSyncTimer;

  // Colors
  final Color _primaryColor = Color(0xFFE53935);
  final Color _secondaryColor = Colors.blue[700]!;
  final Color _accentColor = Colors.orange[700]!;
  final Color _pathColor = Colors.blue[400]!;

  @override
  void initState() {
    super.initState();
    _locationProvider = Provider.of<LocationProvider>(context, listen: false);
    _dbHelper = DatabaseHelper();
    _osrmService = OSRMService();
    _nominatimService = NominatimService();

    _isShipperView = widget.shipperId != null;

    // Khởi tạo tracking
    _initializeTracking();
  }

  @override
  void dispose() {
    // Hủy các subscription để tránh memory leak
    _shipperLocationSubscription?.cancel();
    _orderStatusSubscription?.cancel();
    _locationUpdateTimer?.cancel();
    _sqliteSyncTimer?.cancel();

    // Nếu là shipper, chuyển sang offline khi rời màn hình
    if (_isShipperView && widget.shipperId != null) {
      _setShipperOffline();
    }

    super.dispose();
  }

  Future<void> _initializeTracking() async {
    try {
      setState(() => _isLoading = true);

      // 1. Kiểm tra và xin quyền vị trí (nếu là shipper)
      if (_isShipperView) {
        await _checkLocationPermission();
      }

      // 2. Lấy thông tin đơn hàng từ SQLite
      await _loadOrderInfo();

      // 3. Lấy địa chỉ và tính toán đường đi
      await _loadLocationsAndRoute();

      // 4. Tải dữ liệu shipper từ SQLite (fallback đầu tiên)
      await _loadShipperDataFromSQLite();

      // 5. Thử kết nối Firebase Realtime
      await _tryConnectToFirebase();

      // 6. Bắt đầu tracking nếu đơn đang giao
      if (_orderStatus == 'dang_giao') {
        _startTracking();
      }

      setState(() => _isLoading = false);
    } catch (e) {
      print('❌ Lỗi khởi tạo tracking: $e');
      _showError('Không thể tải thông tin tracking: $e');

      // Vẫn hiển thị màn hình với dữ liệu đã có
      setState(() => _isLoading = false);
    }
  }

  // ============ FIREBASE METHODS ============

  Future<void> _tryConnectToFirebase() async {
    try {
      // Test kết nối Firebase
      await _firebaseRef
          .child('.info/connected')
          .get()
          .timeout(
            Duration(seconds: 5),
            onTimeout: () {
              throw TimeoutException('Firebase connection timeout');
            },
          );

      // Thử kết nối
      await _connectToFirebaseRealtime();

      setState(() {
        _isFirebaseConnected = true;
        _usingFallbackData = false;
      });

      print('✅ Đã kết nối Firebase realtime');
    } catch (e) {
      print('⚠️ Không thể kết nối Firebase: $e');
      print('📌 Sử dụng dữ liệu từ SQLite');

      // Sử dụng fallback từ SQLite
      await _setupSQLiteFallback();

      setState(() {
        _isFirebaseConnected = false;
        _usingFallbackData = true;
      });
    }
  }

  Future<void> _connectToFirebaseRealtime() async {
    try {
      // 1. Lấy shipperId từ Firebase (nếu có)
      _firebaseShipperId = await _getShipperIdFromFirebase();

      if (_firebaseShipperId != null) {
        // 2. Lắng nghe vị trí SHIPPER realtime
        _shipperLocationSubscription = _firebaseRef
            .child('shippers/$_firebaseShipperId/location')
            .onValue
            .listen((event) {
              final data = event.snapshot.value as Map?;
              if (data != null && mounted) {
                final newLocation = LatLng(
                  (data['lat'] ?? 0).toDouble(),
                  (data['lng'] ?? 0).toDouble(),
                );

                setState(() {
                  _shipperLocation = newLocation;
                  _shipperPath.add(newLocation);
                  _updateETA();
                });

                // Lưu vào SQLite để backup
                _saveLocationToSQLite(newLocation);
              }
            });

        // 3. Lắng nghe trạng thái ĐƠN HÀNG realtime
        _orderStatusSubscription = _firebaseRef
            .child('orders/${widget.orderId}')
            .onValue
            .listen((event) {
              final data = event.snapshot.value as Map?;
              if (data != null && mounted) {
                final newStatus = data['status'] as String?;
                if (newStatus != null && newStatus != _orderStatus) {
                  setState(() => _orderStatus = newStatus);
                  _showStatusNotification(newStatus);

                  // Cập nhật SQLite
                  _dbHelper.updateOrderStatus(widget.orderId, newStatus);
                }
              }
            });

        print('🎯 Đang lắng nghe shipper: $_firebaseShipperId');
      } else {
        print('ℹ️ Không tìm thấy shipperId trên Firebase');
        print('📌 Sử dụng shipperId từ SQLite: ${widget.shipperId}');
      }
    } catch (e) {
      print('❌ Lỗi lắng nghe Firebase: $e');
      throw e;
    }
  }

  Future<void> _saveLocationToSQLite(LatLng location) async {
    try {
      if (widget.shipperId != null) {
        await _dbHelper.addTrackingLocation(
          orderId: widget.orderId,
          shipperId: widget.shipperId!,
          latitude: location.latitude,
          longitude: location.longitude,
        );
      }
    } catch (e) {
      print('❌ Lỗi lưu location vào SQLite: $e');
    }
  }

  Future<String?> _getShipperIdFromFirebase() async {
    try {
      // Cách 1: Tìm từ node order_shipper
      final snapshot = await _firebaseRef
          .child('order_shipper/${widget.orderId}')
          .get();

      if (snapshot.exists) {
        return snapshot.value as String;
      }

      // Cách 2: Dùng shipperId từ widget (nếu là shipper view)
      if (_isShipperView && widget.shipperId != null) {
        return widget.shipperId.toString();
      }

      return null;
    } catch (e) {
      print('⚠️ Lỗi lấy shipperId từ Firebase: $e');
      return null;
    }
  }

  // ============ SQLITE FALLBACK METHODS ============

  Future<void> _setupSQLiteFallback() async {
    try {
      // 1. Tải lịch sử tracking từ SQLite
      await _loadShipperDataFromSQLite();

      // 2. Nếu là shipper, thiết lập sync định kỳ
      if (_isShipperView && widget.shipperId != null) {
        // Đồng bộ vị trí định kỳ vào SQLite
        _sqliteSyncTimer = Timer.periodic(Duration(seconds: 15), (_) async {
          await _syncLocationToSQLite();
        });
      }

      // 3. Nếu là khách hàng, lắng nghe thay đổi từ SQLite
      if (!_isShipperView) {
        _setupSQLiteListener();
      }

      print('📁 Đã thiết lập SQLite fallback tracking');
    } catch (e) {
      print('❌ Lỗi thiết lập SQLite fallback: $e');
    }
  }

  Future<void> _loadShipperDataFromSQLite() async {
    try {
      // Lấy tracking history từ SQLite
      final trackingHistory = await _dbHelper.getTrackingLocations(
        widget.orderId,
      );

      if (trackingHistory.isNotEmpty) {
        // Lấy vị trí mới nhất
        final latest = trackingHistory.last;
        final location = LatLng(
          latest['latitude'] as double,
          latest['longitude'] as double,
        );

        setState(() {
          _shipperLocation = location;
          // Xây dựng path từ lịch sử
          _shipperPath = trackingHistory
              .map(
                (item) => LatLng(
                  item['latitude'] as double,
                  item['longitude'] as double,
                ),
              )
              .toList();
        });

        print('📊 Đã tải ${trackingHistory.length} điểm tracking từ SQLite');
      }

      // Lấy thông tin shipper từ SQLite
      if (widget.shipperId != null) {
        final shipper = await _dbHelper.getUserById(widget.shipperId!);
        if (shipper != null) {
          _shipperName = shipper['ten'];
        }
      }
    } catch (e) {
      print('❌ Lỗi tải dữ liệu từ SQLite: $e');
    }
  }

  Future<void> _syncLocationToSQLite() async {
    if (!_isTracking || widget.shipperId == null) return;

    try {
      if (_hasLocationPermission) {
        final position = await Geolocator.getCurrentPosition(
          desiredAccuracy: LocationAccuracy.medium,
        );

        final location = LatLng(position.latitude, position.longitude);

        await _dbHelper.addTrackingLocation(
          orderId: widget.orderId,
          shipperId: widget.shipperId!,
          latitude: location.latitude,
          longitude: location.longitude,
        );

        setState(() {
          _shipperLocation = location;
          _shipperPath.add(location);
          _updateETA();
        });

        print('💾 Đã lưu vị trí vào SQLite: $location');
      }
    } catch (e) {
      print('❌ Lỗi sync location vào SQLite: $e');
    }
  }

  void _setupSQLiteListener() {
    // Kiểm tra định kỳ thay đổi trong SQLite
    Timer.periodic(Duration(seconds: 10), (_) async {
      if (mounted) {
        await _loadShipperDataFromSQLite();
      }
    });
  }

  // ============ SHIPPER TRACKING METHODS ============

  Future<void> _checkLocationPermission() async {
    try {
      bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        _showError('Vui lòng bật dịch vụ vị trí');
        return;
      }

      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
        if (permission == LocationPermission.denied) {
          _showError('Quyền truy cập vị trí bị từ chối');
          return;
        }
      }

      if (permission == LocationPermission.deniedForever) {
        _showError('Quyền truy cập vị trí bị từ chối vĩnh viễn');
        return;
      }

      setState(() => _hasLocationPermission = true);
    } catch (e) {
      print('❌ Lỗi quyền vị trí: $e');
      _showError('Lỗi kiểm tra quyền vị trí: $e');
    }
  }

  void _startTracking() {
    if (_isTracking) return;

    _isTracking = true;

    if (_isShipperView && widget.shipperId != null && _hasLocationPermission) {
      // 1. Nếu có Firebase, cập nhật trạng thái online
      if (_isFirebaseConnected) {
        _updateShipperStatusOnline();
      }

      // 2. Bắt đầu cập nhật vị trí định kỳ
      _locationUpdateTimer = Timer.periodic(Duration(seconds: 10), (
        timer,
      ) async {
        if (!_isTracking || !mounted) {
          timer.cancel();
          return;
        }

        await _updateShipperLocation();
      });

      // 3. Cập nhật UI
      setState(() {});

      print('🚴 Shipper bắt đầu tracking đơn #${widget.orderId}');
    }
  }

  Future<void> _updateShipperLocation() async {
    try {
      // Lấy vị trí hiện tại
      final position = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.medium,
      );

      final currentLocation = LatLng(position.latitude, position.longitude);

      // 1. Nếu có Firebase, cập nhật lên Firebase
      if (_isFirebaseConnected) {
        await _firebaseRef.child('shippers/${widget.shipperId}').update({
          'location': {
            'lat': currentLocation.latitude,
            'lng': currentLocation.longitude,
            'timestamp': ServerValue.timestamp,
          },
          'status': 'online',
          'currentOrder': widget.orderId.toString(),
          'lastUpdate': ServerValue.timestamp,
        });
      }

      // 2. LUÔN lưu vào SQLite (cho cả online và offline)
      await _dbHelper.addTrackingLocation(
        orderId: widget.orderId,
        shipperId: widget.shipperId!,
        latitude: currentLocation.latitude,
        longitude: currentLocation.longitude,
      );

      // 3. Cập nhật UI
      if (mounted) {
        setState(() {
          _shipperLocation = currentLocation;
          _shipperPath.add(currentLocation);
          _updateETA();
        });
      }
    } catch (e) {
      print('❌ Lỗi cập nhật vị trí shipper: $e');
    }
  }

  Future<void> _updateShipperStatusOnline() async {
    try {
      await _firebaseRef.child('shippers/${widget.shipperId}').update({
        'status': 'online',
        'name': _shipperName,
        'currentOrder': widget.orderId.toString(),
      });
    } catch (e) {
      print('❌ Lỗi cập nhật trạng thái online: $e');
    }
  }

  Future<void> _setShipperOffline() async {
    try {
      if (_isFirebaseConnected) {
        await _firebaseRef
            .child('shippers/${widget.shipperId}/status')
            .set('offline');
      }
      print('📴 Shipper chuyển sang offline');
    } catch (e) {
      print('❌ Lỗi set shipper offline: $e');
    }
  }

  void _stopTracking() {
    _isTracking = false;
    _locationUpdateTimer?.cancel();
    setState(() {});
  }

  // ============ LOAD DATA METHODS ============

  Future<void> _loadOrderInfo() async {
    final order = await _dbHelper.getOrderById(widget.orderId);
    if (order == null) {
      throw Exception('Không tìm thấy đơn hàng #${widget.orderId}');
    }

    setState(() {
      _orderStatus = order['trangThai'] ?? '';
      _customerName = order['tenNguoiNhan'] ?? '';
      _customerPhone = order['soDienThoaiNhan'] ?? '';
      _customerAddress = order['diaChiGiao'] ?? '';
    });
  }

  Future<void> _loadLocationsAndRoute() async {
    // 1. Lấy địa chỉ khách hàng
    final address = await _nominatimService.getOrderAddress(widget.orderId);
    if (address != null) {
      _customerLocation = LatLng(address.latitude, address.longitude);
    }

    // 2. Lấy vị trí cửa hàng
    _restaurantLocation = _nominatimService.getRestaurantLocation();

    // 3. Tính toán đường đi
    await _calculateRouteAndETA();
  }

  Future<void> _calculateRouteAndETA() async {
    if (_restaurantLocation == null || _customerLocation == null) return;

    try {
      final route = await _osrmService.getRoute(
        _restaurantLocation!,
        _customerLocation!,
      );

      final routeDetails = await _osrmService.getRouteDetails(
        _restaurantLocation!,
        _customerLocation!,
      );

      setState(() {
        _routePoints = route;
        _estimatedDistance = (routeDetails['distance'] ?? 0).toDouble();
        _estimatedMinutes = (routeDetails['duration_min'] ?? 0).toInt();
        _updateETA();
      });
    } catch (e) {
      print('❌ Lỗi tính toán ETA: $e');
      // Fallback calculation
      if (_restaurantLocation != null && _customerLocation != null) {
        final distance = _calculateHaversineDistance(
          _restaurantLocation!.latitude,
          _restaurantLocation!.longitude,
          _customerLocation!.latitude,
          _customerLocation!.longitude,
        );

        setState(() {
          _estimatedDistance = distance;
          _estimatedMinutes = (distance / 200).ceil(); // 5.5m/s
          _updateETA();
        });
      }
    }
  }

  void _updateETA() {
    if (_shipperLocation != null && _customerLocation != null) {
      final distanceToCustomer = _calculateHaversineDistance(
        _shipperLocation!.latitude,
        _shipperLocation!.longitude,
        _customerLocation!.latitude,
        _customerLocation!.longitude,
      );

      final remainingSeconds = distanceToCustomer / 5.5; // 5.5m/s ≈ 20km/h
      _estimatedArrivalMinutes = (remainingSeconds / 60).ceil();
      _estimatedArrivalTime = DateTime.now().add(
        Duration(minutes: _estimatedArrivalMinutes),
      );
    } else {
      _estimatedArrivalMinutes = _estimatedMinutes;
      _estimatedArrivalTime = DateTime.now().add(
        Duration(minutes: _estimatedMinutes),
      );
    }
  }

  double _calculateHaversineDistance(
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

  // ============ UI BUILD METHODS ============

  Widget _buildLoadingScreen() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          CircularProgressIndicator(color: _primaryColor),
          SizedBox(height: 20),
          Text(
            'Đang tải thông tin tracking...',
            style: TextStyle(
              fontSize: 16,
              color: Colors.grey[700],
              fontWeight: FontWeight.w500,
            ),
          ),
          SizedBox(height: 10),
          if (!_isFirebaseConnected && !_usingFallbackData)
            Column(
              children: [
                SizedBox(height: 10),
                Text(
                  'Đang kết nối Firebase...',
                  style: TextStyle(fontSize: 14, color: Colors.orange[700]),
                ),
                SizedBox(height: 5),
                Text(
                  'Nếu không thể kết nối, sẽ sử dụng dữ liệu offline',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 12, color: Colors.grey[500]),
                ),
              ],
            ),
          if (_usingFallbackData)
            Column(
              children: [
                SizedBox(height: 10),
                Icon(Icons.wifi_off, color: Colors.grey, size: 40),
                SizedBox(height: 10),
                Text(
                  'Đang sử dụng chế độ offline',
                  style: TextStyle(fontSize: 14, color: Colors.grey[600]),
                ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _buildConnectionStatus() {
    if (_isFirebaseConnected) {
      return Container(
        padding: EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: Colors.green,
          borderRadius: BorderRadius.circular(20),
          boxShadow: [
            BoxShadow(
              color: Colors.black26,
              blurRadius: 4,
              offset: Offset(0, 2),
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.wifi, size: 14, color: Colors.white),
            SizedBox(width: 6),
            Text(
              'Realtime',
              style: TextStyle(
                fontSize: 12,
                color: Colors.white,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
      );
    } else if (_usingFallbackData) {
      return Container(
        padding: EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: Colors.orange,
          borderRadius: BorderRadius.circular(20),
          boxShadow: [
            BoxShadow(
              color: Colors.black26,
              blurRadius: 4,
              offset: Offset(0, 2),
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.wifi_off, size: 14, color: Colors.white),
            SizedBox(width: 6),
            Text(
              'Offline',
              style: TextStyle(
                fontSize: 12,
                color: Colors.white,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
      );
    }

    return SizedBox();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('Theo dõi giao hàng'),
        backgroundColor: _primaryColor,
        actions: [
          _buildConnectionStatus(),
          SizedBox(width: 8),
          IconButton(
            icon: Icon(Icons.refresh),
            onPressed: _isLoading ? null : _reinitializeTracking,
            tooltip: 'Tải lại tracking',
          ),
        ],
      ),
      body: _isLoading
          ? _buildLoadingScreen()
          : Stack(
              children: [
                // Map
                Positioned.fill(
                  child: MapWidget(
                    center:
                        _customerLocation ??
                        _shipperLocation ??
                        LatLng(21.0285, 105.8542),
                    zoom: _shipperLocation != null ? 15.0 : 13.0,
                    markers: _buildMarkers(),
                    polylines: _buildPolylines(),
                    interactive: true,
                  ),
                ),

                // ETA Info Card
                Positioned(
                  top: MediaQuery.of(context).padding.top + 10,
                  left: 16,
                  right: 16,
                  child: _buildETAInfoCard(),
                ),

                // Shipper Controls (if shipper view)
                if (_isShipperView && widget.shipperId != null)
                  _buildShipperControls(),

                // Retry Firebase button (if not connected)
                if (!_isFirebaseConnected && !_usingFallbackData)
                  Positioned(
                    bottom: 20,
                    left: 0,
                    right: 0,
                    child: _buildRetryButton(),
                  ),
              ],
            ),
    );
  }

  Widget _buildETAInfoCard() {
    final isDelivering = _orderStatus == 'dang_giao';

    return Card(
      margin: EdgeInsets.zero,
      elevation: 8,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header with status
            Row(
              children: [
                Container(
                  padding: EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: isDelivering
                        ? _secondaryColor.withOpacity(0.1)
                        : _accentColor.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    isDelivering ? Icons.directions_bike : Icons.timer,
                    color: isDelivering ? _secondaryColor : _accentColor,
                    size: 20,
                  ),
                ),
                SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _getStatusText(_orderStatus),
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          color: _getStatusColor(_orderStatus),
                        ),
                      ),
                      SizedBox(height: 2),
                      Text(
                        'Mã đơn: #${widget.orderId}',
                        style: TextStyle(fontSize: 12, color: Colors.grey[600]),
                      ),
                    ],
                  ),
                ),
                if (_usingFallbackData)
                  Tooltip(
                    message: 'Đang sử dụng dữ liệu offline',
                    child: Icon(Icons.wifi_off, color: Colors.orange, size: 20),
                  ),
              ],
            ),

            SizedBox(height: 16),

            // ETA and Distance
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _buildInfoItem(
                  icon: Icons.access_time,
                  iconColor: _accentColor,
                  title: isDelivering ? 'Đến trong' : 'Ước tính',
                  value: '${_estimatedArrivalMinutes} phút',
                  subtitle: _estimatedArrivalTime != null
                      ? '~ ${_formatTime(_estimatedArrivalTime!)}'
                      : 'Đang tính...',
                ),
                Container(width: 1, height: 40, color: Colors.grey[300]),
                _buildInfoItem(
                  icon: Icons.directions,
                  iconColor: _primaryColor,
                  title: 'Khoảng cách',
                  value: _estimatedDistance >= 1000
                      ? '${(_estimatedDistance / 1000).toStringAsFixed(1)} km'
                      : '${_estimatedDistance.round()} m',
                  subtitle:
                      _shipperLocation != null && _customerLocation != null
                      ? 'Còn ${(_calculateHaversineDistance(_shipperLocation!.latitude, _shipperLocation!.longitude, _customerLocation!.latitude, _customerLocation!.longitude) / 1000).toStringAsFixed(1)} km'
                      : 'Từ cửa hàng',
                ),
              ],
            ),

            SizedBox(height: 12),

            // Person info (Customer or Shipper)
            _buildPersonInfo(),
          ],
        ),
      ),
    );
  }

  Widget _buildInfoItem({
    required IconData icon,
    required Color iconColor,
    required String title,
    required String value,
    required String subtitle,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              padding: EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: iconColor.withOpacity(0.1),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Icon(icon, size: 16, color: iconColor),
            ),
            SizedBox(width: 6),
            Text(
              title,
              style: TextStyle(fontSize: 12, color: Colors.grey[600]),
            ),
          ],
        ),
        SizedBox(height: 4),
        Text(
          value,
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.bold,
            color: Colors.grey[800],
          ),
        ),
        Text(subtitle, style: TextStyle(fontSize: 11, color: Colors.grey[500])),
      ],
    );
  }

  Widget _buildPersonInfo() {
    final isDelivering = _orderStatus == 'dang_giao';

    if (isDelivering && _shipperName != null && _shipperName!.isNotEmpty) {
      return _buildShipperInfoCard();
    } else {
      return _buildCustomerInfoCard();
    }
  }

  Widget _buildShipperInfoCard() {
    return Container(
      padding: EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: _secondaryColor.withOpacity(0.05),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _secondaryColor.withOpacity(0.2)),
      ),
      child: Row(
        children: [
          CircleAvatar(
            radius: 16,
            backgroundColor: _secondaryColor.withOpacity(0.1),
            child: Icon(
              Icons.directions_bike,
              size: 16,
              color: _secondaryColor,
            ),
          ),
          SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _shipperName!,
                  style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
                ),
                SizedBox(height: 2),
                Text(
                  'Đang trên đường giao hàng',
                  style: TextStyle(fontSize: 12, color: Colors.grey[600]),
                ),
              ],
            ),
          ),
          if (_isShipperView && _isTracking)
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                color: Colors.red,
                shape: BoxShape.circle,
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildCustomerInfoCard() {
    return Container(
      padding: EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.grey[50],
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          CircleAvatar(
            radius: 16,
            backgroundColor: _primaryColor.withOpacity(0.1),
            child: Icon(Icons.person, size: 16, color: _primaryColor),
          ),
          SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _customerName,
                  style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
                ),
                SizedBox(height: 2),
                Text(
                  _customerPhone,
                  style: TextStyle(fontSize: 13, color: Colors.grey[600]),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildShipperControls() {
    return Positioned(
      bottom: 100,
      right: 16,
      child: Column(
        children: [
          // Center to shipper button
          FloatingActionButton.small(
            heroTag: 'location_btn',
            onPressed: () => _centerToShipper(),
            backgroundColor: Colors.white,
            child: Icon(Icons.my_location, color: _secondaryColor),
            elevation: 4,
          ),
          SizedBox(height: 12),

          // Start/Stop tracking button
          FloatingActionButton(
            heroTag: 'tracking_btn',
            onPressed: () => _toggleTracking(),
            backgroundColor: _isTracking ? Colors.red : _secondaryColor,
            child: Icon(
              _isTracking ? Icons.stop : Icons.play_arrow,
              color: Colors.white,
            ),
            elevation: 4,
          ),
          SizedBox(height: 12),

          // Update status button
          FloatingActionButton.small(
            heroTag: 'status_btn',
            onPressed: () => _updateOrderStatus(),
            backgroundColor: Colors.white,
            child: Icon(Icons.check, color: Colors.green),
            elevation: 4,
          ),
        ],
      ),
    );
  }

  Widget _buildRetryButton() {
    return Center(
      child: ElevatedButton.icon(
        onPressed: _reconnectToFirebase,
        icon: Icon(Icons.wifi, size: 20),
        label: Text('Thử kết nối lại Firebase'),
        style: ElevatedButton.styleFrom(
          backgroundColor: Colors.orange,
          foregroundColor: Colors.white,
          padding: EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(30),
          ),
          elevation: 4,
        ),
      ),
    );
  }

  // ============ MAP MARKERS ============

  List<Marker> _buildMarkers() {
    final markers = <Marker>[];
    final iconSize = 45.0;

    // Restaurant marker
    if (_restaurantLocation != null) {
      markers.add(
        Marker(
          point: _restaurantLocation!,
          width: iconSize,
          height: iconSize,
          builder: (ctx) => Container(
            child: Column(
              children: [
                Container(
                  padding: EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(25),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black26,
                        blurRadius: 8,
                        offset: Offset(0, 4),
                      ),
                    ],
                    border: Border.all(color: _primaryColor, width: 2),
                  ),
                  child: Icon(Icons.store, color: _primaryColor, size: 24),
                ),
                SizedBox(height: 4),
                Container(
                  padding: EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: _primaryColor,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    'Cửa hàng',
                    style: TextStyle(
                      fontSize: 11,
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    // Customer marker
    if (_customerLocation != null) {
      markers.add(
        Marker(
          point: _customerLocation!,
          width: iconSize,
          height: iconSize,
          builder: (ctx) => Container(
            child: Column(
              children: [
                Container(
                  padding: EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(25),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black26,
                        blurRadius: 8,
                        offset: Offset(0, 4),
                      ),
                    ],
                    border: Border.all(color: Colors.red, width: 2),
                  ),
                  child: Icon(Icons.location_on, color: Colors.red, size: 24),
                ),
                SizedBox(height: 4),
                Container(
                  padding: EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: Colors.red,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    'Điểm đến',
                    style: TextStyle(
                      fontSize: 11,
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    // Shipper marker
    if (_shipperLocation != null) {
      markers.add(
        Marker(
          point: _shipperLocation!,
          width: iconSize,
          height: iconSize,
          builder: (ctx) => Container(
            child: Column(
              children: [
                Container(
                  padding: EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(25),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black26,
                        blurRadius: 8,
                        spreadRadius: 1,
                        offset: Offset(0, 4),
                      ),
                    ],
                    border: Border.all(color: _secondaryColor, width: 3),
                  ),
                  child: Stack(
                    children: [
                      Icon(
                        Icons.directions_bike,
                        color: _secondaryColor,
                        size: 24,
                      ),
                      if (_isTracking && _isShipperView)
                        Positioned(
                          right: 0,
                          top: 0,
                          child: Container(
                            width: 12,
                            height: 12,
                            decoration: BoxDecoration(
                              color: Colors.red,
                              shape: BoxShape.circle,
                              border: Border.all(color: Colors.white, width: 2),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                SizedBox(height: 4),
                Container(
                  padding: EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: _secondaryColor,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    'Shipper',
                    style: TextStyle(
                      fontSize: 11,
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return markers;
  }

  List<Polyline> _buildPolylines() {
    final polylines = <Polyline>[];

    // Main route
    if (_routePoints.isNotEmpty) {
      polylines.add(
        Polyline(
          points: _routePoints,
          color: _secondaryColor.withOpacity(0.6),
          strokeWidth: 5.0,
          borderStrokeWidth: 8.0,
          borderColor: Colors.white.withOpacity(0.3),
        ),
      );
    }

    // Shipper path
    if (_shipperPath.length > 1) {
      polylines.add(
        Polyline(
          points: _shipperPath,
          color: _pathColor.withOpacity(0.8),
          strokeWidth: 3.0,
          borderStrokeWidth: 5.0,
          borderColor: Colors.white.withOpacity(0.2),
        ),
      );
    }

    return polylines;
  }

  // ============ HELPER METHODS ============

  void _reinitializeTracking() {
    setState(() => _isLoading = true);
    _initializeTracking();
  }

  Future<void> _reconnectToFirebase() async {
    setState(() => _isLoading = true);
    await _tryConnectToFirebase();
    setState(() => _isLoading = false);
  }

  String _getStatusText(String status) {
    switch (status) {
      case 'cho_xac_nhan':
        return 'CHỜ XÁC NHẬN';
      case 'dang_chuan_bi':
        return 'ĐANG CHUẨN BỊ';
      case 'dang_giao':
        return 'ĐANG GIAO HÀNG';
      case 'da_giao':
        return 'ĐÃ GIAO';
      case 'da_huy':
        return 'ĐÃ HỦY';
      default:
        return 'ĐANG CẬP NHẬT';
    }
  }

  Color _getStatusColor(String status) {
    switch (status) {
      case 'cho_xac_nhan':
        return Colors.orange;
      case 'dang_chuan_bi':
        return Colors.blue;
      case 'dang_giao':
        return _secondaryColor;
      case 'da_giao':
        return Colors.green;
      case 'da_huy':
        return Colors.red;
      default:
        return Colors.grey;
    }
  }

  void _centerToShipper() {
    if (_shipperLocation != null) {
      // TODO: Implement map centering
      print('📍 Centering to shipper location');
      _showSnackBar('Đã định vị đến shipper', _secondaryColor);
    }
  }

  void _toggleTracking() {
    if (_isTracking) {
      _stopTracking();
      _showSnackBar('Đã dừng tracking', Colors.grey);
    } else {
      _startTracking();
      _showSnackBar('Đã bắt đầu tracking', _secondaryColor);
    }
  }

  Future<void> _updateOrderStatus() async {
    final newStatus = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Cập nhật trạng thái'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: Icon(Icons.directions_bike, color: Colors.blue),
              title: Text('Đang giao hàng'),
              onTap: () => Navigator.pop(context, 'dang_giao'),
            ),
            ListTile(
              leading: Icon(Icons.check_circle, color: Colors.green),
              title: Text('Đã giao thành công'),
              onTap: () => Navigator.pop(context, 'da_giao'),
            ),
            ListTile(
              leading: Icon(Icons.cancel, color: Colors.red),
              title: Text('Đã hủy đơn hàng'),
              onTap: () => Navigator.pop(context, 'da_huy'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text('HỦY'),
          ),
        ],
      ),
    );

    if (newStatus != null) {
      try {
        // Update SQLite
        await _dbHelper.updateOrderStatus(widget.orderId, newStatus);

        // Update Firebase if connected
        if (_isFirebaseConnected) {
          await _firebaseRef.child('orders/${widget.orderId}').update({
            'status': newStatus,
            'lastUpdate': ServerValue.timestamp,
          });
        }

        setState(() => _orderStatus = newStatus);
        _showSnackBar('Đã cập nhật trạng thái', Colors.green);
      } catch (e) {
        _showError('Lỗi cập nhật: $e');
      }
    }
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: Colors.red,
        duration: Duration(seconds: 3),
      ),
    );
  }

  void _showSnackBar(String message, Color color) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: color,
        duration: Duration(seconds: 2),
      ),
    );
  }

  void _showStatusNotification(String status) {
    String message;
    Color color;

    switch (status) {
      case 'dang_giao':
        message = 'Shipper đã bắt đầu giao hàng!';
        color = Colors.blue;
        break;
      case 'da_giao':
        message = 'Đơn hàng đã được giao!';
        color = Colors.green;
        break;
      default:
        message = 'Trạng thái đơn hàng đã được cập nhật';
        color = Colors.grey;
    }

    _showSnackBar(message, color);
  }

  String _formatTime(DateTime time) {
    return '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}';
  }
}
