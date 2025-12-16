import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart';

class DatabaseHelper {
  static final DatabaseHelper _instance = DatabaseHelper._internal();
  factory DatabaseHelper() => _instance;
  DatabaseHelper._internal();

  static Database? _database;

  Future<Database> get database async {
    if (_database != null) return _database!;
    _database = await _initDatabase();
    return _database!;
  }

  Future<Database> _initDatabase() async {
    String path = join(await getDatabasesPath(), 'chomchom.db');

    return await openDatabase(path, version: 1, onCreate: _onCreate);
  }

  Future<void> _onCreate(Database db, int version) async {
    // 1. Bảng Người dùng
    await db.execute('''
      CREATE TABLE NguoiDung (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        phanQuyen TEXT CHECK(phanQuyen IN ('admin', 'shipper', 'khach_hang')) DEFAULT 'khach_hang',
        ten TEXT NOT NULL,
        taiKhoan TEXT UNIQUE NOT NULL,
        matKhau TEXT NOT NULL,
        soDienThoai TEXT NOT NULL,
        diaChi TEXT,
        ngayTao TEXT DEFAULT CURRENT_TIMESTAMP
      )
    ''');

    // 2. Bảng Sản phẩm
    await db.execute('''
      CREATE TABLE MenuMon (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        loai TEXT NOT NULL,
        tenMon TEXT NOT NULL,
        gia REAL NOT NULL,
        anhMon TEXT,
        moTa TEXT,
        conHang INTEGER DEFAULT 1,
        ngayTao TEXT DEFAULT CURRENT_TIMESTAMP
      )
    ''');

    // 3. Bảng Giỏ hàng
    await db.execute('''
      CREATE TABLE GioHang (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        nguoiDungId INTEGER NOT NULL,
        monId INTEGER NOT NULL,
        soLuong INTEGER DEFAULT 1 CHECK(soLuong > 0),
        ghiChu TEXT,
        ngayThem TEXT DEFAULT CURRENT_TIMESTAMP,
        UNIQUE(nguoiDungId, monId),
        FOREIGN KEY (nguoiDungId) REFERENCES NguoiDung(id) ON DELETE CASCADE,
        FOREIGN KEY (monId) REFERENCES MenuMon(id) ON DELETE CASCADE
      )
    ''');

    // 4. Bảng Đơn hàng
    await db.execute('''
      CREATE TABLE DonHang (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        maDon TEXT UNIQUE NOT NULL,
        nguoiDungId INTEGER NOT NULL,
        tenNguoiNhan TEXT NOT NULL,
        soDienThoaiNhan TEXT NOT NULL,
        diaChiGiao TEXT NOT NULL,
        diaChiLat REAL,
        diaChiLng REAL,
        tongTienMon REAL NOT NULL,
        tienShip REAL DEFAULT 15000,
        thanhTien REAL NOT NULL,
        phuongThucTT TEXT DEFAULT 'tien_mat',
        trangThai TEXT CHECK(trangThai IN ('cho_xac_nhan', 'dang_chuan_bi', 'dang_giao', 'da_giao', 'da_huy')) DEFAULT 'cho_xac_nhan',
        shipperId INTEGER,
        ghiChu TEXT,
        ngayDat TEXT DEFAULT CURRENT_TIMESTAMP,
        FOREIGN KEY (nguoiDungId) REFERENCES NguoiDung(id),
        FOREIGN KEY (shipperId) REFERENCES NguoiDung(id)
      )
    ''');

    // 5. Bảng Chi tiết đơn hàng
    await db.execute('''
      CREATE TABLE ChiTietDonHang (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        donHangId INTEGER NOT NULL,
        monId INTEGER NOT NULL,
        soLuong INTEGER NOT NULL,
        donGia REAL NOT NULL,
        thanhTien REAL NOT NULL,
        FOREIGN KEY (donHangId) REFERENCES DonHang(id) ON DELETE CASCADE,
        FOREIGN KEY (monId) REFERENCES MenuMon(id)
      )
    ''');

    // 6. Bảng Tracking Shipper
    await db.execute('''
      CREATE TABLE ShipperTracking (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        donHangId INTEGER NOT NULL,
        shipperId INTEGER NOT NULL,
        latitude REAL NOT NULL,
        longitude REAL NOT NULL,
        timestamp TEXT DEFAULT CURRENT_TIMESTAMP,
        FOREIGN KEY (donHangId) REFERENCES DonHang(id),
        FOREIGN KEY (shipperId) REFERENCES NguoiDung(id)
      )
    ''');

    // Insert dữ liệu mẫu
    await _insertSampleData(db);
  }

  Future<void> _insertSampleData(Database db) async {
    // 1. Người dùng mẫu
    await db.insert('NguoiDung', {
      'phanQuyen': 'admin',
      'ten': 'Admin ChomChom',
      'taiKhoan': 'admin',
      'matKhau': '123456',
      'soDienThoai': '0909123456',
      'diaChi': '123 Nguyễn Văn Linh, Q7',
    });

    await db.insert('NguoiDung', {
      'phanQuyen': 'shipper',
      'ten': 'Nguyễn Văn Shipper',
      'taiKhoan': 'shipper1',
      'matKhau': '123456',
      'soDienThoai': '0909111222',
      'diaChi': '456 Lê Văn Việt, Q7',
    });

    await db.insert('NguoiDung', {
      'phanQuyen': 'khach_hang',
      'ten': 'Lê Văn Khách',
      'taiKhoan': 'khach1',
      'matKhau': '123456',
      'soDienThoai': '0909555666',
      'diaChi': '101 Lý Thường Kiệt, Q10',
    });

    // Thêm thêm 1 khách hàng nữa để test
    await db.insert('NguoiDung', {
      'phanQuyen': 'khach_hang',
      'ten': 'Trần Thị Khách',
      'taiKhoan': 'khach2',
      'matKhau': '123456',
      'soDienThoai': '0909444555',
      'diaChi': '789 Nguyễn Thị Minh Khai, Q1',
    });

    // 2. Sản phẩm mẫu
    final products = [
      {
        'loai': 'com',
        'tenMon': 'Cơm Gà Xối Mỡ',
        'gia': 45000,
        'moTa': 'Cơm gà giòn da',
      },
      {
        'loai': 'com',
        'tenMon': 'Cơm Sườn Nướng',
        'gia': 50000,
        'moTa': 'Sườn nướng sốt đặc biệt',
      },
      {
        'loai': 'bun',
        'tenMon': 'Bún Bò Huế',
        'gia': 55000,
        'moTa': 'Bún bò cay nồng',
      },
      {
        'loai': 'pho',
        'tenMon': 'Phở Bò Tái',
        'gia': 60000,
        'moTa': 'Phở truyền thống',
      },
      {
        'loai': 'nuoc',
        'tenMon': 'Trà Chanh',
        'gia': 15000,
        'moTa': 'Trà chanh mát lạnh',
      },
      {
        'loai': 'nuoc',
        'tenMon': 'Cà Phê Sữa Đá',
        'gia': 25000,
        'moTa': 'Cà phê đậm đà',
      },
    ];

    for (var product in products) {
      await db.insert('MenuMon', product);
    }

    // 3. Tạo một số đơn hàng mẫu
    // Đơn hàng 1: khach1
    final order1Id = await db.insert('DonHang', {
      'maDon': 'DH${DateTime.now().millisecondsSinceEpoch}1',
      'nguoiDungId': 3, // khach1
      'tenNguoiNhan': 'Lê Văn Khách',
      'soDienThoaiNhan': '0909555666',
      'diaChiGiao': '101 Lý Thường Kiệt, Q10',
      'tongTienMon': 100000,
      'tienShip': 15000,
      'thanhTien': 115000,
      'trangThai': 'da_giao',
      'shipperId': 2, // shipper1
      'ngayDat': DateTime.now().subtract(Duration(days: 3)).toIso8601String(),
    });

    // Chi tiết đơn hàng 1
    await db.insert('ChiTietDonHang', {
      'donHangId': order1Id,
      'monId': 1,
      'soLuong': 2,
      'donGia': 45000,
      'thanhTien': 90000,
    });

    // Đơn hàng 2: khach2
    final order2Id = await db.insert('DonHang', {
      'maDon': 'DH${DateTime.now().millisecondsSinceEpoch}2',
      'nguoiDungId': 4, // khach2
      'tenNguoiNhan': 'Trần Thị Khách',
      'soDienThoaiNhan': '0909444555',
      'diaChiGiao': '789 Nguyễn Thị Minh Khai, Q1',
      'tongTienMon': 60000,
      'tienShip': 15000,
      'thanhTien': 75000,
      'trangThai': 'dang_giao',
      'shipperId': 2, // shipper1
      'ngayDat': DateTime.now().subtract(Duration(days: 1)).toIso8601String(),
    });

    // Chi tiết đơn hàng 2
    await db.insert('ChiTietDonHang', {
      'donHangId': order2Id,
      'monId': 4,
      'soLuong': 1,
      'donGia': 60000,
      'thanhTien': 60000,
    });

    // Đơn hàng 3: khach1 - chưa có shipper
    final order3Id = await db.insert('DonHang', {
      'maDon': 'DH${DateTime.now().millisecondsSinceEpoch}3',
      'nguoiDungId': 3, // khach1
      'tenNguoiNhan': 'Lê Văn Khách',
      'soDienThoaiNhan': '0909555666',
      'diaChiGiao': '101 Lý Thường Kiệt, Q10',
      'tongTienMon': 150000,
      'tienShip': 15000,
      'thanhTien': 165000,
      'trangThai': 'cho_xac_nhan',
      'ngayDat': DateTime.now().toIso8601String(),
    });

    // Chi tiết đơn hàng 3
    await db.insert('ChiTietDonHang', {
      'donHangId': order3Id,
      'monId': 2,
      'soLuong': 3,
      'donGia': 50000,
      'thanhTien': 150000,
    });
  }

  // ============ USER METHODS ============
  Future<int> insertUser(Map<String, dynamic> user) async {
    Database db = await database;
    return await db.insert('NguoiDung', user);
  }

  Future<Map<String, dynamic>?> getUserByCredentials(
    String taiKhoan,
    String matKhau,
  ) async {
    Database db = await database;
    List<Map<String, dynamic>> results = await db.query(
      'NguoiDung',
      where: 'taiKhoan = ? AND matKhau = ?',
      whereArgs: [taiKhoan, matKhau],
      limit: 1,
    );
    return results.isNotEmpty ? results.first : null;
  }

  Future<Map<String, dynamic>?> getUserById(int id) async {
    Database db = await database;
    List<Map<String, dynamic>> results = await db.query(
      'NguoiDung',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    return results.isNotEmpty ? results.first : null;
  }

  Future<List<Map<String, dynamic>>> getAllUsers() async {
    Database db = await database;
    return await db.query('NguoiDung', orderBy: 'ngayTao DESC');
  }

  Future<List<Map<String, dynamic>>> getUsersByRole(String role) async {
    Database db = await database;
    return await db.query(
      'NguoiDung',
      where: 'phanQuyen = ?',
      whereArgs: [role],
      orderBy: 'ten ASC',
    );
  }

  // ============ PRODUCT METHODS ============
  Future<List<Map<String, dynamic>>> getAllProducts() async {
    Database db = await database;
    return await db.query('MenuMon', orderBy: 'loai, tenMon');
  }

  Future<List<Map<String, dynamic>>> getProductsByCategory(
    String category,
  ) async {
    Database db = await database;
    return await db.query(
      'MenuMon',
      where: 'loai = ? AND conHang = 1',
      whereArgs: [category],
      orderBy: 'tenMon',
    );
  }

  Future<Map<String, dynamic>?> getProductById(int id) async {
    Database db = await database;
    List<Map<String, dynamic>> results = await db.query(
      'MenuMon',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    return results.isNotEmpty ? results.first : null;
  }

  Future<int> updateProduct(int id, Map<String, dynamic> productData) async {
    Database db = await database;
    return await db.update(
      'MenuMon',
      productData,
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<int> deleteProduct(int id) async {
    Database db = await database;
    return await db.delete('MenuMon', where: 'id = ?', whereArgs: [id]);
  }

  // ============ CART METHODS ============
  Future<int> addToCart(int userId, int productId, int quantity) async {
    Database db = await database;

    // Check if item exists in cart
    List<Map<String, dynamic>> existing = await db.query(
      'GioHang',
      where: 'nguoiDungId = ? AND monId = ?',
      whereArgs: [userId, productId],
    );

    if (existing.isNotEmpty) {
      return await db.update(
        'GioHang',
        {'soLuong': quantity},
        where: 'nguoiDungId = ? AND monId = ?',
        whereArgs: [userId, productId],
      );
    } else {
      return await db.insert('GioHang', {
        'nguoiDungId': userId,
        'monId': productId,
        'soLuong': quantity,
      });
    }
  }

  Future<List<Map<String, dynamic>>> getCartItems(int userId) async {
    Database db = await database;
    return await db.rawQuery(
      '''
      SELECT g.*, m.tenMon, m.gia, m.anhMon, (g.soLuong * m.gia) as thanhTien
      FROM GioHang g
      JOIN MenuMon m ON g.monId = m.id
      WHERE g.nguoiDungId = ?
    ''',
      [userId],
    );
  }

  Future<int> removeFromCart(int userId, int productId) async {
    Database db = await database;
    return await db.delete(
      'GioHang',
      where: 'nguoiDungId = ? AND monId = ?',
      whereArgs: [userId, productId],
    );
  }

  Future<int> clearCart(int userId) async {
    Database db = await database;
    return await db.delete(
      'GioHang',
      where: 'nguoiDungId = ?',
      whereArgs: [userId],
    );
  }

  // ============ ORDER METHODS ============

  /// Lấy tất cả đơn hàng (dành cho Admin)
  Future<List<Map<String, dynamic>>> getAllOrders() async {
    Database db = await database;
    return await db.query('DonHang', orderBy: 'ngayDat DESC');
  }

  /// Lấy đơn hàng theo Shipper
  Future<List<Map<String, dynamic>>> getOrdersByShipper(int shipperId) async {
    Database db = await database;
    return await db.query(
      'DonHang',
      where: 'shipperId = ?',
      whereArgs: [shipperId],
      orderBy: 'ngayDat DESC',
    );
  }

  /// Lấy đơn hàng chưa có shipper
  Future<List<Map<String, dynamic>>> getUnassignedOrders() async {
    Database db = await database;
    return await db.query(
      'DonHang',
      where: 'shipperId IS NULL AND trangThai IN (?, ?)',
      whereArgs: ['cho_xac_nhan', 'dang_chuan_bi'],
      orderBy: 'ngayDat DESC',
    );
  }

  Future<int> createOrder(Map<String, dynamic> order) async {
    Database db = await database;
    return await db.insert('DonHang', order);
  }

  Future<List<Map<String, dynamic>>> getUserOrders(int userId) async {
    Database db = await database;
    return await db.query(
      'DonHang',
      where: 'nguoiDungId = ?',
      whereArgs: [userId],
      orderBy: 'ngayDat DESC',
    );
  }

  Future<List<Map<String, dynamic>>> getOrdersByStatus(String status) async {
    Database db = await database;
    return await db.query(
      'DonHang',
      where: 'trangThai = ?',
      whereArgs: [status],
      orderBy: 'ngayDat DESC',
    );
  }

  Future<Map<String, dynamic>?> getOrderById(int orderId) async {
    Database db = await database;
    List<Map<String, dynamic>> results = await db.query(
      'DonHang',
      where: 'id = ?',
      whereArgs: [orderId],
      limit: 1,
    );
    return results.isNotEmpty ? results.first : null;
  }

  /// Lấy chi tiết sản phẩm trong đơn hàng
  Future<List<Map<String, dynamic>>> getOrderItems(int orderId) async {
    Database db = await database;
    return await db.rawQuery(
      '''
      SELECT c.*, m.tenMon, m.anhMon, m.gia as giaGoc
      FROM ChiTietDonHang c
      JOIN MenuMon m ON c.monId = m.id
      WHERE c.donHangId = ?
    ''',
      [orderId],
    );
  }

  /// Lấy thông tin khách hàng từ đơn hàng
  Future<Map<String, dynamic>?> getCustomerFromOrder(int orderId) async {
    Database db = await database;
    final order = await getOrderById(orderId);
    if (order == null) return null;

    final customerId = order['nguoiDungId'] as int;
    return await getUserById(customerId);
  }

  Future<int> updateOrderStatus(int orderId, String newStatus) async {
    Database db = await database;
    return await db.update(
      'DonHang',
      {'trangThai': newStatus},
      where: 'id = ?',
      whereArgs: [orderId],
    );
  }

  Future<int> assignShipper(int orderId, int shipperId) async {
    Database db = await database;
    return await db.update(
      'DonHang',
      {'shipperId': shipperId, 'trangThai': 'dang_giao'},
      where: 'id = ?',
      whereArgs: [orderId],
    );
  }

  Future<int> updateOrder(int orderId, Map<String, dynamic> orderData) async {
    Database db = await database;
    return await db.update(
      'DonHang',
      orderData,
      where: 'id = ?',
      whereArgs: [orderId],
    );
  }

  /// Thống kê đơn hàng
  Future<Map<String, dynamic>> getOrderStatistics() async {
    Database db = await database;

    final allOrders = await getAllOrders();
    final pendingOrders = await getOrdersByStatus('cho_xac_nhan');
    final preparingOrders = await getOrdersByStatus('dang_chuan_bi');
    final deliveringOrders = await getOrdersByStatus('dang_giao');
    final deliveredOrders = await getOrdersByStatus('da_giao');
    final cancelledOrders = await getOrdersByStatus('da_huy');

    // Tính tổng doanh thu
    double totalRevenue = 0;
    for (var order in deliveredOrders) {
      totalRevenue += (order['thanhTien'] as num).toDouble();
    }

    return {
      'total_orders': allOrders.length,
      'pending': pendingOrders.length,
      'preparing': preparingOrders.length,
      'delivering': deliveringOrders.length,
      'delivered': deliveredOrders.length,
      'cancelled': cancelledOrders.length,
      'total_revenue': totalRevenue,
    };
  }

  /// Thêm chi tiết đơn hàng
  Future<int> addOrderItem(Map<String, dynamic> item) async {
    Database db = await database;
    return await db.insert('ChiTietDonHang', item);
  }

  // ============ TRACKING METHODS ============
  Future<int> addTrackingLocation({
    required int orderId,
    required int shipperId,
    required double latitude,
    required double longitude,
  }) async {
    Database db = await database;
    return await db.insert('ShipperTracking', {
      'donHangId': orderId,
      'shipperId': shipperId,
      'latitude': latitude,
      'longitude': longitude,
    });
  }

  Future<List<Map<String, dynamic>>> getTrackingLocations(int orderId) async {
    Database db = await database;
    return await db.query(
      'ShipperTracking',
      where: 'donHangId = ?',
      whereArgs: [orderId],
      orderBy: 'timestamp ASC',
    );
  }

  Future<Map<String, dynamic>?> getLatestTracking(int orderId) async {
    Database db = await database;
    List<Map<String, dynamic>> results = await db.query(
      'ShipperTracking',
      where: 'donHangId = ?',
      whereArgs: [orderId],
      orderBy: 'timestamp DESC',
      limit: 1,
    );
    return results.isNotEmpty ? results.first : null;
  }

  /// Lấy lịch sử tracking của shipper
  Future<List<Map<String, dynamic>>> getShipperTrackingHistory(
    int shipperId,
  ) async {
    Database db = await database;
    return await db.rawQuery(
      '''
      SELECT s.*, d.maDon, d.trangThai
      FROM ShipperTracking s
      JOIN DonHang d ON s.donHangId = d.id
      WHERE s.shipperId = ?
      ORDER BY s.timestamp DESC
    ''',
      [shipperId],
    );
  }

  // ============ GENERIC METHODS ============
  Future<void> close() async {
    Database db = await database;
    await db.close();
  }

  Future<int> insert(String table, Map<String, dynamic> data) async {
    Database db = await database;
    return await db.insert(table, data);
  }

  Future<int> update(
    String table,
    Map<String, dynamic> data, {
    String? where,
    List<Object?>? whereArgs,
  }) async {
    Database db = await database;
    return await db.update(table, data, where: where, whereArgs: whereArgs);
  }

  Future<int> delete(
    String table, {
    String? where,
    List<Object?>? whereArgs,
  }) async {
    Database db = await database;
    return await db.delete(table, where: where, whereArgs: whereArgs);
  }

  // ============ SEARCH METHODS ============
  Future<List<Map<String, dynamic>>> searchProducts(String keyword) async {
    Database db = await database;
    return await db.rawQuery(
      '''
      SELECT * FROM MenuMon 
      WHERE (tenMon LIKE ? OR moTa LIKE ?) AND conHang = 1
      ORDER BY tenMon
    ''',
      ['%$keyword%', '%$keyword%'],
    );
  }

  Future<List<Map<String, dynamic>>> searchOrders(String keyword) async {
    Database db = await database;
    return await db.rawQuery(
      '''
      SELECT * FROM DonHang 
      WHERE maDon LIKE ? OR tenNguoiNhan LIKE ? OR soDienThoaiNhan LIKE ?
      ORDER BY ngayDat DESC
    ''',
      ['%$keyword%', '%$keyword%', '%$keyword%'],
    );
  }

  // ============ STATISTICS METHODS ============
  Future<Map<String, dynamic>> getDashboardStats() async {
    Database db = await database;

    // Đếm người dùng theo vai trò
    final usersByRole = await db.rawQuery('''
      SELECT phanQuyen, COUNT(*) as count 
      FROM NguoiDung 
      GROUP BY phanQuyen
    ''');

    // Đếm sản phẩm theo loại
    final productsByCategory = await db.rawQuery('''
      SELECT loai, COUNT(*) as count 
      FROM MenuMon 
      WHERE conHang = 1 
      GROUP BY loai
    ''');

    // Doanh thu theo ngày (7 ngày gần nhất)
    final revenueByDay = await db.rawQuery('''
      SELECT 
        DATE(ngayDat) as date,
        SUM(thanhTien) as revenue,
        COUNT(*) as order_count
      FROM DonHang 
      WHERE trangThai = 'da_giao'
        AND DATE(ngayDat) >= DATE('now', '-6 days')
      GROUP BY DATE(ngayDat)
      ORDER BY date
    ''');

    final orderStats = await getOrderStatistics();

    return {
      'user_stats': usersByRole,
      'product_stats': productsByCategory,
      'revenue_stats': revenueByDay,
      'order_stats': orderStats,
    };
  }
}
