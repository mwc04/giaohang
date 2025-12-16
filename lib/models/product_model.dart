class Product {
  final int id;
  final String loai;
  final String tenMon;
  final double gia;
  final String? anhMon;
  final String? moTa;
  final bool conHang;
  final DateTime ngayTao;

  Product({
    required this.id,
    required this.loai,
    required this.tenMon,
    required this.gia,
    this.anhMon,
    this.moTa,
    required this.conHang,
    required this.ngayTao,
  });

  factory Product.fromMap(Map<String, dynamic> map) {
    return Product(
      id: map['id'] ?? 0,
      loai: map['loai'] ?? '',
      tenMon: map['tenMon'] ?? '',
      gia: (map['gia'] ?? 0).toDouble(),
      anhMon: map['anhMon'],
      moTa: map['moTa'],
      conHang: map['conHang'] == 1,
      ngayTao: DateTime.parse(map['ngayTao'] ?? DateTime.now().toString()),
    );
  }

  String get formattedPrice =>
      '${gia.toInt().toString().replaceAllMapped(RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'), (Match m) => '${m[1]},')}đ';
}
