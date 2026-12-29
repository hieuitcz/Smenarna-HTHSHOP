// Test bảng giá tivi + phiếu in mẫu FORTIA + nhập dữ liệu cũ.
import 'dart:convert';
import 'dart:io';

import 'package:doi_tien_bang_gia/bang_gia_logic.dart';
import 'package:doi_tien_bang_gia/in_phieu.dart';
import 'package:doi_tien_bang_gia/kho_du_lieu.dart';
import 'package:doi_tien_bang_gia/mo_hinh.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('Phiếu mẫu FORTIA: định dạng tiền/ngày/giờ/tiêu đề', () {
    expect(dinhDangTienPhieu(1100), '1 100,00');
    expect(dinhDangTienPhieu(22), '22,00');
    expect(dinhDangTienPhieu(0), '0,00');
    expect(dinhDangSoLuongPhieu(50), '50');
    expect(dinhDangSoLuongPhieu(50.5), '50,50');
    expect(ngayPhieu(DateTime(2026, 12, 27)), '27.12.2026');
    expect(gioPhieu(DateTime(2026, 12, 27, 11, 3, 2)), '11:03:02');
    expect(tieuDePhieu('MUA'), 'Nákupní odpočet / Receipt - buy');
    expect(tieuDePhieu('BAN'), 'Prodejní odpočet / Receipt - sell');
  });

  test('Phiếu mẫu ảnh: 50 EUR x 22,00 = 1 100,00, zaokr. 0,00', () {
    final giaoDich = GiaoDich(
      so: 32,
      ngay: DateTime(2026, 12, 27, 11, 3, 2),
      loai: 'MUA',
      dong: const [
        DongGiaoDich(tien: 'EUR', soTien: 50, tyGia: 22, tyGiaMua: 22),
      ],
      nhanVien: 'Monika',
    );
    expect(giaoDich.tongKc, 1100);
    expect(tinhZaokrouhleni(giaoDich), 0);
  });

  test('Thông tin phiếu mặc định đúng ảnh mẫu', () {
    final tt = ThongTinPhieu();
    expect(tt.congTy, 'HTH SHOP s.r.o.');
    expect(tt.diaChiCongTy, 'Mezibranská 1482/11');
    expect(tt.maSoThue, '05105846');
    expect(tt.chiNhanh, 'Směnárna HTH SHOP s.r.o.');
    expect(tt.diaChiChiNhanh, 'Celetná 558/12');
    expect(tt.email, 'jangnara2012@gmail.com');
    expect(tt.dienThoai, '+420 774 442 868');
  });

  test('Bảng giá lấy tỉ giá EUR/USD/GBP/CHF từ dữ liệu Đổi tiền', () {
    final duLieu = DuLieu.macDinh();
    duLieu.tyGia['EUR'] = const TyGiaTien(mua: 23, ban: 24.44);
    final bang = AppSettings.tuDuLieu(duLieu);
    expect(bang.currencies.map((c) => c.code), ['EUR', 'USD', 'GBP', 'CHF']);
    expect(bang.currencies.first.buy, 23);
    expect(bang.currencies.first.sell, 24.44);
    expect(bang.currencies.last.name, 'Švýcarský frank');
    expect(bang.companyName, 'Směnárna HTH SHOP s.r.o.');
    expect(bang.companyId, '05105846');
  });

  test('Cài đặt bảng giá + phiếu lưu/đọc JSON không mất', () {
    final duLieu = DuLieu.macDinh();
    duLieu.thongTinPhieu.congTy = 'CONG TY ABC';
    duLieu.bangGia.manChieu = '2';
    duLieu.bangGia.tuDongChieu = true;
    duLieu.thongTinPhieu.chiNhanh = 'Směnárna ABC';
    final docLai = DuLieu.fromJson(
      jsonDecode(jsonEncode(duLieu.toJson())) as Map<String, dynamic>,
    );
    expect(docLai.thongTinPhieu.congTy, 'CONG TY ABC');
    expect(AppSettings.tuDuLieu(docLai).companyName, 'Směnárna CONG TY ABC');
    expect(docLai.bangGia.manChieu, '2');
    expect(docLai.bangGia.tuDongChieu, isTrue);
    expect(docLai.thongTinPhieu.chiNhanh, 'Směnárna ABC');
    expect(docLai.tyGia['CHF']!.mua, 25.02);
  });

  test('Lần mở đầu nhập dữ liệu app Đổi tiền cũ, file cũ giữ nguyên', () async {
    final goc = await Directory.systemTemp.createTemp('dtbg-test');
    final thuMucMoi = Directory('${goc.path}/Doi Tien Bang Gia');
    final thuMucCu = Directory('${goc.path}/Doi tien HTHSHOP');
    await thuMucCu.create(recursive: true);
    final cu = DuLieu.macDinh();
    cu.tyGia['EUR'] = const TyGiaTien(mua: 21, ban: 26);
    cu.quy['Kc'] = 5000;
    final tepCu = File('${thuMucCu.path}/doi-tien.json');
    await tepCu.writeAsString(jsonEncode(cu.toJson()));
    final noiDungCu = await tepCu.readAsString();

    final kho = KhoDuLieu(thuMucGhiDe: thuMucMoi);
    final duLieu = await kho.docDuLieu();
    expect(duLieu.tyGia['EUR']!.mua, 21);
    expect(duLieu.quy['Kc'], 5000);
    // File mới đã được tạo, file cũ không bị đụng.
    expect(
      await File('${thuMucMoi.path}/doi-tien-bang-gia.json').exists(),
      isTrue,
    );
    expect(await tepCu.readAsString(), noiDungCu);
    await goc.delete(recursive: true);
  });

  test('Cashier: phiếu trống tên thì lấy tên nhân viên trong Cài đặt', () {
    final duLieu = DuLieu.macDinh()..nhanVien = 'Monika';
    GiaoDich phieu(String nhanVien) => GiaoDich(
      so: 1,
      ngay: DateTime(2026, 12, 29),
      loai: 'MUA',
      dong: const [
        DongGiaoDich(tien: 'EUR', soTien: 50, tyGia: 22, tyGiaMua: 22),
      ],
      nhanVien: nhanVien,
    );
    expect(tenCashier(duLieu, phieu('')), 'Monika');
    expect(tenCashier(duLieu, phieu('Hiếu Lê')), 'Hiếu Lê');
  });

  test(
    'Phiếu đủ điều khoản dài: chia trang 297mm, không 1 trang vô hạn',
    () async {
      final duLieu = DuLieu.macDinh()..nhanVien = 'Monika';
      final pdf = await vePhieuPdf(
        duLieu,
        GiaoDich(
          so: 32,
          ngay: DateTime(2026, 12, 27, 11, 3, 2),
          loai: 'MUA',
          dong: const [
            DongGiaoDich(tien: 'EUR', soTien: 50, tyGia: 22, tyGiaMua: 22),
          ],
          nhanVien: '',
        ),
      );
      // Mỗi trang 1 MediaBox; phiếu ~455mm phải ra 2 trang 297mm để
      // máy in nhiệt in tiếp phần tiếng Anh + cashier, không cắt.
      final soTrang = 'MediaBox'.allMatches(String.fromCharCodes(pdf)).length;
      expect(soTrang, greaterThanOrEqualTo(2));
    },
  );
}
