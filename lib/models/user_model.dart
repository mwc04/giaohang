// lib/models/user_model.dart
import 'package:intl/intl.dart';

class User {
  final int id;
  final String phanQuyen;
  final String ten;
  final String taiKhoan;
  final String matKhau;
  final String soDienThoai;
  final String? diaChi;
  final DateTime ngayTao;

  User({
    required this.id,
    required this.phanQuyen,
    required this.ten,
    required this.taiKhoan,
    required this.matKhau,
    required this.soDienThoai,
    this.diaChi,
    required this.ngayTao,
  });

  factory User.fromMap(Map<String, dynamic> map) {
    print('=== DEBUG User.fromMap ===');
    print('Map keys: ${map.keys}');
    print('Map values: $map');

    // Xử lý ID
    final dynamic idValue = map['id'];
    int userId;

    if (idValue == null) {
      print('⚠️ WARNING: id is null, defaulting to 0');
      userId = 0;
    } else if (idValue is int) {
      userId = idValue;
      print('✓ id is int: $userId');
    } else if (idValue is String) {
      print('⚠️ id is String: "$idValue", converting to int');
      userId = int.tryParse(idValue) ?? 0;
    } else {
      print('⚠️ id is ${idValue.runtimeType}: $idValue, converting to int');
      userId = int.tryParse(idValue.toString()) ?? 0;
    }

    // Xử lý ngayTao
    DateTime createdDate;
    try {
      final ngayTaoValue = map['ngayTao'];
      if (ngayTaoValue is String) {
        createdDate = DateTime.parse(ngayTaoValue);
      } else if (ngayTaoValue is DateTime) {
        createdDate = ngayTaoValue;
      } else {
        createdDate = DateTime.now();
      }
    } catch (e) {
      print('⚠️ Error parsing ngayTao: $e');
      createdDate = DateTime.now();
    }

    final user = User(
      id: userId,
      phanQuyen: map['phanQuyen']?.toString() ?? 'khach_hang',
      ten: map['ten']?.toString() ?? '',
      taiKhoan: map['taiKhoan']?.toString() ?? '',
      matKhau: map['matKhau']?.toString() ?? '',
      soDienThoai: map['soDienThoai']?.toString() ?? '',
      diaChi: map['diaChi']?.toString(),
      ngayTao: createdDate,
    );

    print('Created User: ${user.toString()}');
    print('=======================');

    return user;
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'phanQuyen': phanQuyen,
      'ten': ten,
      'taiKhoan': taiKhoan,
      'matKhau': matKhau,
      'soDienThoai': soDienThoai,
      'diaChi': diaChi,
      'ngayTao': ngayTao.toIso8601String(),
    };
  }

  String get formattedNgayTao {
    return DateFormat('dd/MM/yyyy HH:mm').format(ngayTao);
  }

  bool get isAdmin => phanQuyen == 'admin';
  bool get isShipper => phanQuyen == 'shipper';
  bool get isCustomer => phanQuyen == 'khach_hang';

  @override
  String toString() {
    return 'User{id: $id, ten: "$ten", taiKhoan: "$taiKhoan", phanQuyen: "$phanQuyen", phone: "$soDienThoai"}';
  }
}
