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
  bool _muonChieu = false;
  int _soLanMoLai = 0;
  String _duongDan = '';

  bool get dangChieu => _muonChieu;

  /// Mở cửa sổ bảng giá (đang mở rồi thì thôi). Trả lỗi hoặc null.
  Future<String?> bat(String duongDanDuLieu) async {
    _muonChieu = true;
    _duongDan = duongDanDuLieu;
    _soLanMoLai = 0;
    return _mo();
  }

  Future<String?> _mo() async {
    if (_tienTrinh != null) return null;
    try {
      final tienTrinh = await Process.start(Platform.resolvedExecutable, [
        thamSoBangGia,
        '--du-lieu=$_duongDan',
      ]);
      _tienTrinh = tienTrinh;
      unawaited(
        tienTrinh.exitCode.then((_) async {
          if (!identical(_tienTrinh, tienTrinh)) return;
          _tienTrinh = null;
          // Tiến trình phụ tự chết/crash khi vẫn đang muốn chiếu:
          // tự mở lại (tối đa 5 lần) thay vì tivi đen/desktop.
          // Esc trên tivi cũng thoát — mở lại là đúng ý chiếu tiếp;
          // muốn tắt hẳn thì bấm Tắt bảng giá ở màn chính.
          if (_muonChieu && _soLanMoLai < 5) {
            _soLanMoLai++;
            await Future.delayed(const Duration(seconds: 1));
            if (_muonChieu) await _mo();
          } else {
            _muonChieu = false;
          }
        }),
      );
      return null;
    } catch (e) {
      _muonChieu = false;
      return 'Không mở được cửa sổ bảng giá: $e';
    }
  }

  /// Tắt cửa sổ bảng giá.
  void tat() {
    _muonChieu = false;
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
Future<Rect?> datCuaSoBangGia(String manChieu) async {
  Rect? khungDich;
  await windowManager.ensureInitialized();
  try {
    await windowManager.waitUntilReadyToShow(
      const WindowOptions(
        title: 'Bảng Giá',
        backgroundColor: Color(0xFFEEF0F8),
      ),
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
        khungDich = man.rect;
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
    try {
      await windowManager.show();
      await windowManager.focus();
    } catch (_) {}
  }
  return khungDich;
}

/// Màn bảng giá toàn màn hình: đọc lại file dữ liệu mỗi giây,
/// ngày tự theo máy, Esc đóng cửa sổ bảng giá.
class ManBangGia extends StatefulWidget {
  final String duongDanDuLieu;
  final String manChieu;
  const ManBangGia({
    super.key,
    required this.duongDanDuLieu,
    this.manChieu = 'auto',
  });

  @override
  State<ManBangGia> createState() => _ManBangGiaState();
}

class _ManBangGiaState extends State<ManBangGia> {
  DuLieu _duLieu = DuLieu.macDinh();
  String _noiDungCu = '';
  Timer? _henGio;
  Timer? _henGioGac;
  Rect? _khungDich;
  int _demGac = 0;

  @override
  void initState() {
    super.initState();
    _docLai();
    _henGio = Timer.periodic(const Duration(seconds: 1), (_) => _docLai());
    // Watchdog: 2 giây/lần kiểm tra cửa sổ còn đúng khung màn đích
    // không (lệch thì dời lại) + ép vẽ lại. Phòng máy/màn mà bề mặt
    // vẽ Flutter đen sau khi nhảy màn (Xiaomi 29.12.2026).
    _henGioGac = Timer.periodic(const Duration(seconds: 2), (_) async {
      _demGac++;
      if (_khungDich == null) {
        _khungDich = await datCuaSoBangGia(widget.manChieu);
        return;
      }
      final hienTai = await docKhungCuaSo();
      if (hienTai == null || !khungKhop(hienTai, _khungDich!)) {
        await doiCuaSoToiKhung(_khungDich!);
      } else if (_demGac <= 5) {
        await veLaiCuaSo();
      }
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _henGio?.cancel();
    _henGioGac?.cancel();
    super.dispose();
  }

  Future<void> _docLai() async {
    try {
      final noiDung = await File(widget.duongDanDuLieu).readAsString();
      if (noiDung == _noiDungCu) {
        // Vẽ lại mỗi giây: ngày tự đổi + ép bề mặt vẽ không đứng đen.
        if (mounted) setState(() {});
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
        backgroundColor: const Color(0xFFEEF0F8),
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
