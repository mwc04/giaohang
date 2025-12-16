import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../../providers/auth_provider.dart';
import '../../database/database_helper.dart';
import '../../screens/shipper/delivery_tracking_screen.dart';

class OrderHistoryScreen extends StatefulWidget {
  @override
  _OrderHistoryScreenState createState() => _OrderHistoryScreenState();
}

class _OrderHistoryScreenState extends State<OrderHistoryScreen> {
  final DatabaseHelper _dbHelper = DatabaseHelper();
  List<Map<String, dynamic>> _orders = [];
  bool _isLoading = true;
  String _selectedFilter =
      'all'; // all, pending, delivering, delivered, cancelled
  final Map<String, IconData> _statusIcons = {
    'cho_xac_nhan': Icons.access_time,
    'dang_chuan_bi': Icons.restaurant,
    'dang_giao': Icons.delivery_dining,
    'da_giao': Icons.check_circle,
    'da_huy': Icons.cancel,
  };

  @override
  void initState() {
    super.initState();
    _loadOrders();
  }

  Future<void> _loadOrders() async {
    setState(() => _isLoading = true);

    try {
      final authProvider = Provider.of<AuthProvider>(context, listen: false);
      final userId = await authProvider.getCurrentUserId();

      if (userId != null) {
        final allOrders = await _dbHelper.getUserOrders(userId);

        // Lọc đơn hàng theo trạng thái
        switch (_selectedFilter) {
          case 'pending':
            _orders = allOrders
                .where((order) => order['trangThai'] == 'cho_xac_nhan')
                .toList();
            break;
          case 'preparing':
            _orders = allOrders
                .where((order) => order['trangThai'] == 'dang_chuan_bi')
                .toList();
            break;
          case 'delivering':
            _orders = allOrders
                .where((order) => order['trangThai'] == 'dang_giao')
                .toList();
            break;
          case 'delivered':
            _orders = allOrders
                .where((order) => order['trangThai'] == 'da_giao')
                .toList();
            break;
          case 'cancelled':
            _orders = allOrders
                .where((order) => order['trangThai'] == 'da_huy')
                .toList();
            break;
          default:
            _orders = allOrders;
        }

        // Sắp xếp theo thời gian mới nhất
        _orders.sort((a, b) => b['ngayDat'].compareTo(a['ngayDat']));
      }
    } catch (e) {
      print('❌ Lỗi tải đơn hàng: $e');
    }

    setState(() => _isLoading = false);
  }

  String _getStatusText(String status) {
    switch (status) {
      case 'cho_xac_nhan':
        return 'Chờ xác nhận';
      case 'dang_chuan_bi':
        return 'Đang chuẩn bị';
      case 'dang_giao':
        return 'Đang giao hàng';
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
    return Scaffold(
      appBar: AppBar(
        title: Text('Lịch sử đơn hàng'),
        backgroundColor: Color(0xFFE53935),
        actions: [
          IconButton(
            icon: Icon(Icons.refresh),
            onPressed: _loadOrders,
            tooltip: 'Tải lại',
          ),
        ],
      ),
      body: Column(
        children: [
          // Filter buttons
          Container(
            padding: EdgeInsets.symmetric(vertical: 12, horizontal: 16),
            color: Colors.grey[50],
            child: Column(
              children: [
                Text(
                  'Lọc theo trạng thái:',
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    color: Colors.grey[700],
                  ),
                ),
                SizedBox(height: 8),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      _buildFilterChip('Tất cả', 'all'),
                      SizedBox(width: 6),
                      _buildFilterChip('Chờ xác nhận', 'pending'),
                      SizedBox(width: 6),
                      _buildFilterChip('Đang chuẩn bị', 'preparing'),
                      SizedBox(width: 6),
                      _buildFilterChip('Đang giao', 'delivering'),
                      SizedBox(width: 6),
                      _buildFilterChip('Đã giao', 'delivered'),
                      SizedBox(width: 6),
                      _buildFilterChip('Đã hủy', 'cancelled'),
                    ],
                  ),
                ),
              ],
            ),
          ),

          // Order count
          Container(
            padding: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            color: Colors.blue[50],
            child: Row(
              children: [
                Icon(Icons.shopping_bag, size: 16, color: Colors.blue),
                SizedBox(width: 8),
                Text(
                  'Tổng số đơn: ${_orders.length}',
                  style: TextStyle(
                    fontWeight: FontWeight.w500,
                    color: Colors.blue[700],
                  ),
                ),
                Spacer(),
                if (_orders.isNotEmpty)
                  Text(
                    'Tổng tiền: ${NumberFormat('#,###').format(_orders.map((o) => (o['thanhTien'] as num).toInt()).reduce((a, b) => a + b))}đ',
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      color: Color(0xFFE53935),
                    ),
                  ),
              ],
            ),
          ),

          // Orders list
          Expanded(
            child: _isLoading
                ? Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        CircularProgressIndicator(color: Color(0xFFE53935)),
                        SizedBox(height: 16),
                        Text(
                          'Đang tải đơn hàng...',
                          style: TextStyle(color: Colors.grey[600]),
                        ),
                      ],
                    ),
                  )
                : _orders.isEmpty
                ? _buildEmptyState()
                : RefreshIndicator(
                    color: Color(0xFFE53935),
                    onRefresh: _loadOrders,
                    child: ListView.builder(
                      padding: EdgeInsets.all(8),
                      itemCount: _orders.length,
                      itemBuilder: (context, index) {
                        final order = _orders[index];
                        return _buildOrderCard(order);
                      },
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.receipt_long, size: 100, color: Colors.grey[300]),
          SizedBox(height: 20),
          Text(
            'Chưa có đơn hàng nào',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w600,
              color: Colors.grey[500],
            ),
          ),
          SizedBox(height: 12),
          Text(
            'Hãy đặt hàng để xem lịch sử tại đây',
            style: TextStyle(color: Colors.grey[400]),
          ),
          SizedBox(height: 24),
          ElevatedButton.icon(
            icon: Icon(Icons.shopping_cart),
            label: Text('Đặt hàng ngay'),
            onPressed: () {
              Navigator.popUntil(context, (route) => route.isFirst);
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: Color(0xFFE53935),
              foregroundColor: Colors.white,
              padding: EdgeInsets.symmetric(horizontal: 24, vertical: 12),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFilterChip(String text, String value) {
    final isSelected = _selectedFilter == value;
    return FilterChip(
      label: Text(
        text,
        style: TextStyle(
          color: isSelected ? Colors.white : Colors.grey[700],
          fontSize: 12,
        ),
      ),
      selected: isSelected,
      onSelected: (selected) {
        if (selected) {
          setState(() => _selectedFilter = value);
          _loadOrders();
        }
      },
      selectedColor: Color(0xFFE53935),
      backgroundColor: Colors.white,
      shape: StadiumBorder(side: BorderSide(color: Colors.grey[300]!)),
      checkmarkColor: Colors.white,
    );
  }

  Widget _buildOrderCard(Map<String, dynamic> order) {
    final status = order['trangThai'];
    final canTrack = status == 'dang_giao';
    final canCancel = status == 'cho_xac_nhan';
    final isDelivered = status == 'da_giao';

    return Card(
      margin: EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: InkWell(
        onTap: () => _showOrderDetails(order),
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header with order number and status
              Row(
                children: [
                  Icon(
                    _statusIcons[status] ?? Icons.receipt,
                    size: 20,
                    color: _getStatusColor(status),
                  ),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Đơn hàng: ${order['maDon']}',
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 14,
                      ),
                    ),
                  ),
                  Container(
                    padding: EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                    decoration: BoxDecoration(
                      color: _getStatusColor(status).withOpacity(0.1),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: _getStatusColor(status).withOpacity(0.3),
                        width: 1,
                      ),
                    ),
                    child: Text(
                      _getStatusText(status),
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: _getStatusColor(status),
                      ),
                    ),
                  ),
                ],
              ),

              SizedBox(height: 12),

              // Order details
              _buildOrderDetail(
                Icons.calendar_today,
                _formatDateTime(order['ngayDat']),
              ),
              SizedBox(height: 6),
              _buildOrderDetail(
                Icons.location_on,
                order['diaChiGiao'] ?? 'Không có địa chỉ',
                maxLines: 2,
              ),
              SizedBox(height: 6),
              _buildOrderDetail(
                Icons.person,
                order['tenNguoiNhan'] ?? 'Không có tên',
              ),

              SizedBox(height: 12),

              // Total amount
              Container(
                padding: EdgeInsets.symmetric(vertical: 8, horizontal: 12),
                decoration: BoxDecoration(
                  color: Colors.grey[50],
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  children: [
                    Text(
                      'Tổng tiền:',
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        color: Colors.grey[700],
                      ),
                    ),
                    Spacer(),
                    Text(
                      '${NumberFormat('#,###').format((order['thanhTien'] as num).toInt())}đ',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                        color: Color(0xFFE53935),
                      ),
                    ),
                  ],
                ),
              ),

              SizedBox(height: 12),

              // Action buttons
              if (canTrack || canCancel || isDelivered)
                Row(
                  children: [
                    if (canCancel)
                      Expanded(
                        child: OutlinedButton.icon(
                          icon: Icon(Icons.cancel, size: 16),
                          label: Text('Hủy đơn'),
                          onPressed: () => _confirmCancelOrder(order),
                          style: OutlinedButton.styleFrom(
                            side: BorderSide(color: Colors.red),
                            foregroundColor: Colors.red,
                          ),
                        ),
                      ),
                    if (canCancel && canTrack) SizedBox(width: 8),
                    if (canTrack)
                      Expanded(
                        child: ElevatedButton.icon(
                          icon: Icon(Icons.map, size: 16),
                          label: Text('Theo dõi shipper'),
                          onPressed: () => _trackShipper(order),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.blue[600],
                            foregroundColor: Colors.white,
                          ),
                        ),
                      ),
                    if (isDelivered)
                      Expanded(
                        child: ElevatedButton.icon(
                          icon: Icon(Icons.rate_review, size: 16),
                          label: Text('Đánh giá'),
                          onPressed: () => _rateOrder(order),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.green,
                            foregroundColor: Colors.white,
                          ),
                        ),
                      ),
                  ],
                ),
            ],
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
            style: TextStyle(color: Colors.grey[600], fontSize: 13),
            maxLines: maxLines,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }

  String _formatDateTime(String dateString) {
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

  // 🚀 HÀM THEO DÕI SHIPPER
  Future<void> _trackShipper(Map<String, dynamic> order) async {
    print('🎯 Tracking shipper for order #${order['id']}');

    try {
      // Kiểm tra order ID
      final orderId = order['id'] as int?;
      if (orderId == null) {
        _showSnackBar('❌ Lỗi: Không tìm thấy ID đơn hàng', Colors.red);
        return;
      }

      // Kiểm tra shipper ID
      final shipperId = order['shipperId'] as int?;
      if (shipperId == null) {
        _showSnackBar('❌ Đơn hàng chưa có shipper', Colors.orange);
        return;
      }

      // Hiển thị loading
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (context) => AlertDialog(
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircularProgressIndicator(color: Color(0xFFE53935)),
              SizedBox(height: 16),
              Text('Đang tải thông tin theo dõi...'),
            ],
          ),
        ),
      );

      // Lấy thông tin shipper
      final shipperInfo = await _dbHelper.getUserById(shipperId);
      final authProvider = Provider.of<AuthProvider>(context, listen: false);
      final userId = await authProvider.getCurrentUserId();

      // Tạo order data
      final orderDataWithShipper = {
        ...order,
        'shipperName': shipperInfo?['ten'] ?? 'Shipper',
        'shipperPhone': shipperInfo?['soDienThoai'] ?? '',
        'userId': userId,
      };

      // Đóng dialog loading
      Navigator.pop(context);

      // Điều hướng đến màn hình tracking
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (context) => DeliveryTrackingScreen(
            orderId: orderId,
            shipperId: shipperId,
            userId: userId?.toString(),
            orderData: orderDataWithShipper,
          ),
        ),
      ).then((_) {
        _loadOrders(); // Refresh khi quay lại
      });
    } catch (e, stackTrace) {
      print('❌ Lỗi tracking shipper: $e');
      print('📌 Stack trace: $stackTrace');

      if (Navigator.canPop(context))
        Navigator.pop(context); // Đóng dialog nếu có

      _showSnackBar('❌ Lỗi: ${e.toString()}', Colors.red);
    }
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

  Future<void> _showOrderDetails(Map<String, dynamic> order) async {
    try {
      final orderItems = await _dbHelper.getOrderItems(order['id']);
      final shipperInfo = order['shipperId'] != null
          ? await _dbHelper.getUserById(order['shipperId'])
          : null;

      showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        builder: (context) => Container(
          padding: EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  margin: EdgeInsets.only(bottom: 20),
                  decoration: BoxDecoration(
                    color: Colors.grey[300],
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),

              Row(
                children: [
                  Icon(Icons.receipt_long, color: Color(0xFFE53935)),
                  SizedBox(width: 10),
                  Text(
                    'Chi tiết đơn hàng',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                ],
              ),

              SizedBox(height: 16),

              // Order info
              _buildDetailItem('Mã đơn:', order['maDon']),
              _buildDetailItem('Ngày đặt:', _formatDateTime(order['ngayDat'])),
              _buildDetailItem(
                'Trạng thái:',
                _getStatusText(order['trangThai']),
              ),
              _buildDetailItem('Người nhận:', order['tenNguoiNhan']),
              _buildDetailItem('Số điện thoại:', order['soDienThoaiNhan']),
              _buildDetailItem('Địa chỉ:', order['diaChiGiao']),

              // Shipper info
              if (shipperInfo != null) ...[
                SizedBox(height: 8),
                Container(
                  padding: EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.blue[50],
                    borderRadius: BorderRadius.circular(8),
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
                      Text('👤 ${shipperInfo['ten']}'),
                      Text('📞 ${shipperInfo['soDienThoai']}'),
                    ],
                  ),
                ),
              ],

              // Track button for delivering orders
              if (order['trangThai'] == 'dang_giao')
                Padding(
                  padding: EdgeInsets.symmetric(vertical: 12),
                  child: ElevatedButton.icon(
                    icon: Icon(Icons.map),
                    label: Text('Theo dõi vị trí shipper'),
                    onPressed: () {
                      Navigator.pop(context);
                      _trackShipper(order);
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.blue[600],
                      foregroundColor: Colors.white,
                      minimumSize: Size(double.infinity, 48),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  ),
                ),

              Divider(height: 24),

              // Order items
              Text(
                '📦 Sản phẩm đã đặt:',
                style: TextStyle(fontWeight: FontWeight.w600, fontSize: 16),
              ),

              SizedBox(height: 8),

              ...orderItems
                  .map(
                    (item) => Padding(
                      padding: EdgeInsets.only(bottom: 8),
                      child: Row(
                        children: [
                          Expanded(child: Text('• ${item['tenMon']}')),
                          Text(
                            'x${item['soLuong']}',
                            style: TextStyle(color: Colors.grey),
                          ),
                          SizedBox(width: 16),
                          Text(
                            '${NumberFormat('#,###').format((item['thanhTien'] as num).toInt())}đ',
                            style: TextStyle(fontWeight: FontWeight.w600),
                          ),
                        ],
                      ),
                    ),
                  )
                  .toList(),

              Divider(height: 24),

              // Total
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    '💰 Tổng tiền:',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                  ),
                  Text(
                    '${NumberFormat('#,###').format((order['thanhTien'] as num).toInt())}đ',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 18,
                      color: Color(0xFFE53935),
                    ),
                  ),
                ],
              ),

              SizedBox(height: 20),
            ],
          ),
        ),
      );
    } catch (e) {
      _showSnackBar('❌ Lỗi tải chi tiết: $e', Colors.red);
    }
  }

  Widget _buildDetailItem(String label, String? value) {
    return Padding(
      padding: EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 100,
            child: Text(label, style: TextStyle(fontWeight: FontWeight.w600)),
          ),
          SizedBox(width: 8),
          Expanded(
            child: Text(
              value ?? 'Không có thông tin',
              style: TextStyle(color: Colors.grey[700]),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _confirmCancelOrder(Map<String, dynamic> order) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Xác nhận hủy đơn'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.warning_amber, size: 48, color: Colors.orange),
            SizedBox(height: 16),
            Text(
              'Bạn có chắc chắn muốn hủy đơn hàng\n${order['maDon']}?',
              textAlign: TextAlign.center,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text('Không hủy'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text('Xác nhận hủy'),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
              foregroundColor: Colors.white,
            ),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      await _cancelOrder(order['id']);
    }
  }

  Future<void> _cancelOrder(int orderId) async {
    try {
      await _dbHelper.updateOrderStatus(orderId, 'da_huy');
      _showSnackBar('✅ Đã hủy đơn hàng thành công', Colors.green);
      _loadOrders();
    } catch (e) {
      _showSnackBar('❌ Hủy đơn hàng thất bại: $e', Colors.red);
    }
  }

  Future<void> _rateOrder(Map<String, dynamic> order) async {
    _showSnackBar('Tính năng đánh giá sẽ sớm có mặt', Colors.blue);
  }
}
