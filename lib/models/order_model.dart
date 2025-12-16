import 'package:flutter/material.dart';

class Order {
  final int id;
  final String maDon;
  final int nguoiDungId;
  final String tenNguoiNhan;
  final String soDienThoaiNhan;
  final String diaChiGiao;
  final double tongTienMon;
  final double tienShip;
  final double thanhTien;
  final String phuongThucTT;
  final String trangThai;
  final int? shipperId;
  final String? ghiChu;
  final DateTime ngayDat;

  Order({
    required this.id,
    required this.maDon,
    required this.nguoiDungId,
    required this.tenNguoiNhan,
    required this.soDienThoaiNhan,
    required this.diaChiGiao,
    required this.tongTienMon,
    required this.tienShip,
    required this.thanhTien,
    required this.phuongThucTT,
    required this.trangThai,
    this.shipperId,
    this.ghiChu,
    required this.ngayDat,
  });

  factory Order.fromMap(Map<String, dynamic> map) {
    return Order(
      id: map['id'] ?? 0,
      maDon: map['maDon'] ?? '',
      nguoiDungId: map['nguoiDungId'] ?? 0,
      tenNguoiNhan: map['tenNguoiNhan'] ?? '',
      soDienThoaiNhan: map['soDienThoaiNhan'] ?? '',
      diaChiGiao: map['diaChiGiao'] ?? '',
      tongTienMon: (map['tongTienMon'] ?? 0).toDouble(),
      tienShip: (map['tienShip'] ?? 0).toDouble(),
      thanhTien: (map['thanhTien'] ?? 0).toDouble(),
      phuongThucTT: map['phuongThucTT'] ?? 'tien_mat',
      trangThai: map['trangThai'] ?? 'cho_xac_nhan',
      shipperId: map['shipperId'],
      ghiChu: map['ghiChu'],
      ngayDat: DateTime.parse(map['ngayDat'] ?? DateTime.now().toString()),
    );
  }

  String get trangThaiText {
    switch (trangThai) {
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
        return trangThai;
    }
  }

  Color get trangThaiColor {
    switch (trangThai) {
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

  String get formattedTotal =>
      '${thanhTien.toInt().toString().replaceAllMapped(RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'), (Match m) => '${m[1]},')}đ';
}
