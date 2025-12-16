import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:geolocator/geolocator.dart';
import 'package:permission_handler/permission_handler.dart';
import '../../providers/auth_provider.dart';
import '../../database/database_helper.dart';
import 'package:intl/intl.dart';

class DeliveryScreen extends StatefulWidget {
  @override
  _DeliveryScreenState createState() => _DeliveryScreenState();
}

class _DeliveryScreenState extends State<DeliveryScreen> {
  final DatabaseHelper _dbHelper = DatabaseHelper();
  List<Map<String, dynamic>> _deliveringOrders = [];
  bool _isLoading = true;
  Position? _currentPosition;

  @override
  void initState() {
    super.initState();
    _loadDeliveringOrders();
    _getCurrentLocation();
  }

  Future<void> _loadDeliveringOrders() async {
    setState(() => _isLoading = true);

    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final userId = await authProvider.getCurrentUserId();

    if (userId != null) {
      final allOrders = await _dbHelper.getOrdersByShipper(userId);
      _deliveringOrders = allOrders
          .where((order) => order['trangThai'] == 'dang_giao')
          .toList();

      // Sắp xếp theo thời gian
      _deliveringOrders.sort((a, b) => b['ngayDat'].compareTo(a['ngayDat']));
    }

    setState(() => _isLoading = false);
  }

  Future<void> _getCurrentLocation() async {
    try {
      // Kiểm tra quyền
      final permission = await Permission.location.request();
      if (permission.isGranted) {
        final position = await Geolocator.getCurrentPosition(
          desiredAccuracy: LocationAccuracy.high,
        );
        setState(() => _currentPosition = position);
      }
    } catch (e) {
      print('Lỗi lấy vị trí: $e');
    }
  }

  Future<void> _updateOrderStatus(int orderId, String status) async {
    try {
      await _dbHelper.updateOrderStatus(orderId, status);

      if (status == 'da_giao') {
        // Gửi thông báo hoàn thành
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Đã hoàn thành giao hàng'),
            backgroundColor: Colors.green,
          ),
        );
      }

      _loadDeliveringOrders();
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Lỗi: $e'), backgroundColor: Colors.red),
      );
    }
  }

  Future<void> _updateLocation(int orderId) async {
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final userId = await authProvider.getCurrentUserId();

    if (userId == null || _currentPosition == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Không thể lấy vị trí hiện tại'),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }

    try {
      await _dbHelper.addTrackingLocation(
        orderId: orderId,
        shipperId: userId,
        latitude: _currentPosition!.latitude,
        longitude: _currentPosition!.longitude,
      );

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Đã cập nhật vị trí'),
          backgroundColor: Colors.green,
          duration: Duration(seconds: 1),
        ),
      );
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Lỗi cập nhật vị trí: $e'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  Future<void> _callCustomer(String phoneNumber) async {
    final url = 'tel:$phoneNumber';
    if (await canLaunch(url)) {
      await launch(url);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Không thể gọi số: $phoneNumber'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  Future<void> _openMap(String address, double? lat, double? lng) async {
    String url;

    if (lat != null && lng != null) {
      // Mở bản đồ với tọa độ
      url = 'https://www.google.com/maps/search/?api=1&query=$lat,$lng';
    } else {
      // Mở bản đồ với địa chỉ
      url =
          'https://www.google.com/maps/search/?api=1&query=${Uri.encodeFull(address)}';
    }

    if (await canLaunch(url)) {
      await launch(url);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Không thể mở bản đồ'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('Đơn hàng đang giao'),
        actions: [
          IconButton(
            icon: Icon(Icons.refresh),
            onPressed: () {
              _loadDeliveringOrders();
              _getCurrentLocation();
            },
          ),
          IconButton(
            icon: Icon(Icons.location_on),
            onPressed: _getCurrentLocation,
            tooltip: 'Lấy vị trí hiện tại',
          ),
        ],
      ),
      body: _isLoading
          ? Center(child: CircularProgressIndicator())
          : _deliveringOrders.isEmpty
          ? Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.delivery_dining, size: 80, color: Colors.grey),
                  SizedBox(height: 20),
                  Text(
                    'Không có đơn hàng đang giao',
                    style: TextStyle(fontSize: 18, color: Colors.grey),
                  ),
                  SizedBox(height: 10),
                  Text(
                    'Hãy nhận đơn hàng từ quản lý',
                    style: TextStyle(color: Colors.grey),
                  ),
                ],
              ),
            )
          : ListView.builder(
              itemCount: _deliveringOrders.length,
              itemBuilder: (context, index) {
                final order = _deliveringOrders[index];
                return _buildDeliveryCard(order);
              },
            ),
    );
  }

  Widget _buildDeliveryCard(Map<String, dynamic> order) {
    return Card(
      margin: EdgeInsets.all(8),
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
                  child: Text(
                    'Đơn hàng: ${order['maDon']}',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                  ),
                ),
                Chip(label: Text('Đang giao'), backgroundColor: Colors.orange),
              ],
            ),

            SizedBox(height: 12),

            // Customer info section
            _buildInfoSection(
              icon: Icons.person,
              title: 'Thông tin khách hàng',
              content: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${order['tenNguoiNhan']}',
                    style: TextStyle(fontWeight: FontWeight.w500),
                  ),
                  SizedBox(height: 4),
                  Row(
                    children: [
                      Expanded(child: Text(order['soDienThoaiNhan'])),
                      IconButton(
                        icon: Icon(Icons.phone, color: Colors.green),
                        onPressed: () =>
                            _callCustomer(order['soDienThoaiNhan']),
                        tooltip: 'Gọi cho khách',
                      ),
                    ],
                  ),
                ],
              ),
            ),

            SizedBox(height: 12),

            // Delivery address section
            _buildInfoSection(
              icon: Icons.location_on,
              title: 'Địa chỉ giao hàng',
              content: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(order['diaChiGiao']),
                  SizedBox(height: 8),
                  // ElevatedButton.icon(
                  //   icon: Icon(Icons.map, size: 16),
                  //   label: Text('Mở bản đồ'),
                  //   onPressed: () => _openMap(
                  //     order['diaChiGiao'],
                  //     order['diaChiLat'],
                  //     order['diaChiLng'],
                  //   ),
                  //   style: ElevatedButton.styleFrom(
                  //     backgroundColor: Colors.blue,
                  //     minimumSize: Size(double.infinity, 40),
                  //   ),
                  // ),
                ],
              ),
            ),

            SizedBox(height: 12),

            // Order info
            _buildInfoSection(
              icon: Icons.receipt,
              title: 'Thông tin đơn hàng',
              content: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('Ngày đặt:'),
                      Text(_formatDate(order['ngayDat'])),
                    ],
                  ),
                  SizedBox(height: 4),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('Tổng tiền:'),
                      Text(
                        '${NumberFormat('#,###').format((order['thanhTien'] as num).toInt())} VND',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          color: Colors.red,
                        ),
                      ),
                    ],
                  ),
                  if (order['ghiChu'] != null &&
                      order['ghiChu'].isNotEmpty) ...[
                    SizedBox(height: 8),
                    Text('Ghi chú: ${order['ghiChu']}'),
                  ],
                ],
              ),
            ),

            SizedBox(height: 16),

            // Action buttons
            Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    icon: Icon(
                      Icons.location_on_outlined,
                      size: 18,
                      color: Colors.white,
                    ),
                    label: Text(
                      'Cập nhật vị trí',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: Colors.white,
                      ),
                    ),
                    onPressed: () => _updateLocation(order['id']),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.blue,
                      padding: EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                      elevation: 2,
                    ),
                  ),
                ),

                SizedBox(width: 8),
                Expanded(
                  child: ElevatedButton.icon(
                    icon: Icon(
                      Icons.check_circle,
                      size: 18,
                      color: Colors.white,
                    ),
                    label: Text(
                      'Hoàn thành',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: Colors.white,
                      ),
                    ),
                    onPressed: () => _completeDeliveryDialog(order['id']),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.green,
                      padding: EdgeInsets.symmetric(vertical: 12),
                      elevation: 2,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  ),
                ),
              ],
            ),

            SizedBox(height: 8),

            ElevatedButton.icon(
              icon: Icon(Icons.cancel),
              label: Text('Gặp vấn đề'),
              onPressed: () => _showProblemDialog(order['id']),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.orange,
                minimumSize: Size(double.infinity, 40),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildInfoSection({
    required IconData icon,
    required String title,
    required Widget content,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, size: 20, color: Colors.blue),
            SizedBox(width: 8),
            Text(
              title,
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
            ),
          ],
        ),
        SizedBox(height: 8),
        Container(
          padding: EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Colors.grey[50],
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: Colors.grey),
          ),
          child: content,
        ),
      ],
    );
  }

  String _formatDate(String dateString) {
    try {
      final date = DateTime.parse(dateString);
      return '${date.day}/${date.month}/${date.year} ${date.hour}:${date.minute.toString().padLeft(2, '0')}';
    } catch (e) {
      return dateString;
    }
  }

  Future<void> _completeDeliveryDialog(int orderId) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Hoàn thành giao hàng'),
        content: Text('Bạn có chắc chắn đã giao hàng thành công cho khách?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text('Chưa'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text('Đã giao'),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.green),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      await _updateOrderStatus(orderId, 'da_giao');
    }
  }

  Future<void> _showProblemDialog(int orderId) async {
    final problemType = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Báo cáo vấn đề'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: Icon(Icons.person_off, color: Colors.orange),
              title: Text('Khách không nghe máy'),
              onTap: () => Navigator.pop(context, 'Khách không nghe máy'),
            ),
            ListTile(
              leading: Icon(Icons.location_off, color: Colors.orange),
              title: Text('Không tìm thấy địa chỉ'),
              onTap: () => Navigator.pop(context, 'Không tìm thấy địa chỉ'),
            ),
            ListTile(
              leading: Icon(Icons.money_off, color: Colors.orange),
              title: Text('Khách không thanh toán'),
              onTap: () => Navigator.pop(context, 'Khách không thanh toán'),
            ),
            ListTile(
              leading: Icon(Icons.cancel, color: Colors.red),
              title: Text('Khách hủy đơn'),
              onTap: () => Navigator.pop(context, 'Khách hủy đơn'),
            ),
            ListTile(
              leading: Icon(Icons.error, color: Colors.red),
              title: Text('Vấn đề khác'),
              onTap: () => _showOtherProblemDialog(orderId),
            ),
          ],
        ),
      ),
    );

    if (problemType != null && problemType != 'Vấn đề khác') {
      await _handleProblem(orderId, problemType);
    }
  }

  Future<void> _showOtherProblemDialog(int orderId) async {
    final TextEditingController controller = TextEditingController();

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: Text('Mô tả vấn đề'),
          content: TextField(
            controller: controller,
            decoration: InputDecoration(
              hintText: 'Nhập mô tả vấn đề...',
              border: OutlineInputBorder(),
            ),
            maxLines: 3,
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text('Hủy'),
            ),
            ElevatedButton(
              onPressed: () {
                if (controller.text.isNotEmpty) {
                  Navigator.pop(context, true);
                }
              },
              child: Text('Gửi'),
              style: ElevatedButton.styleFrom(backgroundColor: Colors.orange),
            ),
          ],
        );
      },
    );

    if (confirmed == true && controller.text.isNotEmpty) {
      await _handleProblem(orderId, controller.text);
    }
  }

  Future<void> _handleProblem(int orderId, String problem) async {
    try {
      // Có thể lưu vấn đề vào database hoặc gửi thông báo cho admin
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Đã báo cáo vấn đề: $problem'),
          backgroundColor: Colors.orange,
        ),
      );

      // Tạm thời hủy đơn nếu là vấn đề nghiêm trọng
      if (problem.contains('hủy') || problem.contains('không thanh toán')) {
        await _dbHelper.updateOrderStatus(orderId, 'da_huy');
        _loadDeliveringOrders();
      }
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Lỗi: $e'), backgroundColor: Colors.red),
      );
    }
  }
}
