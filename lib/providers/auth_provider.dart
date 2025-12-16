import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/user_model.dart';
import '../database/database_helper.dart';

class AuthProvider with ChangeNotifier {
  User? _user;
  bool _isLoading = false;
  String? _errorMessage; // Đã bỏ = null
  String? _successMessage; // Đã bỏ = null
  final DatabaseHelper _dbHelper = DatabaseHelper();

  // StreamController để xử lý logout
  final StreamController<bool> _logoutController =
      StreamController<bool>.broadcast();
  Stream<bool> get logoutStream => _logoutController.stream;

  // Getters
  User? get user => _user;
  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;
  String? get successMessage => _successMessage;
  bool get isAuthenticated => _user != null;
  bool get isAdmin => _user?.phanQuyen == 'admin';
  bool get isShipper => _user?.phanQuyen == 'shipper';
  bool get isCustomer => _user?.phanQuyen == 'khach_hang';

  AuthProvider() {
    _initialize();
  }

  @override
  void dispose() {
    _logoutController.close();
    super.dispose();
  }

  Future<void> _initialize() async {
    await _loadUserFromStorage();
  }

  Future<void> _loadUserFromStorage() async {
    _setLoading(true);

    try {
      final prefs = await SharedPreferences.getInstance();
      final userId = prefs.getInt('userId');

      if (userId != null) {
        final userData = await _dbHelper.getUserById(userId);
        if (userData != null) {
          _user = User.fromMap(userData);
          _clearError();
          _clearSuccess();
          debugPrint(
            '✅ User loaded from storage: ${_user?.ten} (ID: ${_user?.id}) - Role: ${_user?.phanQuyen}',
          );
        } else {
          // User không tồn tại trong database
          await _clearStoredUserData();
          debugPrint('⚠️ User data not found in database, clearing storage');
        }
      } else {
        debugPrint('ℹ️ No user found in storage');
      }
    } catch (e, stackTrace) {
      debugPrint('❌ Error loading user from storage: $e');
      debugPrint('Stack trace: $stackTrace');
      _setError('Không thể tải thông tin người dùng');
    } finally {
      _setLoading(false);
    }
  }

  Future<bool> login({
    required String taiKhoan,
    required String matKhau,
  }) async {
    // Validate input
    if (taiKhoan.isEmpty || matKhau.isEmpty) {
      _setError('Vui lòng nhập đầy đủ thông tin');
      return false;
    }

    _setLoading(true);
    _clearError();
    _clearSuccess();

    try {
      debugPrint('\n=== LOGIN PROCESS ===');
      debugPrint('Account: $taiKhoan');

      // Kiểm tra thông tin đăng nhập
      final userData = await _dbHelper.getUserByCredentials(taiKhoan, matKhau);

      if (userData == null) {
        debugPrint('❌ User not found or password incorrect');
        _setError('Sai tài khoản hoặc mật khẩu');
        return false;
      }

      debugPrint('✅ User found in database');
      debugPrint('User ID: ${userData['id']}');
      debugPrint('User name: ${userData['ten']}');
      debugPrint('User role: ${userData['phanQuyen']}');

      // Tạo user object
      final user = User.fromMap(userData);

      // Lưu user vào state
      _user = user;

      // Lưu vào SharedPreferences
      await _saveUserToStorage(user);

      debugPrint('✅ Login successful!');
      debugPrint('User role: ${user.phanQuyen}');
      debugPrint('================================\n');

      notifyListeners();
      return true;
    } catch (e, stackTrace) {
      debugPrint('❌ Login error: $e');
      debugPrint('Stack trace: $stackTrace');
      _setError('Đăng nhập thất bại. Vui lòng thử lại');
      return false;
    } finally {
      _setLoading(false);
    }
  }

  Future<bool> register({
    required String ten,
    required String taiKhoan,
    required String matKhau,
    required String soDienThoai,
    String? diaChi,
  }) async {
    // Validate input
    if (ten.isEmpty ||
        taiKhoan.isEmpty ||
        matKhau.isEmpty ||
        soDienThoai.isEmpty) {
      _setError('Vui lòng nhập đầy đủ thông tin');
      return false;
    }

    if (matKhau.length < 6) {
      _setError('Mật khẩu phải có ít nhất 6 ký tự');
      return false;
    }

    if (soDienThoai.length < 10) {
      _setError('Số điện thoại không hợp lệ');
      return false;
    }

    _setLoading(true);
    _clearError();
    _clearSuccess();

    try {
      debugPrint('\n=== REGISTRATION ===');
      debugPrint('Registering: $taiKhoan - $ten');

      // Kiểm tra tài khoản đã tồn tại
      final db = await _dbHelper.database;
      final existingAccount = await db.query(
        'NguoiDung',
        where: 'taiKhoan = ?',
        whereArgs: [taiKhoan.trim()],
        limit: 1,
      );

      if (existingAccount.isNotEmpty) {
        debugPrint('❌ Account already exists');
        _setError('Tài khoản đã tồn tại');
        return false;
      }

      // Kiểm tra số điện thoại đã tồn tại
      final existingPhone = await db.query(
        'NguoiDung',
        where: 'soDienThoai = ?',
        whereArgs: [soDienThoai.trim()],
        limit: 1,
      );

      if (existingPhone.isNotEmpty) {
        debugPrint('❌ Phone number already exists');
        _setError('Số điện thoại đã được sử dụng');
        return false;
      }

      final newUser = {
        'ten': ten.trim(),
        'taiKhoan': taiKhoan.trim(),
        'matKhau': matKhau,
        'soDienThoai': soDienThoai.trim(),
        'diaChi': diaChi?.trim(),
        'phanQuyen': 'khach_hang',
        'ngayTao': DateTime.now().toIso8601String(),
      };

      debugPrint('Inserting user...');
      final userId = await _dbHelper.insertUser(newUser);

      if (userId > 0) {
        // Tự động đăng nhập sau khi đăng ký
        final userData = await _dbHelper.getUserById(userId);
        if (userData != null) {
          _user = User.fromMap(userData);
          await _saveUserToStorage(_user!);

          debugPrint('✅ Registration successful!');
          debugPrint('New user ID: ${_user!.id}');
          debugPrint('New user role: ${_user!.phanQuyen}');
          debugPrint('================================\n');

          notifyListeners();
          return true;
        }
      }

      debugPrint('❌ Failed to create user');
      _setError('Không thể tạo tài khoản');
      return false;
    } catch (e, stackTrace) {
      debugPrint('❌ Registration error: $e');
      debugPrint('Stack trace: $stackTrace');
      _setError('Đăng ký thất bại. Vui lòng thử lại');
      return false;
    } finally {
      _setLoading(false);
    }
  }

  Future<bool> changePassword({
    required String currentPassword,
    required String newPassword,
    required String confirmPassword,
  }) async {
    if (_user == null) {
      _setError('Bạn chưa đăng nhập');
      return false;
    }

    if (currentPassword.isEmpty ||
        newPassword.isEmpty ||
        confirmPassword.isEmpty) {
      _setError('Vui lòng nhập đầy đủ thông tin');
      return false;
    }

    if (newPassword.length < 6) {
      _setError('Mật khẩu mới phải có ít nhất 6 ký tự');
      return false;
    }

    if (newPassword != confirmPassword) {
      _setError('Mật khẩu xác nhận không khớp');
      return false;
    }

    _setLoading(true);
    _clearError();
    _clearSuccess();

    try {
      debugPrint('\n=== CHANGING PASSWORD ===');
      debugPrint('User: ${_user!.taiKhoan} (ID: ${_user!.id})');

      // Kiểm tra mật khẩu hiện tại
      final userData = await _dbHelper.getUserByCredentials(
        _user!.taiKhoan,
        currentPassword,
      );

      if (userData == null) {
        debugPrint('❌ Current password incorrect');
        _setError('Mật khẩu hiện tại không đúng');
        return false;
      }

      // Cập nhật mật khẩu mới
      final db = await _dbHelper.database;
      final result = await db.update(
        'NguoiDung',
        {'matKhau': newPassword},
        where: 'id = ?',
        whereArgs: [_user!.id],
      );

      if (result > 0) {
        debugPrint('✅ Password changed successfully');
        _setSuccess('Đổi mật khẩu thành công');

        // Cập nhật lại thông tin user
        final updatedUserData = await _dbHelper.getUserById(_user!.id);
        if (updatedUserData != null) {
          _user = User.fromMap(updatedUserData);
          await _saveUserToStorage(_user!);
        }

        notifyListeners();
        return true;
      } else {
        debugPrint('❌ Failed to update password in database');
        _setError('Không thể đổi mật khẩu');
        return false;
      }
    } catch (e, stackTrace) {
      debugPrint('❌ Change password error: $e');
      debugPrint('Stack trace: $stackTrace');
      _setError('Đổi mật khẩu thất bại');
      return false;
    } finally {
      _setLoading(false);
      debugPrint('================================\n');
    }
  }

  // ============ LOGOUT METHODS ============

  Future<void> logout() async {
    debugPrint('\n=== LOGOUT START ===');
    debugPrint('User before logout: ${_user?.ten} (${_user?.phanQuyen})');

    // Lưu thông tin user trước khi logout để debug
    final previousUser = _user;

    // 1. Xóa user data từ state
    _user = null;

    // 2. Xóa dữ liệu storage
    await _clearStoredUserData();

    // 3. Xóa messages
    _clearError();
    _clearSuccess();

    // 4. Thông báo thay đổi
    notifyListeners();

    // 5. Phát tín hiệu logout qua stream
    _logoutController.add(true);

    debugPrint('✅ User logged out: ${previousUser?.ten}');
    debugPrint('State cleared: ${_user == null}');
    debugPrint('=== LOGOUT END ===\n');
  }

  // Phương thức logout với context để điều hướng
  Future<void> logoutAndNavigate(BuildContext context) async {
    await logout();

    // Điều hướng về login screen
    if (context.mounted) {
      Navigator.pushNamedAndRemoveUntil(context, '/login', (route) => false);
    }
  }

  // ============ USER MANAGEMENT ============

  Future<void> _saveUserToStorage(User user) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt('userId', user.id);
      await prefs.setString('userName', user.ten);
      await prefs.setString('userRole', user.phanQuyen);
      await prefs.setString('userPhone', user.soDienThoai);
      if (user.diaChi != null) {
        await prefs.setString('userAddress', user.diaChi!);
      }
      await prefs.setString('lastLogin', DateTime.now().toIso8601String());

      debugPrint('✅ User saved to storage: ${user.ten} (${user.phanQuyen})');
    } catch (e) {
      debugPrint('❌ Error saving user to storage: $e');
    }
  }

  Future<void> _clearStoredUserData() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final keysToRemove = [
        'userId',
        'userName',
        'userRole',
        'userPhone',
        'userAddress',
        'lastLogin',
      ];

      for (var key in keysToRemove) {
        await prefs.remove(key);
      }

      debugPrint('✅ User data cleared from storage');
    } catch (e) {
      debugPrint('❌ Error clearing user data: $e');
    }
  }

  Future<bool> checkAuthentication() async {
    if (_user != null) return true;

    final prefs = await SharedPreferences.getInstance();
    final userId = prefs.getInt('userId');
    return userId != null;
  }

  Future<int?> getCurrentUserId() async {
    if (_user != null) return _user!.id;

    final prefs = await SharedPreferences.getInstance();
    return prefs.getInt('userId');
  }

  // ============ PERMISSION METHODS ============

  /// Admin và Shipper có thể xem tất cả đơn hàng
  bool canViewAllOrders() {
    return isAdmin || isShipper;
  }

  /// Khách hàng chỉ xem đơn hàng của mình
  bool canViewOwnOrders() {
    return isCustomer;
  }

  /// Chỉ Admin có thể quản lý sản phẩm
  bool canManageProducts() {
    return isAdmin;
  }

  /// Admin và Shipper có thể quản lý đơn hàng
  bool canManageOrders() {
    return isAdmin || isShipper;
  }

  /// Shipper và Customer có thể theo dõi giao hàng
  bool canTrackDelivery() {
    return isShipper || isCustomer;
  }

  /// Chỉ Admin có thể quản lý tài khoản người dùng
  bool canManageUsers() {
    return isAdmin;
  }

  /// Shipper có thể cập nhật trạng thái giao hàng
  bool canUpdateDeliveryStatus() {
    return isShipper;
  }

  /// Shipper có thể xem thông tin khách hàng (hạn chế)
  bool canViewCustomerInfo() {
    return isAdmin || isShipper;
  }

  /// Admin có thể xem tất cả thông tin
  bool canViewAllInfo() {
    return isAdmin;
  }

  /// Shipper chỉ xem thông tin liên quan đến đơn hàng của họ
  bool canViewAssignedOrders() {
    return isShipper;
  }

  // ============ DEBUG METHODS ============

  Future<void> debugAuthInfo() async {
    try {
      debugPrint('\n=== AUTH DEBUG INFO ===');
      debugPrint('Current user: ${_user?.toString() ?? "null"}');
      debugPrint('Is authenticated: $isAuthenticated');
      debugPrint('Is admin: $isAdmin');
      debugPrint('Is shipper: $isShipper');
      debugPrint('Is customer: $isCustomer');

      // SharedPreferences
      final prefs = await SharedPreferences.getInstance();
      debugPrint('\n--- SharedPreferences ---');
      debugPrint('userId: ${prefs.getInt('userId')}');
      debugPrint('userName: ${prefs.getString('userName')}');
      debugPrint('userRole: ${prefs.getString('userRole')}');

      // Database check
      if (_user != null) {
        final userInDb = await _dbHelper.getUserById(_user!.id);
        debugPrint('\n--- Database Check ---');
        debugPrint('User found in DB: ${userInDb != null}');
      }

      debugPrint('================================\n');
    } catch (e) {
      debugPrint('Debug error: $e');
    }
  }

  // ============ HELPER METHODS ============

  void _setLoading(bool loading) {
    _isLoading = loading;
    notifyListeners();
  }

  void _setError(String message) {
    _errorMessage = message;
    _successMessage = null;
    notifyListeners();

    // Auto clear error after 5 seconds
    Future.delayed(const Duration(seconds: 5), () {
      if (_errorMessage == message) {
        _clearError();
      }
    });
  }

  void _setSuccess(String message) {
    _successMessage = message;
    _errorMessage = null;
    notifyListeners();

    // Auto clear success after 5 seconds
    Future.delayed(const Duration(seconds: 5), () {
      if (_successMessage == message) {
        _clearSuccess();
      }
    });
  }

  void _clearError() {
    if (_errorMessage != null) {
      _errorMessage = null;
      notifyListeners();
    }
  }

  void _clearSuccess() {
    if (_successMessage != null) {
      _successMessage = null;
      notifyListeners();
    }
  }

  void clearMessages() {
    _clearError();
    _clearSuccess();
  }

  // ============ ROLE-SPECIFIC HELPER METHODS ============

  /// Lấy danh sách đơn hàng dựa trên quyền
  Future<List<Map<String, dynamic>>> getOrdersBasedOnRole() async {
    if (!isAuthenticated) return [];

    if (isAdmin) {
      // Admin xem tất cả đơn hàng
      return await _dbHelper.getAllOrders();
    } else if (isShipper) {
      // Shipper xem đơn hàng được giao
      final assignedOrders = await _dbHelper.getOrdersByShipper(_user!.id);
      // Và đơn hàng chưa có shipper
      final unassignedOrders = await _dbHelper.getUnassignedOrders();

      // Gộp cả hai danh sách và đánh dấu
      return [
        ...assignedOrders.map((order) => {...order, 'is_assigned': true}),
        ...unassignedOrders.map((order) => {...order, 'is_assigned': false}),
      ];
    } else if (isCustomer) {
      // Customer xem đơn hàng của mình
      return await _dbHelper.getUserOrders(_user!.id);
    }

    return [];
  }

  /// Kiểm tra xem user có thể xem chi tiết đơn hàng này không
  bool canViewOrderDetails(int orderId, {Map<String, dynamic>? orderData}) {
    if (!isAuthenticated) return false;

    if (isAdmin) {
      return true; // Admin xem tất cả
    } else if (isShipper) {
      // Shipper chỉ xem đơn hàng được giao cho mình hoặc chưa có shipper
      if (orderData != null) {
        final shipperId = orderData['shipperId'];
        final nguoiDungId = orderData['nguoiDungId'];
        // Shipper có thể xem đơn hàng của mình hoặc đơn hàng chưa có shipper
        return shipperId == _user!.id || shipperId == null;
      }
      return false;
    } else if (isCustomer) {
      // Customer chỉ xem đơn hàng của mình
      if (orderData != null && orderData['nguoiDungId'] == _user!.id) {
        return true;
      }
    }

    return false;
  }

  /// Kiểm tra xem user có thể xem thông tin khách hàng này không
  bool canViewCustomerDetails(int customerId) {
    if (!isAuthenticated) return false;

    if (isAdmin) {
      return true; // Admin xem tất cả
    } else if (isShipper) {
      // Shipper chỉ xem thông tin khách hàng của đơn hàng họ giao
      // Cần kiểm tra thêm logic nếu cần
      return true;
    }

    return false;
  }

  /// Kiểm tra xem user có thể chỉnh sửa đơn hàng này không
  bool canEditOrder(int orderId, {Map<String, dynamic>? orderData}) {
    if (!isAuthenticated) return false;

    if (isAdmin) {
      return true; // Admin sửa tất cả
    } else if (isShipper) {
      // Shipper chỉ có thể cập nhật trạng thái đơn hàng của mình
      if (orderData != null && orderData['shipperId'] == _user!.id) {
        final status = orderData['trangThai'];
        // Shipper chỉ có thể cập nhật khi đơn hàng đang giao
        return status == 'dang_giao';
      }
    }

    return false;
  }

  /// Lấy tất cả shipper (dành cho Admin khi phân công đơn hàng)
  Future<List<Map<String, dynamic>>> getAllShippers() async {
    if (!isAdmin) return [];

    return await _dbHelper.getUsersByRole('shipper');
  }

  /// Phân công shipper cho đơn hàng (chỉ Admin)
  Future<bool> assignOrderToShipper(int orderId, int shipperId) async {
    if (!isAdmin) return false;

    try {
      final result = await _dbHelper.assignShipper(orderId, shipperId);
      return result > 0;
    } catch (e) {
      debugPrint('Error assigning shipper: $e');
      return false;
    }
  }

  /// Cập nhật trạng thái đơn hàng
  Future<bool> updateOrderStatus(int orderId, String status) async {
    if (!canManageOrders()) return false;

    try {
      final result = await _dbHelper.updateOrderStatus(orderId, status);
      return result > 0;
    } catch (e) {
      debugPrint('Error updating order status: $e');
      return false;
    }
  }
}
