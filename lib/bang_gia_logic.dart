// Logic bảng giá tivi — port từ Slide Bảng Giá 1.0.21 (bản anh đã
// duyệt trên máy thật), rút gọn: tỉ giá lấy trực tiếp từ dữ liệu
// Đổi tiền (EUR/USD/GBP/CHF mua/bán), chữ trên bảng lấy từ
// CaiDatBangGia trong Cài đặt.
import 'mo_hinh.dart';

/// 1 loại tiền trên bảng: tên, mã, số lượng, giá mua/bán, cờ.
class CurrencyRate {
  final String name;
  final String code;
  final int amount;
  final double buy;
  final double sell;
  final String flag;

  const CurrencyRate({
    required this.name,
    required this.code,
    this.amount = 1,
    required this.buy,
    required this.sell,
    this.flag = 'none',
  });
}

/// Hiện tỉ giá kiểu Séc: 2 số thập phân, dấu phẩy ("23,00").
String formatRate(double value) =>
    value.toStringAsFixed(2).replaceAll('.', ',');

/// Ngày hiện trên bảng: dd.MM.yyyy theo ngày hiện tại của máy.
String formatBoardDate(DateTime date) {
  final d = date.day.toString().padLeft(2, '0');
  final m = date.month.toString().padLeft(2, '0');
  return '$d.$m.${date.year}';
}

/// Thứ tự + tên + cờ 4 loại tiền chính trên bảng.
const List<({String code, String name, String flag})> cacTienBangGia = [
  (code: 'EUR', name: 'Euro', flag: 'eu'),
  (code: 'USD', name: 'Americký dolar', flag: 'us'),
  (code: 'GBP', name: 'Anglická libra', flag: 'uk'),
  (code: 'CHF', name: 'Švýcarský frank', flag: 'ch'),
];

/// Dữ liệu hiện trên bảng giá (rate_board.dart vẽ từ đây).
class AppSettings {
  final String companyName;
  final String companyId;
  final String website;
  final String headerLeft;
  final String headerRight;
  final String footerCz;
  final String footerEn;
  final List<CurrencyRate> currencies;

  const AppSettings({
    required this.companyName,
    required this.companyId,
    required this.website,
    required this.headerLeft,
    required this.headerRight,
    required this.footerCz,
    required this.footerEn,
    required this.currencies,
  });

  /// Dựng từ dữ liệu Đổi tiền: chữ từ Cài đặt bảng giá, tỉ giá
  /// mua/bán trực tiếp từ bảng tỉ giá của app.
  factory AppSettings.tuDuLieu(DuLieu duLieu) {
    final bg = duLieu.bangGia;
    return AppSettings(
      // Tên công ty + IČ dùng chung với đầu phiếu in (một chỗ nhập).
      companyName: duLieu.thongTinPhieu.congTy.trim().isEmpty
          ? 'Směnárna'
          : 'Směnárna ${duLieu.thongTinPhieu.congTy.trim()}',
      companyId: duLieu.thongTinPhieu.maSoThue,
      website: bg.trangWeb,
      headerLeft: bg.chuTrai,
      headerRight: bg.chuPhai,
      footerCz: bg.chuCuoiSec,
      footerEn: bg.chuCuoiAnh,
      currencies: [
        for (final tien in cacTienBangGia)
          CurrencyRate(
            name: tien.name,
            code: tien.code,
            buy: duLieu.tyGia[tien.code]?.mua ?? 0,
            sell: duLieu.tyGia[tien.code]?.ban ?? 0,
            flag: tien.flag,
          ),
      ],
    );
  }
}
