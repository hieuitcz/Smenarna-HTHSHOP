// Màn chính — theo mockup man-chinh.png (v3, gọn):
// 2 nút rất to MUA / BÁN, thẻ Kurzovní lístek, thẻ Stav pokladny.
import 'package:flutter/material.dart';

import 'dieu_khien.dart';
import 'dinh_dang.dart';
import 'ios_theme.dart';
import 'man_doi_tien.dart';

class ManChinh extends StatelessWidget {
  final DieuKhien dieuKhien;
  final VoidCallback lamMoi;

  const ManChinh({super.key, required this.dieuKhien, required this.lamMoi});

  Future<void> _moDoiTien(BuildContext context, String loai) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ManDoiTien(dieuKhien: dieuKhien, loaiBanDau: loai),
      ),
    );
    lamMoi();
  }

  Widget _nutLon(
    BuildContext context, {
    required String loai,
    required String tieuDe,
    required String phuDe,
    required Color mau1,
    required Color mau2,
  }) {
    return InkWell(
      onTap: () => _moDoiTien(context, loai),
      borderRadius: BorderRadius.circular(20),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 26),
        decoration: BoxDecoration(
          gradient: LinearGradient(colors: [mau1, mau2]),
          borderRadius: BorderRadius.circular(20),
          boxShadow: [
            BoxShadow(
              color: mau1.withValues(alpha: 0.25),
              blurRadius: 14,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              tieuDe,
              style: const TextStyle(
                fontSize: 28,
                fontWeight: FontWeight.bold,
                color: Colors.white,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              phuDe,
              style: TextStyle(
                fontSize: 14,
                color: Colors.white.withValues(alpha: 0.85),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final duLieu = dieuKhien.duLieu;
    final homNay = DateTime.now();
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Đổi tiền',
            style: TextStyle(
              fontSize: 28,
              fontWeight: FontWeight.bold,
              color: iosLabel,
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            'Chọn Mua hoặc Bán để bắt đầu giao dịch',
            style: TextStyle(fontSize: 14, color: iosSecondary),
          ),
          const SizedBox(height: 16),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  children: [
                    _nutLon(
                      context,
                      loai: 'MUA',
                      tieuDe: 'MUA — WE BUY',
                      phuDe: 'Khách đưa ngoại tệ, nhận Kč',
                      mau1: iosIndigo,
                      mau2: iosBlue,
                    ),
                    const SizedBox(height: 16),
                    _nutLon(
                      context,
                      loai: 'BAN',
                      tieuDe: 'BÁN — WE SELL',
                      phuDe: 'Khách đưa Kč, nhận ngoại tệ',
                      mau1: iosTeal,
                      mau2: const Color(0xFF14B8A6),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  children: [
                    AppCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Expanded(
                                child: Text(
                                  'Kurzovní lístek — Exchange Rates',
                                  style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.bold,
                                    color: iosLabel,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                dinhDangNgaySec(homNay),
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: iosSecondary,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          _hangTyGia(
                            'Měna',
                            'NÁKUP • WE BUY',
                            'PRODEJ • WE SELL',
                            laTieuDe: true,
                          ),
                          const Divider(height: 8),
                          for (final tien in cacTien)
                            _hangTyGia(
                              tien,
                              '${duLieu.tyGia[tien]?.mua.round() ?? 0}',
                              '${duLieu.tyGia[tien]?.ban.round() ?? 0}',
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
                    const SizedBox(height: 16),
                    AppCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Quỹ tiền mặt',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              color: iosLabel,
                            ),
                          ),
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              Expanded(
                                child: _oQuy(
                                  'Kč',
                                  dinhDangKc(duLieu.quy['Kc'] ?? 0),
                                ),
                              ),
                              Expanded(
                                child: _oQuy(
                                  'EUR',
                                  dinhDangNgoaiTe(
                                    duLieu.quy['EUR'] ?? 0,
                                    'EUR',
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              Expanded(
                                child: _oQuy(
                                  'USD',
                                  dinhDangNgoaiTe(
                                    duLieu.quy['USD'] ?? 0,
                                    'USD',
                                  ),
                                ),
                              ),
                              Expanded(
                                child: _oQuy(
                                  'GBP',
                                  dinhDangNgoaiTe(
                                    duLieu.quy['GBP'] ?? 0,
                                    'GBP',
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _hangTyGia(String a, String b, String c, {bool laTieuDe = false}) {
    final kieu = TextStyle(
      fontSize: laTieuDe ? 12 : 16,
      fontWeight: laTieuDe ? FontWeight.w600 : FontWeight.bold,
      color: laTieuDe ? iosSecondary : iosLabel,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Expanded(
            flex: 2,
            child: anhCo.containsKey(a)
                ? Row(
                    children: [
                      coTien(a),
                      const SizedBox(width: 8),
                      Flexible(child: Text(a, style: kieu)),
                    ],
                  )
                : Text(a, style: kieu),
          ),
          Expanded(
            child: Text(b, textAlign: TextAlign.right, style: kieu),
          ),
          Expanded(
            child: Text(c, textAlign: TextAlign.right, style: kieu),
          ),
        ],
      ),
    );
  }

  Widget _oQuy(String nhan, String giaTri) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (anhCo.containsKey(nhan)) coTien(nhan, cao: 14),
        const SizedBox(height: 2),
        Text(
          giaTri,
          style: const TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.bold,
            color: iosLabel,
          ),
        ),
      ],
    );
  }
}
