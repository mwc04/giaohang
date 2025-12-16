import 'package:flutter/material.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:provider/provider.dart';
import '../providers/auth_provider.dart';
import '../screens/customer/home_screen.dart';
import '../screens/customer/cart_screen.dart';
import '../screens/customer/order_history_screen.dart';
import '../screens/customer/profile_screen.dart';
import '../screens/admin/admin_home.dart';
import '../screens/admin/product_management.dart';
import '../screens/admin/order_management.dart';
import '../screens/shipper/shipper_home.dart';
import '../screens/shipper/delivery_screen.dart';
import '../screens/shipper/select_order_for_tracking.dart';

class AppMainScreen extends StatefulWidget {
  const AppMainScreen({super.key});

  @override
  State<AppMainScreen> createState() => _AppMainScreenState();
}

class _AppMainScreenState extends State<AppMainScreen> {
  int _currentIndex = 0;
  late List<Widget> _customerPages;
  late List<Widget> _adminPages;
  late List<Widget> _shipperPages;

  // Icons cho từng role
  final List<IconData> _customerIcons = [
    FontAwesomeIcons.house,
    FontAwesomeIcons.boxOpen,
    FontAwesomeIcons.shoppingCart,
    FontAwesomeIcons.solidCircleUser,
  ];

  final List<String> _customerLabels = [
    "Trang Chủ",
    "Đơn hàng",
    "Giỏ hàng",
    "Tài khoản",
  ];

  final List<IconData> _adminIcons = [
    FontAwesomeIcons.house,
    FontAwesomeIcons.boxes,
    FontAwesomeIcons.clipboardList,
    FontAwesomeIcons.solidCircleUser,
  ];

  final List<String> _adminLabels = [
    "Tổng quan",
    "Sản phẩm",
    "Đơn hàng",
    "Quản trị",
  ];

  final List<IconData> _shipperIcons = [
    FontAwesomeIcons.house,
    FontAwesomeIcons.truckFast,
    FontAwesomeIcons.mapLocationDot,
    FontAwesomeIcons.solidCircleUser,
  ];

  final List<String> _shipperLabels = [
    "Trang chủ",
    "Giao hàng",
    "Bản đồ",
    "Tài khoản",
  ];

  @override
  void initState() {
    super.initState();
    _initializePages();
  }

  void _initializePages() {
    // Pages cho Khách hàng
    _customerPages = [
      const HomeScreen(),
      OrderHistoryScreen(),
      const CartScreen(),
      const ProfileScreen(),
    ];

    // Pages cho Admin
    _adminPages = [
      const AdminHomeScreen(),
      const ProductManagementScreen(),
      OrderManagementScreen(),
      const ProfileScreen(),
    ];

    // Pages cho Shipper
    _shipperPages = [
      const ShipperHomeScreen(),
      DeliveryScreen(),
      SelectOrderForTracking(),
      const ProfileScreen(),
    ];
  }

  List<Widget> get _currentPages {
    final authProvider = context.read<AuthProvider>();

    if (authProvider.isAdmin) {
      return _adminPages;
    } else if (authProvider.isShipper) {
      return _shipperPages;
    } else {
      return _customerPages;
    }
  }

  List<IconData> get _currentIcons {
    final authProvider = context.read<AuthProvider>();

    if (authProvider.isAdmin) {
      return _adminIcons;
    } else if (authProvider.isShipper) {
      return _shipperIcons;
    } else {
      return _customerIcons;
    }
  }

  List<String> get _currentLabels {
    final authProvider = context.read<AuthProvider>();

    if (authProvider.isAdmin) {
      return _adminLabels;
    } else if (authProvider.isShipper) {
      return _shipperLabels;
    } else {
      return _customerLabels;
    }
  }

  String get _appBarTitle {
    final authProvider = context.read<AuthProvider>();
    final user = authProvider.user;

    if (authProvider.isAdmin) {
      return 'Quản trị ChomChom';
    } else if (authProvider.isShipper) {
      return 'Shipper: ${user?.ten ?? ""}';
    } else {
      return 'Chào ${user?.ten ?? "Khách"}';
    }
  }

  @override
  Widget build(BuildContext context) {
    final authProvider = context.watch<AuthProvider>();

    return Scaffold(
      appBar: AppBar(
        title: Text(_appBarTitle),
        actions: [
          if (authProvider.isAuthenticated) ...[
            IconButton(
              icon: const Icon(Icons.logout),
              onPressed: () {
                _showLogoutDialog(context);
              },
            ),
          ],
        ],
      ),
      body: _currentPages[_currentIndex],
      bottomNavigationBar: _buildBottomNavigationBar(),
    );
  }

  Widget _buildBottomNavigationBar() {
    return Container(
      padding: const EdgeInsets.only(top: 10, bottom: 20),
      decoration: BoxDecoration(
        color: Colors.white,
        boxShadow: [
          BoxShadow(
            color: Colors.black12,
            blurRadius: 5,
            offset: const Offset(0, -1),
          ),
        ],
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: List.generate(_currentIcons.length, (index) {
          final bool isSelected = _currentIndex == index;
          return GestureDetector(
            onTap: () => setState(() => _currentIndex = index),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 6,
                  ),
                  decoration: isSelected
                      ? BoxDecoration(
                          color: Colors.red.withOpacity(0.1),
                          borderRadius: BorderRadius.circular(15),
                        )
                      : null,
                  child: Icon(
                    _currentIcons[index],
                    size: 24,
                    color: isSelected ? Colors.red : Colors.grey[600],
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  _currentLabels[index],
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: isSelected
                        ? FontWeight.w600
                        : FontWeight.normal,
                    color: isSelected ? Colors.red : Colors.grey[600],
                  ),
                ),
              ],
            ),
          );
        }),
      ),
    );
  }

  void _showLogoutDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Đăng xuất'),
        content: const Text('Bạn có chắc chắn muốn đăng xuất?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Hủy'),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(context);
              context.read<AuthProvider>().logout();
            },
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            child: const Text('Đăng xuất'),
          ),
        ],
      ),
    );
  }
}
