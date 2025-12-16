import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../providers/auth_provider.dart';
import '../../database/database_helper.dart';
import 'delivery_tracking_screen.dart';

class SelectOrderForTracking extends StatefulWidget {
  @override
  _SelectOrderForTrackingState createState() => _SelectOrderForTrackingState();
}

class _SelectOrderForTrackingState extends State<SelectOrderForTracking> {
  final DatabaseHelper _dbHelper = DatabaseHelper();
  List<Map<String, dynamic>> _deliveringOrders = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadDeliveringOrders();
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
    }

    setState(() => _isLoading = false);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('Chọn đơn hàng để theo dõi')),
      body: _isLoading
          ? Center(child: CircularProgressIndicator())
          : _deliveringOrders.isEmpty
          ? Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.list_alt, size: 80, color: Colors.grey),
                  SizedBox(height: 20),
                  Text(
                    'Không có đơn hàng đang giao',
                    style: TextStyle(fontSize: 18, color: Colors.grey),
                  ),
                ],
              ),
            )
          : ListView.builder(
              itemCount: _deliveringOrders.length,
              itemBuilder: (context, index) {
                final order = _deliveringOrders[index];
                return Card(
                  margin: EdgeInsets.all(8),
                  child: ListTile(
                    leading: Icon(Icons.local_shipping, color: Colors.blue),
                    title: Text('Đơn hàng: ${order['maDon']}'),
                    subtitle: Text(
                      '${order['tenNguoiNhan']} - ${order['diaChiGiao']}',
                    ),
                    trailing: Icon(Icons.arrow_forward_ios),
                    onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) => DeliveryTrackingScreen(
                            orderId: order['id'],
                            orderData: order,
                          ),
                        ),
                      );
                    },
                  ),
                );
              },
            ),
    );
  }
}
