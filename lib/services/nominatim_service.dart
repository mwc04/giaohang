import 'dart:math';
import 'package:dio/dio.dart';
import 'package:latlong2/latlong.dart';
import '../models/address_model.dart';
import '../database/database_helper.dart';

class NominatimService {
  final Dio _dio = Dio();
  final DatabaseHelper _dbHelper = DatabaseHelper();

  // TỌA ĐỘ CỬA HÀNG TRƯỜNG MỎ ĐỊA CHẤT
  static const double restaurantLat = 21.0722;
  static const double restaurantLng = 105.7736;

  NominatimService() {
    _dio.options.baseUrl = 'https://nominatim.openstreetmap.org';
    _dio.options.headers = {
      'User-Agent': 'ChomChomFoodApp/1.0 (contact@chomchom.com)',
      'Accept': 'application/json',
      'Accept-Language': 'vi',
    };
  }

  // ============ CORE METHODS ============

  /// 1. TÌM KIẾM ĐỊA CHỈ TRONG HÀ NỘI
  Future<List<Address>> searchAddress(String query, {int limit = 5}) async {
    try {
      final response = await _dio.get(
        '/search',
        queryParameters: {
          'q': '$query, Hà Nội, Vietnam',
          'format': 'jsonv2',
          'addressdetails': 1,
          'limit': limit,
          'countrycodes': 'vn',
          'viewbox': '105.65,21.15,105.95,20.85', // Bounding box Hà Nội
          'bounded': 1,
        },
      );

      final data = response.data as List;
      if (data.isEmpty) return [];

      return data.map((json) => Address.fromNominatimJson(json)).toList();
    } catch (e) {
      print('❌ Lỗi tìm địa chỉ: $e');
      return [];
    }
  }

  /// 2. LẤY ĐỊA CHỈ TỪ TỌA ĐỘ
  Future<Address> getAddressFromCoordinates(double lat, double lng) async {
    try {
      final response = await _dio.get(
        '/reverse',
        queryParameters: {
          'lat': lat.toString(),
          'lon': lng.toString(),
          'format': 'jsonv2',
          'addressdetails': 1,
          'zoom': 18,
        },
      );

      final json = response.data as Map<String, dynamic>;
      final addressDetails = json['address'] ?? {};

      // Kiểm tra có phải Hà Nội không
      final isHanoi = _isInHanoi(
        addressDetails['city']?.toString(),
        addressDetails['district']?.toString(),
        json['display_name']?.toString(),
      );

      String displayName = json['display_name'] ?? '';
      if (!isHanoi) {
        displayName = '$displayName (Ngoài khu vực Hà Nội)';
      }

      return Address(
        displayName: displayName,
        latitude: double.tryParse(json['lat']?.toString() ?? '0') ?? 0.0,
        longitude: double.tryParse(json['lon']?.toString() ?? '0') ?? 0.0,
        addressDetails: addressDetails,
        houseNumber: addressDetails['house_number'],
        road: addressDetails['road'],
        ward:
            addressDetails['ward'] ??
            addressDetails['suburb'] ??
            addressDetails['neighbourhood'],
        district:
            addressDetails['district'] ??
            addressDetails['city_district'] ??
            addressDetails['borough'],
        city:
            addressDetails['city'] ??
            addressDetails['town'] ??
            addressDetails['village'] ??
            'Hà Nội',
        country: addressDetails['country'] ?? 'Việt Nam',
        postcode: addressDetails['postcode'],
      );
    } catch (e) {
      print('❌ Lỗi lấy địa chỉ từ tọa độ: $e');

      return Address(
        displayName:
            'Tọa độ: ${lat.toStringAsFixed(6)}, ${lng.toStringAsFixed(6)}',
        latitude: lat,
        longitude: lng,
        city: 'Hà Nội',
        country: 'Việt Nam',
      );
    }
  }

  /// 3. KIỂM TRA ĐỊA CHỈ CÓ TRONG HÀ NỘI KHÔNG
  bool isAddressInHanoi(Address address) {
    return _isInHanoi(address.city, address.district, address.displayName) ||
        _isInHanoiBoundingBox(address.latitude, address.longitude);
  }

  // ============ ORDER-RELATED METHODS ============

  /// 4. LẤY THÔNG TIN ĐỊA CHỈ ĐƠN HÀNG
  Future<Address?> getOrderAddress(int orderId) async {
    try {
      final order = await _dbHelper.getOrderById(orderId);

      if (order == null || order['diaChiLat'] == null) {
        return null;
      }

      return Address(
        id: orderId,
        displayName: order['diaChiGiao'] ?? '',
        latitude: order['diaChiLat'] as double,
        longitude: order['diaChiLng'] as double,
        city: 'Hà Nội',
        country: 'Việt Nam',
      );
    } catch (e) {
      print('❌ Lỗi lấy địa chỉ đơn hàng: $e');
      return null;
    }
  }

  /// 5. CẬP NHẬT ĐỊA CHỈ CHO ĐƠN HÀNG
  Future<Map<String, dynamic>> updateOrderWithAddress(
    int orderId,
    Address address,
  ) async {
    try {
      // Kiểm tra có trong Hà Nội không
      if (!isAddressInHanoi(address)) {
        return {
          'success': false,
          'message': 'Địa chỉ ngoài khu vực giao hàng Hà Nội',
        };
      }

      // Tính khoảng cách từ cửa hàng
      final distance = calculateDistanceBetween(
        restaurantLat,
        restaurantLng,
        address.latitude,
        address.longitude,
      );

      // Tính phí ship
      final shippingFee = calculateShippingFeeByDistance(distance);

      // Cập nhật database
      await _dbHelper.updateOrder(orderId, {
        'diaChiLat': address.latitude,
        'diaChiLng': address.longitude,
        'diaChiGiao': address.formattedAddress,
        'tienShip': shippingFee,
      });

      print('✅ Đã cập nhật địa chỉ cho đơn hàng #$orderId');

      return {
        'success': true,
        'message': 'Đã cập nhật địa chỉ giao hàng',
        'distance': distance,
        'distanceKm': (distance / 1000).toStringAsFixed(1),
        'shippingFee': shippingFee,
        'address': address,
      };
    } catch (e) {
      print('❌ Lỗi cập nhật đơn hàng: $e');
      return {'success': false, 'message': 'Lỗi cập nhật: $e'};
    }
  }

  /// 6. TÍNH KHOẢNG CÁCH TỪ CỬA HÀNG
  Future<double> calculateDistanceFromRestaurant(int orderId) async {
    try {
      final order = await _dbHelper.getOrderById(orderId);

      if (order == null || order['diaChiLat'] == null) {
        return 0.0;
      }

      return calculateDistanceBetween(
        restaurantLat,
        restaurantLng,
        order['diaChiLat'] as double,
        order['diaChiLng'] as double,
      );
    } catch (e) {
      print('❌ Lỗi tính khoảng cách: $e');
      return 0.0;
    }
  }

  /// 7. TÍNH TIỀN SHIP CHO ĐƠN HÀNG
  Future<double> calculateShippingFeeForOrder(int orderId) async {
    try {
      final distance = await calculateDistanceFromRestaurant(orderId);
      return calculateShippingFeeByDistance(distance);
    } catch (e) {
      print('❌ Lỗi tính phí ship: $e');
      return 15000.0; // Mặc định
    }
  }

  /// 8. GỢI Ý ĐỊA ĐIỂM PHỔ BIẾN Ở HÀ NỘI
  List<Address> getPopularHanoiLocations() {
    return [
      Address(
        displayName: 'Hồ Gươm, Hoàn Kiếm, Hà Nội',
        latitude: 21.028511,
        longitude: 105.852442,
        city: 'Hà Nội',
        country: 'Việt Nam',
      ),
      Address(
        displayName: 'Vincom Center Nguyễn Chí Thanh, Ba Đình, Hà Nội',
        latitude: 21.030874,
        longitude: 105.811190,
        city: 'Hà Nội',
        country: 'Việt Nam',
      ),
      Address(
        displayName: 'AEON MALL Hà Đông, Hà Nội',
        latitude: 20.971595,
        longitude: 105.775470,
        city: 'Hà Nội',
        country: 'Việt Nam',
      ),
      Address(
        displayName: 'Times City, Hai Bà Trưng, Hà Nội',
        latitude: 20.995983,
        longitude: 105.871597,
        city: 'Hà Nội',
        country: 'Việt Nam',
      ),
      Address(
        displayName: 'Royal City, Thanh Xuân, Hà Nội',
        latitude: 21.003120,
        longitude: 105.816514,
        city: 'Hà Nội',
        country: 'Việt Nam',
      ),
      Address(
        displayName: 'Đại học Bách Khoa Hà Nội',
        latitude: 21.005859,
        longitude: 105.842018,
        city: 'Hà Nội',
        country: 'Việt Nam',
      ),
      Address(
        displayName: 'Bệnh viện Bạch Mai, Hai Bà Trưng, Hà Nội',
        latitude: 21.002329,
        longitude: 105.846428,
        city: 'Hà Nội',
        country: 'Việt Nam',
      ),
      Address(
        displayName: 'Cầu Giấy, Hà Nội',
        latitude: 21.036237,
        longitude: 105.790583,
        city: 'Hà Nội',
        country: 'Việt Nam',
      ),
    ];
  }

  // ============ PUBLIC METHODS (CHO LOCATION_PROVIDER) ============

  /// 9. TÍNH KHOẢNG CÁCH GIỮA 2 ĐIỂM (PUBLIC)
  double calculateDistanceBetween(
    double lat1,
    double lon1,
    double lat2,
    double lon2,
  ) {
    return _calculateDistance(lat1, lon1, lat2, lon2);
  }

  /// 10. TÍNH PHÍ SHIP THEO KHOẢNG CÁCH (PUBLIC)
  double calculateShippingFeeByDistance(double distanceMeters) {
    return _calculateShippingFee(distanceMeters);
  }

  /// 11. CẬP NHẬT TIỀN SHIP THEO KHOẢNG CÁCH
  Future<void> updateShippingFeeByDistance(int orderId) async {
    try {
      final distance = await calculateDistanceFromRestaurant(orderId);
      final shippingFee = calculateShippingFeeByDistance(distance);

      await _dbHelper.updateOrder(orderId, {'tienShip': shippingFee});

      print(
        '✅ Đã cập nhật tiền ship: ${shippingFee.toInt()}đ cho đơn #$orderId',
      );
    } catch (e) {
      print('❌ Lỗi cập nhật tiền ship: $e');
    }
  }

  /// 12. TÍNH TỔNG TIỀN ĐƠN HÀNG (có ship)
  Future<double> calculateOrderTotal(int orderId) async {
    try {
      final order = await _dbHelper.getOrderById(orderId);
      if (order == null) return 0.0;

      final productTotal = order['tongTienMon'] as double;
      final shippingFee = await calculateShippingFeeForOrder(orderId);

      return productTotal + shippingFee;
    } catch (e) {
      print('❌ Lỗi tính tổng tiền: $e');
      return 0.0;
    }
  }

  /// 13. LẤY TỌA ĐỘ CỬA HÀNG
  LatLng getRestaurantLocation() {
    return LatLng(restaurantLat, restaurantLng);
  }

  /// 14. KIỂM TRA TRONG PHẠM VI GIAO HÀNG
  bool isInDeliveryArea(double lat, double lng) {
    final distance = calculateDistanceBetween(
      restaurantLat,
      restaurantLng,
      lat,
      lng,
    );
    return distance <= 7000; // 7km
  }

  /// 15. KIỂM TRA ĐƠN HÀNG CÓ GIAO ĐƯỢC KHÔNG
  Future<bool> canDeliverOrder(int orderId) async {
    try {
      final address = await getOrderAddress(orderId);
      if (address == null) return false;

      return isInDeliveryArea(address.latitude, address.longitude);
    } catch (e) {
      print('❌ Lỗi kiểm tra giao hàng: $e');
      return false;
    }
  }

  // ============ PRIVATE METHODS ============

  // Kiểm tra địa chỉ có phải Hà Nội không qua tên
  bool _isInHanoi(String? city, String? district, String? displayName) {
    final cityLower = city?.toLowerCase() ?? '';
    final districtLower = district?.toLowerCase() ?? '';
    final displayNameLower = displayName?.toLowerCase() ?? '';

    return cityLower.contains('hà nội') ||
        cityLower.contains('ha noi') ||
        districtLower.contains('hà nội') ||
        districtLower.contains('ha noi') ||
        displayNameLower.contains('hà nội') ||
        displayNameLower.contains('ha noi');
  }

  // Kiểm tra qua bounding box
  bool _isInHanoiBoundingBox(double lat, double lng) {
    const minLat = 20.85;
    const maxLat = 21.15;
    const minLng = 105.65;
    const maxLng = 105.95;

    return lat >= minLat && lat <= maxLat && lng >= minLng && lng <= maxLng;
  }

  // Tính khoảng cách (Haversine formula) - PRIVATE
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

  // Tính phí ship theo khoảng cách (Hà Nội) - PRIVATE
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
