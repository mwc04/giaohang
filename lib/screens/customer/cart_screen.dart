// import 'dart:io';
// import 'package:flutter/material.dart';
// import 'package:provider/provider.dart';
// import 'package:google_places_flutter/google_places_flutter.dart';
// import 'package:google_places_flutter/model/prediction.dart';
// import '../../models/product_model.dart';
// import '../../providers/cart_provider.dart';
// import '../../providers/auth_provider.dart';
// import '../../database/database_helper.dart';
// import '../app_main_screen.dart';

// class CartScreen extends StatefulWidget {
//   const CartScreen({super.key});

//   @override
//   State<CartScreen> createState() => _CartScreenState();
// }

// class _CartScreenState extends State<CartScreen> {
//   final DatabaseHelper _dbHelper = DatabaseHelper();
//   bool _isProcessingOrder = false;
//   final TextEditingController _nameController = TextEditingController();
//   final TextEditingController _phoneController = TextEditingController();
//   final TextEditingController _addressController = TextEditingController();
//   final TextEditingController _notesController = TextEditingController();

//   // Coordinates và place data
//   double? _deliveryLat;
//   double? _deliveryLng;
//   String? _placeId;

//   // Google Places API key - THAY BẰNG KEY THẬT CỦA BẠN
//   static const String _googleApiKey = 'AIzaSyAQldkpV7_KVcIIF_-bA4hlK7-SdGmcu0M';

//   @override
//   void initState() {
//     super.initState();
//     _initializeUserInfo();
//   }

//   @override
//   void dispose() {
//     _nameController.dispose();
//     _phoneController.dispose();
//     _addressController.dispose();
//     _notesController.dispose();
//     super.dispose();
//   }

//   Future<void> _initializeUserInfo() async {
//     try {
//       final authProvider = context.read<AuthProvider>();
//       final user = authProvider.user;
//       if (user != null) {
//         _nameController.text = user.ten;
//         _phoneController.text = user.soDienThoai;
//         _addressController.text = user.diaChi ?? '';
//       }
//     } catch (e) {
//       print('Error initializing user info: $e');
//     }
//   }

//   @override
//   Widget build(BuildContext context) {
//     final cartProvider = context.watch<CartProvider>();
//     final authProvider = context.watch<AuthProvider>();
//     final cartItems = cartProvider.cartItems;

//     return Scaffold(
//       appBar: AppBar(
//         title: const Text('Giỏ hàng'),
//         centerTitle: true,
//         actions: [
//           if (cartItems.isNotEmpty)
//             IconButton(
//               icon: const Icon(Icons.delete_sweep),
//               onPressed: () => _showClearCartDialog(cartProvider, authProvider),
//               tooltip: 'Xóa tất cả',
//             ),
//         ],
//       ),
//       body: Column(
//         children: [
//           Container(
//             padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
//             decoration: BoxDecoration(
//               color: Colors.red[50],
//               border: Border(
//                 bottom: BorderSide(color: Colors.grey[300]!, width: 0.5),
//               ),
//             ),
//             child: Row(
//               mainAxisAlignment: MainAxisAlignment.spaceBetween,
//               children: [
//                 Column(
//                   crossAxisAlignment: CrossAxisAlignment.start,
//                   children: [
//                     Text(
//                       'Tổng số món: ${cartProvider.totalItems}',
//                       style: const TextStyle(
//                         fontSize: 14,
//                         fontWeight: FontWeight.w500,
//                       ),
//                     ),
//                     const SizedBox(height: 2),
//                     Text(
//                       'Tổng tiền: ${cartProvider.formattedTotalAmount}',
//                       style: const TextStyle(
//                         fontSize: 16,
//                         fontWeight: FontWeight.bold,
//                         color: Colors.red,
//                       ),
//                     ),
//                   ],
//                 ),
//                 if (cartItems.isNotEmpty)
//                   ElevatedButton(
//                     onPressed: _isProcessingOrder
//                         ? null
//                         : () =>
//                               _placeOrder(context, cartProvider, authProvider),
//                     style: ElevatedButton.styleFrom(
//                       backgroundColor: Colors.red,
//                       foregroundColor: Colors.white,
//                       padding: const EdgeInsets.symmetric(
//                         horizontal: 24,
//                         vertical: 10,
//                       ),
//                       shape: RoundedRectangleBorder(
//                         borderRadius: BorderRadius.circular(20),
//                       ),
//                     ),
//                     child: _isProcessingOrder
//                         ? const SizedBox(
//                             width: 20,
//                             height: 20,
//                             child: CircularProgressIndicator(
//                               strokeWidth: 2,
//                               color: Colors.white,
//                             ),
//                           )
//                         : const Text(
//                             'Đặt hàng',
//                             style: TextStyle(fontWeight: FontWeight.bold),
//                           ),
//                   ),
//               ],
//             ),
//           ),

//           Expanded(
//             child: cartItems.isEmpty
//                 ? _buildEmptyCart()
//                 : ListView.builder(
//                     padding: const EdgeInsets.only(bottom: 80),
//                     itemCount: cartItems.length,
//                     itemBuilder: (context, index) {
//                       final item = cartItems[index];
//                       return _buildCartItem(item, cartProvider);
//                     },
//                   ),
//           ),
//         ],
//       ),
//     );
//   }

//   Widget _buildEmptyCart() {
//     return Center(
//       child: Column(
//         mainAxisAlignment: MainAxisAlignment.center,
//         children: [
//           Icon(Icons.shopping_cart_outlined, size: 80, color: Colors.grey[400]),
//           const SizedBox(height: 20),
//           const Text(
//             'Giỏ hàng của bạn đang trống',
//             style: TextStyle(
//               fontSize: 18,
//               fontWeight: FontWeight.w500,
//               color: Colors.grey,
//             ),
//           ),
//           const SizedBox(height: 8),
//           Text(
//             'Hãy thêm sản phẩm vào giỏ hàng',
//             style: TextStyle(fontSize: 14, color: Colors.grey[600]),
//           ),
//           const SizedBox(height: 20),
//           ElevatedButton.icon(
//             onPressed: () {
//               Navigator.pushAndRemoveUntil(
//                 context,
//                 MaterialPageRoute(builder: (context) => AppMainScreen()),
//                 (Route<dynamic> route) => false,
//               );
//             },
//             icon: const Icon(Icons.shopping_bag_outlined),
//             label: const Text('Tiếp tục mua sắm'),
//             style: ElevatedButton.styleFrom(
//               backgroundColor: Colors.red,
//               foregroundColor: Colors.white,
//               padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
//             ),
//           ),
//         ],
//       ),
//     );
//   }

//   Widget _buildCartItem(CartItem item, CartProvider cartProvider) {
//     return Card(
//       margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
//       elevation: 1,
//       child: Padding(
//         padding: const EdgeInsets.all(12),
//         child: Row(
//           crossAxisAlignment: CrossAxisAlignment.start,
//           children: [
//             _buildProductImage(item.product),
//             const SizedBox(width: 12),

//             Expanded(
//               child: Column(
//                 crossAxisAlignment: CrossAxisAlignment.start,
//                 children: [
//                   Text(
//                     item.product.tenMon,
//                     style: const TextStyle(
//                       fontSize: 16,
//                       fontWeight: FontWeight.w600,
//                     ),
//                     maxLines: 2,
//                     overflow: TextOverflow.ellipsis,
//                   ),
//                   const SizedBox(height: 4),
//                   Text(
//                     item.product.formattedPrice,
//                     style: const TextStyle(
//                       color: Colors.red,
//                       fontWeight: FontWeight.bold,
//                     ),
//                   ),
//                   const SizedBox(height: 8),

//                   Row(
//                     mainAxisAlignment: MainAxisAlignment.spaceBetween,
//                     children: [
//                       Container(
//                         decoration: BoxDecoration(
//                           color: Colors.grey[50],
//                           borderRadius: BorderRadius.circular(20),
//                           border: Border.all(color: Colors.grey[300]!),
//                         ),
//                         child: Row(
//                           children: [
//                             IconButton(
//                               icon: const Icon(Icons.remove, size: 18),
//                               onPressed: item.quantity > 1
//                                   ? () => cartProvider.updateQuantity(
//                                       item.product,
//                                       item.quantity - 1,
//                                     )
//                                   : null,
//                               padding: EdgeInsets.zero,
//                               constraints: const BoxConstraints(
//                                 minWidth: 36,
//                                 minHeight: 36,
//                               ),
//                               color: item.quantity > 1
//                                   ? Colors.red
//                                   : Colors.grey,
//                             ),

//                             Container(
//                               padding: const EdgeInsets.symmetric(
//                                 horizontal: 12,
//                               ),
//                               child: Text(
//                                 item.quantity.toString(),
//                                 style: const TextStyle(
//                                   fontSize: 16,
//                                   fontWeight: FontWeight.w600,
//                                 ),
//                               ),
//                             ),

//                             IconButton(
//                               icon: const Icon(Icons.add, size: 18),
//                               onPressed: () => cartProvider.updateQuantity(
//                                 item.product,
//                                 item.quantity + 1,
//                               ),
//                               padding: EdgeInsets.zero,
//                               constraints: const BoxConstraints(
//                                 minWidth: 36,
//                                 minHeight: 36,
//                               ),
//                               color: Colors.red,
//                             ),
//                           ],
//                         ),
//                       ),

//                       Column(
//                         crossAxisAlignment: CrossAxisAlignment.end,
//                         children: [
//                           Text(
//                             _formatPrice(item.subtotal),
//                             style: const TextStyle(
//                               fontSize: 16,
//                               fontWeight: FontWeight.bold,
//                               color: Colors.red,
//                             ),
//                           ),
//                           const SizedBox(height: 4),
//                           TextButton.icon(
//                             onPressed: () => _removeItemDialog(
//                               context,
//                               item.product,
//                               cartProvider,
//                             ),
//                             icon: const Icon(Icons.delete_outline, size: 16),
//                             label: const Text('Xóa'),
//                             style: TextButton.styleFrom(
//                               foregroundColor: Colors.grey[600],
//                               padding: EdgeInsets.zero,
//                             ),
//                           ),
//                         ],
//                       ),
//                     ],
//                   ),
//                 ],
//               ),
//             ),
//           ],
//         ),
//       ),
//     );
//   }

//   Widget _buildProductImage(Product product) {
//     return Container(
//       width: 80,
//       height: 80,
//       decoration: BoxDecoration(
//         color: Colors.grey[100],
//         borderRadius: BorderRadius.circular(8),
//         border: Border.all(color: Colors.grey[300]!),
//       ),
//       child: ClipRRect(
//         borderRadius: BorderRadius.circular(8),
//         child: _buildImageContent(product),
//       ),
//     );
//   }

//   Widget _buildImageContent(Product product) {
//     if (product.anhMon != null && product.anhMon!.isNotEmpty) {
//       try {
//         return Image(
//           image: _getImageProvider(product.anhMon!),
//           fit: BoxFit.cover,
//           width: 80,
//           height: 80,
//           errorBuilder: (context, error, stackTrace) {
//             return _buildPlaceholderIcon();
//           },
//         );
//       } catch (e) {
//         return _buildPlaceholderIcon();
//       }
//     } else {
//       return _buildPlaceholderIcon();
//     }
//   }

//   ImageProvider _getImageProvider(String imagePath) {
//     if (imagePath.startsWith('http')) {
//       return NetworkImage(imagePath);
//     } else if (imagePath.startsWith('/') || imagePath.startsWith('file:')) {
//       return FileImage(File(imagePath));
//     } else {
//       return AssetImage(imagePath);
//     }
//   }

//   Widget _buildPlaceholderIcon() {
//     return Container(
//       color: Colors.grey[100],
//       child: const Center(
//         child: Icon(Icons.fastfood_outlined, color: Colors.grey, size: 35),
//       ),
//     );
//   }

//   Future<void> _removeItemDialog(
//     BuildContext context,
//     Product product,
//     CartProvider cartProvider,
//   ) async {
//     final confirmed = await showDialog<bool>(
//       context: context,
//       builder: (context) => AlertDialog(
//         title: const Text('Xác nhận xóa'),
//         content: Text(
//           'Bạn có chắc muốn xóa "${product.tenMon}" khỏi giỏ hàng?',
//         ),
//         actions: [
//           TextButton(
//             onPressed: () => Navigator.pop(context, false),
//             child: const Text('Hủy'),
//           ),
//           ElevatedButton(
//             onPressed: () => Navigator.pop(context, true),
//             style: ElevatedButton.styleFrom(
//               backgroundColor: Colors.red,
//               foregroundColor: Colors.white,
//             ),
//             child: const Text('Xóa'),
//           ),
//         ],
//       ),
//     );

//     if (confirmed == true) {
//       cartProvider.removeFromCart(product);
//       _showSnackBar('Đã xóa "${product.tenMon}" khỏi giỏ hàng', Colors.green);
//     }
//   }

//   Future<void> _showClearCartDialog(
//     CartProvider cartProvider,
//     AuthProvider authProvider,
//   ) async {
//     final confirmed = await showDialog<bool>(
//       context: context,
//       builder: (context) => AlertDialog(
//         title: const Text('Xác nhận xóa tất cả'),
//         content: const Text(
//           'Bạn có chắc muốn xóa tất cả sản phẩm khỏi giỏ hàng?',
//         ),
//         actions: [
//           TextButton(
//             onPressed: () => Navigator.pop(context, false),
//             child: const Text('Hủy'),
//           ),
//           ElevatedButton(
//             onPressed: () => Navigator.pop(context, true),
//             style: ElevatedButton.styleFrom(
//               backgroundColor: Colors.red,
//               foregroundColor: Colors.white,
//             ),
//             child: const Text('Xóa tất cả'),
//           ),
//         ],
//       ),
//     );

//     if (confirmed == true) {
//       try {
//         final actualUserId = await authProvider.getCurrentUserId();
//         if (actualUserId != null) {
//           await _dbHelper.clearCart(actualUserId);
//         }
//       } catch (e) {
//         print('Error clearing cart from DB: $e');
//       }

//       cartProvider.clearCart();
//       _showSnackBar('Đã xóa tất cả sản phẩm khỏi giỏ hàng', Colors.green);
//     }
//   }

//   Future<void> _showAddressSearchDialog(BuildContext context) async {
//     await showDialog(
//       context: context,
//       builder: (context) {
//         return AlertDialog(
//           title: const Text('Tìm địa chỉ giao hàng'),
//           content: SizedBox(
//             width: double.maxFinite,
//             height: 450,
//             child: GooglePlaceAutoCompleteTextField(
//               textEditingController: TextEditingController(),
//               googleAPIKey: _googleApiKey,
//               inputDecoration: const InputDecoration(
//                 hintText: 'Nhập địa chỉ...',
//                 prefixIcon: Icon(Icons.search),
//                 border: OutlineInputBorder(),
//               ),
//               debounceTime: 800,
//               countries: const ['vn'], // Giới hạn tìm kiếm ở Việt Nam
//               isLatLngRequired: true,
//               getPlaceDetailWithLatLng: (Prediction prediction) {
//                 if (prediction.lat != null && prediction.lng != null) {
//                   setState(() {
//                     _addressController.text = prediction.description ?? '';
//                     _deliveryLat = double.tryParse(prediction.lat!);
//                     _deliveryLng = double.tryParse(prediction.lng!);
//                     _placeId = prediction.placeId;
//                   });
//                   Navigator.pop(context);
//                   _showSnackBar('✅ Đã chọn địa chỉ', Colors.green);
//                 }
//               },
//               itemClick: (Prediction prediction) {},
//               itemBuilder: (context, index, Prediction prediction) {
//                 return Container(
//                   padding: const EdgeInsets.all(10),
//                   child: Row(
//                     children: [
//                       const Icon(
//                         Icons.location_on,
//                         color: Colors.blue,
//                         size: 24,
//                       ),
//                       const SizedBox(width: 12),
//                       Expanded(
//                         child: Column(
//                           crossAxisAlignment: CrossAxisAlignment.start,
//                           children: [
//                             Text(
//                               prediction.structuredFormatting?.mainText ??
//                                   prediction.description ??
//                                   'Địa chỉ',
//                               style: const TextStyle(
//                                 fontWeight: FontWeight.w500,
//                                 fontSize: 14,
//                               ),
//                               maxLines: 1,
//                               overflow: TextOverflow.ellipsis,
//                             ),
//                             if (prediction
//                                     .structuredFormatting
//                                     ?.secondaryText !=
//                                 null)
//                               Padding(
//                                 padding: const EdgeInsets.only(top: 2),
//                                 child: Text(
//                                   prediction
//                                       .structuredFormatting!
//                                       .secondaryText!,
//                                   style: TextStyle(
//                                     fontSize: 12,
//                                     color: Colors.grey[600],
//                                   ),
//                                   maxLines: 2,
//                                   overflow: TextOverflow.ellipsis,
//                                 ),
//                               ),
//                           ],
//                         ),
//                       ),
//                     ],
//                   ),
//                 );
//               },
//               seperatedBuilder: const Divider(height: 1, color: Colors.grey),
//               containerHorizontalPadding: 0,
//               containerVerticalPadding: 0,
//             ),
//           ),
//           actions: [
//             TextButton(
//               onPressed: () => Navigator.pop(context),
//               child: const Text('Hủy'),
//             ),
//           ],
//         );
//       },
//     );
//   }

//   // ============ DELIVERY INFO DIALOG ============

//   Future<Map<String, String>?> _showDeliveryInfoDialog(
//     BuildContext context,
//     dynamic user,
//   ) async {
//     _nameController.text = user.ten;
//     _phoneController.text = user.soDienThoai;
//     _addressController.text = user.diaChi ?? '';
//     _notesController.clear();

//     return await showDialog<Map<String, String>>(
//       context: context,
//       builder: (context) => AlertDialog(
//         title: const Text('Thông tin giao hàng'),
//         content: SingleChildScrollView(
//           child: Column(
//             mainAxisSize: MainAxisSize.min,
//             children: [
//               TextField(
//                 controller: _nameController,
//                 decoration: const InputDecoration(
//                   labelText: 'Tên người nhận *',
//                   border: OutlineInputBorder(),
//                   prefixIcon: Icon(Icons.person),
//                 ),
//               ),
//               const SizedBox(height: 12),
//               TextField(
//                 controller: _phoneController,
//                 decoration: const InputDecoration(
//                   labelText: 'Số điện thoại *',
//                   border: OutlineInputBorder(),
//                   prefixIcon: Icon(Icons.phone),
//                 ),
//                 keyboardType: TextInputType.phone,
//               ),
//               const SizedBox(height: 12),
//               TextFormField(
//                 controller: _addressController,
//                 decoration: InputDecoration(
//                   labelText: 'Địa chỉ giao hàng *',
//                   border: const OutlineInputBorder(),
//                   prefixIcon: const Icon(Icons.location_on),
//                   suffixIcon: IconButton(
//                     icon: const Icon(Icons.search),
//                     onPressed: () => _showAddressSearchDialog(context),
//                     tooltip: 'Tìm địa chỉ trên Google Maps',
//                   ),
//                   hintText: 'Nhập địa chỉ hoặc bấm 🔍 để tìm',
//                 ),
//                 maxLines: 3,
//                 readOnly: false,
//               ),
//               const SizedBox(height: 12),
//               TextField(
//                 controller: _notesController,
//                 decoration: const InputDecoration(
//                   labelText: 'Ghi chú (không bắt buộc)',
//                   border: OutlineInputBorder(),
//                   prefixIcon: Icon(Icons.note),
//                 ),
//                 maxLines: 2,
//               ),
//               if (_deliveryLat != null && _deliveryLng != null)
//                 Padding(
//                   padding: const EdgeInsets.only(top: 8),
//                   child: Row(
//                     children: [
//                       const Icon(
//                         Icons.location_pin,
//                         size: 14,
//                         color: Colors.green,
//                       ),
//                       const SizedBox(width: 4),
//                       Text(
//                         '✅ Địa chỉ đã được định vị trên bản đồ',
//                         style: TextStyle(
//                           fontSize: 12,
//                           color: Colors.green[700],
//                         ),
//                       ),
//                     ],
//                   ),
//                 ),
//             ],
//           ),
//         ),
//         actions: [
//           TextButton(
//             onPressed: () => Navigator.pop(context),
//             child: const Text('Hủy'),
//           ),
//           ElevatedButton(
//             onPressed: () {
//               if (_nameController.text.isEmpty) {
//                 _showSnackBar('Vui lòng nhập tên người nhận', Colors.red);
//                 return;
//               }
//               if (_phoneController.text.isEmpty) {
//                 _showSnackBar('Vui lòng nhập số điện thoại', Colors.red);
//                 return;
//               }
//               if (_addressController.text.isEmpty) {
//                 _showSnackBar('Vui lòng nhập địa chỉ giao hàng', Colors.red);
//                 return;
//               }

//               Navigator.pop(context, {
//                 'name': _nameController.text,
//                 'phone': _phoneController.text,
//                 'address': _addressController.text,
//                 'notes': _notesController.text,
//               });
//             },
//             style: ElevatedButton.styleFrom(
//               backgroundColor: Colors.red,
//               foregroundColor: Colors.white,
//             ),
//             child: const Text('Xác nhận'),
//           ),
//         ],
//       ),
//     );
//   }

//   // ============ ORDER PLACING ============
//   Future<void> _placeOrder(
//     BuildContext context,
//     CartProvider cartProvider,
//     AuthProvider authProvider,
//   ) async {
//     final user = authProvider.user;

//     if (user == null) {
//       _showSnackBar('Vui lòng đăng nhập để đặt hàng', Colors.red);
//       return;
//     }

//     if (cartProvider.cartItems.isEmpty) {
//       _showSnackBar('Giỏ hàng trống', Colors.red);
//       return;
//     }

//     final actualUserId = await authProvider.getCurrentUserId();
//     if (actualUserId == null) {
//       _showSnackBar('Không thể xác định người dùng', Colors.red);
//       return;
//     }

//     final deliveryInfo = await _showDeliveryInfoDialog(context, user);
//     if (deliveryInfo == null) return;

//     setState(() => _isProcessingOrder = true);

//     try {
//       final orderCode = 'DH${DateTime.now().millisecondsSinceEpoch}';
//       final totalAmount = cartProvider.totalAmount;
//       final shippingFee = 15000.0;
//       final finalAmount = totalAmount + shippingFee;

//       final db = await _dbHelper.database;
//       final orderId = await db.insert('DonHang', {
//         'maDon': orderCode,
//         'nguoiDungId': actualUserId,
//         'tenNguoiNhan': deliveryInfo['name'],
//         'soDienThoaiNhan': deliveryInfo['phone'],
//         'diaChiGiao': deliveryInfo['address'],
//         'diaChiLat': _deliveryLat,
//         'diaChiLng': _deliveryLng,
//         'tongTienMon': totalAmount,
//         'tienShip': shippingFee,
//         'thanhTien': finalAmount,
//         'phuongThucTT': 'tien_mat',
//         'trangThai': 'cho_xac_nhan',
//         'ghiChu': deliveryInfo['notes'],
//         'ngayDat': DateTime.now().toIso8601String(),
//       });

//       for (var item in cartProvider.cartItems) {
//         await db.insert('ChiTietDonHang', {
//           'donHangId': orderId,
//           'monId': item.product.id,
//           'soLuong': item.quantity,
//           'donGia': item.product.gia,
//           'thanhTien': item.subtotal,
//         });
//       }

//       cartProvider.clearCart();
//       await _dbHelper.clearCart(actualUserId);

//       setState(() => _isProcessingOrder = false);

//       await _showOrderSuccessDialog(
//         context,
//         orderCode,
//         finalAmount,
//         deliveryInfo['phone'] ?? '',
//       );
//     } catch (e) {
//       setState(() => _isProcessingOrder = false);
//       print('❌ ERROR PLACING ORDER: $e');
//       _showSnackBar('Đặt hàng thất bại: ${e.toString()}', Colors.red);
//     }
//   }

//   Future<void> _showOrderSuccessDialog(
//     BuildContext context,
//     String orderCode,
//     double totalAmount,
//     String phone,
//   ) async {
//     await showDialog(
//       context: context,
//       barrierDismissible: false,
//       builder: (context) => AlertDialog(
//         title: const Row(
//           children: [
//             Icon(Icons.check_circle, color: Colors.green),
//             SizedBox(width: 8),
//             Text(
//               'Đơn hàng của bạn  đang được xử lý!',
//               style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
//             ),
//           ],
//         ),
//         content: Column(
//           mainAxisSize: MainAxisSize.min,
//           crossAxisAlignment: CrossAxisAlignment.start,
//           children: [
//             const Text('Cảm ơn bạn đã đặt hàng!'),
//             const SizedBox(height: 12),
//             Text('📦 Mã đơn hàng: $orderCode'),
//             const SizedBox(height: 8),
//             Text('💰 Tổng tiền: ${_formatPrice(totalAmount)}'),
//             const SizedBox(height: 8),
//             Text('📱 Số điện thoại: $phone'),
//             if (_deliveryLat != null && _deliveryLng != null)
//               Padding(
//                 padding: const EdgeInsets.only(top: 8),
//                 child: Row(
//                   children: [
//                     const Icon(
//                       Icons.location_pin,
//                       size: 14,
//                       color: Colors.green,
//                     ),
//                     const SizedBox(width: 4),
//                     Text(
//                       '📍 Địa chỉ đã được định vị chính xác',
//                       style: TextStyle(fontSize: 12, color: Colors.green[700]),
//                     ),
//                   ],
//                 ),
//               ),
//             const SizedBox(height: 16),
//             Container(
//               padding: const EdgeInsets.all(12),
//               decoration: BoxDecoration(
//                 color: Colors.blue[50],
//                 borderRadius: BorderRadius.circular(8),
//               ),
//               child: const Text(
//                 'Đơn hàng của bạn đang chờ xác nhận. '
//                 'Chúng tôi sẽ liên hệ với bạn sớm nhất. '
//                 'Bạn có thể theo dõi đơn hàng trong mục "Lịch sử đơn hàng".',
//                 style: TextStyle(fontSize: 12),
//               ),
//             ),
//           ],
//         ),
//         actions: [
//           TextButton(
//             onPressed: () {
//               Navigator.pop(context);
//               Navigator.pushAndRemoveUntil(
//                 context,
//                 MaterialPageRoute(builder: (context) => AppMainScreen()),
//                 (Route<dynamic> route) => false,
//               );
//             },
//             child: const Text('Tiếp tục mua sắm'),
//           ),
//           ElevatedButton(
//             onPressed: () {
//               Navigator.pop(context);
//               // TODO: Điều hướng đến trang lịch sử đơn hàng
//             },
//             child: const Text('Xem đơn hàng'),
//           ),
//         ],
//       ),
//     );
//   }

//   void _showSnackBar(String message, Color color) {
//     ScaffoldMessenger.of(context).showSnackBar(
//       SnackBar(
//         content: Text(message),
//         backgroundColor: color,
//         duration: const Duration(seconds: 3),
//       ),
//     );
//   }

//   String _formatPrice(double price) {
//     return '${price.toStringAsFixed(0).replaceAllMapped(RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'), (Match m) => '${m[1]},')}đ';
//   }
// }
import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:google_places_flutter/google_places_flutter.dart';
import 'package:google_places_flutter/model/prediction.dart';
import 'package:geolocator/geolocator.dart';
import 'package:permission_handler/permission_handler.dart';
import '../../models/product_model.dart';
import '../../models/address_model.dart';
import '../../providers/cart_provider.dart';
import '../../providers/auth_provider.dart';
import '../../database/database_helper.dart';
import '../../widgets/address_search_field.dart';
import '../../services/nominatim_service.dart';
import '../../database/database_firebase.dart';
import '../app_main_screen.dart';

class CartScreen extends StatefulWidget {
  const CartScreen({super.key});

  @override
  State<CartScreen> createState() => _CartScreenState();
}

class _CartScreenState extends State<CartScreen> {
  final DatabaseHelper _dbHelper = DatabaseHelper();
  final DatabaseFirebase _dbFirebase = DatabaseFirebase();
  bool _isProcessingOrder = false;
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _phoneController = TextEditingController();
  final TextEditingController _addressController = TextEditingController();
  final TextEditingController _notesController = TextEditingController();

  // Coordinates và place data
  double? _deliveryLat;
  double? _deliveryLng;
  String? _placeId;
  Address? _selectedAddress;

  // Services
  final NominatimService _nominatimService = NominatimService();

  // Location state
  bool _isLoadingCurrentLocation = false;
  String _locationStatus = '';
  Position? _currentPosition;

  // Google Places API key
  static const String _googleApiKey = 'YOUR_GOOGLE_API_KEY_HERE';

  @override
  void initState() {
    super.initState();
    _initializeUserInfo();
    _checkLocationPermission();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    _addressController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  Future<void> _initializeUserInfo() async {
    try {
      final authProvider = context.read<AuthProvider>();
      final user = authProvider.user;
      if (user != null) {
        _nameController.text = user.ten;
        _phoneController.text = user.soDienThoai;
        _addressController.text = user.diaChi ?? '';
      }
    } catch (e) {
      print('Error initializing user info: $e');
    }
  }

  Future<void> _checkLocationPermission() async {
    final status = await Permission.location.status;
    if (!status.isGranted) {
      _locationStatus = 'Chưa cấp quyền vị trí';
    } else {
      _locationStatus = 'Đã cấp quyền vị trí';
    }
  }

  @override
  Widget build(BuildContext context) {
    final cartProvider = context.watch<CartProvider>();
    final authProvider = context.watch<AuthProvider>();
    final cartItems = cartProvider.cartItems;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Giỏ hàng'),
        centerTitle: true,
        actions: [
          if (cartItems.isNotEmpty)
            IconButton(
              icon: const Icon(Icons.delete_sweep),
              onPressed: () => _showClearCartDialog(cartProvider, authProvider),
              tooltip: 'Xóa tất cả',
            ),
        ],
      ),
      body: Column(
        children: [
          // Header với tổng tiền
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: Colors.red[50],
              border: Border(
                bottom: BorderSide(color: Colors.grey[300]!, width: 0.5),
              ),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Tổng số món: ${cartProvider.totalItems}',
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Tổng tiền: ${cartProvider.formattedTotalAmount}',
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: Colors.red,
                      ),
                    ),
                  ],
                ),
                if (cartItems.isNotEmpty)
                  ElevatedButton(
                    onPressed: _isProcessingOrder
                        ? null
                        : () =>
                              _placeOrder(context, cartProvider, authProvider),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.red,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 24,
                        vertical: 10,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(20),
                      ),
                    ),
                    child: _isProcessingOrder
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Text(
                            'Đặt hàng',
                            style: TextStyle(fontWeight: FontWeight.bold),
                          ),
                  ),
              ],
            ),
          ),

          // Danh sách sản phẩm
          Expanded(
            child: cartItems.isEmpty
                ? _buildEmptyCart()
                : ListView.builder(
                    padding: const EdgeInsets.only(bottom: 80),
                    itemCount: cartItems.length,
                    itemBuilder: (context, index) {
                      final item = cartItems[index];
                      return _buildCartItem(item, cartProvider);
                    },
                  ),
          ),
        ],
      ),
    );
  }

  // ============ UI COMPONENTS ============

  Widget _buildEmptyCart() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.shopping_cart_outlined, size: 80, color: Colors.grey[400]),
          const SizedBox(height: 20),
          const Text(
            'Giỏ hàng của bạn đang trống',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w500,
              color: Colors.grey,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Hãy thêm sản phẩm vào giỏ hàng',
            style: TextStyle(fontSize: 14, color: Colors.grey[600]),
          ),
          const SizedBox(height: 20),
          ElevatedButton.icon(
            onPressed: () {
              Navigator.pushAndRemoveUntil(
                context,
                MaterialPageRoute(builder: (context) => AppMainScreen()),
                (Route<dynamic> route) => false,
              );
            },
            icon: const Icon(Icons.shopping_bag_outlined),
            label: const Text('Tiếp tục mua sắm'),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCartItem(CartItem item, CartProvider cartProvider) {
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      elevation: 1,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Hình ảnh sản phẩm
            Container(
              width: 80,
              height: 80,
              decoration: BoxDecoration(
                color: Colors.grey[100],
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.grey[300]!),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: _buildProductImage(item.product),
              ),
            ),
            const SizedBox(width: 12),

            // Thông tin sản phẩm
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.product.tenMon,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    item.product.formattedPrice,
                    style: const TextStyle(
                      color: Colors.red,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 8),

                  // Quantity controls
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Container(
                        decoration: BoxDecoration(
                          color: Colors.grey[50],
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: Colors.grey[300]!),
                        ),
                        child: Row(
                          children: [
                            IconButton(
                              icon: const Icon(Icons.remove, size: 18),
                              onPressed: item.quantity > 1
                                  ? () => cartProvider.updateQuantity(
                                      item.product,
                                      item.quantity - 1,
                                    )
                                  : null,
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(
                                minWidth: 36,
                                minHeight: 36,
                              ),
                              color: item.quantity > 1
                                  ? Colors.red
                                  : Colors.grey,
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                              ),
                              child: Text(
                                item.quantity.toString(),
                                style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            IconButton(
                              icon: const Icon(Icons.add, size: 18),
                              onPressed: () => cartProvider.updateQuantity(
                                item.product,
                                item.quantity + 1,
                              ),
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(
                                minWidth: 36,
                                minHeight: 36,
                              ),
                              color: Colors.red,
                            ),
                          ],
                        ),
                      ),

                      // Subtotal và nút xóa
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            _formatPrice(item.subtotal),
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              color: Colors.red,
                            ),
                          ),
                          const SizedBox(height: 4),
                          TextButton.icon(
                            onPressed: () => _removeItemDialog(
                              context,
                              item.product,
                              cartProvider,
                            ),
                            icon: const Icon(Icons.delete_outline, size: 16),
                            label: const Text('Xóa'),
                            style: TextButton.styleFrom(
                              foregroundColor: Colors.grey[600],
                              padding: EdgeInsets.zero,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildProductImage(Product product) {
    if (product.anhMon != null && product.anhMon!.isNotEmpty) {
      try {
        final imageProvider = _getImageProvider(product.anhMon!);
        return Image(
          image: imageProvider,
          fit: BoxFit.cover,
          width: 80,
          height: 80,
          errorBuilder: (context, error, stackTrace) => _buildPlaceholderIcon(),
        );
      } catch (e) {
        return _buildPlaceholderIcon();
      }
    } else {
      return _buildPlaceholderIcon();
    }
  }

  ImageProvider _getImageProvider(String imagePath) {
    if (imagePath.startsWith('http')) {
      return NetworkImage(imagePath);
    } else if (imagePath.startsWith('/') || imagePath.startsWith('file:')) {
      return FileImage(File(imagePath));
    } else {
      return AssetImage(imagePath);
    }
  }

  Widget _buildPlaceholderIcon() {
    return Container(
      color: Colors.grey[100],
      child: const Center(
        child: Icon(Icons.fastfood_outlined, color: Colors.grey, size: 35),
      ),
    );
  }

  // ============ DIALOGS ============

  Future<void> _removeItemDialog(
    BuildContext context,
    Product product,
    CartProvider cartProvider,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Xác nhận xóa'),
        content: Text(
          'Bạn có chắc muốn xóa "${product.tenMon}" khỏi giỏ hàng?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Hủy'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
              foregroundColor: Colors.white,
            ),
            child: const Text('Xóa'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      cartProvider.removeFromCart(product);
      _showSnackBar('Đã xóa "${product.tenMon}" khỏi giỏ hàng', Colors.green);
    }
  }

  Future<void> _showClearCartDialog(
    CartProvider cartProvider,
    AuthProvider authProvider,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Xác nhận xóa tất cả'),
        content: const Text(
          'Bạn có chắc muốn xóa tất cả sản phẩm khỏi giỏ hàng?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Hủy'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
              foregroundColor: Colors.white,
            ),
            child: const Text('Xóa tất cả'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      try {
        final actualUserId = await authProvider.getCurrentUserId();
        if (actualUserId != null) {
          await _dbHelper.clearCart(actualUserId);
        }
      } catch (e) {
        print('Error clearing cart from DB: $e');
      }

      cartProvider.clearCart();
      _showSnackBar('Đã xóa tất cả sản phẩm khỏi giỏ hàng', Colors.green);
    }
  }

  // ============ LOCATION METHODS ============

  Future<bool> _checkAndRequestLocationPermission() async {
    LocationPermission permission = await Geolocator.checkPermission();

    if (permission == LocationPermission.deniedForever) {
      _showSnackBar(
        'Quyền vị trí bị từ chối vĩnh viễn. Vui lòng cấp quyền trong cài đặt',
        Colors.red,
      );
      await openAppSettings();
      return false;
    }

    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
      if (permission != LocationPermission.whileInUse &&
          permission != LocationPermission.always) {
        _showSnackBar(
          'Cần quyền truy cập vị trí để sử dụng tính năng này',
          Colors.red,
        );
        return false;
      }
    }

    return true;
  }

  Future<void> _getCurrentLocation() async {
    if (!await _checkAndRequestLocationPermission()) {
      return;
    }

    setState(() => _isLoadingCurrentLocation = true);

    try {
      bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        final shouldOpen = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Dịch vụ vị trí'),
            content: const Text(
              'Dịch vụ vị trí chưa được bật. Bạn có muốn mở cài đặt để bật không?',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Hủy'),
              ),
              ElevatedButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Mở cài đặt'),
              ),
            ],
          ),
        );

        if (shouldOpen == true) {
          await Geolocator.openLocationSettings();
        }
        return;
      }

      Position position = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
        timeLimit: const Duration(seconds: 10),
      );

      _currentPosition = position;

      final address = await _nominatimService.getAddressFromCoordinates(
        position.latitude,
        position.longitude,
      );

      setState(() {
        _selectedAddress = address;
        _addressController.text = address.formattedAddress;
        _deliveryLat = address.latitude;
        _deliveryLng = address.longitude;
      });

      final isInHanoi = _nominatimService.isAddressInHanoi(address);
      if (isInHanoi) {
        _showSnackBar('✅ Đã lấy vị trí hiện tại tại Hà Nội', Colors.green);
      } else {
        _showSnackBar(
          '⚠️ Vị trí hiện tại ngoài khu vực giao hàng Hà Nội',
          Colors.orange,
        );
      }
    } on LocationServiceDisabledException {
      _showSnackBar('Dịch vụ vị trí bị tắt. Vui lòng bật GPS', Colors.red);
    } on PermissionDeniedException {
      _showSnackBar('Không có quyền truy cập vị trí', Colors.red);
    } on TimeoutException {
      _showSnackBar('Lấy vị trí timeout. Vui lòng thử lại', Colors.orange);
    } catch (e) {
      print('Error getting location: $e');
      _showSnackBar('Không thể lấy vị trí: $e', Colors.red);
    } finally {
      if (mounted) {
        setState(() => _isLoadingCurrentLocation = false);
      }
    }
  }

  // ============ ADDRESS SEARCH DIALOGS ============

  Future<void> _showAddressSearchDialog(BuildContext context) async {
    await showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('Tìm địa chỉ giao hàng'),
          content: SizedBox(
            width: double.maxFinite,
            height: 450,
            child: GooglePlaceAutoCompleteTextField(
              textEditingController: TextEditingController(),
              googleAPIKey: _googleApiKey,
              inputDecoration: const InputDecoration(
                hintText: 'Nhập địa chỉ...',
                prefixIcon: Icon(Icons.search),
                border: OutlineInputBorder(),
              ),
              debounceTime: 800,
              countries: const ['vn'],
              isLatLngRequired: true,
              getPlaceDetailWithLatLng: (Prediction prediction) {
                if (prediction.lat != null && prediction.lng != null) {
                  setState(() {
                    _addressController.text = prediction.description ?? '';
                    _deliveryLat = double.tryParse(prediction.lat!);
                    _deliveryLng = double.tryParse(prediction.lng!);
                    _placeId = prediction.placeId;
                  });
                  Navigator.pop(context);
                  _showSnackBar('✅ Đã chọn địa chỉ', Colors.green);
                }
              },
              itemClick: (Prediction prediction) {},
              itemBuilder: (context, index, Prediction prediction) {
                return Container(
                  padding: const EdgeInsets.all(10),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.location_on,
                        color: Colors.blue,
                        size: 24,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              prediction.structuredFormatting?.mainText ??
                                  prediction.description ??
                                  'Địa chỉ',
                              style: const TextStyle(
                                fontWeight: FontWeight.w500,
                                fontSize: 14,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            if (prediction
                                    .structuredFormatting
                                    ?.secondaryText !=
                                null)
                              Padding(
                                padding: const EdgeInsets.only(top: 2),
                                child: Text(
                                  prediction
                                      .structuredFormatting!
                                      .secondaryText!,
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: Colors.grey[600],
                                  ),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                );
              },
              seperatedBuilder: const Divider(height: 1, color: Colors.grey),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Hủy'),
            ),
          ],
        );
      },
    );
  }

  Future<void> _showHanoiAddressSearchDialog(BuildContext context) async {
    await showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('Tìm địa chỉ giao hàng tại Hà Nội'),
          content: SizedBox(
            width: double.maxFinite,
            height: 500,
            child: HanoiAddressSearchField(
              controller: _addressController,
              labelText: 'Địa chỉ giao hàng',
              hintText: 'Nhập số nhà, đường, phường ở Hà Nội...',
              onAddressSelected: (Address address) {
                _selectedAddress = address;
                _addressController.text = address.formattedAddress;
                _deliveryLat = address.latitude;
                _deliveryLng = address.longitude;

                final isInHanoi = _nominatimService.isAddressInHanoi(address);
                Navigator.pop(context);

                if (isInHanoi) {
                  _showSnackBar('✅ Đã chọn địa chỉ tại Hà Nội', Colors.green);
                } else {
                  _showSnackBar(
                    '⚠️ Địa chỉ ngoài khu vực giao hàng Hà Nội',
                    Colors.orange,
                  );
                }
              },
              showPopularPlaces: true,
              showCurrentLocation: true,
              enabled: true,
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Hủy'),
            ),
          ],
        );
      },
    );
  }

  // ============ DELIVERY INFO DIALOG ============

  Future<Map<String, String>?> _showDeliveryInfoDialog(
    BuildContext context,
    dynamic user,
  ) async {
    _nameController.text = user.ten;
    _phoneController.text = user.soDienThoai;
    _addressController.text = user.diaChi ?? '';
    _notesController.clear();

    return await showDialog<Map<String, String>>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setState) {
          return AlertDialog(
            title: const Text('Thông tin giao hàng'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Tên người nhận
                  TextField(
                    controller: _nameController,
                    decoration: const InputDecoration(
                      labelText: 'Tên người nhận *',
                      border: OutlineInputBorder(),
                      prefixIcon: Icon(Icons.person),
                    ),
                  ),
                  const SizedBox(height: 12),

                  // Số điện thoại
                  TextField(
                    controller: _phoneController,
                    decoration: const InputDecoration(
                      labelText: 'Số điện thoại *',
                      border: OutlineInputBorder(),
                      prefixIcon: Icon(Icons.phone),
                    ),
                    keyboardType: TextInputType.phone,
                  ),
                  const SizedBox(height: 12),

                  // Địa chỉ giao hàng
                  _buildAddressInputField(context, setState),
                  const SizedBox(height: 12),

                  // Ghi chú
                  TextField(
                    controller: _notesController,
                    decoration: const InputDecoration(
                      labelText: 'Ghi chú (không bắt buộc)',
                      border: OutlineInputBorder(),
                      prefixIcon: Icon(Icons.note),
                    ),
                    maxLines: 2,
                  ),

                  // Hiển thị thông tin địa chỉ nếu có
                  if (_selectedAddress != null)
                    _buildAddressInfoCard(_selectedAddress!),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Hủy'),
              ),
              ElevatedButton(
                onPressed: () {
                  if (_validateDeliveryInfo()) {
                    Navigator.pop(context, {
                      'name': _nameController.text,
                      'phone': _phoneController.text,
                      'address': _addressController.text,
                      'notes': _notesController.text,
                    });
                  }
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.red,
                  foregroundColor: Colors.white,
                ),
                child: const Text('Xác nhận'),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildAddressInputField(BuildContext context, StateSetter setState) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Địa chỉ giao hàng *',
          style: TextStyle(fontSize: 12, color: Colors.grey),
        ),
        const SizedBox(height: 4),
        TextFormField(
          controller: _addressController,
          decoration: InputDecoration(
            border: const OutlineInputBorder(),
            prefixIcon: const Icon(Icons.location_on),
            suffixIcon: PopupMenuButton<String>(
              icon: const Icon(Icons.more_vert),
              tooltip: 'Tùy chọn địa chỉ',
              onSelected: (value) =>
                  _handleAddressOptionSelected(value, context),
              itemBuilder: (context) => [
                const PopupMenuItem(
                  value: 'search_hanoi',
                  child: Row(
                    children: [
                      Icon(Icons.search, size: 18),
                      SizedBox(width: 8),
                      Text('Tìm địa chỉ Hà Nội'),
                    ],
                  ),
                ),
                const PopupMenuItem(
                  value: 'search_google',
                  child: Row(
                    children: [
                      Icon(Icons.map, size: 18),
                      SizedBox(width: 8),
                      Text('Tìm địa chỉ Google Maps'),
                    ],
                  ),
                ),
                PopupMenuItem(
                  value: 'current_location',
                  child: Row(
                    children: [
                      _isLoadingCurrentLocation
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.my_location, size: 18),
                      const SizedBox(width: 8),
                      const Text('Vị trí hiện tại'),
                    ],
                  ),
                ),
                if (_selectedAddress != null)
                  const PopupMenuItem(
                    value: 'clear_address',
                    child: Row(
                      children: [
                        Icon(Icons.clear, size: 18),
                        SizedBox(width: 8),
                        Text('Xóa địa chỉ'),
                      ],
                    ),
                  ),
              ],
            ),
            hintText: 'Nhập địa chỉ hoặc bấm ⋮ để tìm',
          ),
          maxLines: 3,
          onChanged: (value) {
            setState(() {
              if (value.isEmpty) {
                _selectedAddress = null;
                _deliveryLat = null;
                _deliveryLng = null;
              }
            });
          },
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => _showHanoiAddressSearchDialog(context),
                icon: const Icon(Icons.location_city, size: 16),
                label: const Text('Hà Nội'),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                ),
              ),
            ),
            const SizedBox(width: 8),
            // Expanded(
            //   child: OutlinedButton.icon(
            //     onPressed: () => _showAddressSearchDialog(context),
            //     icon: const Icon(Icons.map_outlined, size: 16),
            //     label: const Text('Google'),
            //     style: OutlinedButton.styleFrom(
            //       padding: const EdgeInsets.symmetric(vertical: 8),
            //     ),
            //   ),
            // ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _isLoadingCurrentLocation
                    ? null
                    : _getCurrentLocation,
                icon: _isLoadingCurrentLocation
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.my_location, size: 16),
                label: const Text('Hiện tại'),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildAddressInfoCard(Address address) {
    final isInHanoi = _nominatimService.isAddressInHanoi(address);

    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isInHanoi ? Colors.green[50] : Colors.orange[50],
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: isInHanoi ? Colors.green[100]! : Colors.orange[100]!,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                isInHanoi ? Icons.check_circle : Icons.warning,
                size: 16,
                color: isInHanoi ? Colors.green : Colors.orange,
              ),
              const SizedBox(width: 6),
              Text(
                isInHanoi ? 'Địa chỉ Hà Nội' : 'Ngoài khu vực Hà Nội',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  color: isInHanoi ? Colors.green[800] : Colors.orange[800],
                ),
              ),
            ],
          ),
          if (address.district != null || address.ward != null)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                '${address.ward ?? ''}${address.ward != null && address.district != null ? ', ' : ''}${address.district ?? ''}',
                style: const TextStyle(fontSize: 12),
              ),
            ),
          const SizedBox(height: 4),
          Row(
            children: [
              const Icon(Icons.location_pin, size: 12, color: Colors.grey),
              const SizedBox(width: 4),
              Text(
                '${address.latitude.toStringAsFixed(6)}, ${address.longitude.toStringAsFixed(6)}',
                style: const TextStyle(fontSize: 10, color: Colors.grey),
              ),
            ],
          ),
        ],
      ),
    );
  }

  void _handleAddressOptionSelected(String value, BuildContext context) {
    switch (value) {
      case 'search_hanoi':
        _showHanoiAddressSearchDialog(context);
        break;
      case 'search_google':
        _showAddressSearchDialog(context);
        break;
      case 'current_location':
        _getCurrentLocation();
        break;
      case 'clear_address':
        _clearAddress();
        break;
    }
  }

  void _clearAddress() {
    setState(() {
      _selectedAddress = null;
      _addressController.clear();
      _deliveryLat = null;
      _deliveryLng = null;
    });
    _showSnackBar('Đã xóa địa chỉ', Colors.grey);
  }

  bool _validateDeliveryInfo() {
    if (_nameController.text.isEmpty) {
      _showSnackBar('Vui lòng nhập tên người nhận', Colors.red);
      return false;
    }
    if (_phoneController.text.isEmpty) {
      _showSnackBar('Vui lòng nhập số điện thoại', Colors.red);
      return false;
    }
    if (_addressController.text.isEmpty) {
      _showSnackBar('Vui lòng nhập địa chỉ giao hàng', Colors.red);
      return false;
    }
    return true;
  }

  // ============ ORDER PROCESSING ============

  Future<void> _placeOrder(
    BuildContext context,
    CartProvider cartProvider,
    AuthProvider authProvider,
  ) async {
    final user = authProvider.user;

    if (user == null) {
      _showSnackBar('Vui lòng đăng nhập để đặt hàng', Colors.red);
      return;
    }

    if (cartProvider.cartItems.isEmpty) {
      _showSnackBar('Giỏ hàng trống', Colors.red);
      return;
    }

    final actualUserId = await authProvider.getCurrentUserId();
    if (actualUserId == null) {
      _showSnackBar('Không thể xác định người dùng', Colors.red);
      return;
    }

    final deliveryInfo = await _showDeliveryInfoDialog(context, user);
    if (deliveryInfo == null) return;

    setState(() => _isProcessingOrder = true);

    try {
      final orderCode = 'DH${DateTime.now().millisecondsSinceEpoch}';
      final totalAmount = cartProvider.totalAmount;

      // Tính phí ship
      double shippingFee = 15000.0;
      if (_selectedAddress != null) {
        final distance = _nominatimService.calculateDistanceBetween(
          21.0722,
          105.7736,
          _selectedAddress!.latitude,
          _selectedAddress!.longitude,
        );
        shippingFee = _calculateShippingFeeByDistance(distance);
      }

      final finalAmount = totalAmount + shippingFee;

      // Lưu vào SQLite trước
      final db = await _dbHelper.database;
      final orderId = await db.insert('DonHang', {
        'maDon': orderCode,
        'nguoiDungId': actualUserId,
        'tenNguoiNhan': deliveryInfo['name'],
        'soDienThoaiNhan': deliveryInfo['phone'],
        'diaChiGiao': deliveryInfo['address'],
        'diaChiLat': _deliveryLat,
        'diaChiLng': _deliveryLng,
        'tongTienMon': totalAmount,
        'tienShip': shippingFee,
        'thanhTien': finalAmount,
        'phuongThucTT': 'tien_mat',
        'trangThai': 'cho_xac_nhan',
        'ghiChu': deliveryInfo['notes'],
        'ngayDat': DateTime.now().toIso8601String(),
      });

      // Lưu chi tiết đơn hàng vào SQLite
      for (var item in cartProvider.cartItems) {
        await db.insert('ChiTietDonHang', {
          'donHangId': orderId,
          'monId': item.product.id,
          'soLuong': item.quantity,
          'donGia': item.product.gia,
          'thanhTien': item.subtotal,
        });
      }

      // THÊM PHẦN NÀY: Đồng bộ lên Firebase
      // Phần đồng bộ Firebase trong hàm _placeOrder
      try {
        final firebaseOrderId = await _dbFirebase.createOrder(orderId);
        print('✅ Đã đồng bộ đơn hàng lên Firebase với ID: $firebaseOrderId');
        _showSnackBar('Đã đồng bộ lên Firebase thành công', Colors.green);
      } catch (firebaseError) {
        print('⚠️ Lưu Firebase thất bại: $firebaseError');
        _showSnackBar(
          'Đã lưu đơn hàng cục bộ, sẽ đồng bộ khi có mạng',
          Colors.orange,
        );
      }

      // Xóa giỏ hàng
      cartProvider.clearCart();
      await _dbHelper.clearCart(actualUserId);

      setState(() => _isProcessingOrder = false);

      // Hiển thị thông báo thành công
      await _showOrderSuccessDialog(
        context,
        orderCode,
        finalAmount,
        deliveryInfo['phone'] ?? '',
        shippingFee,
      );
    } catch (e) {
      setState(() => _isProcessingOrder = false);
      print('❌ ERROR PLACING ORDER: $e');
      _showSnackBar('Đặt hàng thất bại: ${e.toString()}', Colors.red);
    }
  }

  double _calculateShippingFeeByDistance(double distanceMeters) {
    if (distanceMeters <= 3000) return 15000.0;
    if (distanceMeters <= 5000) return 20000.0;
    if (distanceMeters <= 7000) return 25000.0;
    return 30000.0;
  }

  Future<void> _showOrderSuccessDialog(
    BuildContext context,
    String orderCode,
    double totalAmount,
    String phone,
    double shippingFee,
  ) async {
    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.check_circle, color: Colors.green),
            SizedBox(width: 8),
            Text(
              'Đơn hàng của bạn đang được xử lý!',
              style: TextStyle(fontSize: 12),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Cảm ơn bạn đã đặt hàng!'),
            const SizedBox(height: 12),
            Text('📦 Mã đơn hàng: $orderCode'),
            const SizedBox(height: 8),
            Text('💰 Tổng tiền: ${_formatPrice(totalAmount)}'),
            const SizedBox(height: 4),
            Text('🚚 Phí ship: ${_formatPrice(shippingFee)}'),
            const SizedBox(height: 8),
            Text('📱 Số điện thoại: $phone'),
            if (_selectedAddress != null)
              _buildAddressInfoCard(_selectedAddress!),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.blue[50],
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Text(
                'Đơn hàng của bạn đang chờ xác nhận. '
                'Chúng tôi sẽ liên hệ với bạn sớm nhất. '
                'Bạn có thể theo dõi đơn hàng trong mục "Lịch sử đơn hàng".',
                style: TextStyle(fontSize: 12),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              Navigator.pushAndRemoveUntil(
                context,
                MaterialPageRoute(builder: (context) => AppMainScreen()),
                (Route<dynamic> route) => false,
              );
            },
            child: const Text('Tiếp tục mua sắm'),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(context);
              // TODO: Điều hướng đến trang lịch sử đơn hàng
            },
            child: const Text('Xem đơn hàng'),
          ),
        ],
      ),
    );
  }

  // ============ UTILITIES ============

  void _showSnackBar(String message, Color color) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: color,
        duration: const Duration(seconds: 3),
      ),
    );
  }

  String _formatPrice(double price) {
    return '${price.toStringAsFixed(0).replaceAllMapped(RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'), (Match m) => '${m[1]},')}đ';
  }
}
