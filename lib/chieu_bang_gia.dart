// Chiếu bảng giá lên tivi: cửa sổ thứ hai của chính app này,
// chạy như tiến trình phụ với tham số --bang-gia. Màn chính vẫn
// dùng Đổi tiền bình thường; tiến trình bảng giá đọc lại file dữ
// liệu mỗi giây nên sửa tỉ giá là tivi đổi ngay.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:window_manager/window_manager.dart';

import 'bang_gia_logic.dart';
import 'man_hinh_win32.dart';
import 'mo_hinh.dart';
import 'rate_board.dart';

/// Tham số dòng lệnh mở cửa sổ bảng giá.
const String thamSoBangGia = '--bang-gia';

/// Điều khiển tiến trình chiếu bảng giá từ màn chính.
class DieuKhienChieu {
  Process? _tienTrinh;

  bool get dangChieu => _tienTrinh != null;

  /// Mở cửa sổ bảng giá (đang mở rồi thì thôi). Trả lỗi hoặc null.
  Future<String?> bat(String duongDanDuLieu) async {
    if (_tienTrinh != null) return null;
    try {
      final tienTrinh = await Process.start(Platform.resolvedExecutable, [
        thamSoBangGia,
        '--du-lieu=$duongDanDuLieu',
      ]);
      _tienTrinh = tienTrinh;
      // Tiến trình tự thoát (Esc trên tivi) thì quên handle để
      // bấm Chiếu lại mở được cửa sổ mới.
      unawaited(
        tienTrinh.exitCode.then((_) {
          if (identical(_tienTrinh, tienTrinh)) _tienTrinh = null;
        }),
      );
      return null;
    } catch (e) {
      return 'Không mở được cửa sổ bảng giá: $e';
    }
  }

  /// Tắt cửa sổ bảng giá.
  void tat() {
    _tienTrinh?.kill();
    _tienTrinh = null;
  }
}

// ---------- Khởi động cùng Windows (registry HKCU\...\Run) ----------

const String _tenGiaTriKhoiDong = 'SmenarnaHTHSHOP';
const String _khoaRun = r'HKCU\Software\Microsoft\Windows\CurrentVersion\Run';

Future<bool> _chayReg(List<String> thamSo) async {
  try {
    final ketQua = await Process.run('reg', thamSo);
    return ketQua.exitCode == 0;
  } catch (_) {
    return false;
  }
}

/// true khi app đang bật khởi động cùng Windows.
Future<bool> dangKhoiDongCungWindows() =>
    _chayReg(['query', _khoaRun, '/v', _tenGiaTriKhoiDong]);

/// Bật/tắt khởi động cùng Windows cho exe hiện tại. Tắt khi chưa
/// có sẵn cũng coi như xong (reg delete trả lỗi khi value không
/// tồn tại).
Future<bool> datKhoiDongCungWindows(bool bat) async {
  if (bat) {
    return _chayReg([
      'add',
      _khoaRun,
      '/v',
      _tenGiaTriKhoiDong,
      '/t',
      'REG_SZ',
      '/d',
      '"${Platform.resolvedExecutable}"',
      '/f',
    ]);
  }
  if (!await dangKhoiDongCungWindows()) return true;
  return _chayReg(['delete', _khoaRun, '/v', _tenGiaTriKhoiDong, '/f']);
}

// ---------- Cửa sổ bảng giá (tiến trình phụ) ----------

/// Đặt cửa sổ bảng giá toàn màn hình trên màn đã chọn:
/// 'auto' = màn phụ đầu tiên (tivi, không phải màn chính),
/// '1'/'2'/'3' = màn số đó. Chỉ có 1 màn thì chiếu luôn màn đó.
///
/// Trình tự như Slide Bảng Giá 1.0.21 (đã đúng trên máy thật):
/// chờ cửa sổ sẵn sàng -> bỏ khung -> hiện -> MoveWindow (Win32)
/// tới đúng rect vật lý của màn đích. KHÔNG dùng screen_retriever
/// (tọa độ sai trên máy cửa hàng) và KHÔNG setFullScreen (ghim cửa
/// sổ vào màn máy tính nó đang đứng — lỗi bản 1.0.2).
Future<void> datCuaSoBangGia(String manChieu) async {
  await windowManager.ensureInitialized();
  try {
    await windowManager.waitUntilReadyToShow(
      const WindowOptions(title: 'Bảng Giá', backgroundColor: Colors.black),
    );
    await windowManager.setTitle('Bảng Giá');
    try {
      await windowManager.setAsFrameless();
    } catch (_) {}
    await windowManager.show();
    var daDoi = false;
    if (Platform.isWindows) {
      final cacMan = await docDanhSachManHinh();
      if (cacMan.isNotEmpty) {
        final man = cacMan[chonManChieu(cacMan, manChieu)];
        daDoi = await doiCuaSoToiKhung(man.rect);
      }
    }
    if (!daDoi) {
      // Không đọc được màn hình Win32: toàn màn hình tại chỗ còn
      // hơn cửa sổ nhỏ lơ lửng.
      try {
        await windowManager.setFullScreen(true);
      } catch (_) {}
    }
    await windowManager.focus();
  } catch (_) {
    // Lỗi gì cũng hiện cửa sổ lên, không bao giờ chiếu mà không
    // thấy bảng giá.
    try {
      await windowManager.show();
      await windowManager.focus();
    } catch (_) {}
  }
}

/// Màn bảng giá toàn màn hình: đọc lại file dữ liệu mỗi giây,
/// ngày tự theo máy, Esc đóng cửa sổ bảng giá.
class ManBangGia extends StatefulWidget {
  final String duongDanDuLieu;
  const ManBangGia({super.key, required this.duongDanDuLieu});

  @override
  State<ManBangGia> createState() => _ManBangGiaState();
}

class _ManBangGiaState extends State<ManBangGia> {
  DuLieu _duLieu = DuLieu.macDinh();
  String _noiDungCu = '';
  Timer? _henGio;

  @override
  void initState() {
    super.initState();
    _docLai();
    _henGio = Timer.periodic(const Duration(seconds: 1), (_) => _docLai());
  }

  @override
  void dispose() {
    _henGio?.cancel();
    super.dispose();
  }

  Future<void> _docLai() async {
    try {
      final noiDung = await File(widget.duongDanDuLieu).readAsString();
      if (noiDung == _noiDungCu) {
        // Vẫn vẽ lại mỗi phút để ngày tự sang ngày mới.
        if (mounted && DateTime.now().second == 0) setState(() {});
        return;
      }
      _noiDungCu = noiDung;
      final duLieu = DuLieu.fromJson(
        jsonDecode(noiDung) as Map<String, dynamic>,
      );
      if (mounted) setState(() => _duLieu = duLieu);
    } catch (_) {
      // File đang ghi dở / chưa có: giữ bảng cũ, giây sau đọc lại.
    }
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      home: Scaffold(
        backgroundColor: Colors.black,
        body: Focus(
          autofocus: true,
          onKeyEvent: (node, event) {
            if (event is KeyDownEvent &&
                event.logicalKey == LogicalKeyboardKey.escape) {
              exit(0);
            }
            return KeyEventResult.ignored;
          },
          child: RateBoard(
            settings: AppSettings.tuDuLieu(_duLieu),
            date: DateTime.now(),
          ),
        ),
      ),
    );
  }
}
