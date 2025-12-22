import 'dart:async';
import 'dart:math'; // Thêm import này
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../providers/auth_provider.dart';
import '../../database/database_helper.dart';
import '../../database/database_firebase.dart';
import 'package:intl/intl.dart';

class OrderManagementScreen extends StatefulWidget {
  @override
  _OrderManagementScreenState createState() => _OrderManagementScreenState();
}

class _OrderManagementScreenState extends State<OrderManagementScreen> {
  final DatabaseHelper _dbHelper = DatabaseHelper();
  final DatabaseFirebase _dbFirebase = DatabaseFirebase();
  List<Map<String, dynamic>> _orders = [];
  bool _isLoading = true;
  String _selectedFilter = 'all';
  String _errorMessage = '';
  bool _hasNetworkConnection = true;
  StreamSubscription? _firebaseOrdersStream;

  @override
  void initState() {
    super.initState();
    _checkNetworkConnection();
    _setupFirebaseListener();
    _loadOrders();
  }

  @override
  void dispose() {
    _firebaseOrdersStream?.cancel();
    super.dispose();
  }

  Future<void> _checkNetworkConnection() async {
    try {
      _hasNetworkConnection = await _dbFirebase.checkConnection();
      print(
        '📶 Network status: ${_hasNetworkConnection ? 'Connected' : 'Disconnected'}',
      );
    } catch (e) {
      print('❌ Error checking network: $e');
      _hasNetworkConnection = false;
    }
  }

  void _setupFirebaseListener() {
    try {
      _firebaseOrdersStream = _dbFirebase.getOrdersStream().listen(
        (event) {
          print('📡 Firebase orders changed, reloading...');
          if (mounted) {
            _loadOrders();
          }
        },
        onError: (error) {
          print('❌ Firebase listener error: $error');
        },
      );
      print('✅ Firebase listener setup complete');
    } catch (e) {
      print('❌ Error setting up Firebase listener: $e');
    }
  }

  Future<void> _loadOrders() async {
    setState(() {
      _isLoading = true;
      _errorMessage = '';
    });

    print("🔄 [OrderManagement] Bắt đầu tải đơn hàng...");

    try {
      final authProvider = Provider.of<AuthProvider>(context, listen: false);
      print(
        "👤 [OrderManagement] Role: ${authProvider.isAdmin
            ? 'Admin'
            : authProvider.isShipper
            ? 'Shipper'
            : 'User'}",
      );

      List<Map<String, dynamic>> allOrders = [];
      List<Map<String, dynamic>> sqliteOrders = [];
      List<Map<String, dynamic>> firebaseOrders = [];

      // 1. LUÔN LUÔN THỬ LẤY TỪ FIREBASE TRƯỚC
      if (_hasNetworkConnection) {
        try {
          print("☁️ [OrderManagement] Đang tải orders từ Firebase...");
          firebaseOrders = await _dbFirebase.getAllOrdersFromFirebase();
          print("✅ [OrderManagement] Firebase: ${firebaseOrders.length} đơn");

          // Thêm source để phân biệt
          firebaseOrders = firebaseOrders
              .map(
                (order) => {
                  ...order,
                  'source': 'firebase',
                  'display_id':
                      order['maDon']?.toString() ?? order['id']?.toString(),
                },
              )
              .toList();
        } catch (firebaseError) {
          print("⚠️ [OrderManagement] Lỗi Firebase: $firebaseError");
          print("🔧 [OrderManagement] Tiếp tục với SQLite...");
        }
      } else {
        print("📴 [OrderManagement] Không có kết nối mạng, bỏ qua Firebase");
      }

      // 2. LẤY TỪ SQLITE LOCAL
      if (authProvider.isAdmin) {
        print("👑 [OrderManagement] Đang gọi getAllOrders() từ SQLite");
        sqliteOrders = await _dbHelper.getAllOrders();
        print("✅ [OrderManagement] SQLite: ${sqliteOrders.length} đơn");
      } else if (authProvider.isShipper) {
        final userId = await authProvider.getCurrentUserId();
        print("🚴 [OrderManagement] Shipper ID: $userId");

        if (userId != null) {
          print("📋 [OrderManagement] Đang lấy đơn từ SQLite...");
          final assignedOrders = await _dbHelper.getOrdersByShipper(userId);
          final unassignedOrders = await _dbHelper.getUnassignedOrders();
          sqliteOrders = [
            ...assignedOrders.map((order) => {...order, 'is_assigned': true}),
            ...unassignedOrders.map(
              (order) => {...order, 'is_assigned': false},
            ),
          ];
          print(
            "📦 [OrderManagement] SQLite shipper: ${sqliteOrders.length} đơn",
          );
        }
      }

      // Thêm source cho SQLite orders
      sqliteOrders = sqliteOrders
          .map(
            (order) => {
              ...order,
              'source': 'sqlite',
              'display_id':
                  order['maDon']?.toString() ?? order['id']?.toString(),
            },
          )
          .toList();

      // 3. GỘP DỮ LIỆU: ƯU TIÊN FIREBASE, BỔ SUNG SQLITE
      if (firebaseOrders.isNotEmpty) {
        print("📱 [OrderManagement] Ưu tiên dùng dữ liệu từ Firebase");
        allOrders = firebaseOrders;

        // Bổ sung đơn từ SQLite nếu chưa có trên Firebase
        final firebaseIds = firebaseOrders
            .map((o) => o['maDon']?.toString() ?? o['id']?.toString())
            .toSet();
        for (var sqliteOrder in sqliteOrders) {
          final sqliteId =
              sqliteOrder['maDon']?.toString() ?? sqliteOrder['id']?.toString();
          if (!firebaseIds.contains(sqliteId)) {
            print("➕ [OrderManagement] Thêm đơn từ SQLite: $sqliteId");
            allOrders.add(sqliteOrder);
          }
        }
      } else {
        print("💾 [OrderManagement] Chỉ có dữ liệu từ SQLite local");
        allOrders = sqliteOrders;
      }

      // 4. KIỂM TRA DỮ LIỆU
      if (allOrders.isEmpty) {
        print(
          "⚠️ [OrderManagement] Không có đơn hàng nào từ cả Firebase và SQLite",
        );
      } else {
        print(
          "📊 [OrderManagement] Tổng số đơn sau khi gộp: ${allOrders.length}",
        );
        // Log thông tin chi tiết cho debug - ĐÃ SỬA: dùng math.min thay vì min
        int logCount = min(3, allOrders.length); // Sử dụng math.min
        for (var i = 0; i < logCount; i++) {
          final order = allOrders[i];
          print(
            "🔍 Đơn $i - Mã: ${order['maDon']}, Source: ${order['source']}, ID: ${order['id']}, SQLite ID: ${_getSqliteOrderId(order)}",
          );
        }
      }

      // 5. ÁP DỤNG BỘ LỌC
      if (_selectedFilter != 'all') {
        _orders = allOrders
            .where((order) => order['trangThai'] == _selectedFilter)
            .toList();
        print(
          "🎯 [OrderManagement] Sau khi lọc '$_selectedFilter': ${_orders.length} đơn",
        );
      } else {
        _orders = allOrders;
      }

      // 6. SẮP XẾP
      List<Map<String, dynamic>> ordersToSort = [..._orders];

      ordersToSort.sort((a, b) {
        // Ưu tiên "chờ xác nhận" lên đầu
        if (a['trangThai'] == 'cho_xac_nhan' &&
            b['trangThai'] != 'cho_xac_nhan')
          return -1;
        if (a['trangThai'] != 'cho_xac_nhan' &&
            b['trangThai'] == 'cho_xac_nhan')
          return 1;

        // Sắp xếp theo ngày mới nhất
        try {
          String? dateAStr =
              a['ngayDat']?.toString() ?? a['ngayTaoFirebase']?.toString();
          String? dateBStr =
              b['ngayDat']?.toString() ?? b['ngayTaoFirebase']?.toString();

          if (dateAStr != null && dateBStr != null) {
            final dateA = DateTime.parse(dateAStr);
            final dateB = DateTime.parse(dateBStr);
            return dateB.compareTo(dateA);
          }
        } catch (e) {
          print("⚠️ [OrderManagement] Lỗi parse date: $e");
        }
        return 0;
      });

      _orders = ordersToSort;

      print("✅ [OrderManagement] Hoàn thành tải ${_orders.length} đơn hàng");
    } catch (e, stackTrace) {
      print("❌ [OrderManagement] LỖI trong _loadOrders: $e");
      print("📋 [OrderManagement] StackTrace: $stackTrace");
      _errorMessage = "Lỗi tải đơn hàng: ${e.toString()}";
      _orders = [];
    }

    setState(() {
      _isLoading = false;
    });
  }

  // Helper function để lấy Firebase order ID
  String? _getFirebaseOrderId(Map<String, dynamic> order) {
    // Ưu tiên lấy firebase_id, sau đó đến maDon
    return order['firebase_id']?.toString() ?? order['maDon']?.toString();
  }

  // Helper function để lấy SQLite order ID
  int? _getSqliteOrderId(Map<String, dynamic> order) {
    // Nếu order có id và source là sqlite, trả về id
    if (order['source'] == 'sqlite' && order['id'] != null) {
      return order['id'] as int;
    }

    // Nếu từ Firebase, trả về null - sẽ tìm bằng maDon sau
    if (order['source'] == 'firebase') {
      return null;
    }

    // Fallback
    if (order['id'] != null) return order['id'] as int;
    if (order['sqlite_id'] != null) return order['sqlite_id'] as int;

    return null;
  }

  // Hàm tìm SQLite ID bằng maDon
  Future<int?> _findSqliteIdByMaDon(String maDon) async {
    try {
      print("🔍 [OrderManagement] Tìm SQLite ID cho maDon: $maDon");

      // Cách 1: Tìm bằng searchOrders (phương thức có sẵn trong DatabaseHelper)
      try {
        final searchResults = await _dbHelper.searchOrders(maDon);
        for (var order in searchResults) {
          final orderMaDon = order['maDon']?.toString();
          if (orderMaDon == maDon && order['id'] != null) {
            print(
              "✅ [OrderManagement] Tìm thấy SQLite ID: ${order['id']} cho maDon: $maDon (từ search)",
            );
            return order['id'] as int;
          }
        }
      } catch (e) {
        print("⚠️ [OrderManagement] Lỗi khi search: $e");
      }

      // Cách 2: Tìm trong tất cả orders (fallback)
      final allOrders = await _dbHelper.getAllOrders();
      for (var order in allOrders) {
        final orderMaDon = order['maDon']?.toString();
        if (orderMaDon == maDon && order['id'] != null) {
          print(
            "✅ [OrderManagement] Tìm thấy SQLite ID: ${order['id']} cho maDon: $maDon (cách 2)",
          );
          return order['id'] as int;
        }
      }

      // Cách 3: Tìm bằng firebase_id
      for (var order in allOrders) {
        final firebaseId = order['firebase_id']?.toString();
        if (firebaseId == maDon && order['id'] != null) {
          print(
            "✅ [OrderManagement] Tìm thấy SQLite ID: ${order['id']} cho firebase_id: $maDon",
          );
          return order['id'] as int;
        }
      }

      print("⚠️ [OrderManagement] Không tìm thấy SQLite ID cho maDon: $maDon");
      return null;
    } catch (e) {
      print("❌ [OrderManagement] Lỗi tìm SQLite ID: $e");
      return null;
    }
  }

  // Cập nhật trạng thái cả SQLite và Firebase
  Future<void> _updateOrderStatusBoth(
    dynamic orderIdentifier,
    String newStatus,
  ) async {
    try {
      print(
        "🔄 [OrderManagement] Cập nhật trạng thái: $orderIdentifier -> $newStatus",
      );

      int? sqliteOrderId;
      String? maDon;

      // Xác định loại tham số
      if (orderIdentifier is int) {
        // Đã có SQLite ID
        sqliteOrderId = orderIdentifier;
      } else if (orderIdentifier is String) {
        // Là maDon, cần tìm SQLite ID
        maDon = orderIdentifier;
        sqliteOrderId = await _findSqliteIdByMaDon(maDon!);

        if (sqliteOrderId == null) {
          _showSnackBar(
            '❌ Không tìm thấy đơn hàng với mã: $maDon trong SQLite',
            Colors.red,
          );
          return;
        }
      } else {
        _showSnackBar('❌ Định dạng order identifier không hợp lệ', Colors.red);
        return;
      }

      // 1. Lấy thông tin đơn từ SQLite
      final order = await _dbHelper.getOrderById(sqliteOrderId!);
      if (order == null) {
        _showSnackBar('❌ Không tìm thấy đơn hàng trong SQLite', Colors.red);
        return;
      }

      final orderMaDon = order['maDon']?.toString();

      // 2. Cập nhật SQLite
      try {
        await _dbHelper.updateOrderStatus(sqliteOrderId, newStatus);
        print("✅ [OrderManagement] Đã cập nhật SQLite ID: $sqliteOrderId");
      } catch (sqliteError) {
        print("⚠️ [OrderManagement] Lỗi SQLite: $sqliteError");
        _showSnackBar('❌ Lỗi cập nhật SQLite', Colors.red);
        return;
      }

      // 3. Cập nhật Firebase (nếu có mạng)
      if (_hasNetworkConnection) {
        try {
          // Tìm firebase_id từ SQLite hoặc dùng maDon
          final firebaseId = order['firebase_id']?.toString() ?? orderMaDon;
          if (firebaseId != null) {
            await _dbFirebase.updateOrderStatus(firebaseId, newStatus);
            print("✅ [OrderManagement] Đã cập nhật Firebase: $firebaseId");
          } else {
            // Nếu không có firebase_id, thử đồng bộ toàn bộ đơn
            try {
              await _dbFirebase.syncOrderToFirebase(sqliteOrderId);
              print("✅ [OrderManagement] Đã đồng bộ đơn lên Firebase trước");
            } catch (syncError) {
              print("⚠️ [OrderManagement] Lỗi đồng bộ: $syncError");
            }
          }
        } catch (firebaseError) {
          print("⚠️ [OrderManagement] Lỗi Firebase: $firebaseError");
          _showSnackBar(
            '✅ Đã cập nhật cục bộ, sẽ đồng bộ khi có mạng',
            Colors.orange,
          );
        }
      } else {
        _showSnackBar(
          '✅ Đã cập nhật cục bộ, sẽ đồng bộ khi có mạng',
          Colors.orange,
        );
      }

      // 4. Reload dữ liệu
      await _loadOrders();

      _showSnackBar('✅ Đã cập nhật trạng thái đơn hàng', Colors.green);
    } catch (e) {
      print("❌ [OrderManagement] Lỗi trong _updateOrderStatusBoth: $e");
      _showSnackBar('❌ Lỗi cập nhật: ${e.toString()}', Colors.red);
    }
  }

  // Gán shipper cả SQLite và Firebase
  Future<void> _assignShipperBoth(
    dynamic orderIdentifier,
    dynamic shipperId,
  ) async {
    try {
      print(
        "🔄 [OrderManagement] Gán shipper: $orderIdentifier -> shipper $shipperId",
      );

      int? sqliteOrderId;
      String? maDon;

      // Xác định loại tham số
      if (orderIdentifier is int) {
        // Đã có SQLite ID
        sqliteOrderId = orderIdentifier;
      } else if (orderIdentifier is String) {
        // Là maDon, cần tìm SQLite ID
        maDon = orderIdentifier;
        sqliteOrderId = await _findSqliteIdByMaDon(maDon!);

        if (sqliteOrderId == null) {
          _showSnackBar(
            '❌ Không tìm thấy đơn hàng với mã: $maDon trong SQLite',
            Colors.red,
          );
          return;
        }
      } else {
        _showSnackBar('❌ Định dạng order identifier không hợp lệ', Colors.red);
        return;
      }

      // 1. Lấy thông tin đơn từ SQLite
      final order = await _dbHelper.getOrderById(sqliteOrderId!);
      if (order == null) {
        _showSnackBar('❌ Không tìm thấy đơn hàng trong SQLite', Colors.red);
        return;
      }

      final orderMaDon = order['maDon']?.toString();

      // 2. Cập nhật SQLite
      try {
        await _dbHelper.assignShipper(sqliteOrderId, shipperId);
        await _dbHelper.updateOrderStatus(sqliteOrderId, 'dang_giao');
        print("✅ [OrderManagement] Đã cập nhật SQLite");
      } catch (sqliteError) {
        print("⚠️ [OrderManagement] Lỗi SQLite: $sqliteError");
        _showSnackBar('❌ Lỗi cập nhật SQLite', Colors.red);
        return;
      }

      // 3. Cập nhật Firebase (nếu có mạng)
      if (_hasNetworkConnection) {
        try {
          // Tìm firebase_id từ SQLite hoặc dùng maDon
          final firebaseId = order['firebase_id']?.toString() ?? orderMaDon;
          if (firebaseId != null) {
            await _dbFirebase.assignShipperToOrder(firebaseId, shipperId);
            print("✅ [OrderManagement] Đã cập nhật Firebase: $firebaseId");
          } else {
            // Nếu không có firebase_id, thử đồng bộ toàn bộ đơn
            try {
              await _dbFirebase.syncOrderToFirebase(sqliteOrderId);
              print("✅ [OrderManagement] Đã đồng bộ đơn lên Firebase trước");
            } catch (syncError) {
              print("⚠️ [OrderManagement] Lỗi đồng bộ: $syncError");
            }
          }
        } catch (firebaseError) {
          print("⚠️ [OrderManagement] Lỗi Firebase: $firebaseError");
          _showSnackBar(
            '✅ Đã cập nhật cục bộ, sẽ đồng bộ khi có mạng',
            Colors.orange,
          );
        }
      } else {
        _showSnackBar(
          '✅ Đã cập nhật cục bộ, sẽ đồng bộ khi có mạng',
          Colors.orange,
        );
      }

      // 4. Reload dữ liệu
      await _loadOrders();

      _showSnackBar('✅ Đã gán shipper cho đơn hàng', Colors.green);
    } catch (e) {
      print("❌ [OrderManagement] Lỗi trong _assignShipperBoth: $e");
      _showSnackBar('❌ Lỗi gán shipper: ${e.toString()}', Colors.red);
    }
  }

  // Lấy order identifier (có thể là SQLite ID hoặc maDon)
  dynamic _getOrderIdentifier(Map<String, dynamic> order) {
    final sqliteId = _getSqliteOrderId(order);
    if (sqliteId != null) {
      return sqliteId;
    }

    // Nếu không có SQLite ID, dùng maDon
    final maDon = order['maDon']?.toString();
    if (maDon != null) {
      return maDon;
    }

    return null;
  }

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

  Color _getStatusColor(String status) {
    switch (status) {
      case 'cho_xac_nhan':
        return Colors.orange;
      case 'dang_chuan_bi':
        return Colors.blue;
      case 'dang_giao':
        return Colors.purple;
      case 'da_giao':
        return Colors.green;
      case 'da_huy':
        return Colors.red;
      default:
        return Colors.grey;
    }
  }

  @override
  Widget build(BuildContext context) {
    final authProvider = Provider.of<AuthProvider>(context);

    return Scaffold(
      appBar: AppBar(
        title: Text(
          authProvider.isAdmin ? 'Quản lý đơn hàng' : 'Đơn hàng của tôi',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w600,
            color: Colors.white,
          ),
        ),
        backgroundColor: Colors.red,
        centerTitle: true,
        elevation: 2,
        actions: [
          // Nút refresh có hiển thị trạng thái mạng
          Tooltip(
            message: _hasNetworkConnection ? 'Đang kết nối' : 'Mất kết nối',
            child: IconButton(
              icon: Stack(
                children: [
                  Icon(Icons.refresh, color: Colors.white),
                  if (!_hasNetworkConnection)
                    Positioned(
                      top: 0,
                      right: 0,
                      child: Container(
                        padding: EdgeInsets.all(2),
                        decoration: BoxDecoration(
                          color: Colors.red,
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          Icons.wifi_off,
                          size: 10,
                          color: Colors.white,
                        ),
                      ),
                    ),
                ],
              ),
              onPressed: () async {
                await _checkNetworkConnection();
                _loadOrders();
              },
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          // Shipper info banner (chỉ hiển thị cho shipper)
          if (authProvider.isShipper) _buildShipperInfo(),

          // Filter tabs
          Container(
            height: 60,
            padding: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            color: Colors.white,
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  _buildFilterChip('Tất cả', 'all'),
                  SizedBox(width: 8),
                  _buildFilterChip('Chờ xác nhận', 'cho_xac_nhan'),
                  SizedBox(width: 8),
                  _buildFilterChip('Đang chuẩn bị', 'dang_chuan_bi'),
                  SizedBox(width: 8),
                  _buildFilterChip('Đang giao', 'dang_giao'),
                  SizedBox(width: 8),
                  _buildFilterChip('Đã giao', 'da_giao'),
                  SizedBox(width: 8),
                  _buildFilterChip('Đã hủy', 'da_huy'),
                ],
              ),
            ),
          ),

          // Error message display
          if (_errorMessage.isNotEmpty)
            Container(
              padding: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              color: Colors.red[50],
              child: Row(
                children: [
                  Icon(Icons.error_outline, color: Colors.red, size: 16),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _errorMessage,
                      style: TextStyle(color: Colors.red[700], fontSize: 12),
                    ),
                  ),
                  IconButton(
                    icon: Icon(Icons.close, size: 16),
                    onPressed: () {
                      setState(() {
                        _errorMessage = '';
                      });
                    },
                  ),
                ],
              ),
            ),

          // Network status indicator
          Container(
            padding: EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            color: _hasNetworkConnection ? Colors.green[50] : Colors.orange[50],
            child: Row(
              children: [
                Icon(
                  _hasNetworkConnection ? Icons.wifi : Icons.wifi_off,
                  size: 14,
                  color: _hasNetworkConnection ? Colors.green : Colors.orange,
                ),
                SizedBox(width: 8),
                Text(
                  _hasNetworkConnection
                      ? 'Đang kết nối Firebase'
                      : 'Đang dùng dữ liệu cục bộ',
                  style: TextStyle(
                    fontSize: 12,
                    color: _hasNetworkConnection
                        ? Colors.green[700]
                        : Colors.orange[700],
                  ),
                ),
              ],
            ),
          ),

          // Orders count indicator
          Container(
            padding: EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            color: Colors.grey[50],
            child: Row(
              children: [
                Icon(Icons.receipt_long, size: 18, color: Colors.blue),
                SizedBox(width: 8),
                Text(
                  'Tổng số đơn: ${_orders.length}',
                  style: TextStyle(
                    fontWeight: FontWeight.w500,
                    color: Colors.blue[700],
                  ),
                ),
                Spacer(),
                if (_orders.isNotEmpty && authProvider.isAdmin)
                  Text(
                    'Tổng doanh thu: ${NumberFormat('#,###').format(_orders.map((o) => (o['thanhTien'] as num?)?.toInt() ?? 0).reduce((a, b) => a + b))}đ',
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      color: Colors.green[700],
                    ),
                  ),
              ],
            ),
          ),

          // Orders list
          Expanded(
            child: _isLoading
                ? _buildLoadingState()
                : _orders.isEmpty
                ? _buildEmptyState(authProvider)
                : RefreshIndicator(
                    onRefresh: _loadOrders,
                    color: Colors.red,
                    child: ListView.builder(
                      padding: EdgeInsets.all(12),
                      itemCount: _orders.length,
                      itemBuilder: (context, index) {
                        final order = _orders[index];
                        return _buildOrderCard(order, authProvider);
                      },
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildShipperInfo() {
    final authProvider = Provider.of<AuthProvider>(context);

    return Container(
      padding: EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Colors.blue[50]!, Colors.blue[100]!],
        ),
      ),
      child: Row(
        children: [
          Container(
            padding: EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: Colors.white,
              shape: BoxShape.circle,
            ),
            child: Icon(Icons.delivery_dining, color: Colors.blue),
          ),
          SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Xin chào, ${authProvider.user?.ten ?? 'Shipper'}!',
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 16,
                    color: Colors.blue[800],
                  ),
                ),
                SizedBox(height: 4),
                Text(
                  'Bạn có thể nhận đơn hàng chưa có shipper',
                  style: TextStyle(fontSize: 13, color: Colors.blue[600]),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFilterChip(String label, String value) {
    final isSelected = _selectedFilter == value;
    return GestureDetector(
      onTap: () {
        setState(() => _selectedFilter = value);
        _loadOrders();
      },
      child: Container(
        padding: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected ? Colors.red : Colors.grey[100],
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isSelected ? Colors.red : Colors.grey[300]!,
            width: 1,
          ),
          boxShadow: isSelected
              ? [
                  BoxShadow(
                    color: Colors.red.withOpacity(0.2),
                    blurRadius: 4,
                    offset: Offset(0, 2),
                  ),
                ]
              : [],
        ),
        child: Text(
          label,
          style: TextStyle(
            color: isSelected ? Colors.white : Colors.grey[700],
            fontWeight: isSelected ? FontWeight.w600 : FontWeight.normal,
            fontSize: 13,
          ),
        ),
      ),
    );
  }

  Widget _buildLoadingState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          CircularProgressIndicator(color: Colors.red),
          SizedBox(height: 16),
          Text(
            'Đang tải đơn hàng...',
            style: TextStyle(color: Colors.grey[600]),
          ),
          SizedBox(height: 8),
          Text(
            'Kiểm tra console log để biết chi tiết',
            style: TextStyle(color: Colors.grey[400], fontSize: 12),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState(AuthProvider authProvider) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.inventory_2_outlined, size: 80, color: Colors.grey[300]),
          SizedBox(height: 20),
          Text(
            authProvider.isShipper
                ? 'Chưa có đơn hàng'
                : 'Không tìm thấy đơn hàng',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w600,
              color: Colors.grey[500],
            ),
          ),
          SizedBox(height: 8),
          Text(
            authProvider.isShipper
                ? 'Đang chờ đơn hàng mới từ admin'
                : 'Hãy thử lọc bằng trạng thái khác',
            style: TextStyle(color: Colors.grey[400]),
          ),
          if (_errorMessage.isNotEmpty) ...[
            SizedBox(height: 16),
            Container(
              padding: EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.red[50],
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                'Lỗi: $_errorMessage',
                style: TextStyle(color: Colors.red[700], fontSize: 12),
              ),
            ),
          ],
          SizedBox(height: 24),
          ElevatedButton.icon(
            icon: Icon(Icons.refresh, size: 18),
            label: Text('Thử lại'),
            onPressed: _loadOrders,
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
              foregroundColor: Colors.white,
              padding: EdgeInsets.symmetric(horizontal: 24, vertical: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildOrderCard(
    Map<String, dynamic> order,
    AuthProvider authProvider,
  ) {
    final status = order['trangThai']?.toString() ?? 'unknown';
    final total = (order['thanhTien'] as num?)?.toInt() ?? 0;
    final orderIdentifier = _getOrderIdentifier(order);
    final sqliteId = _getSqliteOrderId(order);
    final source = order['source'] ?? 'unknown';

    return Container(
      margin: EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.grey.withOpacity(0.1),
            blurRadius: 8,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () => _showOrderDetails(order, authProvider),
          borderRadius: BorderRadius.circular(16),
          child: Padding(
            padding: EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Order header
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Đơn hàng: ${order['maDon']?.toString() ?? 'N/A'}',
                            style: TextStyle(
                              fontWeight: FontWeight.w600,
                              fontSize: 16,
                              color: Colors.grey[800],
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          SizedBox(height: 4),
                          // Hiển thị nguồn dữ liệu và ID
                          Row(
                            children: [
                              Icon(
                                source == 'firebase'
                                    ? Icons.cloud
                                    : Icons.storage,
                                size: 12,
                                color: source == 'firebase'
                                    ? Colors.blue
                                    : Colors.grey,
                              ),
                              SizedBox(width: 4),
                              Text(
                                source == 'firebase' ? 'Firebase' : 'Local',
                                style: TextStyle(
                                  fontSize: 10,
                                  color: source == 'firebase'
                                      ? Colors.blue
                                      : Colors.grey,
                                ),
                              ),
                              SizedBox(width: 8),
                              if (sqliteId != null)
                                Container(
                                  padding: EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.green[50],
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                  child: Text(
                                    'ID: $sqliteId',
                                    style: TextStyle(
                                      fontSize: 9,
                                      color: Colors.green[700],
                                    ),
                                  ),
                                )
                              else
                                Container(
                                  padding: EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.orange[50],
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                  child: Text(
                                    'Firebase',
                                    style: TextStyle(
                                      fontSize: 9,
                                      color: Colors.orange[700],
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    Container(
                      padding: EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: _getStatusColor(status).withOpacity(0.1),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: _getStatusColor(status).withOpacity(0.3),
                          width: 1,
                        ),
                      ),
                      child: Text(
                        _getStatusText(status),
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: _getStatusColor(status),
                        ),
                      ),
                    ),
                  ],
                ),

                SizedBox(height: 12),

                // Customer info
                _buildOrderDetail(
                  Icons.person_outline,
                  'Khách hàng: ${order['tenNguoiNhan']?.toString() ?? 'Không có tên'}',
                ),
                SizedBox(height: 6),
                _buildOrderDetail(
                  Icons.phone_outlined,
                  order['soDienThoaiNhan']?.toString() ?? 'Không có SĐT',
                ),
                SizedBox(height: 6),
                _buildOrderDetail(
                  Icons.location_on_outlined,
                  order['diaChiGiao']?.toString() ?? 'Không có địa chỉ',
                  maxLines: 2,
                ),

                // Shipper assignment info
                if (authProvider.isShipper && order.containsKey('is_assigned'))
                  Padding(
                    padding: EdgeInsets.only(top: 8),
                    child: Container(
                      padding: EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: order['is_assigned'] == true
                            ? Colors.green[50]
                            : Colors.orange[50],
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: order['is_assigned'] == true
                              ? Colors.green[100]!
                              : Colors.orange[100]!,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            order['is_assigned'] == true
                                ? Icons.check_circle
                                : Icons.pending,
                            size: 12,
                            color: order['is_assigned'] == true
                                ? Colors.green
                                : Colors.orange,
                          ),
                          SizedBox(width: 4),
                          Text(
                            order['is_assigned'] == true
                                ? 'Đã nhận đơn'
                                : 'Chưa có shipper',
                            style: TextStyle(
                              fontSize: 11,
                              color: order['is_assigned'] == true
                                  ? Colors.green[700]
                                  : Colors.orange[700],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                SizedBox(height: 12),

                // Order info và tổng tiền
                Container(
                  padding: EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.grey[50],
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.calendar_today, size: 16, color: Colors.grey),
                      SizedBox(width: 8),
                      Text(
                        _formatDate(order['ngayDat']?.toString()),
                        style: TextStyle(fontSize: 13, color: Colors.grey[600]),
                      ),
                      Spacer(),
                      Text(
                        '${NumberFormat('#,###').format(total)}đ',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                          color: Colors.red,
                        ),
                      ),
                    ],
                  ),
                ),

                SizedBox(height: 12),

                // Action buttons
                _buildActionButtons(order, authProvider, orderIdentifier),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildOrderDetail(IconData icon, String text, {int maxLines = 1}) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 16, color: Colors.grey[500]),
        SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            style: TextStyle(fontSize: 13, color: Colors.grey[700]),
            maxLines: maxLines,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }

  String _formatDate(String? dateString) {
    if (dateString == null || dateString.isEmpty) return 'Không có ngày';

    try {
      final date = DateTime.parse(dateString);
      final now = DateTime.now();
      final difference = now.difference(date);

      if (difference.inDays == 0) {
        return 'Hôm nay, ${DateFormat('HH:mm').format(date)}';
      } else if (difference.inDays == 1) {
        return 'Hôm qua, ${DateFormat('HH:mm').format(date)}';
      } else {
        return DateFormat('dd/MM/yyyy, HH:mm').format(date);
      }
    } catch (e) {
      return dateString;
    }
  }

  Widget _buildActionButtons(
    Map<String, dynamic> order,
    AuthProvider authProvider,
    dynamic orderIdentifier,
  ) {
    final status = order['trangThai']?.toString() ?? '';
    final actions = <Widget>[];

    // Xem chi tiết button
    actions.add(
      Expanded(
        child: OutlinedButton.icon(
          icon: Icon(Icons.remove_red_eye_outlined, size: 16),
          label: Text('Chi tiết', style: TextStyle(fontSize: 13)),
          onPressed: () => _showOrderDetails(order, authProvider),
          style: OutlinedButton.styleFrom(
            padding: EdgeInsets.symmetric(vertical: 10),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            side: BorderSide(color: Colors.blueAccent),
          ),
        ),
      ),
    );

    // Admin actions
    if (authProvider.isAdmin) {
      if (status == 'cho_xac_nhan') {
        actions.addAll([
          SizedBox(width: 8),
          Expanded(
            child: ElevatedButton.icon(
              icon: Icon(Icons.check_circle_outline, size: 16),
              label: Text('Xác nhận', style: TextStyle(fontSize: 13)),
              onPressed: orderIdentifier != null
                  ? () => _confirmOrder(orderIdentifier)
                  : () => _showSnackBar(
                      '❌ Không thể xác định đơn hàng',
                      Colors.red,
                    ),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.green,
                foregroundColor: Colors.white,
                padding: EdgeInsets.symmetric(vertical: 10),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ),
          SizedBox(width: 8),
          Expanded(
            child: ElevatedButton.icon(
              icon: Icon(Icons.cancel_outlined, size: 16),
              label: Text('Từ chối', style: TextStyle(fontSize: 13)),
              onPressed: orderIdentifier != null
                  ? () => _rejectOrder(orderIdentifier)
                  : () => _showSnackBar(
                      '❌ Không thể xác định đơn hàng',
                      Colors.red,
                    ),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.red,
                foregroundColor: Colors.white,
                padding: EdgeInsets.symmetric(vertical: 10),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ),
        ]);
      } else if (status == 'dang_chuan_bi') {
        actions.addAll([
          SizedBox(width: 8),
          Expanded(
            child: ElevatedButton.icon(
              icon: Icon(Icons.delivery_dining_outlined, size: 16),
              label: Text('Giao hàng', style: TextStyle(fontSize: 13)),
              onPressed: orderIdentifier != null
                  ? () => _startDelivery(orderIdentifier)
                  : () => _showSnackBar(
                      '❌ Không thể xác định đơn hàng',
                      Colors.red,
                    ),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.blue,
                foregroundColor: Colors.white,
                padding: EdgeInsets.symmetric(vertical: 10),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ),
        ]);
      }
    }

    // Shipper actions
    if (authProvider.isShipper) {
      final shipperId = order['shipperId'];
      final currentUserId = authProvider.user?.id?.toString();

      if ((status == 'cho_xac_nhan' || status == 'dang_chuan_bi') &&
          (shipperId == null || shipperId.toString().isEmpty)) {
        actions.addAll([
          SizedBox(width: 8),
          Expanded(
            child: ElevatedButton.icon(
              icon: Icon(Icons.add_task, size: 16),
              label: Text('Nhận đơn', style: TextStyle(fontSize: 13)),
              onPressed: orderIdentifier != null
                  ? () => _acceptOrder(orderIdentifier)
                  : () => _showSnackBar(
                      '❌ Không thể xác định đơn hàng',
                      Colors.red,
                    ),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.green,
                foregroundColor: Colors.white,
                padding: EdgeInsets.symmetric(vertical: 10),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ),
        ]);
      } else if (status == 'dang_giao' &&
          shipperId?.toString() == currentUserId) {
        actions.addAll([
          SizedBox(width: 8),
          Expanded(
            child: ElevatedButton.icon(
              icon: Icon(Icons.task_alt_outlined, size: 16),
              label: Text('Hoàn thành', style: TextStyle(fontSize: 13)),
              onPressed: orderIdentifier != null
                  ? () => _completeDelivery(orderIdentifier)
                  : () => _showSnackBar(
                      '❌ Không thể xác định đơn hàng',
                      Colors.red,
                    ),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.green,
                foregroundColor: Colors.white,
                padding: EdgeInsets.symmetric(vertical: 10),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ),
        ]);
      }
    }

    return Row(children: actions);
  }

  Future<void> _showOrderDetails(
    Map<String, dynamic> order,
    AuthProvider authProvider,
  ) async {
    try {
      final orderIdentifier = _getOrderIdentifier(order);
      final sqliteId = _getSqliteOrderId(order);

      List<Map<String, dynamic>> orderItems = [];
      Map<String, dynamic>? customerInfo;

      // Lấy thông tin chi tiết từ SQLite nếu có ID
      if (sqliteId != null) {
        orderItems = await _dbHelper.getOrderItems(sqliteId);
        customerInfo = await _dbHelper.getCustomerFromOrder(sqliteId);
      } else if (orderIdentifier is String) {
        // Nếu chỉ có maDon, thử tìm SQLite ID
        final foundId = await _findSqliteIdByMaDon(orderIdentifier);
        if (foundId != null) {
          orderItems = await _dbHelper.getOrderItems(foundId);
          customerInfo = await _dbHelper.getCustomerFromOrder(foundId);
        }
      }

      await showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
        builder: (context) => Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: SingleChildScrollView(
            child: Padding(
              padding: EdgeInsets.all(20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Handle
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      margin: EdgeInsets.only(bottom: 16),
                      decoration: BoxDecoration(
                        color: Colors.grey[300],
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),

                  // Header
                  Row(
                    children: [
                      Container(
                        padding: EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: Colors.red.withOpacity(0.1),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(
                          Icons.receipt_long,
                          color: Colors.red,
                          size: 24,
                        ),
                      ),
                      SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${order['maDon']?.toString() ?? 'N/A'}',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            SizedBox(height: 4),
                            Row(
                              children: [
                                Container(
                                  padding: EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: _getStatusColor(
                                      order['trangThai']?.toString() ?? '',
                                    ).withOpacity(0.1),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    _getStatusText(
                                      order['trangThai']?.toString() ?? '',
                                    ),
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: _getStatusColor(
                                        order['trangThai']?.toString() ?? '',
                                      ),
                                    ),
                                  ),
                                ),
                                SizedBox(width: 8),
                                Icon(
                                  order['source'] == 'firebase'
                                      ? Icons.cloud
                                      : Icons.storage,
                                  size: 14,
                                  color: order['source'] == 'firebase'
                                      ? Colors.blue
                                      : Colors.grey,
                                ),
                                SizedBox(width: 4),
                                Text(
                                  order['source'] == 'firebase'
                                      ? 'Firebase'
                                      : 'Local',
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: order['source'] == 'firebase'
                                        ? Colors.blue
                                        : Colors.grey,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),

                  SizedBox(height: 24),

                  // Customer info
                  _buildDetailRow(
                    'Ngày đặt:',
                    _formatDate(order['ngayDat']?.toString()),
                  ),
                  _buildDetailRow(
                    'Người nhận:',
                    order['tenNguoiNhan']?.toString() ?? 'N/A',
                  ),
                  _buildDetailRow(
                    'Số điện thoại:',
                    order['soDienThoaiNhan']?.toString() ?? 'N/A',
                  ),
                  _buildDetailRow(
                    'Địa chỉ:',
                    order['diaChiGiao']?.toString() ?? 'N/A',
                  ),

                  if (customerInfo != null) ...[
                    _buildDetailRow(
                      'Tài khoản KH:',
                      customerInfo['taiKhoan']?.toString() ?? 'N/A',
                    ),
                    _buildDetailRow(
                      'Email/SĐT KH:',
                      customerInfo['soDienThoai']?.toString() ?? 'N/A',
                    ),
                  ],

                  // Shipper info
                  if (order['shipperId'] != null) ...[
                    SizedBox(height: 12),
                    FutureBuilder<Map<String, dynamic>?>(
                      future: _dbHelper.getUserById(order['shipperId']),
                      builder: (context, snapshot) {
                        if (snapshot.hasData && snapshot.data != null) {
                          final shipper = snapshot.data!;
                          return Container(
                            padding: EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: Colors.blue[50],
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '🚴 Shipper giao hàng:',
                                  style: TextStyle(
                                    fontWeight: FontWeight.w600,
                                    color: Colors.blue[700],
                                  ),
                                ),
                                SizedBox(height: 4),
                                Text(
                                  '👤 ${shipper['ten']?.toString() ?? 'N/A'}',
                                ),
                                Text(
                                  '📞 ${shipper['soDienThoai']?.toString() ?? 'N/A'}',
                                ),
                              ],
                            ),
                          );
                        }
                        return SizedBox();
                      },
                    ),
                  ],

                  SizedBox(height: 24),

                  // Order items
                  Text(
                    '📦 Sản phẩm đã đặt:',
                    style: TextStyle(fontWeight: FontWeight.w600, fontSize: 16),
                  ),

                  SizedBox(height: 12),

                  if (orderItems.isEmpty)
                    Padding(
                      padding: EdgeInsets.symmetric(vertical: 12),
                      child: Text(
                        'Không có thông tin sản phẩm chi tiết',
                        style: TextStyle(
                          color: Colors.grey,
                          fontStyle: FontStyle.italic,
                        ),
                      ),
                    )
                  else
                    ...orderItems
                        .map(
                          (item) => Padding(
                            padding: EdgeInsets.only(bottom: 12),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        '• ${item['tenMon']?.toString() ?? 'N/A'}',
                                        style: TextStyle(
                                          fontWeight: FontWeight.w500,
                                        ),
                                      ),
                                      SizedBox(height: 4),
                                      Row(
                                        children: [
                                          Chip(
                                            label: Text(
                                              'SL: ${item['soLuong']?.toString() ?? '0'}',
                                            ),
                                            padding: EdgeInsets.symmetric(
                                              horizontal: 6,
                                              vertical: 0,
                                            ),
                                            backgroundColor: Colors.blue[50],
                                            side: BorderSide.none,
                                            labelStyle: TextStyle(fontSize: 11),
                                          ),
                                          SizedBox(width: 8),
                                          Text(
                                            '${NumberFormat('#,###').format((item['donGia'] as num?)?.toInt() ?? 0)}đ',
                                            style: TextStyle(
                                              fontSize: 12,
                                              color: Colors.grey[600],
                                            ),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                                Text(
                                  '${NumberFormat('#,###').format((item['thanhTien'] as num?)?.toInt() ?? 0)}đ',
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 14,
                                    color: Colors.green[700],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        )
                        .toList(),

                  SizedBox(height: 24),

                  // Payment summary
                  Container(
                    padding: EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.grey[50],
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Column(
                      children: [
                        _buildPriceRow(
                          'Tổng tiền món:',
                          '${NumberFormat('#,###').format((order['tongTienMon'] as num?)?.toInt() ?? 0)}đ',
                        ),
                        SizedBox(height: 8),
                        _buildPriceRow(
                          'Phí vận chuyển:',
                          '${NumberFormat('#,###').format((order['tienShip'] as num?)?.toInt() ?? 0)}đ',
                        ),
                        SizedBox(height: 12),
                        Divider(height: 1, color: Colors.grey[300]),
                        SizedBox(height: 12),
                        _buildPriceRow(
                          'Tổng thanh toán:',
                          '${NumberFormat('#,###').format((order['thanhTien'] as num?)?.toInt() ?? 0)}đ',
                          isTotal: true,
                        ),
                      ],
                    ),
                  ),

                  SizedBox(height: 24),

                  // Action buttons
                  _buildActionButtons(order, authProvider, orderIdentifier),

                  SizedBox(height: 8),
                ],
              ),
            ),
          ),
        ),
      );
    } catch (e) {
      print("❌ [OrderManagement] Lỗi hiển thị chi tiết: $e");
      _showSnackBar('Lỗi tải chi tiết đơn hàng', Colors.red);
    }
  }

  Widget _buildDetailRow(String label, String? value) {
    return Padding(
      padding: EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 100,
            child: Text(
              label,
              style: TextStyle(
                fontWeight: FontWeight.w500,
                fontSize: 14,
                color: Colors.grey[700],
              ),
            ),
          ),
          SizedBox(width: 8),
          Expanded(
            child: Text(
              value ?? 'Không có thông tin',
              style: TextStyle(fontSize: 14, color: Colors.grey[700]),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPriceRow(String label, String value, {bool isTotal = false}) {
    return Row(
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: isTotal ? 15 : 14,
            color: isTotal ? Colors.grey[800] : Colors.grey[600],
            fontWeight: isTotal ? FontWeight.w600 : FontWeight.normal,
          ),
        ),
        Spacer(),
        Text(
          value,
          style: TextStyle(
            fontSize: isTotal ? 18 : 15,
            fontWeight: FontWeight.bold,
            color: isTotal ? Colors.red : Colors.green[700],
          ),
        ),
      ],
    );
  }

  Future<void> _confirmOrder(dynamic orderIdentifier) async {
    await _updateOrderStatusBoth(orderIdentifier, 'dang_chuan_bi');
  }

  Future<void> _rejectOrder(dynamic orderIdentifier) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Từ chối đơn hàng'),
        content: Text('Bạn có chắc chắn muốn từ chối đơn hàng này?'),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text('Hủy'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text('Từ chối'),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
              foregroundColor: Colors.white,
            ),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      await _updateOrderStatusBoth(orderIdentifier, 'da_huy');
    }
  }

  Future<void> _startDelivery(dynamic orderIdentifier) async {
    final shippers = await _dbHelper.getUsersByRole('shipper');

    if (shippers.isEmpty) {
      _showSnackBar('⚠️ Không có shipper nào', Colors.orange);
      return;
    }

    await showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (context) => Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 40,
              height: 4,
              margin: EdgeInsets.only(top: 12, bottom: 16),
              decoration: BoxDecoration(
                color: Colors.grey[300],
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Padding(
              padding: EdgeInsets.symmetric(horizontal: 20),
              child: Row(
                children: [
                  Icon(Icons.delivery_dining, color: Colors.red),
                  SizedBox(width: 12),
                  Text(
                    'Chọn shipper giao hàng',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                ],
              ),
            ),
            SizedBox(height: 16),
            Container(
              height: 300,
              child: ListView.builder(
                padding: EdgeInsets.all(8),
                itemCount: shippers.length,
                itemBuilder: (context, index) {
                  final shipper = shippers[index];
                  return ListTile(
                    leading: CircleAvatar(
                      backgroundColor: Colors.blue[50],
                      child: Text(
                        (shipper['ten']?.toString()[0] ?? 'S').toUpperCase(),
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          color: Colors.blue,
                        ),
                      ),
                    ),
                    title: Text(
                      shipper['ten']?.toString() ?? 'Shipper',
                      style: TextStyle(fontWeight: FontWeight.w500),
                    ),
                    subtitle: Text(shipper['soDienThoai']?.toString() ?? ''),
                    trailing: ElevatedButton(
                      onPressed: () async {
                        Navigator.pop(context);
                        await _assignShipperBoth(
                          orderIdentifier,
                          shipper['id'],
                        );
                      },
                      child: Text('Chọn'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.red,
                        foregroundColor: Colors.white,
                        minimumSize: Size(60, 36),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _acceptOrder(dynamic orderIdentifier) async {
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final userId = await authProvider.getCurrentUserId();

    if (userId == null) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Nhận đơn hàng'),
        content: Text('Bạn có chắc chắn muốn nhận đơn hàng này?'),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text('Hủy'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text('Nhận đơn'),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.green,
              foregroundColor: Colors.white,
            ),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      await _assignShipperBoth(orderIdentifier, userId);
    }
  }

  Future<void> _completeDelivery(dynamic orderIdentifier) async {
    await _updateOrderStatusBoth(orderIdentifier, 'da_giao');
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
}
