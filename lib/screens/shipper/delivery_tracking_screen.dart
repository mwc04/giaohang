import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';
import 'package:geolocator/geolocator.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/foundation.dart';

import '../../providers/location_provider.dart';
import '../../services/nominatim_service.dart';
import '../../services/osrm_service.dart';
import '../../database/database_helper.dart';
import '../../widgets/map_widget.dart';

class DeliveryTrackingScreen extends StatefulWidget {
  final int orderId;
  final int? shipperId;
  final String? userId;
  final Map<String, dynamic>? orderData;
  final String userType; // 'khach_hang' hoặc 'shipper'

  const DeliveryTrackingScreen({
    Key? key,
    required this.orderId,
    this.shipperId,
    this.userId,
    this.orderData,
    this.userType = 'khach_hang',
  }) : super(key: key);

  @override
  _DeliveryTrackingScreenState createState() => _DeliveryTrackingScreenState();
}

class _DeliveryTrackingScreenState extends State<DeliveryTrackingScreen>
    with WidgetsBindingObserver, TickerProviderStateMixin {
  // Services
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
  String? _shipperName = '';
  int? _assignedShipperId;

  // Firebase keys
  String _orderKey = '';
  String _shipperKey = '';

  // UI states
  bool _isLoading = true;
  bool _isTracking = false;
  bool _isShipperView = false;
  bool _isFirebaseConnected = false;
  bool _hasLocationPermission = false;
  bool _usingFallbackData = false;

  // Timer
  Timer? _locationUpdateTimer;
  Timer? _fallbackTimer;

  // Colors
  final Color _primaryColor = const Color(0xFFE53935);
  final Color _secondaryColor = Colors.blue;
  final Color _accentColor = Colors.orange;
  final Color _pathColor = Colors.blue[400]!;

  // Animation
  late AnimationController _pulseController;
  late Animation<double> _pulseAnimation;

  // Getter phân quyền
  bool get _isCustomer => widget.userType == 'khach_hang';
  bool get _isShipperUser => widget.userType == 'shipper';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);

    // Khởi tạo animation
    _pulseController = AnimationController(
      duration: const Duration(seconds: 2),
      vsync: this,
    );

    _pulseAnimation = Tween<double>(begin: 0.7, end: 1.0).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );

    // Khởi tạo services
    _dbHelper = DatabaseHelper();
    _osrmService = OSRMService();
    _nominatimService = NominatimService();

    // Xác định view dựa trên userType
    _isShipperView = widget.userType == 'shipper' && widget.shipperId != null;

    // Tạo keys
    _orderKey = widget.orderId.toString();
    _shipperKey = widget.shipperId?.toString() ?? '';

    debugPrint('🚀 KHỞI TẠO TRACKING SCREEN');
    debugPrint('📦 Order ID: ${widget.orderId}');
    debugPrint('👤 User Type: ${widget.userType}');
    debugPrint('🚴 Shipper View: $_isShipperView');
    debugPrint('🔑 Shipper Key: $_shipperKey');

    // Khởi tạo tracking
    _initializeTracking();

    // Tự động start tracking nếu là shipper
    if (_isShipperUser) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _checkAndAutoStartTracking();
      });
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    debugPrint('📱 App Lifecycle: $state');

    switch (state) {
      case AppLifecycleState.paused:
        if (_isTracking) {
          debugPrint('⏸️ App paused - dừng tracking');
          _locationUpdateTimer?.cancel();
        }
        break;
      case AppLifecycleState.resumed:
        if (_isTracking) {
          debugPrint('▶️ App resumed - tiếp tục tracking');
          _startLocationPolling();
        }
        break;
      default:
        break;
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    debugPrint('🧹 Cleaning up tracking screen...');

    // Hủy tất cả listeners và timers
    _shipperLocationSubscription?.cancel();
    _orderStatusSubscription?.cancel();
    _locationUpdateTimer?.cancel();
    _fallbackTimer?.cancel();
    _pulseController.dispose();

    // Đặt shipper offline khi thoát
    if (_isShipperView && _shipperKey.isNotEmpty && _isFirebaseConnected) {
      _setShipperOffline();
    }

    // Dừng tracking nếu đang chạy
    if (_isTracking) {
      _stopRealtimeTracking();
    }

    super.dispose();
  }

  // ============ KHỞI TẠO ============

  Future<void> _initializeTracking() async {
    try {
      setState(() => _isLoading = true);
      debugPrint('📋 Bắt đầu khởi tạo tracking...');

      // 1. Load thông tin đơn hàng
      await _loadOrderInfo();

      // 2. Load vị trí và tính toán đường đi
      await _loadLocationsAndRoute();

      // 3. Kiểm tra và yêu cầu quyền vị trí nếu là shipper
      if (_isShipperView) {
        await _checkAndRequestLocationPermission();
      }

      // 4. Load lịch sử tracking từ SQLite
      await _loadShipperDataFromSQLite();

      // 5. Kết nối Firebase nếu cần
      if (await _shouldConnectToFirebase()) {
        debugPrint('🌐 Đang kết nối Firebase...');
        await _tryConnectToFirebase();
      } else {
        debugPrint('ℹ️ Sử dụng chế độ offline');
        await _setupOfflineMode();
      }

      setState(() => _isLoading = false);
      debugPrint('✅ Khởi tạo thành công');
    } catch (e, stackTrace) {
      debugPrint('❌ Lỗi khởi tạo: $e');
      debugPrint('📌 Stack trace: $stackTrace');

      _showError(
        'Không thể tải thông tin tracking: ${e.toString().split('\n').first}',
      );

      await _setupFallbackMode();
      setState(() => _isLoading = false);
    }
  }

  // ============ KIỂM TRA VÀ TỰ ĐỘNG START TRACKING ============

  Future<void> _checkAndAutoStartTracking() async {
    await Future.delayed(const Duration(seconds: 3));

    if (!mounted) return;

    debugPrint('🔍 Kiểm tra điều kiện auto-start tracking:');
    debugPrint('  - Is shipper user: $_isShipperUser');
    debugPrint('  - Order status: $_orderStatus');
    debugPrint('  - Is tracking: $_isTracking');
    debugPrint('  - Has location permission: $_hasLocationPermission');
    debugPrint('  - Shipper ID: ${widget.shipperId}');

    // Điều kiện để auto-start tracking
    if (_isShipperUser &&
        _orderStatus == 'dang_giao' &&
        !_isTracking &&
        _hasLocationPermission &&
        widget.shipperId != null) {
      debugPrint('🚀 TỰ ĐỘNG bắt đầu tracking cho shipper!');
      _startRealtimeTracking();

      _showSnackBar('Đã tự động bắt đầu tracking vị trí', _secondaryColor);
    }
  }

  // ============ LOAD DATA ============

  Future<void> _loadOrderInfo() async {
    try {
      final order = await _dbHelper.getOrderById(widget.orderId);
      if (order == null) {
        throw Exception('Không tìm thấy đơn hàng #${widget.orderId}');
      }

      _assignedShipperId = order['shipperId'] as int?;

      setState(() {
        _orderStatus = order['trangThai']?.toString() ?? 'cho_xac_nhan';
        _customerName = order['tenNguoiNhan']?.toString() ?? 'Khách hàng';
        _customerPhone = order['soDienThoaiNhan']?.toString() ?? '';
        _customerAddress = order['diaChiGiao']?.toString() ?? '';
      });

      // Lấy tên shipper nếu có
      if (_assignedShipperId != null) {
        final shipper = await _dbHelper.getUserById(_assignedShipperId!);
        _shipperName = shipper?['ten']?.toString() ?? 'Shipper';
      } else if (widget.orderData?['shipperName'] != null) {
        _shipperName = widget.orderData!['shipperName'].toString();
      }

      debugPrint('📄 Thông tin đơn hàng:');
      debugPrint('  - Trạng thái: $_orderStatus');
      debugPrint('  - Khách hàng: $_customerName');
      debugPrint('  - Shipper ID: $_assignedShipperId');
      debugPrint('  - Shipper Name: $_shipperName');
    } catch (e) {
      debugPrint('❌ Lỗi load order info: $e');
      rethrow;
    }
  }

  Future<void> _loadLocationsAndRoute() async {
    try {
      debugPrint('📍 Đang tải vị trí...');

      // 1. Vị trí cửa hàng
      final locationProvider = Provider.of<LocationProvider>(
        context,
        listen: false,
      );
      _restaurantLocation = locationProvider.getRestaurantLocation();
      debugPrint('🏪 Cửa hàng: $_restaurantLocation');

      // 2. Vị trí khách hàng
      final address = await _nominatimService.getOrderAddress(widget.orderId);
      if (address != null) {
        _customerLocation = LatLng(address.latitude, address.longitude);
        debugPrint('👤 Khách hàng: $_customerLocation');
      } else if (widget.orderData?['customerLat'] != null &&
          widget.orderData?['customerLng'] != null) {
        // Fallback: dùng từ orderData
        _customerLocation = LatLng(
          (widget.orderData!['customerLat'] as num).toDouble(),
          (widget.orderData!['customerLng'] as num).toDouble(),
        );
        debugPrint('📍 Khách hàng từ orderData: $_customerLocation');
      } else {
        // Fallback cuối cùng
        _customerLocation = _restaurantLocation != null
            ? LatLng(
                _restaurantLocation!.latitude + 0.01,
                _restaurantLocation!.longitude + 0.01,
              )
            : const LatLng(21.0385, 105.8642);
        debugPrint('⚠️ Dùng vị trí mặc định: $_customerLocation');
      }

      // 3. Tính toán đường đi
      if (_restaurantLocation != null && _customerLocation != null) {
        await _calculateRouteAndETA();
      }
    } catch (e) {
      debugPrint('❌ Lỗi load locations: $e');
      _restaurantLocation = const LatLng(21.0285, 105.8542);
      _customerLocation = const LatLng(21.0385, 105.8642);
      await _calculateRouteAndETA();
    }
  }

  Future<void> _calculateRouteAndETA() async {
    if (_restaurantLocation == null || _customerLocation == null) return;

    try {
      debugPrint('🗺️ Đang tính toán đường đi...');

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

      debugPrint('📏 Khoảng cách: ${_estimatedDistance}m');
      debugPrint('⏱️ Thời gian: $_estimatedMinutes phút');
    } catch (e) {
      debugPrint('⚠️ Lỗi tính route: $e');
      final distance = _calculateHaversineDistance(
        _restaurantLocation!.latitude,
        _restaurantLocation!.longitude,
        _customerLocation!.latitude,
        _customerLocation!.longitude,
      );

      setState(() {
        _estimatedDistance = distance;
        _estimatedMinutes = (distance / 200).ceil();
        _updateETA();
      });
    }
  }

  Future<void> _loadShipperDataFromSQLite() async {
    try {
      final trackingHistory = await _dbHelper.getTrackingLocations(
        widget.orderId,
      );

      if (trackingHistory.isNotEmpty) {
        final latest = trackingHistory.last;
        final location = LatLng(
          latest['latitude'] as double,
          latest['longitude'] as double,
        );

        setState(() {
          _shipperLocation = location;
          _shipperPath = trackingHistory
              .map(
                (item) => LatLng(
                  item['latitude'] as double,
                  item['longitude'] as double,
                ),
              )
              .toList();
        });

        debugPrint(
          '📊 Loaded ${trackingHistory.length} tracking points from SQLite',
        );
        debugPrint('📍 Latest shipper location: $_shipperLocation');
      }
    } catch (e) {
      debugPrint('⚠️ Lỗi load SQLite data: $e');
    }
  }

  // ============ LOCATION PERMISSION ============

  Future<void> _checkAndRequestLocationPermission() async {
    try {
      debugPrint('🔍 Kiểm tra quyền vị trí...');

      // Kiểm tra dịch vụ location
      bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        debugPrint('⚠️ Dịch vụ location chưa bật');
        final enabled = await Geolocator.openLocationSettings();
        if (!enabled) {
          _showError('Vui lòng bật dịch vụ vị trí');
          return;
        }
      }

      // Kiểm tra quyền
      LocationPermission permission = await Geolocator.checkPermission();
      debugPrint('🔑 Quyền hiện tại: $permission');

      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
        debugPrint('🔑 Quyền sau khi yêu cầu: $permission');

        if (permission == LocationPermission.denied) {
          _showError('Quyền truy cập vị trí bị từ chối');
          return;
        }
      }

      if (permission == LocationPermission.deniedForever) {
        _showError(
          'Quyền truy cập vị trí bị từ chối vĩnh viễn. Vui lòng cấp quyền trong cài đặt.',
        );
        await Geolocator.openAppSettings();
        return;
      }

      // Test lấy vị trí
      try {
        Position testPosition = await Geolocator.getCurrentPosition(
          desiredAccuracy: LocationAccuracy.best,
          timeLimit: const Duration(seconds: 5),
        );

        debugPrint(
          '📍 Test location thành công: ${testPosition.latitude}, ${testPosition.longitude}',
        );

        setState(() => _hasLocationPermission = true);

        // Lưu vị trí hiện tại nếu là shipper
        if (_isShipperUser) {
          final location = LatLng(
            testPosition.latitude,
            testPosition.longitude,
          );
          _shipperLocation = location;
          _shipperPath.add(location);

          // Lưu vào SQLite
          await _saveLocationToSQLite(location);
        }
      } catch (e) {
        debugPrint('⚠️ Test location thất bại: $e');
        _showError('Không thể lấy vị trí: ${e.toString().split('\n').first}');
      }
    } catch (e) {
      debugPrint('❌ Lỗi kiểm tra quyền: $e');
      _showError('Lỗi kiểm tra quyền vị trí');
    }
  }

  // ============ FIREBASE METHODS ============

  Future<bool> _shouldConnectToFirebase() async {
    if (_orderStatus != 'dang_giao') {
      debugPrint('ℹ️ Đơn chưa giao - Bỏ qua Firebase');
      return false;
    }

    if (_isShipperView && widget.shipperId != null) {
      return true;
    }

    if (_assignedShipperId != null) {
      return true;
    }

    return false;
  }

  Future<void> _tryConnectToFirebase() async {
    try {
      debugPrint('🔌 Đang test kết nối Firebase...');

      // Test connection
      await _firebaseRef
          .child('connection_test')
          .set({'test': DateTime.now().millisecondsSinceEpoch})
          .timeout(const Duration(seconds: 3));

      await _setupFirebaseListeners();

      setState(() {
        _isFirebaseConnected = true;
        _usingFallbackData = false;
      });

      debugPrint('✅ Kết nối Firebase thành công');

      // Set shipper online nếu là shipper
      if (_isShipperView && _shipperKey.isNotEmpty) {
        await _updateShipperStatusOnline();
      }
    } catch (e) {
      debugPrint('⚠️ Không thể kết nối Firebase: $e');
      await _setupOfflineMode();
      setState(() {
        _isFirebaseConnected = false;
        _usingFallbackData = true;
      });
    }
  }

  Future<void> _setupFirebaseListeners() async {
    try {
      debugPrint('👂 Đang thiết lập Firebase listeners...');

      // 1. Lắng nghe thay đổi trạng thái đơn hàng
      if (_orderKey.isNotEmpty) {
        _orderStatusSubscription = _firebaseRef
            .child('orders')
            .child(_orderKey)
            .onValue
            .listen(
              (event) {
                final data = event.snapshot.value;
                if (data != null && data is Map && mounted) {
                  final newStatus = data['status']?.toString();
                  if (newStatus != null && newStatus != _orderStatus) {
                    debugPrint('🔄 Trạng thái đơn thay đổi: $newStatus');
                    setState(() => _orderStatus = newStatus);
                    _showStatusNotification(newStatus);

                    _dbHelper.updateOrderStatus(widget.orderId, newStatus);
                  }
                }
              },
              onError: (error) {
                debugPrint('❌ Lỗi order listener: $error');
              },
            );
      }

      // 2. Lắng nghe vị trí shipper (chỉ cho khách hàng)
      if (_isCustomer) {
        final shipperIdToTrack = _getShipperIdForTracking();
        if (shipperIdToTrack != null) {
          debugPrint('🎯 Lắng nghe shipper: $shipperIdToTrack');

          _shipperLocationSubscription = _firebaseRef
              .child('shippers')
              .child(shipperIdToTrack)
              .child('location')
              .onValue
              .listen(
                (event) {
                  final data = event.snapshot.value;
                  if (data != null && data is Map && mounted) {
                    final lat = data['lat'];
                    final lng = data['lng'];

                    if (lat != null && lng != null) {
                      final newLocation = LatLng(
                        (lat is num
                            ? lat.toDouble()
                            : double.tryParse(lat.toString()) ?? 0.0),
                        (lng is num
                            ? lng.toDouble()
                            : double.tryParse(lng.toString()) ?? 0.0),
                      );

                      debugPrint('📍 Nhận vị trí từ Firebase: $newLocation');

                      setState(() {
                        _shipperLocation = newLocation;
                        if (_shipperPath.isEmpty ||
                            _shipperPath.last.latitude !=
                                newLocation.latitude ||
                            _shipperPath.last.longitude !=
                                newLocation.longitude) {
                          _shipperPath.add(newLocation);
                        }
                        _updateETA();
                      });

                      _saveLocationToSQLite(newLocation);
                    }
                  }
                },
                onError: (error) {
                  debugPrint('❌ Lỗi shipper listener: $error');
                },
              );
        }
      }

      debugPrint('✅ Firebase listeners đã sẵn sàng');
    } catch (e) {
      debugPrint('❌ Lỗi thiết lập listeners: $e');
      rethrow;
    }
  }

  String? _getShipperIdForTracking() {
    if (_isShipperView && widget.shipperId != null) {
      return widget.shipperId.toString();
    }

    if (_assignedShipperId != null) {
      return _assignedShipperId.toString();
    }

    return null;
  }

  Future<void> _updateShipperStatusOnline() async {
    try {
      if (_shipperKey.isEmpty) return;

      await _firebaseRef.child('shippers').child(_shipperKey).update({
        'status': 'online',
        'name': _shipperName,
        'currentOrder': widget.orderId.toString(),
        'lastUpdate': ServerValue.timestamp,
      });
      debugPrint('🟢 Shipper online trên Firebase');
    } catch (e) {
      debugPrint('⚠️ Lỗi update shipper status: $e');
    }
  }

  Future<void> _setShipperOffline() async {
    try {
      if (_shipperKey.isNotEmpty && _isFirebaseConnected) {
        await _firebaseRef
            .child('shippers')
            .child(_shipperKey)
            .child('status')
            .set('offline');
        debugPrint('📴 Shipper offline trên Firebase');
      }
    } catch (e) {
      debugPrint('⚠️ Lỗi set shipper offline: $e');
    }
  }

  // ============ REALTIME TRACKING ============

  void _startRealtimeTracking() {
    if (_isTracking) {
      debugPrint('⚠️ Đã tracking rồi, không start lại');
      return;
    }

    debugPrint('🚴=== BẮT ĐẦU REALTIME TRACKING ===');
    debugPrint('📱 Is mounted: $mounted');
    debugPrint('👤 Is shipper user: $_isShipperUser');
    debugPrint('📍 Has location permission: $_hasLocationPermission');
    debugPrint('📦 Order status: $_orderStatus');

    if (!_isShipperUser) {
      debugPrint('❌ Không phải shipper - không tracking');
      return;
    }

    if (!_hasLocationPermission) {
      debugPrint('❌ Không có quyền location');
      _showError('Vui lòng cấp quyền vị trí để tracking');
      return;
    }

    if (_orderStatus != 'dang_giao') {
      debugPrint('ℹ️ Đơn không ở trạng thái đang giao: $_orderStatus');
      return;
    }

    setState(() {
      _isTracking = true;
    });

    // 1. Bắt đầu location polling (mỗi 1 phút)
    _startLocationPolling();

    // 2. Set shipper online trên Firebase
    if (_isFirebaseConnected) {
      _updateShipperStatusOnline();
    }

    // 3. Bắt đầu animation
    _pulseController.repeat(reverse: true);

    debugPrint('✅ Đã bắt đầu tracking realtime');
    _showSnackBar('Đã bắt đầu tracking vị trí', _secondaryColor);
  }

  void _startLocationPolling() {
    // Hủy timer cũ nếu có
    _locationUpdateTimer?.cancel();

    // 🔥 Bắt đầu timer mới: MỖI 1 PHÚT (60 giây)
    _locationUpdateTimer = Timer.periodic(const Duration(seconds: 60), (
      timer,
    ) async {
      if (!_isTracking || !mounted) {
        debugPrint(
          '🛑 Dừng timer - isTracking: $_isTracking, mounted: $mounted',
        );
        timer.cancel();
        return;
      }

      try {
        debugPrint('⏰ [1 PHÚT] Lấy vị trí hiện tại...');

        final position = await Geolocator.getCurrentPosition(
          desiredAccuracy: LocationAccuracy.best,
          timeLimit: const Duration(seconds: 10),
        );

        final newLocation = LatLng(position.latitude, position.longitude);
        debugPrint('📍 Vị trí mới: $newLocation');

        // 🔥 KIỂM TRA: Chỉ update nếu di chuyển > 5 mét
        bool shouldUpdate = _shouldUpdateLocation(newLocation);

        if (shouldUpdate) {
          // Cập nhật UI
          setState(() {
            _shipperLocation = newLocation;
            _shipperPath.add(newLocation);
            _updateETA();
          });

          // 🔥 Gửi lên Firebase
          await _sendLocationToFirebase(newLocation);

          // Lưu vào SQLite
          await _saveLocationToSQLite(newLocation);

          debugPrint('✅ Đã cập nhật và gửi vị trí lên Firebase');
        } else {
          debugPrint('⏭️ Bỏ qua - Di chuyển chưa đủ 5m');
        }
      } catch (e) {
        debugPrint('⚠️ Lỗi lấy vị trí: $e');
      }
    });

    debugPrint('⏰ Đã bắt đầu location polling (mỗi 1 phút)');
  }

  bool _shouldUpdateLocation(LatLng newLocation) {
    // Nếu chưa có vị trí cũ => LUÔN cập nhật
    if (_shipperLocation == null) {
      debugPrint('📍 Lần đầu cập nhật vị trí');
      return true;
    }

    // Tính khoảng cách di chuyển
    final distance = _calculateHaversineDistance(
      _shipperLocation!.latitude,
      _shipperLocation!.longitude,
      newLocation.latitude,
      newLocation.longitude,
    );

    debugPrint('📏 Khoảng cách di chuyển: ${distance.toStringAsFixed(2)}m');

    // 🔥 CHỈ CẦN 1 ĐIỀU KIỆN: Di chuyển > 5 mét
    final shouldUpdate = distance > 5.0;

    debugPrint('🔍 Điều kiện cập nhật:');
    debugPrint(
      '   - Di chuyển > 5m: $shouldUpdate (${distance.toStringAsFixed(2)}m)',
    );
    debugPrint('   => Should update: $shouldUpdate');

    return shouldUpdate;
  }

  Future<void> _sendLocationToFirebase(LatLng location) async {
    try {
      if (_shipperKey.isEmpty) {
        debugPrint('⚠️ Shipper key rỗng, không gửi Firebase');
        return;
      }

      if (!_isFirebaseConnected) {
        debugPrint('⚠️ Firebase chưa kết nối, thử kết nối lại...');
        await _tryConnectToFirebase();

        if (!_isFirebaseConnected) {
          debugPrint('❌ Vẫn không kết nối được Firebase');
          return;
        }
      }

      debugPrint('🔥 Đang gửi vị trí lên Firebase...');
      debugPrint('📍 Location: $location');

      // Tạo dữ liệu gửi lên
      final updateData = {
        'lat': location.latitude,
        'lng': location.longitude,
        'timestamp': ServerValue.timestamp,
      };

      // Gửi lên Firebase
      await _firebaseRef
          .child('shippers')
          .child(_shipperKey)
          .child('location')
          .update(updateData);

      // Cập nhật thời gian lastUpdate
      await _firebaseRef.child('shippers').child(_shipperKey).update({
        'lastUpdate': ServerValue.timestamp,
        'status': 'online',
      });

      debugPrint('✅ ĐÃ GỬI THÀNH CÔNG VỊ TRÍ LÊN FIREBASE');
    } catch (e) {
      debugPrint('❌ LỖI GỬI FIREBASE: $e');

      // Đánh dấu không kết nối
      _isFirebaseConnected = false;
      debugPrint('🔄 Đánh dấu Firebase disconnected, sẽ thử lại lần sau');

      // Lưu vào SQLite để đồng bộ sau
      await _saveLocationToSQLite(location);
    }
  }

  void _stopRealtimeTracking() {
    debugPrint('🛑=== DỪNG REALTIME TRACKING ===');

    setState(() {
      _isTracking = false;
    });

    // Hủy timers
    _locationUpdateTimer?.cancel();
    _locationUpdateTimer = null;
    _fallbackTimer?.cancel();
    _fallbackTimer = null;

    // Dừng animation
    _pulseController.stop();

    // Set shipper offline
    if (_isFirebaseConnected) {
      _setShipperOffline();
    }

    debugPrint('✅ Đã dừng tracking');
    _showSnackBar('Đã dừng tracking vị trí', Colors.grey);
  }

  void _toggleTracking() {
    if (_isTracking) {
      _stopRealtimeTracking();
    } else {
      _startRealtimeTracking();
    }
  }

  // ============ OFFLINE/FALLBACK MODE ============

  Future<void> _setupOfflineMode() async {
    debugPrint('📴 Thiết lập chế độ offline...');

    if (_isShipperUser && _hasLocationPermission) {
      // Fallback cho shipper: lấy vị trí mỗi 10 giây
      _fallbackTimer = Timer.periodic(const Duration(seconds: 10), (
        timer,
      ) async {
        if (!mounted || !_isShipperUser) {
          timer.cancel();
          return;
        }

        try {
          final position = await Geolocator.getCurrentPosition(
            desiredAccuracy: LocationAccuracy.medium,
            timeLimit: const Duration(seconds: 5),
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

          debugPrint('💾 Đã lưu vị trí offline: $location');
        } catch (e) {
          debugPrint('⚠️ Lỗi cập nhật offline: $e');
        }
      });
    }

    if (_isCustomer) {
      // Fallback cho khách hàng: refresh data mỗi 15 giây
      _fallbackTimer = Timer.periodic(const Duration(seconds: 15), (
        timer,
      ) async {
        if (mounted) {
          await _loadShipperDataFromSQLite();
        }
      });
    }
  }

  Future<void> _setupFallbackMode() async {
    debugPrint('🔄 Thiết lập chế độ fallback...');

    // Sử dụng dữ liệu mặc định
    _restaurantLocation ??= const LatLng(21.0285, 105.8542);
    _customerLocation ??= const LatLng(21.0385, 105.8642);
    _shipperLocation ??= _restaurantLocation;

    _updateETA();

    if (_isShipperUser) {
      // Thử lấy vị trí hiện tại
      try {
        final position = await Geolocator.getCurrentPosition(
          desiredAccuracy: LocationAccuracy.low,
          timeLimit: const Duration(seconds: 3),
        );

        final location = LatLng(position.latitude, position.longitude);
        setState(() {
          _shipperLocation = location;
          _shipperPath.add(location);
        });

        await _saveLocationToSQLite(location);
        debugPrint('📍 Fallback - Đã lấy được vị trí: $location');
      } catch (e) {
        debugPrint('⚠️ Fallback - Không thể lấy vị trí: $e');
      }
    }
  }

  // ============ ETA CALCULATION ============

  void _updateETA() {
    if (_shipperLocation != null && _customerLocation != null) {
      final distanceToCustomer = _calculateHaversineDistance(
        _shipperLocation!.latitude,
        _shipperLocation!.longitude,
        _customerLocation!.latitude,
        _customerLocation!.longitude,
      );

      // Giả sử tốc độ trung bình 20km/h ≈ 5.5m/s
      final remainingSeconds = distanceToCustomer / 5.5;
      _estimatedArrivalMinutes = (remainingSeconds / 60).ceil();
      _estimatedArrivalTime = DateTime.now().add(
        Duration(minutes: _estimatedArrivalMinutes),
      );

      debugPrint(
        '🕐 ETA: $_estimatedArrivalMinutes phút, Khoảng cách: ${distanceToCustomer.toStringAsFixed(0)}m',
      );
    } else {
      _estimatedArrivalMinutes = _estimatedMinutes;
      _estimatedArrivalTime = DateTime.now().add(
        Duration(minutes: _estimatedMinutes),
      );
      debugPrint('🕐 ETA mặc định: $_estimatedArrivalMinutes phút');
    }
  }

  double _calculateHaversineDistance(
    double lat1,
    double lon1,
    double lat2,
    double lon2,
  ) {
    const R = 6371e3; // Bán kính Trái đất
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

  // ============ SQLITE ============

  Future<void> _saveLocationToSQLite(LatLng location) async {
    try {
      final shipperId = _assignedShipperId ?? widget.shipperId;

      if (shipperId != null) {
        await _dbHelper.addTrackingLocation(
          orderId: widget.orderId,
          shipperId: shipperId,
          latitude: location.latitude,
          longitude: location.longitude,
        );
        debugPrint('💾 Đã lưu vị trí vào SQLite: $location');
      }
    } catch (e) {
      debugPrint('⚠️ Lỗi lưu SQLite: $e');
    }
  }

  // ============ UI WIDGETS ============

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_isCustomer ? 'Theo dõi đơn hàng' : 'Giao hàng - Theo dõi'),
        backgroundColor: _primaryColor,
        actions: [
          _buildConnectionStatus(),
          const SizedBox(width: 8),
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _isLoading ? null : _reinitializeTracking,
            tooltip: 'Tải lại',
          ),
          if (_isShipperUser)
            IconButton(
              icon: const Icon(Icons.info_outline),
              onPressed: _showDebugInfo,
              tooltip: 'Thông tin',
            ),
        ],
      ),
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
    return Consumer<LocationProvider>(
      builder: (context, locationProvider, child) {
        // Debug: Kiểm tra location từ provider
        if (_isShipperUser && locationProvider.currentLocation != null) {
          final providerLocation = locationProvider.currentLocation!;

          // So sánh với vị trí hiện tại
          if (_shipperLocation == null ||
              _shipperLocation!.latitude != providerLocation.latitude ||
              _shipperLocation!.longitude != providerLocation.longitude) {
            debugPrint('🔄 Provider có vị trí mới: $providerLocation');

            // Cập nhật vị trí
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) {
                setState(() {
                  _shipperLocation = providerLocation;
                  _shipperPath.add(providerLocation);
                  _updateETA();
                });

                // Lưu vào SQLite
                _saveLocationToSQLite(providerLocation);
              }
            });
          }
        }

        return _isLoading
            ? _buildLoadingScreen()
            : Stack(
                children: [
                  // Bản đồ
                  Positioned.fill(
                    child: MapWidget(
                      center: _getMapCenter(),
                      zoom: _getMapZoom(),
                      markers: _buildMarkers(),
                      polylines: _buildPolylines(),
                      interactive: true,
                    ),
                  ),

                  // Thông tin ETA
                  Positioned(
                    top: MediaQuery.of(context).padding.top + 10,
                    left: 16,
                    right: 16,
                    child: _buildETAInfoCard(),
                  ),

                  // Controls cho shipper
                  if (_isShipperUser && widget.shipperId != null)
                    _buildShipperControls(),

                  // Nút kết nối lại Firebase
                  if (!_isFirebaseConnected && !_usingFallbackData && mounted)
                    Positioned(
                      bottom: 20,
                      left: 16,
                      right: 16,
                      child: _buildRetryButton(),
                    ),

                  // Debug overlay
                  if (kDebugMode && _isShipperUser) _buildDebugOverlay(),
                ],
              );
      },
    );
  }

  Widget _buildLoadingScreen() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          CircularProgressIndicator(color: _primaryColor),
          const SizedBox(height: 20),
          Text(
            'Đang tải thông tin giao hàng...',
            style: TextStyle(fontSize: 16, color: Colors.grey[700]),
          ),
          const SizedBox(height: 10),
          if (_usingFallbackData)
            Text(
              'Đang sử dụng chế độ offline',
              style: const TextStyle(fontSize: 14, color: Colors.orange),
            ),
        ],
      ),
    );
  }

  Widget _buildConnectionStatus() {
    if (_isFirebaseConnected) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: Colors.green,
          borderRadius: BorderRadius.circular(20),
        ),
        child: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.wifi, size: 14, color: Colors.white),
            SizedBox(width: 6),
            Text(
              'Realtime',
              style: TextStyle(fontSize: 12, color: Colors.white),
            ),
          ],
        ),
      );
    } else if (_usingFallbackData) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: Colors.orange,
          borderRadius: BorderRadius.circular(20),
        ),
        child: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.wifi_off, size: 14, color: Colors.white),
            SizedBox(width: 6),
            Text(
              'Offline',
              style: TextStyle(fontSize: 12, color: Colors.white),
            ),
          ],
        ),
      );
    }
    return const SizedBox();
  }

  Widget _buildDebugOverlay() {
    return Positioned(
      bottom: 20,
      left: 20,
      child: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: Colors.black54,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Trạng thái: $_orderStatus',
              style: const TextStyle(color: Colors.white, fontSize: 10),
            ),
            Text(
              'Tracking: $_isTracking',
              style: TextStyle(
                color: _isTracking ? Colors.green : Colors.red,
                fontSize: 10,
              ),
            ),
            Text(
              'Vị trí: ${_shipperLocation?.toString() ?? "null"}',
              style: const TextStyle(color: Colors.white, fontSize: 10),
            ),
            Text(
              'Số điểm: ${_shipperPath.length}',
              style: const TextStyle(color: Colors.white, fontSize: 10),
            ),
            Text(
              'Firebase: $_isFirebaseConnected',
              style: TextStyle(
                color: _isFirebaseConnected ? Colors.green : Colors.red,
                fontSize: 10,
              ),
            ),
            Text(
              'Loại user: ${widget.userType}',
              style: const TextStyle(color: Colors.white, fontSize: 10),
            ),
          ],
        ),
      ),
    );
  }

  // ============ ETA INFO CARD ============

  Widget _buildETAInfoCard() {
    final isDelivering = _orderStatus == 'dang_giao';

    return Card(
      margin: EdgeInsets.zero,
      elevation: 8,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          minWidth: MediaQuery.of(context).size.width * 0.9,
        ),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: isDelivering
                          ? _secondaryColor.withOpacity(0.1)
                          : _accentColor.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                      isDelivering ? Icons.directions_bike : Icons.access_time,
                      color: isDelivering ? _secondaryColor : _accentColor,
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 12),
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
                        const SizedBox(height: 2),
                        Text(
                          'Đơn hàng #${widget.orderId}',
                          style: TextStyle(
                            fontSize: 12,
                            color: Colors.grey[600],
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (_usingFallbackData)
                    const Icon(Icons.wifi_off, color: Colors.orange, size: 20),
                ],
              ),

              const SizedBox(height: 16),

              // Thông tin thời gian và khoảng cách
              Row(
                children: [
                  Expanded(
                    child: _buildInfoItem(
                      icon: Icons.access_time,
                      iconColor: _accentColor,
                      title: isDelivering ? 'Đến trong' : 'Ước tính',
                      value: '${_estimatedArrivalMinutes} phút',
                      subtitle: _estimatedArrivalTime != null
                          ? '~ ${_formatTime(_estimatedArrivalTime!)}'
                          : 'Đang tính...',
                    ),
                  ),

                  Container(
                    width: 1,
                    height: 40,
                    color: Colors.grey[300],
                    margin: const EdgeInsets.symmetric(horizontal: 8),
                  ),

                  Expanded(
                    child: _buildInfoItem(
                      icon: Icons.directions,
                      iconColor: _primaryColor,
                      title: 'Khoảng cách',
                      value: _estimatedDistance >= 1000
                          ? '${(_estimatedDistance / 1000).toStringAsFixed(1)} km'
                          : '${_estimatedDistance.round()} m',
                      subtitle:
                          _shipperLocation != null && _customerLocation != null
                          ? '${(_calculateHaversineDistance(_shipperLocation!.latitude, _shipperLocation!.longitude, _customerLocation!.latitude, _customerLocation!.longitude) / 1000).toStringAsFixed(1)} km còn lại'
                          : 'Đang tính...',
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 12),

              // Thông tin người nhận/shipper
              _buildPersonInfo(),
            ],
          ),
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
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: iconColor.withOpacity(0.1),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Icon(icon, size: 16, color: iconColor),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                title,
                style: TextStyle(fontSize: 12, color: Colors.grey[600]),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          value,
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.bold,
            color: Colors.grey[800],
          ),
          overflow: TextOverflow.ellipsis,
        ),
        Text(
          subtitle,
          style: const TextStyle(fontSize: 11, color: Colors.grey),
          overflow: TextOverflow.ellipsis,
        ),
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
      padding: const EdgeInsets.all(12),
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
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _shipperName!,
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 14,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(
                  'Đang trên đường giao hàng',
                  style: TextStyle(fontSize: 12, color: Colors.grey[600]),
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          if (_isTracking)
            AnimatedBuilder(
              animation: _pulseAnimation,
              builder: (context, child) {
                return Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: Colors.green.withOpacity(_pulseAnimation.value),
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: Colors.green.withOpacity(
                          0.5 * _pulseAnimation.value,
                        ),
                        blurRadius: 4,
                        spreadRadius: 1,
                      ),
                    ],
                  ),
                );
              },
            ),
        ],
      ),
    );
  }

  Widget _buildCustomerInfoCard() {
    return Container(
      padding: const EdgeInsets.all(12),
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
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _customerName,
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 14,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(
                  _customerPhone,
                  style: TextStyle(fontSize: 13, color: Colors.grey[600]),
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ============ SHIPPER CONTROLS ============

  Widget _buildShipperControls() {
    return Positioned(
      bottom: 120,
      right: 16,
      child: Column(
        children: [
          // Nút định vị
          FloatingActionButton.small(
            heroTag: 'location_${widget.orderId}',
            onPressed: _centerToShipper,
            backgroundColor: Colors.white,
            child: Icon(Icons.my_location, color: _secondaryColor),
            elevation: 4,
          ),
          const SizedBox(height: 12),

          // Nút bắt đầu/dừng tracking
          FloatingActionButton(
            heroTag: 'tracking_${widget.orderId}',
            onPressed: _toggleTracking,
            backgroundColor: _isTracking ? Colors.red : _secondaryColor,
            child: Icon(
              _isTracking ? Icons.stop : Icons.play_arrow,
              color: Colors.white,
            ),
            elevation: 4,
          ),
          const SizedBox(height: 12),

          // Nút cập nhật trạng thái
          FloatingActionButton.small(
            heroTag: 'status_${widget.orderId}',
            onPressed: _updateOrderStatus,
            backgroundColor: Colors.white,
            child: const Icon(Icons.check, color: Colors.green),
            elevation: 4,
          ),
          const SizedBox(height: 12),

          // Nút test Firebase
          FloatingActionButton.small(
            heroTag: 'test_firebase_${widget.orderId}',
            onPressed: _testFirebaseConnection,
            backgroundColor: Colors.purple,
            child: const Icon(Icons.cloud_upload, color: Colors.white),
            elevation: 4,
          ),
        ],
      ),
    );
  }

  Widget _buildRetryButton() {
    return ElevatedButton.icon(
      onPressed: _reconnectToFirebase,
      icon: const Icon(Icons.wifi, size: 20),
      label: const Text('Kết nối lại Firebase'),
      style: ElevatedButton.styleFrom(
        backgroundColor: Colors.orange,
        foregroundColor: Colors.white,
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(30)),
      ),
    );
  }

  // ============ MAP MARKERS & POLYLINES ============

  List<Marker> _buildMarkers() {
    final markers = <Marker>[];
    const markerSize = 40.0;

    // Marker cửa hàng
    if (_restaurantLocation != null) {
      markers.add(
        Marker(
          point: _restaurantLocation!,
          width: markerSize,
          height: markerSize,
          builder: (ctx) => Container(
            child: Stack(
              children: [
                Positioned(
                  top: 0,
                  left: 0,
                  child: Container(
                    width: 30,
                    height: 30,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(15),
                      boxShadow: const [
                        BoxShadow(
                          color: Colors.black26,
                          blurRadius: 4,
                          offset: Offset(0, 2),
                        ),
                      ],
                      border: Border.all(color: _primaryColor, width: 2),
                    ),
                    child: Icon(Icons.store, color: _primaryColor, size: 16),
                  ),
                ),
                Positioned(
                  bottom: 0,
                  left: 0,
                  right: 0,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: _primaryColor,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: const Text(
                      'CH',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 8,
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    // Marker khách hàng
    if (_customerLocation != null) {
      markers.add(
        Marker(
          point: _customerLocation!,
          width: markerSize,
          height: markerSize,
          builder: (ctx) => Container(
            child: Stack(
              children: [
                Positioned(
                  top: 0,
                  left: 0,
                  child: Container(
                    width: 30,
                    height: 30,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(15),
                      boxShadow: const [
                        BoxShadow(
                          color: Colors.black26,
                          blurRadius: 4,
                          offset: Offset(0, 2),
                        ),
                      ],
                      border: Border.all(color: Colors.red, width: 2),
                    ),
                    child: const Icon(
                      Icons.location_on,
                      color: Colors.red,
                      size: 16,
                    ),
                  ),
                ),
                Positioned(
                  bottom: 0,
                  left: 0,
                  right: 0,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.red,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: const Text(
                      'KH',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 8,
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    // Marker shipper
    if (_shipperLocation != null) {
      markers.add(
        Marker(
          point: _shipperLocation!,
          width: markerSize,
          height: markerSize,
          builder: (ctx) => Container(
            child: Stack(
              children: [
                Positioned(
                  top: 0,
                  left: 0,
                  child: Container(
                    width: 30,
                    height: 30,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(15),
                      boxShadow: const [
                        BoxShadow(
                          color: Colors.black26,
                          blurRadius: 4,
                          offset: Offset(0, 2),
                        ),
                      ],
                      border: Border.all(color: _secondaryColor, width: 2),
                    ),
                    child: Stack(
                      children: [
                        Center(
                          child: Icon(
                            Icons.directions_bike,
                            color: _secondaryColor,
                            size: 16,
                          ),
                        ),
                        if (_isTracking)
                          Positioned(
                            right: 0,
                            top: 0,
                            child: Container(
                              width: 8,
                              height: 8,
                              decoration: BoxDecoration(
                                color: Colors.green,
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: Colors.white,
                                  width: 1,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                Positioned(
                  bottom: 0,
                  left: 0,
                  right: 0,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: _secondaryColor,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: const Text(
                      'SP',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 8,
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                      ),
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

    // Đường đi từ cửa hàng đến khách hàng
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

    // Đường đi của shipper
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

  void _centerToShipper() {
    if (_shipperLocation != null) {
      _showSnackBar('Đã định vị đến shipper', _secondaryColor);
    } else {
      _showSnackBar('Chưa có vị trí shipper', Colors.orange);
    }
  }

  Future<void> _updateOrderStatus() async {
    final newStatus = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Cập nhật trạng thái'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.directions_bike, color: Colors.blue),
              title: const Text('Đang giao hàng'),
              onTap: () => Navigator.pop(context, 'dang_giao'),
            ),
            ListTile(
              leading: const Icon(Icons.check_circle, color: Colors.green),
              title: const Text('Đã giao thành công'),
              onTap: () => Navigator.pop(context, 'da_giao'),
            ),
            ListTile(
              leading: const Icon(Icons.cancel, color: Colors.red),
              title: const Text('Đã hủy đơn hàng'),
              onTap: () => Navigator.pop(context, 'da_huy'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('HỦY'),
          ),
        ],
      ),
    );

    if (newStatus != null) {
      try {
        await _dbHelper.updateOrderStatus(widget.orderId, newStatus);

        if (_isFirebaseConnected && _orderKey.isNotEmpty) {
          await _firebaseRef.child('orders').child(_orderKey).update({
            'status': newStatus,
            'lastUpdate': ServerValue.timestamp,
          });
        }

        setState(() => _orderStatus = newStatus);
        _showSnackBar('Đã cập nhật trạng thái', Colors.green);

        // Nếu chuyển sang trạng thái khác "dang_giao", dừng tracking
        if (newStatus != 'dang_giao' && _isTracking) {
          _stopRealtimeTracking();
        }

        // Nếu chuyển sang "dang_giao", tự động start tracking nếu là shipper
        if (newStatus == 'dang_giao' && _isShipperUser && !_isTracking) {
          _checkAndAutoStartTracking();
        }
      } catch (e) {
        _showError('Lỗi cập nhật: $e');
      }
    }
  }

  Future<void> _testFirebaseConnection() async {
    debugPrint('\n🔥=== TEST FIREBASE CONNECTION ===');

    // 1. Test kết nối
    debugPrint('1. Testing Firebase connection...');
    try {
      await _firebaseRef
          .child('test')
          .set({
            'test': DateTime.now().millisecondsSinceEpoch,
            'shipperId': _shipperKey,
          })
          .timeout(const Duration(seconds: 5));
      debugPrint('✅ Firebase connection: OK');
    } catch (e) {
      debugPrint('❌ Firebase connection: FAILED - $e');
    }

    // 2. Test ghi dữ liệu
    debugPrint('2. Testing write to shippers node...');
    try {
      if (_shipperKey.isNotEmpty) {
        await _firebaseRef.child('shippers').child(_shipperKey).update({
          'testTime': DateTime.now().toString(),
          'status': 'testing',
        });
        debugPrint('✅ Write to shippers: OK');
      } else {
        debugPrint('⚠️ Shipper key is empty');
      }
    } catch (e) {
      debugPrint('❌ Write to shippers: FAILED - $e');
    }

    // 3. Test gửi vị trí
    debugPrint('3. Testing location update...');
    if (_shipperLocation != null) {
      await _sendLocationToFirebase(_shipperLocation!);
    } else {
      debugPrint('⚠️ No shipper location available');
    }

    // 4. Hiển thị kết quả
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Kết quả Test Firebase'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Shipper Key: $_shipperKey'),
            Text('Is Connected: $_isFirebaseConnected'),
            Text('Order Status: $_orderStatus'),
            Text('Is Tracking: $_isTracking'),
            const SizedBox(height: 10),
            Text('Vị trí hiện tại: ${_shipperLocation?.toString() ?? "null"}'),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Đóng'),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              _reconnectToFirebase();
            },
            child: const Text('Kết nối lại'),
          ),
        ],
      ),
    );
  }

  void _showDebugInfo() {
    final locationProvider = Provider.of<LocationProvider>(
      context,
      listen: false,
    );

    debugPrint('\n🔍=== DEBUG INFO ===');
    debugPrint('📍 Cửa hàng: $_restaurantLocation');
    debugPrint('👤 Khách hàng: $_customerLocation');
    debugPrint('🚴 Shipper: $_shipperLocation');
    debugPrint('🚴 Provider Location: ${locationProvider.currentLocation}');
    debugPrint('🛣️ Route points: ${_routePoints.length}');
    debugPrint('📏 Shipper path: ${_shipperPath.length}');
    debugPrint('📊 Status: $_orderStatus');
    debugPrint('📡 Firebase: $_isFirebaseConnected');
    debugPrint('📱 Tracking: $_isTracking');
    debugPrint('👤 Shipper View: $_isShipperView');
    debugPrint('👤 User Type: ${widget.userType}');
    debugPrint('🔑 Shipper Key: $_shipperKey');
    debugPrint('🔑 Order Key: $_orderKey');
    debugPrint('⏰ Timer active: ${_locationUpdateTimer?.isActive ?? false}');

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Thông tin Debug'),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Firebase Connected: $_isFirebaseConnected'),
              Text('Shipper Key: $_shipperKey'),
              Text('Order Key: $_orderKey'),
              Text('Tracking Active: $_isTracking'),
              Text('Timer Active: ${_locationUpdateTimer?.isActive ?? false}'),
              const Divider(),
              Text(
                'Shipper Location: ${_shipperLocation?.toString() ?? "null"}',
              ),
              Text('Path Points: ${_shipperPath.length}'),
              Text('Last Update: ${DateTime.now().toString()}'),
              Text('Logic: Update Firebase mỗi 1 phút, nếu di chuyển > 5m'),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Đóng'),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              _reinitializeTracking();
            },
            child: const Text('Reload'),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              _testFirebaseConnection();
            },
            child: const Text('Test Firebase'),
          ),
        ],
      ),
    );
  }

  LatLng _getMapCenter() {
    if (_shipperLocation != null) return _shipperLocation!;
    if (_customerLocation != null) return _customerLocation!;
    if (_restaurantLocation != null) return _restaurantLocation!;
    return const LatLng(21.0285, 105.8542);
  }

  double _getMapZoom() {
    if (_shipperLocation != null) return 15.0;
    if (_customerLocation != null || _restaurantLocation != null) return 13.0;
    return 12.0;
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

  void _showError(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: Colors.red,
        duration: const Duration(seconds: 3),
      ),
    );
  }

  void _showSnackBar(String message, Color color) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: color,
        duration: const Duration(seconds: 2),
      ),
    );
  }

  void _showStatusNotification(String status) {
    String message = 'Trạng thái đơn hàng đã được cập nhật';
    Color color = Colors.grey;

    if (status == 'dang_giao') {
      message = 'Shipper đã bắt đầu giao hàng!';
      color = Colors.blue;
    } else if (status == 'da_giao') {
      message = 'Đơn hàng đã được giao thành công!';
      color = Colors.green;
    }

    _showSnackBar(message, color);
  }

  String _formatTime(DateTime time) {
    return '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}';
  }
}
