// lib/database/database_firebase.dart
import 'package:firebase_database/firebase_database.dart';
import 'package:firebase_database/firebase_database.dart' as fb;
import '../database/database_helper.dart';

class DatabaseFirebase {
  // Singleton instance
  static final DatabaseFirebase _instance = DatabaseFirebase._internal();
  factory DatabaseFirebase() => _instance;
  DatabaseFirebase._internal();

  final FirebaseDatabase _database = FirebaseDatabase.instance;
  DatabaseHelper _dbHelper = DatabaseHelper();

  // Database references
  DatabaseReference get _ordersRef => _database.ref('orders');
  DatabaseReference get _usersRef => _database.ref('users');
  DatabaseReference get _productsRef => _database.ref('products');
  DatabaseReference get _orderItemsRef => _database.ref('order_items');
  DatabaseReference get _syncStatusRef => _database.ref('sync_status');
  DatabaseReference get _syncLogRef => _database.ref('sync_logs');

  /// ============ ĐỒNG BỘ TỪ SQLite LÊN FIREBASE ============

  /// Đồng bộ đơn hàng lên Firebase và trả về Firebase Order ID
  Future<String> syncOrderToFirebase(int sqliteOrderId) async {
    try {
      print('🚀 Bắt đầu đồng bộ order SQLite ID: $sqliteOrderId');

      // 1. Lấy dữ liệu từ SQLite
      final orderData = await _dbHelper.getOrderById(sqliteOrderId);
      if (orderData == null) {
        throw Exception('Không tìm thấy order trong SQLite: $sqliteOrderId');
      }
      print('✅ Lấy được order từ SQLite: ${orderData['maDon']}');

      // 2. Lấy thông tin user từ SQLite
      final userId = orderData['nguoiDungId'] as int;
      final userData = await _dbHelper.getUserById(userId);

      // 3. Lấy chi tiết sản phẩm
      final orderItems = await _dbHelper.getOrderItems(sqliteOrderId);
      print('✅ Số sản phẩm: ${orderItems.length}');

      // 4. Chuẩn bị dữ liệu cho Firebase
      final firebaseOrderId = orderData['maDon'] as String;

      final firebaseOrderData = {
        // Thông tin cơ bản
        'maDon': firebaseOrderId,
        'sqlite_id': sqliteOrderId,
        'firebase_id': firebaseOrderId,

        // Thông tin người dùng từ SQLite
        'nguoiDungId': userId,
        'user_email': userData?['taiKhoan'] ?? orderData['soDienThoaiNhan'],
        'user_name': userData?['ten'] ?? orderData['tenNguoiNhan'],
        'user_phone': userData?['soDienThoai'] ?? orderData['soDienThoaiNhan'],

        // Thông tin giao hàng
        'tenNguoiNhan': orderData['tenNguoiNhan'],
        'soDienThoaiNhan': orderData['soDienThoaiNhan'],
        'diaChiGiao': orderData['diaChiGiao'],
        'diaChiLat': orderData['diaChiLat'] ?? 0.0,
        'diaChiLng': orderData['diaChiLng'] ?? 0.0,

        // Thông tin thanh toán
        'tongTienMon': orderData['tongTienMon'],
        'tienShip': orderData['tienShip'] ?? 15000,
        'thanhTien': orderData['thanhTien'],
        'phuongThucTT': orderData['phuongThucTT'] ?? 'tien_mat',

        // Trạng thái
        'trangThai': orderData['trangThai'] ?? 'cho_xac_nhan',
        'trangThaiText': _getStatusText(
          orderData['trangThai'] ?? 'cho_xac_nhan',
        ),

        // Thông tin khác
        'shipperId': orderData['shipperId'],
        'ghiChu': orderData['ghiChu'] ?? '',
        'ngayDat': orderData['ngayDat'],
        'ngayTaoFirebase': DateTime.now().toIso8601String(),

        // Metadata
        'is_synced': true,
        'synced_at': DateTime.now().millisecondsSinceEpoch,
        'synced_at_text': DateTime.now().toIso8601String(),
        'source': 'sqlite_sync',
        'last_updated': DateTime.now().millisecondsSinceEpoch,
      };

      print('📦 Chuẩn bị xong dữ liệu Firebase');

      // 5. Lưu đơn hàng lên Firebase
      await _ordersRef.child(firebaseOrderId).set(firebaseOrderData);
      print('✅ Đã lưu order lên Firebase: $firebaseOrderId');

      // 6. Lưu chi tiết sản phẩm
      if (orderItems.isNotEmpty) {
        for (var item in orderItems) {
          final itemKey = '${firebaseOrderId}_${item['monId']}';
          final itemData = {
            'order_id': firebaseOrderId,
            'product_id': item['monId'],
            'product_name': item['tenMon'] ?? 'Sản phẩm',
            'quantity': item['soLuong'],
            'price': item['donGia'],
            'total': item['thanhTien'],
            'image_url': item['anhMon'] ?? '',
            'created_at': DateTime.now().toIso8601String(),
          };

          await _orderItemsRef.child(itemKey).set(itemData);
        }
        print('✅ Đã lưu ${orderItems.length} sản phẩm');
      }

      // 7. Lưu sync status
      await _saveSyncStatus(sqliteOrderId, firebaseOrderId, 'order');

      // 8. Cập nhật user orders trên Firebase
      await _updateUserOrders(userId.toString(), firebaseOrderId);

      print('🎉 ĐỒNG BỘ THÀNH CÔNG: $firebaseOrderId');
      await _logSync(
        'order_sync_success',
        'Order $firebaseOrderId synced successfully',
      );

      return firebaseOrderId;
    } catch (e, stackTrace) {
      print('❌ LỖI KHI ĐỒNG BỘ:');
      print('Error: $e');
      print('Stack trace: $stackTrace');
      await _logSync(
        'order_sync_error',
        'Error syncing order $sqliteOrderId: $e',
      );
      throw Exception('Lỗi đồng bộ Firebase: $e');
    }
  }

  /// ============ ĐỒNG BỘ TỪ FIREBASE VỀ SQLite ============

  /// Đồng bộ sản phẩm từ Firebase về SQLite
  Future<void> syncProductsFromFirebaseToSQLite() async {
    try {
      print('🔄 Đang lấy sản phẩm từ Firebase về SQLite...');
      await _logSync(
        'product_sync_start',
        'Starting product sync from Firebase',
      );

      final snapshot = await _productsRef.get();

      if (!snapshot.exists) {
        print('📭 Không có sản phẩm trên Firebase');
        await _logSync('product_sync_empty', 'No products found on Firebase');
        return;
      }

      final data = Map<dynamic, dynamic>.from(snapshot.value as Map);
      int syncedCount = 0;
      int updatedCount = 0;

      for (var entry in data.entries) {
        try {
          final productData = Map<String, dynamic>.from(entry.value as Map);
          final firebaseId = entry.key.toString();
          final sqliteId = productData['id'] ?? int.tryParse(firebaseId) ?? 0;

          if (sqliteId == 0) {
            print('⚠️ Bỏ qua sản phẩm không có ID: $firebaseId');
            continue;
          }

          // Kiểm tra sản phẩm đã tồn tại trong SQLite chưa
          final existingProduct = await _dbHelper.getProductById(sqliteId);

          final productForSQLite = {
            'id': sqliteId,
            'loai': productData['loai'] ?? 'unknown',
            'tenMon': productData['tenMon'] ?? 'Unknown Product',
            'gia': (productData['gia'] ?? 0).toDouble(),
            'anhMon': productData['anhMon'] ?? '',
            'moTa': productData['moTa'] ?? '',
            'conHang': (productData['conHang'] ?? true) ? 1 : 0,
            'ngayTao':
                productData['ngayTao'] ?? DateTime.now().toIso8601String(),
            'last_synced': DateTime.now().millisecondsSinceEpoch,
          };

          if (existingProduct == null) {
            // Thêm mới vào SQLite
            await _dbHelper.insert('MenuMon', productForSQLite);
            syncedCount++;
            print('➕ Thêm mới sản phẩm: ${productData['tenMon']}');
          } else {
            // Cập nhật sản phẩm hiện có
            final existingLastUpdated = existingProduct['last_synced'] ?? 0;
            final firebaseLastUpdated = productData['last_updated'] ?? 0;

            // Chỉ cập nhật nếu dữ liệu Firebase mới hơn
            if (firebaseLastUpdated > existingLastUpdated) {
              await _dbHelper.updateProduct(sqliteId, productForSQLite);
              updatedCount++;
              print('🔄 Cập nhật sản phẩm: ${productData['tenMon']}');
            }
          }

          // Lưu sync status
          await _saveSyncStatus(sqliteId, firebaseId, 'product');
        } catch (e) {
          print('⚠️ Lỗi đồng bộ sản phẩm ${entry.key}: $e');
          await _logSync(
            'product_item_error',
            'Error syncing product ${entry.key}: $e',
          );
        }
      }

      final message =
          '✅ Đã đồng bộ $syncedCount sản phẩm mới, cập nhật $updatedCount sản phẩm từ Firebase về SQLite';
      print(message);
      await _logSync('product_sync_success', message);
    } catch (e, stackTrace) {
      final errorMessage = '❌ Lỗi đồng bộ sản phẩm từ Firebase: $e';
      print(errorMessage);
      print('Stack trace: $stackTrace');
      await _logSync('product_sync_error', errorMessage);
    }
  }

  /// Đồng bộ đơn hàng từ Firebase về SQLite
  Future<void> syncOrdersFromFirebaseToSQLite() async {
    try {
      print('🔄 Đang lấy đơn hàng từ Firebase về SQLite...');
      await _logSync('order_sync_start', 'Starting order sync from Firebase');

      final snapshot = await _ordersRef.get();

      if (!snapshot.exists) {
        print('📭 Không có đơn hàng trên Firebase');
        await _logSync('order_sync_empty', 'No orders found on Firebase');
        return;
      }

      final data = Map<dynamic, dynamic>.from(snapshot.value as Map);
      int syncedCount = 0;
      int updatedCount = 0;

      for (var entry in data.entries) {
        try {
          final orderData = Map<String, dynamic>.from(entry.value as Map);
          final firebaseId = entry.key.toString();
          final sqliteId = orderData['sqlite_id'] ?? 0;

          if (sqliteId == 0) {
            // Nếu không có sqlite_id, tạo order mới trong SQLite
            await _createOrderInSQLite(orderData, firebaseId);
            syncedCount++;
          } else {
            // Kiểm tra order đã tồn tại trong SQLite
            final existingOrder = await _dbHelper.getOrderById(sqliteId);

            if (existingOrder == null) {
              // Order chưa tồn tại trong SQLite, tạo mới
              await _createOrderInSQLite(orderData, firebaseId);
              syncedCount++;
            } else {
              // Cập nhật order hiện có
              await _updateOrderInSQLite(sqliteId, orderData);
              updatedCount++;
            }
          }

          // Lưu sync status
          await _saveSyncStatus(sqliteId, firebaseId, 'order');
        } catch (e) {
          print('⚠️ Lỗi đồng bộ order ${entry.key}: $e');
          await _logSync(
            'order_item_error',
            'Error syncing order ${entry.key}: $e',
          );
        }
      }

      final message =
          '✅ Đã đồng bộ $syncedCount đơn hàng mới, cập nhật $updatedCount đơn hàng từ Firebase về SQLite';
      print(message);
      await _logSync('order_sync_success', message);
    } catch (e, stackTrace) {
      final errorMessage = '❌ Lỗi đồng bộ orders từ Firebase: $e';
      print(errorMessage);
      print('Stack trace: $stackTrace');
      await _logSync('order_sync_error', errorMessage);
    }
  }

  /// Tạo order mới trong SQLite từ Firebase data
  Future<void> _createOrderInSQLite(
    Map<String, dynamic> firebaseOrder,
    String firebaseId,
  ) async {
    final orderId = await _dbHelper.insert('DonHang', {
      'maDon': firebaseOrder['maDon'] ?? firebaseId,
      'nguoiDungId': firebaseOrder['nguoiDungId'] ?? 0,
      'tenNguoiNhan': firebaseOrder['tenNguoiNhan'] ?? '',
      'soDienThoaiNhan': firebaseOrder['soDienThoaiNhan'] ?? '',
      'diaChiGiao': firebaseOrder['diaChiGiao'] ?? '',
      'diaChiLat': firebaseOrder['diaChiLat'] ?? 0.0,
      'diaChiLng': firebaseOrder['diaChiLng'] ?? 0.0,
      'tongTienMon': firebaseOrder['tongTienMon'] ?? 0.0,
      'tienShip': firebaseOrder['tienShip'] ?? 15000.0,
      'thanhTien': firebaseOrder['thanhTien'] ?? 0.0,
      'phuongThucTT': firebaseOrder['phuongThucTT'] ?? 'tien_mat',
      'trangThai': firebaseOrder['trangThai'] ?? 'cho_xac_nhan',
      'shipperId': firebaseOrder['shipperId'],
      'ghiChu': firebaseOrder['ghiChu'] ?? '',
      'ngayDat': firebaseOrder['ngayDat'] ?? DateTime.now().toIso8601String(),
      'firebase_id': firebaseId,
      'last_synced': DateTime.now().millisecondsSinceEpoch,
    });

    print(
      '➕ Thêm mới order từ Firebase: ${firebaseOrder['maDon']} (SQLite ID: $orderId)',
    );
  }

  /// Cập nhật order trong SQLite từ Firebase data
  Future<void> _updateOrderInSQLite(
    int sqliteId,
    Map<String, dynamic> firebaseOrder,
  ) async {
    await _dbHelper.update(
      'DonHang',
      {
        'trangThai': firebaseOrder['trangThai'] ?? 'cho_xac_nhan',
        'shipperId': firebaseOrder['shipperId'],
        'ghiChu': firebaseOrder['ghiChu'] ?? '',
        'diaChiLat': firebaseOrder['diaChiLat'] ?? 0.0,
        'diaChiLng': firebaseOrder['diaChiLng'] ?? 0.0,
        'last_synced': DateTime.now().millisecondsSinceEpoch,
      },
      where: 'id = ?',
      whereArgs: [sqliteId],
    );

    print('🔄 Cập nhật order SQLite ID $sqliteId từ Firebase');
  }

  /// ============ REAL-TIME STREAMS ============

  /// Stream lắng nghe thay đổi products từ Firebase (REAL-TIME)
  Stream<fb.DatabaseEvent> getProductsStream() {
    return _productsRef.onValue;
  }

  /// Stream lắng nghe thay đổi orders từ Firebase (REAL-TIME)
  Stream<fb.DatabaseEvent> getOrdersStream() {
    return _ordersRef.onValue;
  }

  /// Stream lắng nghe thay đổi orders của user cụ thể (REAL-TIME)
  Stream<fb.DatabaseEvent> getUserOrdersStream(int userId) {
    return _ordersRef.orderByChild('nguoiDungId').equalTo(userId).onValue;
  }

  /// Stream lắng nghe thay đổi order theo trạng thái (REAL-TIME)
  Stream<fb.DatabaseEvent> getOrdersByStatusStream(String status) {
    return _ordersRef.orderByChild('trangThai').equalTo(status).onValue;
  }

  /// ============ ĐỒNG BỘ TỰ ĐỘNG ============

  /// Đồng bộ tất cả dữ liệu chưa sync (hai chiều)
  Future<void> syncAllData() async {
    try {
      print('🔄 Bắt đầu đồng bộ tất cả dữ liệu...');
      await _logSync('full_sync_start', 'Starting full data sync');

      // 1. Đồng bộ từ Firebase về SQLite (ĐỌC)
      await syncProductsFromFirebaseToSQLite();
      await syncOrdersFromFirebaseToSQLite();

      // 2. Đồng bộ từ SQLite lên Firebase (GHI)
      await syncUnsyncedOrdersToFirebase();

      print('🎉 ĐỒNG BỘ HOÀN TẤT');
      await _logSync(
        'full_sync_success',
        'Full data sync completed successfully',
      );
    } catch (e, stackTrace) {
      print('❌ LỖI ĐỒNG BỘ TOÀN BỘ:');
      print('Error: $e');
      print('Stack trace: $stackTrace');
      await _logSync('full_sync_error', 'Full data sync failed: $e');
    }
  }

  /// Đồng bộ tất cả orders chưa sync từ SQLite lên Firebase
  Future<void> syncUnsyncedOrdersToFirebase() async {
    try {
      print('🔄 Đồng bộ orders chưa sync từ SQLite lên Firebase...');

      // Lấy tất cả orders từ SQLite
      final allOrders = await _dbHelper.getAllOrders();
      print('📊 Tổng số orders trong SQLite: ${allOrders.length}');

      int syncedCount = 0;
      int failedCount = 0;

      for (var order in allOrders) {
        try {
          final sqliteOrderId = order['id'] as int;
          final firebaseId = order['firebase_id'];

          // Kiểm tra đã sync lên Firebase chưa
          if (firebaseId == null || firebaseId.toString().isEmpty) {
            print(
              '🔄 Order $sqliteOrderId chưa có firebase_id, đồng bộ lên...',
            );
            await syncOrderToFirebase(sqliteOrderId);
            syncedCount++;
          } else {
            print('⏭️ Order $sqliteOrderId đã có firebase_id, bỏ qua');
          }

          await Future.delayed(const Duration(milliseconds: 50));
        } catch (e) {
          print('❌ Lỗi đồng bộ order ${order['id']}: $e');
          failedCount++;
        }
      }

      final message =
          '🎉 KẾT QUẢ ĐỒNG BỘ SQLite → Firebase: Thành công: $syncedCount, Thất bại: $failedCount';
      print(message);
      await _logSync('sync_unsynced_result', message);
    } catch (e, stackTrace) {
      print('❌ LỖI ĐỒNG BỘ HÀNG LOẠT SQLite → Firebase:');
      print('Error: $e');
      print('Stack trace: $stackTrace');
    }
  }

  /// ============ UTILITY METHODS ============

  /// Lưu trạng thái sync
  Future<void> _saveSyncStatus(
    int sqliteId,
    String firebaseId,
    String type,
  ) async {
    try {
      await _syncStatusRef.child(type).child(sqliteId.toString()).set({
        'sqlite_id': sqliteId,
        'firebase_id': firebaseId,
        'type': type,
        'synced_at': DateTime.now().millisecondsSinceEpoch,
        'synced_at_text': DateTime.now().toIso8601String(),
      });
    } catch (e) {
      print('⚠️ Lỗi lưu sync status: $e');
    }
  }

  /// Ghi log sync
  Future<void> _logSync(String type, String message) async {
    try {
      final logId = DateTime.now().millisecondsSinceEpoch;
      await _syncLogRef.child(logId.toString()).set({
        'type': type,
        'message': message,
        'timestamp': DateTime.now().millisecondsSinceEpoch,
        'timestamp_text': DateTime.now().toIso8601String(),
      });
    } catch (e) {
      print('⚠️ Lỗi ghi log: $e');
    }
  }

  /// Cập nhật orders của user trên Firebase
  Future<void> _updateUserOrders(String userId, String orderId) async {
    try {
      await _usersRef
          .child('sqlite_$userId')
          .child('orders')
          .child(orderId)
          .set({
            'order_id': orderId,
            'added_at': DateTime.now().millisecondsSinceEpoch,
            'added_at_text': DateTime.now().toIso8601String(),
            'user_id': userId,
          });
    } catch (e) {
      print('⚠️ Lỗi cập nhật user orders: $e');
    }
  }

  /// Chuyển mã trạng thái thành text
  String _getStatusText(String status) {
    switch (status) {
      case 'cho_xac_nhan':
        return 'Chờ xác nhận';
      case 'dang_chuan_bi':
        return 'Đang chuẩn bị';
      case 'dang_giao':
        return 'Đang giao';
      case 'da_giao':
        return 'Đã giao';
      case 'da_huy':
        return 'Đã hủy';
      default:
        return status;
    }
  }

  /// Alias cho syncOrderToFirebase để tương thích với code cũ
  Future<String> createOrder(int sqliteOrderId) async {
    return await syncOrderToFirebase(sqliteOrderId);
  }

  /// Kiểm tra kết nối Firebase
  Future<bool> checkConnection() async {
    try {
      print('🔄 Kiểm tra kết nối Firebase...');

      final testRef = _database.ref('connection_test');
      final testData = {
        'timestamp': DateTime.now().millisecondsSinceEpoch,
        'device': 'chomchom_app',
        'test_time': DateTime.now().toIso8601String(),
        'test': 'connection_test',
      };

      await testRef.set(testData);
      final snapshot = await testRef.get();

      if (snapshot.exists) {
        print('✅ Firebase connection: OK');
        await testRef.remove();
        return true;
      }
      return false;
    } catch (e, stackTrace) {
      print('❌ Firebase connection FAILED:');
      print('Error: $e');
      print('Stack trace: $stackTrace');
      return false;
    }
  }

  /// Test function
  Future<void> testWriteToFirebase() async {
    try {
      print('🧪 Bắt đầu test Firebase write...');

      final testRef = _database.ref('test_data');
      final testData = {
        'message': 'Hello from ChomChom App!',
        'timestamp': DateTime.now().millisecondsSinceEpoch,
        'timestamp_text': DateTime.now().toIso8601String(),
        'app_name': 'ChomChom App',
        'test_type': 'database_test',
      };

      await testRef.set(testData);
      print('✅ Đã ghi test data lên Firebase');

      final snapshot = await testRef.get();
      if (snapshot.exists) {
        print('📖 Test data trên Firebase:');
        print(snapshot.value);
      }
    } catch (e, stackTrace) {
      print('❌ Test write FAILED:');
      print('Error: $e');
      print('Stack trace: $stackTrace');
    }
  }

  /// ============ GET METHODS ============

  /// Lấy order từ Firebase bằng ID
  Future<Map<String, dynamic>?> getOrderFromFirebase(String orderId) async {
    try {
      final snapshot = await _ordersRef.child(orderId).get();

      if (!snapshot.exists) {
        return null;
      }

      return Map<String, dynamic>.from(snapshot.value as Map);
    } catch (e) {
      print('❌ Lỗi lấy order từ Firebase: $e');
      return null;
    }
  }

  /// Lấy tất cả orders từ Firebase
  Future<List<Map<String, dynamic>>> getAllOrdersFromFirebase({
    String? status,
  }) async {
    try {
      print('🔄 Lấy tất cả orders từ Firebase...');

      final snapshot = status != null
          ? await _ordersRef.orderByChild('trangThai').equalTo(status).get()
          : await _ordersRef.get();

      if (!snapshot.exists) {
        print('📭 Không có orders nào trên Firebase');
        return [];
      }

      final List<Map<String, dynamic>> orders = [];
      final data = Map<dynamic, dynamic>.from(snapshot.value as Map);

      data.forEach((key, value) {
        try {
          final orderData = Map<String, dynamic>.from(value as Map);
          orders.add(orderData);
        } catch (e) {
          print('⚠️ Lỗi parse order $key: $e');
        }
      });

      print('✅ Lấy được ${orders.length} orders từ Firebase');
      return orders;
    } catch (e, stackTrace) {
      print('❌ Lỗi lấy orders từ Firebase:');
      print('Error: $e');
      print('Stack trace: $stackTrace');
      return [];
    }
  }

  /// Lấy orders từ Firebase theo user ID
  Future<List<Map<String, dynamic>>> getUserOrdersFromFirebase(
    int sqliteUserId,
  ) async {
    try {
      print('🔄 Lấy orders từ Firebase cho user SQLite ID: $sqliteUserId');

      final query = _ordersRef
          .orderByChild('nguoiDungId')
          .equalTo(sqliteUserId);
      final snapshot = await query.get();

      if (!snapshot.exists) {
        print('📭 Không có orders nào trên Firebase cho user $sqliteUserId');
        return [];
      }

      final List<Map<String, dynamic>> orders = [];
      final data = Map<dynamic, dynamic>.from(snapshot.value as Map);

      data.forEach((key, value) {
        try {
          final orderData = Map<String, dynamic>.from(value as Map);
          orders.add(orderData);
        } catch (e) {
          print('⚠️ Lỗi parse order $key: $e');
        }
      });

      print(
        '✅ Lấy được ${orders.length} orders từ Firebase cho user $sqliteUserId',
      );
      return orders;
    } catch (e, stackTrace) {
      print('❌ Lỗi lấy orders từ Firebase:');
      print('Error: $e');
      print('Stack trace: $stackTrace');
      return [];
    }
  }

  /// Cập nhật trạng thái order trên Firebase
  Future<void> updateOrderStatus(String orderId, String newStatus) async {
    try {
      print('🔄 Cập nhật trạng thái order $orderId -> $newStatus');

      await _ordersRef.child(orderId).update({
        'trangThai': newStatus,
        'trangThaiText': _getStatusText(newStatus),
        'updated_at': DateTime.now().millisecondsSinceEpoch,
        'updated_at_text': DateTime.now().toIso8601String(),
        'last_updated': DateTime.now().millisecondsSinceEpoch,
      });

      print('✅ Đã cập nhật trạng thái');
    } catch (e, stackTrace) {
      print('❌ Lỗi cập nhật trạng thái:');
      print('Error: $e');
      print('Stack trace: $stackTrace');
      rethrow;
    }
  }

  /// Gán shipper cho đơn hàng
  Future<void> assignShipperToOrder(String orderId, int shipperId) async {
    try {
      print('🔄 Gán shipper $shipperId cho order $orderId');

      await _ordersRef.child(orderId).update({
        'shipperId': shipperId,
        'trangThai': 'dang_giao',
        'trangThaiText': 'Đang giao',
        'assigned_at': DateTime.now().millisecondsSinceEpoch,
        'assigned_at_text': DateTime.now().toIso8601String(),
        'last_updated': DateTime.now().millisecondsSinceEpoch,
      });

      print('✅ Đã gán shipper');
    } catch (e, stackTrace) {
      print('❌ Lỗi gán shipper:');
      print('Error: $e');
      print('Stack trace: $stackTrace');
      rethrow;
    }
  }

  /// Đồng bộ sản phẩm từ SQLite lên Firebase
  Future<void> syncProductsToFirebase() async {
    try {
      print('🔄 Đồng bộ sản phẩm lên Firebase...');

      final products = await _dbHelper.getAllProducts();
      print('📊 Tổng số sản phẩm trong SQLite: ${products.length}');

      int syncedCount = 0;

      for (var product in products) {
        try {
          final productId = product['id'];
          final productData = {
            'id': productId,
            'loai': product['loai'],
            'tenMon': product['tenMon'],
            'gia': product['gia'],
            'anhMon': product['anhMon'] ?? '',
            'moTa': product['moTa'] ?? '',
            'conHang': product['conHang'] == 1,
            'ngayTao': product['ngayTao'] ?? DateTime.now().toIso8601String(),
            'last_updated': DateTime.now().millisecondsSinceEpoch,
            'synced_at': DateTime.now().millisecondsSinceEpoch,
            'synced_at_text': DateTime.now().toIso8601String(),
          };

          await _productsRef.child(productId.toString()).set(productData);
          syncedCount++;

          await _saveSyncStatus(productId, productId.toString(), 'product');
        } catch (e) {
          print('❌ Lỗi đồng bộ sản phẩm ${product['id']}: $e');
        }
      }

      print('✅ Đã đồng bộ $syncedCount sản phẩm lên Firebase');
    } catch (e, stackTrace) {
      print('❌ Lỗi đồng bộ sản phẩm:');
      print('Error: $e');
      print('Stack trace: $stackTrace');
    }
  }

  /// Lấy sync status của một item
  Future<Map<String, dynamic>?> getSyncStatus(int sqliteId, String type) async {
    try {
      final snapshot = await _syncStatusRef
          .child(type)
          .child(sqliteId.toString())
          .get();
      if (!snapshot.exists) return null;
      return Map<String, dynamic>.from(snapshot.value as Map);
    } catch (e) {
      print('❌ Lỗi lấy sync status: $e');
      return null;
    }
  }

  /// Xóa dữ liệu test trên Firebase
  Future<void> clearTestData() async {
    try {
      print('🧹 Đang xóa dữ liệu test...');
      await _database.ref('test_data').remove();
      await _database.ref('connection_test').remove();
      print('✅ Đã xóa dữ liệu test');
    } catch (e) {
      print('❌ Lỗi xóa dữ liệu test: $e');
    }
  }
}
