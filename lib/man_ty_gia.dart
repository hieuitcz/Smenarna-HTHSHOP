// Màn Tỷ giá & Báo cáo — theo mockup man-ty-gia-bao-cao.png (v2):
// bảng tỷ giá chủ sửa được + chốt ca hôm nay + lãi từng loại tiền.
// Nhân viên CHỈ xem được bảng tỷ giá, không thấy nút sửa, nút báo
// cáo, nút chốt ca — các phần đó chỉ hiện khi đã đăng nhập chủ.
// (Theo skill tiered_role_visibility: ẩn hẳn, không hiện rồi khóa.)
import 'dart:io';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';

import 'dieu_khien.dart';
import 'dinh_dang.dart';
import 'ho_tro_ui.dart';
import 'in_phieu.dart';
import 'ios_theme.dart';
import 'mo_hinh.dart';

class ManTyGia extends StatefulWidget {
  final DieuKhien dieuKhien;
  final VoidCallback lamMoi;

  const ManTyGia({super.key, required this.dieuKhien, required this.lamMoi});

  @override
  State<ManTyGia> createState() => _ManTyGiaState();
}

class _ManTyGiaState extends State<ManTyGia> {
  DieuKhien get _dk => widget.dieuKhien;
  DateTime _ngay = DateTime.now();
  final Map<String, TextEditingController> _mua = {};
  final Map<String, TextEditingController> _ban = {};
  bool _dangLuuGia = false;

  @override
  void initState() {
    super.initState();
    _napGiaVaoO();
  }

  void _napGiaVaoO() {
    for (final c in [..._mua.values, ..._ban.values]) {
      c.dispose();
    }
    _mua.clear();
    _ban.clear();
    for (final tien in cacTien) {
      _mua[tien] = TextEditingController(
        text: (_dk.duLieu.tyGia[tien]?.mua ?? 0).round().toString(),
      );
      _ban[tien] = TextEditingController(
        text: (_dk.duLieu.tyGia[tien]?.ban ?? 0).round().toString(),
      );
    }
  }

  @override
  void dispose() {
    for (final c in [..._mua.values, ..._ban.values]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _luuTyGia() async {
    if (_dangLuuGia) return;
    final moi = <String, TyGiaTien>{};
    for (final tien in cacTien) {
      final mua = docSoTien(_mua[tien]!.text);
      final ban = docSoTien(_ban[tien]!.text);
      if (mua == null || ban == null) {
        hienThongBao(context, 'Tỷ giá $tien chưa đúng.', loi: true);
        return;
      }
      moi[tien] = TyGiaTien(mua: mua, ban: ban);
    }
    setState(() => _dangLuuGia = true);
    // luuTyGia kiểm tra lại quyền chủ ở trong hàm.
    final loi = await _dk.luuTyGia(moi);
    if (!mounted) return;
    setState(() => _dangLuuGia = false);
    if (loi != null) {
      hienThongBao(context, loi, loi: true);
      return;
    }
    widget.lamMoi();
    hienThongBao(context, 'Đã lưu tỷ giá mới.');
  }

  Future<void> _chotCa() async {
    final baoCao = _dk.baoCaoNgay(_ngay);
    if (baoCao.soGiaoDich == 0) {
      hienThongBao(context, 'Ngày này chưa có giao dịch nào.', loi: true);
      return;
    }
    final dongY = await hoiXacNhan(
      context,
      tieuDe: 'Chốt ca ${dinhDangNgaySec(_ngay)}?',
      noiDung:
          'Mua vào ${dinhDangKc(baoCao.muaVao)}, bán ra '
          '${dinhDangKc(baoCao.banRa)}, lãi ${dinhDangKc(baoCao.lai.round())}, '
          '${baoCao.soGiaoDich} giao dịch. Chốt rồi thì các phiếu ngày này '
          'không sửa được nữa.',
      nutDongY: 'Chốt ca',
    );
    if (!dongY) return;
    final loi = await _dk.chotCa(_ngay);
    if (!mounted) return;
    if (loi != null) {
      hienThongBao(context, loi, loi: true);
      return;
    }
    widget.lamMoi();
    setState(() {});
    hienThongBao(context, 'Đã chốt ca ${dinhDangNgaySec(_ngay)}.');
  }

  Future<void> _xuatCsv() async {
    final baoCao = _dk.baoCaoNgay(_ngay);
    final csv = veBaoCaoNgayCsv(_dk.duLieu, _ngay, baoCao);
    try {
      final thuMuc = await getApplicationDocumentsDirectory();
      final ten = 'doi-tien-bao-cao-${khoaNgay(_ngay)}.csv';
      final tep = File('${thuMuc.path}/$ten');
      await tep.writeAsString(csv);
      if (mounted) {
        hienThongBao(context, 'Đã xuất CSV: ${tep.path}');
      }
    } catch (e) {
      if (mounted) hienThongBao(context, 'Xuất CSV lỗi: $e', loi: true);
    }
  }

  // Xuất PDF = LƯU FILE A4 vào Documents (không in): báo cáo ngày là
  // khổ A4, còn máy in mặc định là máy nhiệt 80mm (để in phiếu) nên
  // in thẳng sẽ chỉ ra dải trái ~72mm của trang A4, mất phần lớn
  // nội dung. Muốn in báo cáo thì mở file bằng trình đọc PDF rồi in
  // ra máy in A4. Làm y hệt _xuatCsv bên trên.
  Future<void> _xuatPdf() async {
    final baoCao = _dk.baoCaoNgay(_ngay);
    try {
      final pdf = await veBaoCaoNgayPdf(_dk.duLieu, _ngay, baoCao);
      final thuMuc = await getApplicationDocumentsDirectory();
      final ten = 'doi-tien-bao-cao-${khoaNgay(_ngay)}.pdf';
      final tep = File('${thuMuc.path}/$ten');
      await tep.writeAsBytes(pdf);
      if (mounted) {
        hienThongBao(context, 'Đã xuất PDF: ${tep.path}');
      }
    } catch (e) {
      if (mounted) hienThongBao(context, 'Xuất PDF lỗi: $e', loi: true);
    }
  }

  Future<void> _doiNgay(int soNgay) async {
    setState(() {
      _ngay = _ngay.add(Duration(days: soNgay));
    });
  }

  @override
  Widget build(BuildContext context) {
    final laChu = _dk.laChu;
    final baoCao = laChu ? _dk.baoCaoNgay(_ngay) : null;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Tỷ giá & Báo cáo',
                  style: TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.bold,
                    color: iosLabel,
                  ),
                ),
              ),
              if (laChu)
                const Chip(
                  label: Text(
                    'CHỦ',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                  ),
                  backgroundColor: iosIndigo,
                ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            laChu
                ? 'Hôm nay, ${dinhDangNgaySec(_ngay)} • Chốt ca 17:30'
                : 'Bảng tỷ giá hôm nay — nhân viên chỉ xem',
            style: const TextStyle(fontSize: 14, color: iosSecondary),
          ),
          const SizedBox(height: 16),
          // Bảng tỷ giá.
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'Kurzovní lístek — Exchange Rates',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: iosLabel,
                      ),
                    ),
                    if (laChu)
                      PrimaryButton(
                        label: _dangLuuGia ? 'Đang lưu…' : 'Lưu tỷ giá',
                        onPressed: _dangLuuGia ? null : _luuTyGia,
                      ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  laChu
                      ? 'Chỉ chủ sửa được. Nhân viên chỉ xem bảng, không thấy màn này.'
                      : 'Muốn sửa tỷ giá, bấm nút đăng nhập chủ ở đầu trang.',
                  style: const TextStyle(fontSize: 12, color: iosSecondary),
                ),
                const SizedBox(height: 10),
                _hangGia(
                  'Tiền',
                  'Tên tiền',
                  'NÁKUP • WE BUY (Kč)',
                  'PRODEJ • WE SELL (Kč)',
                  laTieuDe: true,
                ),
                const Divider(height: 8),
                for (final tien in cacTien)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Row(
                      children: [
                        Expanded(
                          flex: 1,
                          child: Row(
                            children: [
                              coTien(tien),
                              const SizedBox(width: 8),
                              Text(
                                tien,
                                style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Expanded(
                          flex: 2,
                          child: Text(
                            tenTien[tien] ?? tien,
                            style: const TextStyle(fontSize: 14),
                          ),
                        ),
                        Expanded(
                          flex: 2,
                          child: Column(
                            children: [
                              laChu
                                  ? _oGia(_mua[tien]!)
                                  : Text(
                                      '${_dk.duLieu.tyGia[tien]?.mua.round() ?? 0}',
                                      textAlign: TextAlign.center,
                                      style: const TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                              // Giá mua tiền cũ (mua − 2) để chủ đối chiếu.
                              Text(
                                'tiền cũ: ${tyGiaMuaTienCu(_dk.duLieu.tyGia[tien]?.mua ?? 0).round()}',
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: iosSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Expanded(
                          flex: 2,
                          child: laChu
                              ? _oGia(_ban[tien]!)
                              : Text(
                                  '${_dk.duLieu.tyGia[tien]?.ban.round() ?? 0}',
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                        ),
                      ],
                    ),
                  ),
                const SizedBox(height: 8),
                const Center(
                  child: Text(
                    '0% COMMISSION • BEZ POPLATKU',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: iosTealDark,
                    ),
                  ),
                ),
              ],
            ),
          ),
          // Phần báo cáo + chốt ca: CHỈ CHỦ thấy.
          if (laChu && baoCao != null) ...[
            const SizedBox(height: 16),
            Row(
              children: [
                IconButton(
                  icon: const Icon(Icons.chevron_left, color: iosIndigo),
                  onPressed: () => _doiNgay(-1),
                ),
                Expanded(
                  child: Center(
                    child: Text(
                      'Chốt ca — ${dinhDangNgaySec(_ngay)}'
                      '${baoCao.daChotCa ? ' • Đã chốt' : ''}',
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.chevron_right, color: iosIndigo),
                  onPressed: () => _doiNgay(1),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: _oBaoCaoSo(
                    'TỔNG MUA VÀO',
                    dinhDangKc(baoCao.muaVao),
                    'Quầy mua ngoại tệ',
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _oBaoCaoSo(
                    'TỔNG BÁN RA',
                    dinhDangKc(baoCao.banRa),
                    'Quầy bán ngoại tệ',
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: _oBaoCaoSo(
                    'LÃI CHÊNH LỆCH',
                    dinhDangKc(baoCao.lai.round()),
                    'Chênh lệch mua — bán',
                    noiBat: true,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _oBaoCaoSo(
                    'SỐ GIAO DỊCH',
                    '${baoCao.soGiaoDich}',
                    'Mua + Bán',
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Chi tiết theo loại tiền',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: iosLabel,
                    ),
                  ),
                  const SizedBox(height: 8),
                  _hangBaoCao(
                    'Tiền',
                    'Mua vào',
                    'Bán ra',
                    'Lãi',
                    laTieuDe: true,
                  ),
                  const Divider(height: 8),
                  for (final tien in cacTien)
                    _hangBaoCao(
                      tien,
                      dinhDangKc(baoCao.theoTien[tien]!.muaVao),
                      dinhDangKc(baoCao.theoTien[tien]!.banRa),
                      dinhDangKc(baoCao.theoTien[tien]!.lai.round()),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: PrimaryButton(
                    label: baoCao.daChotCa ? 'Đã chốt ca' : 'Chốt ca',
                    onPressed: baoCao.daChotCa ? null : _chotCa,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TintedButton(
                    label: 'Xuất Excel (CSV)',
                    icon: Icons.table_chart_outlined,
                    tint: iosBlue,
                    onPressed: _xuatCsv,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TintedButton(
                    label: 'Xuất PDF',
                    icon: Icons.picture_as_pdf_outlined,
                    tint: iosTealDark,
                    onPressed: _xuatPdf,
                  ),
                ),
              ],
            ),
          ],
          if (!laChu) ...[
            const SizedBox(height: 16),
            AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'Phần báo cáo và chốt ca chỉ chủ mới xem được.',
                    style: TextStyle(fontSize: 15, color: iosLabel),
                  ),
                  const SizedBox(height: 10),
                  PrimaryButton(
                    label: 'Đăng nhập chủ',
                    icon: Icons.lock_outline,
                    onPressed: () async {
                      final ok = await hoiPinChu(context, _dk);
                      if (ok) {
                        widget.lamMoi();
                        setState(() {
                          _napGiaVaoO();
                        });
                      }
                    },
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _oGia(TextEditingController dieuKhien) {
    return CupertinoTextField(
      controller: dieuKhien,
      keyboardType: TextInputType.number,
      textAlign: TextAlign.center,
      decoration: BoxDecoration(
        color: iosPageBg,
        borderRadius: BorderRadius.circular(10),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 9),
      style: const TextStyle(
        fontSize: 16,
        fontWeight: FontWeight.bold,
        color: iosLabel,
      ),
    );
  }

  Widget _hangGia(
    String a,
    String b,
    String c,
    String d, {
    bool laTieuDe = false,
  }) {
    final kieu = TextStyle(
      fontSize: laTieuDe ? 12 : 15,
      fontWeight: laTieuDe ? FontWeight.w600 : FontWeight.bold,
      color: laTieuDe ? iosSecondary : iosLabel,
    );
    return Row(
      children: [
        Expanded(flex: 1, child: Text(a, style: kieu)),
        Expanded(flex: 2, child: Text(b, style: kieu)),
        Expanded(
          flex: 2,
          child: Text(c, textAlign: TextAlign.center, style: kieu),
        ),
        Expanded(
          flex: 2,
          child: Text(d, textAlign: TextAlign.center, style: kieu),
        ),
      ],
    );
  }

  Widget _oBaoCaoSo(
    String nhan,
    String giaTri,
    String phu, {
    bool noiBat = false,
  }) {
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            nhan,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: iosSecondary,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            giaTri,
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.bold,
              color: noiBat ? iosTealDark : iosLabel,
            ),
          ),
          Text(phu, style: const TextStyle(fontSize: 12, color: iosSecondary)),
        ],
      ),
    );
  }

  Widget _hangBaoCao(
    String a,
    String b,
    String c,
    String d, {
    bool laTieuDe = false,
  }) {
    final kieu = TextStyle(
      fontSize: laTieuDe ? 12 : 15,
      fontWeight: laTieuDe ? FontWeight.w600 : FontWeight.bold,
      color: laTieuDe ? iosSecondary : iosLabel,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(flex: 1, child: Text(a, style: kieu)),
          Expanded(
            flex: 2,
            child: Text(b, textAlign: TextAlign.right, style: kieu),
          ),
          Expanded(
            flex: 2,
            child: Text(c, textAlign: TextAlign.right, style: kieu),
          ),
          Expanded(
            flex: 2,
            child: Text(d, textAlign: TextAlign.right, style: kieu),
          ),
        ],
      ),
    );
  }
}
