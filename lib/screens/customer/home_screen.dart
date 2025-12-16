import 'dart:io';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../providers/auth_provider.dart';
import '../../providers/cart_provider.dart'; // Thêm import này
import '../../models/product_model.dart'; // Sửa import theo cấu trúc của bạn
import '../../database/database_helper.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  List<Product> _products = [];
  List<Product> _filteredProducts = [];
  bool _isLoading = true;
  String _selectedCategory = 'all';
  String _searchQuery = '';
  final DatabaseHelper _dbHelper = DatabaseHelper();
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocusNode = FocusNode();

  @override
  void initState() {
    super.initState();
    _loadProducts();
    _searchController.addListener(_onSearchChanged);
  }

  @override
  void dispose() {
    _searchController.dispose();
    _searchFocusNode.dispose();
    super.dispose();
  }

  Future<void> _loadProducts() async {
    try {
      final productsData = await _dbHelper.getAllProducts();
      setState(() {
        _products = productsData.map((data) => Product.fromMap(data)).toList();
        _filteredProducts = _applyFilters(_products);
        _isLoading = false;
      });
    } catch (e) {
      print('Error loading products: $e');
      setState(() => _isLoading = false);
    }
  }

  void _onSearchChanged() {
    setState(() {
      _searchQuery = _searchController.text.trim().toLowerCase();
      _filteredProducts = _applyFilters(_products);
    });
  }

  List<Product> _applyFilters(List<Product> products) {
    List<Product> filtered = products;

    // Áp dụng bộ lọc tìm kiếm
    if (_searchQuery.isNotEmpty) {
      filtered = filtered.where((product) {
        return product.tenMon.toLowerCase().contains(_searchQuery) ||
            (product.moTa?.toLowerCase().contains(_searchQuery) ?? false) ||
            product.loai.toLowerCase().contains(_searchQuery);
      }).toList();
    }

    // Áp dụng bộ lọc danh mục
    if (_selectedCategory != 'all') {
      filtered = filtered.where((p) => p.loai == _selectedCategory).toList();
    }

    return filtered;
  }

  Set<String> get _categories {
    return {'all', ..._products.map((p) => p.loai).toSet()};
  }

  void _clearSearch() {
    _searchController.clear();
    _searchFocusNode.unfocus();
    setState(() {
      _searchQuery = '';
      _filteredProducts = _applyFilters(_products);
    });
  }

  // Phương thức để lấy ImageProvider phù hợp
  ImageProvider _getImageProvider(String imagePath) {
    if (imagePath.startsWith('http')) {
      return NetworkImage(imagePath);
    } else {
      return FileImage(File(imagePath));
    }
  }

  @override
  Widget build(BuildContext context) {
    final authProvider = context.watch<AuthProvider>();
    final user = authProvider.user;

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            // Header với thông tin user
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              color: Colors.red[50],
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 25,
                    backgroundColor: Colors.red[100],
                    child: Icon(Icons.person, color: Colors.red, size: 30),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Xin chào, ${user?.ten ?? "Khách"}!',
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          user?.soDienThoai ?? '',
                          style: TextStyle(
                            color: Colors.grey[600],
                            fontSize: 14,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  Stack(
                    children: [
                      IconButton(
                        icon: const Icon(Icons.notifications_outlined),
                        onPressed: () {},
                      ),
                      Positioned(
                        right: 8,
                        top: 8,
                        child: Container(
                          padding: const EdgeInsets.all(2),
                          decoration: BoxDecoration(
                            color: Colors.red,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          constraints: const BoxConstraints(
                            minWidth: 16,
                            minHeight: 16,
                          ),
                          child: const Text(
                            '3',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                            ),
                            textAlign: TextAlign.center,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),

            // Search bar với chức năng tìm kiếm
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: TextField(
                controller: _searchController,
                focusNode: _searchFocusNode,
                decoration: InputDecoration(
                  hintText: 'Tìm kiếm món ăn...',
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: _searchQuery.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.clear),
                          onPressed: _clearSearch,
                        )
                      : null,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(25),
                    borderSide: BorderSide.none,
                  ),
                  filled: true,
                  fillColor: Colors.grey[100],
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  constraints: const BoxConstraints(maxHeight: 50),
                ),
                onChanged: (value) {
                  setState(() {
                    _searchQuery = value.trim().toLowerCase();
                    _filteredProducts = _applyFilters(_products);
                  });
                },
              ),
            ),

            // Categories filter
            SizedBox(
              height: 40,
              child: ListView.builder(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                itemCount: _categories.length,
                itemBuilder: (context, index) {
                  final category = _categories.toList()[index];
                  final isSelected = _selectedCategory == category;
                  return Padding(
                    padding: EdgeInsets.only(
                      right: index == _categories.length - 1 ? 0 : 8,
                    ),
                    child: ChoiceChip(
                      label: Text(
                        category == 'all'
                            ? 'Tất cả'
                            : _getCategoryName(category),
                        style: TextStyle(
                          color: isSelected ? Colors.white : Colors.black87,
                          fontSize: 12,
                        ),
                      ),
                      selected: isSelected,
                      onSelected: (selected) {
                        setState(() {
                          _selectedCategory = category;
                          _filteredProducts = _applyFilters(_products);
                        });
                      },
                      selectedColor: Colors.red,
                      backgroundColor: Colors.grey[200],
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 4,
                      ),
                    ),
                  );
                },
              ),
            ),

            const SizedBox(height: 4),

            // Title với số lượng kết quả
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    _searchQuery.isNotEmpty
                        ? 'Kết quả tìm kiếm cho "$_searchQuery"'
                        : 'Món ăn',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: Colors.grey[800],
                    ),
                  ),
                  Text(
                    '${_filteredProducts.length} món',
                    style: TextStyle(fontSize: 12, color: Colors.grey[600]),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 4),

            // Products grid
            Expanded(
              child: _isLoading
                  ? const Center(child: CircularProgressIndicator())
                  : _filteredProducts.isEmpty
                  ? _buildEmptyState()
                  : NotificationListener<OverscrollIndicatorNotification>(
                      onNotification: (notification) {
                        notification.disallowIndicator();
                        return false;
                      },
                      child: RefreshIndicator(
                        onRefresh: _loadProducts,
                        child: GridView.builder(
                          padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
                          physics: const AlwaysScrollableScrollPhysics(),
                          gridDelegate:
                              const SliverGridDelegateWithFixedCrossAxisCount(
                                crossAxisCount: 2,
                                crossAxisSpacing: 10,
                                mainAxisSpacing: 10,
                                childAspectRatio: 0.72,
                              ),
                          itemCount: _filteredProducts.length,
                          itemBuilder: (context, index) {
                            final product = _filteredProducts[index];
                            return _buildProductCard(product, context);
                          },
                        ),
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildProductCard(Product product, BuildContext context) {
    final cartProvider = context.read<CartProvider>();
    final isInCart = cartProvider.isInCart(product);
    final cartQuantity = cartProvider.getQuantity(product);

    return Card(
      elevation: 1,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: product.conHang
            ? () {
                _showProductDetail(product, cartProvider);
              }
            : null,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Product image với ImageProvider phù hợp
            Container(
              height: 90,
              width: double.infinity,
              decoration: BoxDecoration(
                color: Colors.grey[100],
                borderRadius: const BorderRadius.only(
                  topLeft: Radius.circular(10),
                  topRight: Radius.circular(10),
                ),
                image: product.anhMon != null && product.anhMon!.isNotEmpty
                    ? DecorationImage(
                        image: _getImageProvider(product.anhMon!),
                        fit: BoxFit.cover,
                      )
                    : null,
              ),
              alignment: Alignment.center,
              child: product.anhMon == null || product.anhMon!.isEmpty
                  ? const Icon(
                      Icons.fastfood_outlined,
                      size: 35,
                      color: Colors.grey,
                    )
                  : null,
            ),

            // Product info
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          product.tenMon,
                          style: const TextStyle(
                            fontWeight: FontWeight.w600,
                            fontSize: 13,
                            height: 1.2,
                          ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          product.moTa ?? '',
                          style: TextStyle(
                            fontSize: 10,
                            color: Colors.grey[600],
                            height: 1.2,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          product.formattedPrice,
                          style: const TextStyle(
                            color: Colors.red,
                            fontWeight: FontWeight.bold,
                            fontSize: 14,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 1,
                              ),
                              decoration: BoxDecoration(
                                color: product.conHang
                                    ? Colors.green[50]
                                    : Colors.red[50],
                                borderRadius: BorderRadius.circular(3),
                                border: Border.all(
                                  color: product.conHang
                                      ? Colors.green[100]!
                                      : Colors.red[100]!,
                                  width: 0.5,
                                ),
                              ),
                              child: Text(
                                product.conHang ? 'Còn hàng' : 'Hết hàng',
                                style: TextStyle(
                                  fontSize: 9,
                                  color: product.conHang
                                      ? Colors.green[800]
                                      : Colors.red[800],
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                            Container(
                              width: 28,
                              height: 28,
                              decoration: BoxDecoration(
                                color: isInCart
                                    ? Colors.green
                                    : (product.conHang
                                          ? Colors.red
                                          : Colors.grey[300]),
                                shape: BoxShape.circle,
                              ),
                              child: IconButton(
                                icon: isInCart
                                    ? const Icon(Icons.check, size: 16)
                                    : const Icon(
                                        Icons.add_shopping_cart,
                                        size: 16,
                                      ),
                                color: Colors.white,
                                padding: EdgeInsets.zero,
                                onPressed: product.conHang
                                    ? () {
                                        if (isInCart) {
                                          _showQuantityDialog(
                                            product,
                                            cartProvider,
                                            cartQuantity,
                                          );
                                        } else {
                                          cartProvider.addToCart(product);
                                          _showSnackBar(
                                            'Đã thêm ${product.tenMon} vào giỏ',
                                            Colors.green,
                                          );
                                        }
                                      }
                                    : null,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showProductDetail(Product product, CartProvider cartProvider) {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      isScrollControlled: true,
      builder: (context) {
        final isInCart = cartProvider.isInCart(product);
        final cartQuantity = cartProvider.getQuantity(product);

        return StatefulBuilder(
          builder: (context, setState) {
            return Container(
              padding: const EdgeInsets.all(20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Product image
                  Container(
                    height: 200,
                    width: double.infinity,
                    decoration: BoxDecoration(
                      color: Colors.grey[100],
                      borderRadius: BorderRadius.circular(15),
                      image:
                          product.anhMon != null && product.anhMon!.isNotEmpty
                          ? DecorationImage(
                              image: _getImageProvider(product.anhMon!),
                              fit: BoxFit.cover,
                            )
                          : null,
                    ),
                    child: product.anhMon == null || product.anhMon!.isEmpty
                        ? const Icon(
                            Icons.fastfood_outlined,
                            size: 60,
                            color: Colors.grey,
                          )
                        : null,
                  ),

                  const SizedBox(height: 20),

                  // Product name and price
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          product.tenMon,
                          style: const TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      Text(
                        product.formattedPrice,
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                          color: Colors.red,
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 10),

                  // Category and status
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.orange[100],
                          borderRadius: BorderRadius.circular(5),
                        ),
                        child: Text(
                          _getCategoryName(product.loai),
                          style: TextStyle(
                            fontSize: 12,
                            color: Colors.orange[800],
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: product.conHang
                              ? Colors.green[100]
                              : Colors.red[100],
                          borderRadius: BorderRadius.circular(5),
                        ),
                        child: Text(
                          product.conHang ? 'Còn hàng' : 'Hết hàng',
                          style: TextStyle(
                            fontSize: 12,
                            color: product.conHang
                                ? Colors.green[800]
                                : Colors.red[800],
                          ),
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 15),

                  // Description
                  if (product.moTa != null && product.moTa!.isNotEmpty)
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Mô tả:',
                          style: TextStyle(
                            fontWeight: FontWeight.w600,
                            fontSize: 16,
                          ),
                        ),
                        const SizedBox(height: 5),
                        Text(
                          product.moTa!,
                          style: TextStyle(
                            fontSize: 14,
                            color: Colors.grey[700],
                          ),
                        ),
                      ],
                    ),

                  const SizedBox(height: 20),

                  // Quantity controls and add to cart button
                  if (product.conHang)
                    Row(
                      children: [
                        // Quantity selector
                        Container(
                          decoration: BoxDecoration(
                            color: Colors.grey[50],
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(color: Colors.grey[300]!),
                          ),
                          child: Row(
                            children: [
                              // Decrease button
                              IconButton(
                                icon: const Icon(Icons.remove, size: 20),
                                onPressed: isInCart && cartQuantity > 1
                                    ? () {
                                        cartProvider.updateQuantity(
                                          product,
                                          cartQuantity - 1,
                                        );
                                        setState(() {});
                                      }
                                    : null,
                                padding: EdgeInsets.zero,
                                constraints: const BoxConstraints(
                                  minWidth: 40,
                                  minHeight: 40,
                                ),
                                color: isInCart && cartQuantity > 1
                                    ? Colors.red
                                    : Colors.grey,
                              ),

                              // Quantity display
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                ),
                                child: Text(
                                  isInCart ? cartQuantity.toString() : '1',
                                  style: const TextStyle(
                                    fontSize: 18,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),

                              // Increase button
                              IconButton(
                                icon: const Icon(Icons.add, size: 20),
                                onPressed: () {
                                  if (isInCart) {
                                    cartProvider.updateQuantity(
                                      product,
                                      cartQuantity + 1,
                                    );
                                  } else {
                                    cartProvider.addToCart(product);
                                  }
                                  setState(() {});
                                },
                                padding: EdgeInsets.zero,
                                constraints: const BoxConstraints(
                                  minWidth: 40,
                                  minHeight: 40,
                                ),
                                color: Colors.red,
                              ),
                            ],
                          ),
                        ),

                        const SizedBox(width: 16),

                        // Add to cart button
                        Expanded(
                          child: ElevatedButton.icon(
                            onPressed: () {
                              if (isInCart) {
                                Navigator.pop(context);
                              } else {
                                cartProvider.addToCart(product);
                                _showSnackBar(
                                  'Đã thêm ${product.tenMon} vào giỏ',
                                  Colors.green,
                                );
                                Navigator.pop(context);
                              }
                            },
                            icon: Icon(
                              isInCart ? Icons.check : Icons.shopping_cart,
                              size: 20,
                            ),
                            label: Text(
                              isInCart ? 'Đã thêm vào giỏ' : 'Thêm vào giỏ',
                            ),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: isInCart
                                  ? Colors.green
                                  : Colors.red,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(vertical: 15),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(20),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),

                  const SizedBox(height: 10),
                ],
              ),
            );
          },
        );
      },
    );
  }

  void _showQuantityDialog(
    Product product,
    CartProvider cartProvider,
    int currentQuantity,
  ) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Số lượng sản phẩm'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              product.tenMon,
              style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 16),
            ),
            const SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                IconButton(
                  icon: const Icon(Icons.remove_circle_outline, size: 30),
                  onPressed: currentQuantity > 1
                      ? () {
                          cartProvider.updateQuantity(
                            product,
                            currentQuantity - 1,
                          );
                          Navigator.pop(context);
                        }
                      : null,
                  color: currentQuantity > 1 ? Colors.red : Colors.grey,
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Text(
                    currentQuantity.toString(),
                    style: const TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.add_circle_outline, size: 30),
                  onPressed: () {
                    cartProvider.updateQuantity(product, currentQuantity + 1);
                    Navigator.pop(context);
                  },
                  color: Colors.red,
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              'Tổng: ${_formatPrice(product.gia * currentQuantity)}',
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: Colors.red,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () {
              cartProvider.removeFromCart(product);
              Navigator.pop(context);
              _showSnackBar(
                'Đã xóa ${product.tenMon} khỏi giỏ hàng',
                Colors.green,
              );
            },
            child: const Text(
              'Xóa khỏi giỏ',
              style: TextStyle(color: Colors.red),
            ),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('OK'),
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
          Icon(
            _searchQuery.isNotEmpty
                ? Icons.search_off
                : Icons.fastfood_outlined,
            size: 50,
            color: Colors.grey,
          ),
          const SizedBox(height: 12),
          Text(
            _searchQuery.isNotEmpty
                ? 'Không tìm thấy món ăn "$_searchQuery"'
                : 'Không có sản phẩm nào',
            style: const TextStyle(fontSize: 14, color: Colors.grey),
          ),
          if (_searchQuery.isNotEmpty) ...[
            const SizedBox(height: 8),
            ElevatedButton(
              onPressed: _clearSearch,
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.red,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20),
                ),
              ),
              child: const Text(
                'Xóa tìm kiếm',
                style: TextStyle(color: Colors.white, fontSize: 12),
              ),
            ),
          ],
        ],
      ),
    );
  }

  void _showSnackBar(String message, Color color) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: color,
        duration: const Duration(milliseconds: 1000),
      ),
    );
  }

  String _formatPrice(double price) {
    return '${price.toStringAsFixed(0).replaceAllMapped(RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'), (Match m) => '${m[1]},')}đ';
  }

  String _getCategoryName(String category) {
    switch (category) {
      case 'com':
        return 'Cơm';
      case 'bun':
        return 'Bún';
      case 'pho':
        return 'Phở';
      case 'nuoc':
        return 'Đồ uống';
      default:
        return category;
    }
  }
}
