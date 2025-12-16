import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:permission_handler/permission_handler.dart';
import '../../models/product_model.dart';
import '../../database/database_helper.dart';
import 'package:intl/intl.dart';

class ProductManagementScreen extends StatefulWidget {
  const ProductManagementScreen({Key? key}) : super(key: key);

  @override
  State<ProductManagementScreen> createState() =>
      _ProductManagementScreenState();
}

class _ProductManagementScreenState extends State<ProductManagementScreen> {
  final DatabaseHelper _dbHelper = DatabaseHelper();
  List<Product> _products = [];
  bool _isLoading = true;
  String _searchQuery = '';
  final List<String> _categories = ['com', 'bun', 'pho', 'nuoc'];
  final Map<String, String> _categoryNames = {
    'com': 'Cơm',
    'bun': 'Bún',
    'pho': 'Phở',
    'nuoc': 'Đồ uống',
  };

  @override
  void initState() {
    super.initState();
    _loadProducts();
  }

  Future<void> _loadProducts() async {
    try {
      final productsData = await _dbHelper.getAllProducts();
      setState(() {
        _products = productsData.map((data) => Product.fromMap(data)).toList();
        _isLoading = false;
      });
    } catch (e) {
      print('Error loading products: $e');
      setState(() => _isLoading = false);
    }
  }

  List<Product> get _filteredProducts {
    if (_searchQuery.isEmpty) return _products;
    return _products
        .where(
          (product) =>
              product.tenMon.toLowerCase().contains(
                _searchQuery.toLowerCase(),
              ) ||
              (product.moTa != null &&
                  product.moTa!.toLowerCase().contains(
                    _searchQuery.toLowerCase(),
                  )),
        )
        .toList();
  }

  Future<void> _openAddProductDialog() async {
    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (context) => ProductDialog(
        title: 'Thêm sản phẩm mới',
        categories: _categories,
        categoryNames: _categoryNames,
        onSave: _loadProducts,
      ),
    );

    if (result != null) {
      await _loadProducts();
    }
  }

  Future<void> _openEditProductDialog(Product product) async {
    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (context) => ProductDialog(
        title: 'Chỉnh sửa sản phẩm',
        product: product,
        categories: _categories,
        categoryNames: _categoryNames,
        onSave: _loadProducts,
      ),
    );

    if (result != null) {
      await _loadProducts();
    }
  }

  Future<void> _deleteProduct(Product product) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Xác nhận xóa vĩnh viễn'),
        content: Text(
          'Bạn có chắc chắn muốn xóa vĩnh viễn "${product.tenMon}"?\n\nHành động này không thể hoàn tác!',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Hủy'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            child: const Text(
              'Xóa vĩnh viễn',
              style: TextStyle(color: Colors.white),
            ),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      setState(() => _isLoading = true);
      try {
        final db = await _dbHelper.database;
        await db.delete('MenuMon', where: 'id = ?', whereArgs: [product.id]);
        await _loadProducts();
        _showSuccess('Đã xóa vĩnh viễn "${product.tenMon}"');
      } catch (e) {
        _showError('Lỗi: $e');
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _toggleDisplayStatus(Product product) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Thay đổi trạng thái hiển thị'),
        content: Text(
          'Bạn có muốn ${product.conHang ? 'ẩn' : 'hiển thị'} sản phẩm "${product.tenMon}"?\n\nSản phẩm ẩn sẽ không hiển thị cho khách hàng.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Hủy'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.orange),
            child: Text(
              product.conHang ? 'Ẩn sản phẩm' : 'Hiển thị',
              style: const TextStyle(color: Colors.white),
            ),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      try {
        final db = await _dbHelper.database;
        await db.update(
          'MenuMon',
          {'conHang': product.conHang ? 0 : 1},
          where: 'id = ?',
          whereArgs: [product.id],
        );
        await _loadProducts();
        _showSuccess(
          'Đã ${product.conHang ? 'ẩn' : 'hiển thị'} sản phẩm "${product.tenMon}"',
        );
      } catch (e) {
        _showError('Lỗi: $e');
      }
    }
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), backgroundColor: Colors.red),
    );
  }

  void _showSuccess(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), backgroundColor: Colors.green),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Quản lý sản phẩm'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _loadProducts,
            tooltip: 'Làm mới',
          ),
          IconButton(
            icon: const Icon(Icons.add),
            onPressed: _openAddProductDialog,
            tooltip: 'Thêm sản phẩm',
          ),
        ],
      ),
      body: Column(
        children: [
          // Search bar
          Padding(
            padding: const EdgeInsets.all(16),
            child: TextField(
              decoration: InputDecoration(
                hintText: 'Tìm kiếm sản phẩm...',
                prefixIcon: const Icon(Icons.search),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
                filled: true,
                fillColor: Colors.grey[100],
              ),
              onChanged: (value) {
                setState(() => _searchQuery = value);
              },
            ),
          ),

          // Stats
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                _buildStatCard(
                  'Tổng sản phẩm',
                  _products.length.toString(),
                  Colors.blue,
                ),
                const SizedBox(width: 8),
                _buildStatCard(
                  'Đang hiển thị',
                  _products.where((p) => p.conHang).length.toString(),
                  Colors.green,
                ),
                const SizedBox(width: 8),
                _buildStatCard(
                  'Đã ẩn',
                  _products.where((p) => !p.conHang).length.toString(),
                  Colors.orange,
                ),
              ],
            ),
          ),

          const SizedBox(height: 16),

          // Products list
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : _filteredProducts.isEmpty
                ? const Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.inventory_2_outlined,
                          size: 60,
                          color: Colors.grey,
                        ),
                        SizedBox(height: 16),
                        Text(
                          'Không có sản phẩm nào',
                          style: TextStyle(fontSize: 16, color: Colors.grey),
                        ),
                      ],
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.only(bottom: 80),
                    itemCount: _filteredProducts.length,
                    itemBuilder: (context, index) {
                      final product = _filteredProducts[index];
                      return _buildProductItem(product);
                    },
                  ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: _openAddProductDialog,
        backgroundColor: Colors.red,
        child: const Icon(Icons.add, color: Colors.white),
      ),
    );
  }

  Widget _buildStatCard(String title, String value, Color color) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: color.withOpacity(0.1),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: color.withOpacity(0.3)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Text(
              value,
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: color,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              title,
              style: TextStyle(fontSize: 12, color: color.withOpacity(0.8)),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildProductItem(Product product) {
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      color: !product.conHang ? Colors.grey[100] : null,
      child: ListTile(
        leading: Container(
          width: 50,
          height: 50,
          decoration: BoxDecoration(
            color: Colors.grey[200],
            borderRadius: BorderRadius.circular(8),
            image: product.anhMon != null && product.anhMon!.isNotEmpty
                ? DecorationImage(
                    image: _getImageProvider(product.anhMon!),
                    fit: BoxFit.cover,
                  )
                : null,
          ),
          child: product.anhMon == null || product.anhMon!.isEmpty
              ? const Icon(Icons.fastfood_outlined, color: Colors.grey)
              : null,
        ),
        title: Text(
          product.tenMon,
          style: TextStyle(
            fontWeight: FontWeight.w600,
            color: !product.conHang ? Colors.grey[600] : Colors.black,
            fontStyle: !product.conHang ? FontStyle.italic : FontStyle.normal,
            decoration: !product.conHang
                ? TextDecoration.lineThrough
                : TextDecoration.none,
          ),
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              product.formattedPrice,
              style: TextStyle(
                color: !product.conHang ? Colors.grey : Colors.red,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 2),
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: _getCategoryColor(product.loai),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    _categoryNames[product.loai] ?? product.loai,
                    style: const TextStyle(
                      fontSize: 10,
                      color: Colors.white,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: product.conHang
                        ? Colors.green[100]
                        : Colors.orange[100],
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    product.conHang ? 'Đang hiển thị' : 'Đã ẩn',
                    style: TextStyle(
                      fontSize: 10,
                      color: product.conHang
                          ? Colors.green[800]
                          : Colors.orange[800],
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
        trailing: PopupMenuButton<String>(
          onSelected: (value) async {
            switch (value) {
              case 'edit':
                await _openEditProductDialog(product);
                break;
              case 'toggle_display':
                await _toggleDisplayStatus(product);
                break;
              case 'delete':
                await _deleteProduct(product);
                break;
            }
          },
          itemBuilder: (context) => [
            const PopupMenuItem(
              value: 'edit',
              child: Row(
                children: [
                  Icon(Icons.edit, size: 20, color: Colors.blue),
                  SizedBox(width: 8),
                  Text('Chỉnh sửa'),
                ],
              ),
            ),
            PopupMenuItem(
              value: 'toggle_display',
              child: Row(
                children: [
                  Icon(Icons.visibility, size: 20, color: Colors.orange),
                  const SizedBox(width: 8),
                  Text(product.conHang ? 'Ẩn sản phẩm' : 'Hiển thị'),
                ],
              ),
            ),
            const PopupMenuItem(
              value: 'delete',
              child: Row(
                children: [
                  Icon(Icons.delete_forever, size: 20, color: Colors.red),
                  SizedBox(width: 8),
                  Text('Xóa vĩnh viễn'),
                ],
              ),
            ),
          ],
        ),
        onTap: () => _openEditProductDialog(product),
      ),
    );
  }

  ImageProvider _getImageProvider(String imagePath) {
    if (imagePath.startsWith('http')) {
      return NetworkImage(imagePath);
    } else {
      return FileImage(File(imagePath));
    }
  }

  Color _getCategoryColor(String category) {
    switch (category) {
      case 'com':
        return Colors.orange;
      case 'bun':
        return Colors.blue;
      case 'pho':
        return Colors.green;
      case 'nuoc':
        return Colors.purple;
      default:
        return Colors.grey;
    }
  }
}

// Product Dialog WITH image preview fix
class ProductDialog extends StatefulWidget {
  final String title;
  final Product? product;
  final List<String> categories;
  final Map<String, String> categoryNames;
  final Function? onSave;

  const ProductDialog({
    Key? key,
    required this.title,
    this.product,
    required this.categories,
    required this.categoryNames,
    this.onSave,
  }) : super(key: key);

  @override
  State<ProductDialog> createState() => _ProductDialogState();
}

class _ProductDialogState extends State<ProductDialog> {
  final _formKey = GlobalKey<FormState>();
  final _tenMonController = TextEditingController();
  final _giaController = TextEditingController();
  final _moTaController = TextEditingController();
  final _anhMonController = TextEditingController();
  final ImagePicker _picker = ImagePicker();

  String _selectedCategory = 'com';
  bool _conHang = true;
  bool _isSaving = false;
  File? _selectedImage;

  @override
  void initState() {
    super.initState();
    if (widget.product != null) {
      final product = widget.product!;
      _tenMonController.text = product.tenMon;
      _giaController.text = product.gia.toString();
      _moTaController.text = product.moTa ?? '';
      _anhMonController.text = product.anhMon ?? '';
      _selectedCategory = product.loai;
      _conHang = product.conHang;
    }
  }

  @override
  void dispose() {
    _tenMonController.dispose();
    _giaController.dispose();
    _moTaController.dispose();
    _anhMonController.dispose();
    super.dispose();
  }

  // Chọn ảnh từ gallery
  Future<void> _pickImageFromGallery() async {
    try {
      print('=== DEBUG: Opening gallery ===');
      final XFile? image = await _picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 800,
        maxHeight: 800,
        imageQuality: 85,
      );

      print('Gallery result: $image');
      if (image != null) {
        print('Image path: ${image.path}');
        setState(() {
          _selectedImage = File(image.path);
          _anhMonController.text = image.path;
        });
        _showSnackBar('Đã chọn ảnh từ thư viện', Colors.green);
      }
    } catch (e) {
      print('Error picking image from gallery: $e');
      _showSnackBar('Không thể chọn ảnh: $e', Colors.red);
    }
  }

  // Chụp ảnh từ camera
  Future<void> _takePhotoFromCamera() async {
    try {
      print('=== DEBUG: Opening camera ===');
      final XFile? image = await _picker.pickImage(
        source: ImageSource.camera,
        maxWidth: 800,
        maxHeight: 800,
        imageQuality: 85,
      );

      print('Camera result: $image');
      if (image != null) {
        print('Image path: ${image.path}');
        setState(() {
          _selectedImage = File(image.path);
          _anhMonController.text = image.path;
        });
        _showSnackBar('Đã chụp ảnh thành công', Colors.green);
      }
    } catch (e) {
      print('Error taking photo: $e');
      _showSnackBar('Không thể chụp ảnh: $e', Colors.red);
    }
  }

  void _showSnackBar(String message, Color color) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: color,
        duration: const Duration(seconds: 2),
      ),
    );
  }

  // Hiển thị dialog chọn nguồn ảnh
  Future<void> _showImageSourceDialog() async {
    await showModalBottomSheet(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_library, color: Colors.blue),
              title: const Text('Chọn từ thư viện ảnh'),
              onTap: () {
                Navigator.pop(context);
                _pickImageFromGallery();
              },
            ),
            ListTile(
              leading: const Icon(Icons.camera_alt, color: Colors.green),
              title: const Text('Chụp ảnh mới'),
              onTap: () {
                Navigator.pop(context);
                _takePhotoFromCamera();
              },
            ),
            if (_selectedImage != null ||
                (widget.product?.anhMon != null &&
                    widget.product!.anhMon!.isNotEmpty))
              ListTile(
                leading: const Icon(Icons.delete, color: Colors.red),
                title: const Text('Xóa ảnh hiện tại'),
                onTap: () {
                  Navigator.pop(context);
                  setState(() {
                    _selectedImage = null;
                    _anhMonController.clear();
                  });
                },
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _saveProduct() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isSaving = true);

    try {
      final productData = {
        'tenMon': _tenMonController.text.trim(),
        'loai': _selectedCategory,
        'gia': double.parse(_giaController.text),
        'moTa': _moTaController.text.trim().isNotEmpty
            ? _moTaController.text.trim()
            : null,
        'anhMon': _anhMonController.text.trim().isNotEmpty
            ? _anhMonController.text.trim()
            : null,
        'conHang': _conHang ? 1 : 0,
      };

      final dbHelper = DatabaseHelper();
      final db = await dbHelper.database;

      if (widget.product == null) {
        // Thêm mới
        await db.insert('MenuMon', productData);
        _showSnackBar('Thêm sản phẩm thành công', Colors.green);
      } else {
        // Cập nhật
        await db.update(
          'MenuMon',
          productData,
          where: 'id = ?',
          whereArgs: [widget.product!.id],
        );
        _showSnackBar('Cập nhật sản phẩm thành công', Colors.green);
      }

      // Callback để refresh list
      if (widget.onSave != null) {
        widget.onSave!();
      }

      Navigator.pop(context, productData);
    } catch (e) {
      print('Error saving product: $e');
      _showSnackBar('Lỗi: $e', Colors.red);
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  Widget _buildImagePreview() {
    return GestureDetector(
      onTap: _showImageSourceDialog,
      child: Container(
        height: 180,
        width: double.infinity,
        decoration: BoxDecoration(
          color: Colors.grey[200],
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.blue.shade300, width: 2),
        ),
        child: _buildImageContent(),
      ),
    );
  }

  Widget _buildImageContent() {
    // Kiểm tra xem có ảnh đã chọn không
    if (_selectedImage != null) {
      print(
        '=== DEBUG: Displaying selected image: ${_selectedImage!.path} ===',
      );
      return ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: Stack(
          fit: StackFit.expand,
          children: [
            Image.file(
              _selectedImage!,
              fit: BoxFit.cover,
              errorBuilder: (context, error, stackTrace) {
                print('Error loading file image: $error');
                return _buildPlaceholder();
              },
            ),
            _buildImageOverlay(),
          ],
        ),
      );
    }

    // Kiểm tra xem có URL ảnh từ sản phẩm cũ không
    if (widget.product?.anhMon != null && widget.product!.anhMon!.isNotEmpty) {
      print(
        '=== DEBUG: Displaying product image URL: ${widget.product!.anhMon} ===',
      );
      return ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: Stack(
          fit: StackFit.expand,
          children: [
            Image.network(
              widget.product!.anhMon!,
              fit: BoxFit.cover,
              errorBuilder: (context, error, stackTrace) {
                print('Error loading network image: $error');
                return _buildPlaceholder();
              },
            ),
            _buildImageOverlay(),
          ],
        ),
      );
    }

    // Không có ảnh, hiển thị placeholder
    return _buildPlaceholder();
  }

  Widget _buildPlaceholder() {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(Icons.add_photo_alternate, size: 60, color: Colors.blue[300]),
        const SizedBox(height: 12),
        Text(
          'Chạm để chọn ảnh',
          style: TextStyle(
            fontSize: 16,
            color: Colors.blue[600],
            fontWeight: FontWeight.w500,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          '(Gallery hoặc Camera)',
          style: TextStyle(fontSize: 12, color: Colors.blue[400]),
        ),
      ],
    );
  }

  Widget _buildImageOverlay() {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(10),
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Colors.black.withOpacity(0.3),
            Colors.transparent,
            Colors.transparent,
            Colors.black.withOpacity(0.3),
          ],
        ),
      ),
      child: Align(
        alignment: Alignment.topRight,
        child: Container(
          margin: const EdgeInsets.all(8),
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            color: Colors.black.withOpacity(0.6),
            shape: BoxShape.circle,
          ),
          child: const Icon(Icons.camera_alt, color: Colors.white, size: 20),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Header
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    widget.title,
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                      color: Colors.red,
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
              const SizedBox(height: 20),

              // Form
              Form(
                key: _formKey,
                child: Column(
                  children: [
                    // Image preview and picker
                    _buildImagePreview(),
                    const SizedBox(height: 16),

                    // Image selection buttons
                    Row(
                      children: [
                        Expanded(
                          child: ElevatedButton.icon(
                            onPressed: _pickImageFromGallery,
                            icon: const Icon(Icons.photo_library, size: 20),
                            label: const Text('Thư viện'),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.blue,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(vertical: 12),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: ElevatedButton.icon(
                            onPressed: _takePhotoFromCamera,
                            icon: const Icon(Icons.camera_alt, size: 20),
                            label: const Text('Camera'),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.green,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(vertical: 12),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Ảnh đã chọn sẽ hiển thị ở trên',
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.green[700],
                        fontStyle: FontStyle.italic,
                      ),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 20),

                    // URL field (optional alternative)
                    TextFormField(
                      controller: _anhMonController,
                      decoration: InputDecoration(
                        labelText: 'Hoặc nhập URL hình ảnh',
                        hintText: 'https://example.com/image.jpg',
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                        prefixIcon: const Icon(Icons.link),
                        filled: true,
                        fillColor: Colors.grey[50],
                      ),
                      onChanged: (value) {
                        if (value.isNotEmpty) {
                          setState(() {
                            _selectedImage = null;
                          });
                        }
                      },
                    ),
                    const SizedBox(height: 16),

                    // Product name
                    TextFormField(
                      controller: _tenMonController,
                      decoration: InputDecoration(
                        labelText: 'Tên món *',
                        hintText: 'Nhập tên món ăn',
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                        prefixIcon: const Icon(Icons.fastfood),
                        filled: true,
                        fillColor: Colors.grey[50],
                      ),
                      validator: (value) {
                        if (value == null || value.trim().isEmpty) {
                          return 'Vui lòng nhập tên món';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 16),

                    // Category dropdown
                    DropdownButtonFormField<String>(
                      value: _selectedCategory,
                      decoration: InputDecoration(
                        labelText: 'Loại món *',
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                        prefixIcon: const Icon(Icons.category),
                        filled: true,
                        fillColor: Colors.grey[50],
                      ),
                      items: widget.categories.map((category) {
                        return DropdownMenuItem(
                          value: category,
                          child: Text(
                            widget.categoryNames[category] ?? category,
                          ),
                        );
                      }).toList(),
                      onChanged: (value) {
                        if (value != null) {
                          setState(() => _selectedCategory = value);
                        }
                      },
                      validator: (value) {
                        if (value == null || value.isEmpty) {
                          return 'Vui lòng chọn loại món';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 16),

                    // Price
                    TextFormField(
                      controller: _giaController,
                      decoration: InputDecoration(
                        labelText: 'Giá (VNĐ) *',
                        hintText: 'Nhập giá món ăn',
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                        prefixIcon: const Icon(Icons.attach_money),
                        filled: true,
                        fillColor: Colors.grey[50],
                      ),
                      keyboardType: TextInputType.number,
                      validator: (value) {
                        if (value == null || value.isEmpty) {
                          return 'Vui lòng nhập giá';
                        }
                        final price = double.tryParse(value);
                        if (price == null || price <= 0) {
                          return 'Vui lòng nhập giá hợp lệ';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 16),

                    // Description
                    TextFormField(
                      controller: _moTaController,
                      decoration: InputDecoration(
                        labelText: 'Mô tả (không bắt buộc)',
                        hintText: 'Nhập mô tả món ăn',
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                        prefixIcon: const Icon(Icons.description),
                        filled: true,
                        fillColor: Colors.grey[50],
                      ),
                      maxLines: 3,
                    ),
                    const SizedBox(height: 20),

                    // Display status
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: Colors.grey[50],
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: Colors.grey[300]!),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Trạng thái hiển thị',
                            style: TextStyle(
                              fontWeight: FontWeight.w600,
                              fontSize: 16,
                              color: Colors.grey,
                            ),
                          ),
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              Expanded(
                                child: _buildStatusButton(
                                  icon: Icons.visibility,
                                  label: 'Hiển thị',
                                  isSelected: _conHang,
                                  color: Colors.green,
                                  onTap: () => setState(() => _conHang = true),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: _buildStatusButton(
                                  icon: Icons.visibility_off,
                                  label: 'Ẩn',
                                  isSelected: !_conHang,
                                  color: Colors.orange,
                                  onTap: () => setState(() => _conHang = false),
                                ),
                              ),
                            ],
                          ),
                          if (!_conHang)
                            Padding(
                              padding: const EdgeInsets.only(top: 12),
                              child: Row(
                                children: [
                                  Icon(
                                    Icons.info,
                                    size: 16,
                                    color: Colors.orange[700],
                                  ),
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: Text(
                                      'Sản phẩm ẩn sẽ không hiển thị cho khách hàng',
                                      style: TextStyle(
                                        fontSize: 13,
                                        color: Colors.orange[700],
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 24),

              // Action buttons
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: _isSaving
                          ? null
                          : () => Navigator.pop(context),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.grey[700],
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        side: BorderSide(color: Colors.grey[400]!),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      child: const Text('Hủy'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: ElevatedButton(
                      onPressed: _isSaving ? null : _saveProduct,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.red,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      child: _isSaving
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Text(
                              'Lưu',
                              style: TextStyle(fontWeight: FontWeight.bold),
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

  Widget _buildStatusButton({
    required IconData icon,
    required String label,
    required bool isSelected,
    required Color color,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
        decoration: BoxDecoration(
          color: isSelected ? color.withOpacity(0.15) : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: isSelected ? color : Colors.grey[300]!,
            width: isSelected ? 2 : 1,
          ),
        ),
        child: Column(
          children: [
            Icon(icon, color: isSelected ? color : Colors.grey[600], size: 24),
            const SizedBox(height: 6),
            Text(
              label,
              style: TextStyle(
                fontWeight: FontWeight.w500,
                color: isSelected ? color : Colors.grey[600],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
