// Bảng giá tivi vẽ bằng Win32/GDI gốc — không dùng bề mặt Flutter.
//
// Máy POS GoPOS + tivi Xiaomi (2 màn 1366x768, màn phụ bên trái):
// cửa sổ Flutter đúng khung, tiến trình không crash, nhưng hình
// hiện vài giây rồi đen xì ở mọi bản 1.0.16–1.0.21 (watchdog,
// bỏ topmost, chừa 1px, nhịp vẽ, WARP, đặt cửa sổ trước khung đầu
// đều không hết). LG/cửa hàng 27 vẫn chiếu tốt bằng Flutter, nhưng
// GDI vẽ được ở mọi máy nên dùng GDI cho mọi cửa sổ bảng giá:
// cửa sổ popup Win32 thường, FillRect/DrawTextW của Windows vẽ
// thẳng, không qua GPU/ANGLE/bề mặt Flutter nào.
//
// Tiến trình phụ --bang-gia gọi chayBangGiaGdi(): ẩn cửa sổ
// Flutter của runner, tạo cửa sổ GDI đúng rect màn đích, vòng lặp
// GetMessage chặn main isolate; WM_TIMER đọc lại file dữ liệu
// mỗi giây, tỉ giá/ngày đổi thì bảng đổi theo. Esc đóng.
// GDI lỗi bất cứ chỗ nào thì trả false để main() về đường Flutter cũ.
//
// Bảng tĩnh vẫn đen trên Xiaomi (1.0.22): đối chiếu Slide Bảng
// Giá là clone nguyên xi slide ảnh (cửa sổ giống hệt), khác duy
// nhất slide ảnh đổi hình TOÀN khung mỗi 10 giây + mờ dần 1 giây
// còn bảng đứng yên thì hiện vài giây rồi đen. Chấm 2px nhịp vẽ
// (1.0.20) thay đổi quá nhỏ không đủ. Nên bảng "thở" sáng-tối
// rất nhẹ chu kỳ 8 giây: phủ lớp đen trong suốt alpha 0..8/255
// (~3%, mắt gần như không thấy) lên TOÀN khung, vẽ lại toàn bộ
// 5 khung/giây — khung hình đổi thật liên tục như slide ảnh.
import 'dart:convert';
import 'dart:ffi';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui';

import 'package:ffi/ffi.dart';

import 'bang_gia_logic.dart';
import 'chieu_bang_gia.dart' show ghiLogBangGia, moTaKhung;
import 'man_hinh_win32.dart';
import 'mo_hinh.dart';

// Màu bảng (khớp rate_board.dart), dạng COLORREF 0x00BBGGRR.
int _mau(int r, int g, int b) => r | (g << 8) | (b << 16);
final int _maroon = _mau(0x80, 0x14, 0x1C);
final int _navy = _mau(0x10, 0x12, 0x36);
final int _cyan = _mau(0x46, 0xBE, 0xDC);
final int _nenDau = _mau(0xEE, 0xF0, 0xF8);
final int _doDong = _mau(0xA5, 0x08, 0x0E);
final int _doDongLe = _mau(0x8C, 0x08, 0x0E);
final int _doCuoi = _mau(0xD6, 0x18, 0x18);
final int _trang = _mau(0xFF, 0xFF, 0xFF);
final int _keCot = _mau(0xDC, 0xDC, 0xE6);

/// Khung vẽ 16:9 căn giữa trong cửa sổ [rong]x[cao] (letterbox như
/// AspectRatio+FittedBox của bản Flutter). Phần thuần, test được.
Rect khungVe16x9(double rong, double cao) {
  if (rong <= 0 || cao <= 0) return Rect.zero;
  final tiLe = math.min(rong / 1920, cao / 1080);
  final w = 1920 * tiLe;
  final h = 1080 * tiLe;
  return Rect.fromLTWH((rong - w) / 2, (cao - h) / 2, w, h);
}

// ------------------------------------------------------------------
// Struct Win32
// ------------------------------------------------------------------

base class _Rect extends Struct {
  @Int32()
  external int left;
  @Int32()
  external int top;
  @Int32()
  external int right;
  @Int32()
  external int bottom;
}

base class _WndClassEx extends Struct {
  @Uint32()
  external int cbSize;
  @Uint32()
  external int style;
  external Pointer<
    NativeFunction<IntPtr Function(IntPtr, Uint32, IntPtr, IntPtr)>
  >
  lpfnWndProc;
  @Int32()
  external int cbClsExtra;
  @Int32()
  external int cbWndExtra;
  @IntPtr()
  external int hInstance;
  @IntPtr()
  external int hIcon;
  @IntPtr()
  external int hCursor;
  @IntPtr()
  external int hbrBackground;
  external Pointer<Utf16> lpszMenuName;
  external Pointer<Utf16> lpszClassName;
  @IntPtr()
  external int hIconSm;
}

base class _Msg extends Struct {
  @IntPtr()
  external int hWnd;
  @Uint32()
  external int message;
  @IntPtr()
  external int wParam;
  @IntPtr()
  external int lParam;
  @Uint32()
  external int time;
  @Int32()
  external int ptX;
  @Int32()
  external int ptY;
  @Uint32()
  external int lPrivate;
}

base class _PaintStruct extends Struct {
  @IntPtr()
  external int hdc;
  @Int32()
  external int fErase;
  external _Rect rcPaint;
  @Int32()
  external int fRestore;
  @Int32()
  external int fIncUpdate;
  @Array(32)
  external Array<Uint8> rgbReserved;
}

base class _BlendFunction extends Struct {
  @Uint8()
  external int blendOp;
  @Uint8()
  external int blendFlags;
  @Uint8()
  external int sourceConstantAlpha;
  @Uint8()
  external int alphaFormat;
}

base class _LogFont extends Struct {
  @Int32()
  external int lfHeight;
  @Int32()
  external int lfWidth;
  @Int32()
  external int lfEscapement;
  @Int32()
  external int lfOrientation;
  @Int32()
  external int lfWeight;
  @Uint8()
  external int lfItalic;
  @Uint8()
  external int lfUnderline;
  @Uint8()
  external int lfStrikeOut;
  @Uint8()
  external int lfCharSet;
  @Uint8()
  external int lfOutPrecision;
  @Uint8()
  external int lfClipPrecision;
  @Uint8()
  external int lfQuality;
  @Uint8()
  external int lfPitchAndFamily;
  @Array(32)
  external Array<Uint16> lfFaceName;
}

// ------------------------------------------------------------------
// Binding user32/gdi32/kernel32 (nạp lazy như man_hinh_win32.dart)
// ------------------------------------------------------------------

final DynamicLibrary _user32 = DynamicLibrary.open('user32.dll');
final DynamicLibrary _gdi32 = DynamicLibrary.open('gdi32.dll');
final DynamicLibrary _kernel32 = DynamicLibrary.open('kernel32.dll');
final DynamicLibrary _msimg32 = DynamicLibrary.open('msimg32.dll');

final _registerClassEx = _user32
    .lookupFunction<
      Uint16 Function(Pointer<_WndClassEx>),
      int Function(Pointer<_WndClassEx>)
    >('RegisterClassExW');
final _createWindowEx = _user32
    .lookupFunction<
      IntPtr Function(
        Uint32,
        Pointer<Utf16>,
        Pointer<Utf16>,
        Uint32,
        Int32,
        Int32,
        Int32,
        Int32,
        IntPtr,
        IntPtr,
        IntPtr,
        Pointer<Void>,
      ),
      int Function(
        int,
        Pointer<Utf16>,
        Pointer<Utf16>,
        int,
        int,
        int,
        int,
        int,
        int,
        int,
        int,
        Pointer<Void>,
      )
    >('CreateWindowExW');
final _defWindowProc = _user32
    .lookupFunction<
      IntPtr Function(IntPtr, Uint32, IntPtr, IntPtr),
      int Function(int, int, int, int)
    >('DefWindowProcW');
final _getMessage = _user32
    .lookupFunction<
      Int32 Function(Pointer<_Msg>, IntPtr, Uint32, Uint32),
      int Function(Pointer<_Msg>, int, int, int)
    >('GetMessageW');
final _translateMessage = _user32
    .lookupFunction<Int32 Function(Pointer<_Msg>), int Function(Pointer<_Msg>)>(
      'TranslateMessage',
    );
final _dispatchMessage = _user32
    .lookupFunction<
      IntPtr Function(Pointer<_Msg>),
      int Function(Pointer<_Msg>)
    >('DispatchMessageW');
final _postQuitMessage = _user32
    .lookupFunction<Void Function(Int32), void Function(int)>(
      'PostQuitMessage',
    );
final _destroyWindow = _user32
    .lookupFunction<Int32 Function(IntPtr), int Function(int)>('DestroyWindow');
final _showWindow = _user32
    .lookupFunction<Int32 Function(IntPtr, Int32), int Function(int, int)>(
      'ShowWindow',
    );
final _setTimer = _user32
    .lookupFunction<
      IntPtr Function(IntPtr, IntPtr, Uint32, Pointer<Void>),
      int Function(int, int, int, Pointer<Void>)
    >('SetTimer');
final _invalidateRect = _user32
    .lookupFunction<
      Int32 Function(IntPtr, Pointer<_Rect>, Int32),
      int Function(int, Pointer<_Rect>, int)
    >('InvalidateRect');
final _beginPaint = _user32
    .lookupFunction<
      IntPtr Function(IntPtr, Pointer<_PaintStruct>),
      int Function(int, Pointer<_PaintStruct>)
    >('BeginPaint');
final _endPaint = _user32
    .lookupFunction<
      Int32 Function(IntPtr, Pointer<_PaintStruct>),
      int Function(int, Pointer<_PaintStruct>)
    >('EndPaint');
final _getClientRect = _user32
    .lookupFunction<
      Int32 Function(IntPtr, Pointer<_Rect>),
      int Function(int, Pointer<_Rect>)
    >('GetClientRect');
final _loadCursor = _user32
    .lookupFunction<IntPtr Function(IntPtr, IntPtr), int Function(int, int)>(
      'LoadCursorW',
    );
final _getModuleHandle = _kernel32
    .lookupFunction<
      IntPtr Function(Pointer<Utf16>),
      int Function(Pointer<Utf16>)
    >('GetModuleHandleW');

final _createSolidBrush = _gdi32
    .lookupFunction<IntPtr Function(Uint32), int Function(int)>(
      'CreateSolidBrush',
    );
final _fillRect = _user32
    .lookupFunction<
      Int32 Function(IntPtr, Pointer<_Rect>, IntPtr),
      int Function(int, Pointer<_Rect>, int)
    >('FillRect');
final _drawText = _user32
    .lookupFunction<
      Int32 Function(IntPtr, Pointer<Utf16>, Int32, Pointer<_Rect>, Uint32),
      int Function(int, Pointer<Utf16>, int, Pointer<_Rect>, int)
    >('DrawTextW');
final _createFontIndirect = _gdi32
    .lookupFunction<
      IntPtr Function(Pointer<_LogFont>),
      int Function(Pointer<_LogFont>)
    >('CreateFontIndirectW');
final _selectObject = _gdi32
    .lookupFunction<IntPtr Function(IntPtr, IntPtr), int Function(int, int)>(
      'SelectObject',
    );
final _deleteObject = _gdi32
    .lookupFunction<Int32 Function(IntPtr), int Function(int)>('DeleteObject');
final _setTextColor = _gdi32
    .lookupFunction<Uint32 Function(IntPtr, Uint32), int Function(int, int)>(
      'SetTextColor',
    );
final _setBkMode = _gdi32
    .lookupFunction<Int32 Function(IntPtr, Int32), int Function(int, int)>(
      'SetBkMode',
    );
final _ellipse = _gdi32
    .lookupFunction<
      Int32 Function(IntPtr, Int32, Int32, Int32, Int32),
      int Function(int, int, int, int, int)
    >('Ellipse');
final _createCompatibleDc = _gdi32
    .lookupFunction<IntPtr Function(IntPtr), int Function(int)>(
      'CreateCompatibleDC',
    );
final _createCompatibleBitmap = _gdi32
    .lookupFunction<
      IntPtr Function(IntPtr, Int32, Int32),
      int Function(int, int, int)
    >('CreateCompatibleBitmap');
final _deleteDc = _gdi32
    .lookupFunction<Int32 Function(IntPtr), int Function(int)>('DeleteDC');
final _alphaBlend = _msimg32
    .lookupFunction<
      Int32 Function(
        IntPtr,
        Int32,
        Int32,
        Int32,
        Int32,
        IntPtr,
        Int32,
        Int32,
        Int32,
        Int32,
        _BlendFunction,
      ),
      int Function(
        int,
        int,
        int,
        int,
        int,
        int,
        int,
        int,
        int,
        int,
        _BlendFunction,
      )
    >('AlphaBlend');

// ------------------------------------------------------------------
// Trạng thái bảng (tiến trình phụ, 1 cửa sổ duy nhất)
// ------------------------------------------------------------------

String _duongDanDuLieu = '';
AppSettings _caiDat = AppSettings.tuDuLieu(DuLieu.macDinh());
String _noiDungCu = '';
int _phutCu = -1;
int _hwndBang = 0;
final Stopwatch _dongHoMo = Stopwatch();
int _nhipTimer = 0;

bool _docLaiDuLieu() {
  try {
    final noiDung = File(_duongDanDuLieu).readAsStringSync();
    final phut = DateTime.now().minute;
    if (noiDung == _noiDungCu && phut == _phutCu) return false;
    _phutCu = phut;
    if (noiDung != _noiDungCu) {
      _noiDungCu = noiDung;
      _caiDat = AppSettings.tuDuLieu(
        DuLieu.fromJson(jsonDecode(noiDung) as Map<String, dynamic>),
      );
    }
    return true;
  } catch (_) {
    return false; // file đang ghi dở: giữ bảng cũ
  }
}

void _toMau(int hdc, Rect r, int mau) {
  final brush = _createSolidBrush(mau);
  final rect = calloc<_Rect>();
  rect.ref
    ..left = r.left.round()
    ..top = r.top.round()
    ..right = r.right.round()
    ..bottom = r.bottom.round();
  _fillRect(hdc, rect, brush);
  calloc.free(rect);
  _deleteObject(brush);
}

/// Chữ 1 dòng trong khung [r] (tọa độ thiết kế đã nhân tỉ lệ),
/// [co] là cỡ chữ thiết kế 1920x1080. canLe: 0 trái, 1 giữa, 2 phải.
void _chu(
  int hdc,
  String text,
  Rect r,
  double co,
  double tiLe,
  int mau, {
  int canLe = 0,
  bool dam = true,
}) {
  if (text.trim().isEmpty) return;
  final lf = calloc<_LogFont>();
  lf.ref
    ..lfHeight = -(co * tiLe).round()
    ..lfWeight = dam ? 700 : 400
    ..lfCharSet = 1; // DEFAULT_CHARSET: dấu Séc đúng
  const matChu = 'Segoe UI';
  for (var i = 0; i < matChu.length; i++) {
    lf.ref.lfFaceName[i] = matChu.codeUnitAt(i);
  }
  final font = _createFontIndirect(lf);
  calloc.free(lf);
  final fontCu = _selectObject(hdc, font);
  _setTextColor(hdc, mau);
  _setBkMode(hdc, 1); // TRANSPARENT
  final rect = calloc<_Rect>();
  rect.ref
    ..left = r.left.round()
    ..top = r.top.round()
    ..right = r.right.round()
    ..bottom = r.bottom.round();
  // DT_SINGLELINE|DT_VCENTER|DT_END_ELLIPSIS + căn lề.
  final co2 =
      0x20 |
      0x4 |
      0x8000 |
      (canLe == 1
          ? 0x1
          : canLe == 2
          ? 0x2
          : 0);
  final chuPtr = text.toNativeUtf16();
  _drawText(hdc, chuPtr, -1, rect, co2);
  calloc.free(chuPtr);
  calloc.free(rect);
  _selectObject(hdc, fontCu);
  _deleteObject(font);
}

void _hinhTron(int hdc, Rect r, int mau) {
  final brush = _createSolidBrush(mau);
  final penCu = _selectObject(hdc, brush);
  _ellipse(
    hdc,
    r.left.round(),
    r.top.round(),
    r.right.round(),
    r.bottom.round(),
  );
  _selectObject(hdc, penCu);
  _deleteObject(brush);
}

/// Cờ đơn giản (sọc/chữ thập/vòng tròn) — gọn như bản Flutter.
void _co(int hdc, String kind, Rect r) {
  void soc(List<int> mau, {bool doc = false}) {
    final n = mau.length;
    for (var i = 0; i < n; i++) {
      _toMau(
        hdc,
        doc
            ? Rect.fromLTWH(
                r.left + i * r.width / n,
                r.top,
                r.width / n + 1,
                r.height,
              )
            : Rect.fromLTWH(
                r.left,
                r.top + i * r.height / n,
                r.width,
                r.height / n + 1,
              ),
        mau[i],
      );
    }
  }

  void thapBacAu(int nen, int thap, [int? trong]) {
    _toMau(hdc, r, nen);
    final cx = r.left + r.width * 0.36;
    final ngoai = trong == null ? 0.16 : 0.24;
    _toMau(
      hdc,
      Rect.fromLTWH(cx - r.width * ngoai / 2, r.top, r.width * ngoai, r.height),
      thap,
    );
    _toMau(
      hdc,
      Rect.fromLTWH(
        r.left,
        r.center.dy - r.height * ngoai / 2,
        r.width,
        r.height * ngoai,
      ),
      thap,
    );
    if (trong != null) {
      _toMau(
        hdc,
        Rect.fromLTWH(cx - r.width * 0.07, r.top, r.width * 0.14, r.height),
        trong,
      );
      _toMau(
        hdc,
        Rect.fromLTWH(
          r.left,
          r.center.dy - r.height * 0.07,
          r.width,
          r.height * 0.14,
        ),
        trong,
      );
    }
  }

  switch (kind) {
    case 'eu':
      _toMau(hdc, r, _mau(0x00, 0x33, 0x99));
      for (var i = 0; i < 12; i++) {
        final a = 2 * math.pi * i / 12 - math.pi / 2;
        final cx = r.center.dx + math.cos(a) * r.width * 0.30;
        final cy = r.center.dy + math.sin(a) * r.height * 0.32;
        final rad = r.height * 0.053;
        _hinhTron(
          hdc,
          Rect.fromCircle(center: Offset(cx, cy), radius: rad),
          _mau(0xFF, 0xCC, 0x00),
        );
      }
    case 'us':
      soc([
        for (var i = 0; i < 7; i++) i.isEven ? _mau(0xB3, 0x22, 0x34) : _trang,
      ]);
      _toMau(
        hdc,
        Rect.fromLTWH(r.left, r.top, r.width * 0.45, r.height * 4 / 7),
        _mau(0x0A, 0x31, 0x61),
      );
    case 'uk':
      _toMau(hdc, r, _mau(0x01, 0x21, 0x69));
      _toMau(
        hdc,
        Rect.fromLTWH(
          r.center.dx - r.width * 0.16,
          r.top,
          r.width * 0.32,
          r.height,
        ),
        _trang,
      );
      _toMau(
        hdc,
        Rect.fromLTWH(
          r.left,
          r.center.dy - r.height * 0.14,
          r.width,
          r.height * 0.28,
        ),
        _trang,
      );
      _toMau(
        hdc,
        Rect.fromLTWH(
          r.center.dx - r.width * 0.10,
          r.top,
          r.width * 0.20,
          r.height,
        ),
        _mau(0xC8, 0x10, 0x2E),
      );
      _toMau(
        hdc,
        Rect.fromLTWH(
          r.left,
          r.center.dy - r.height * 0.09,
          r.width,
          r.height * 0.18,
        ),
        _mau(0xC8, 0x10, 0x2E),
      );
    case 'ch':
      _toMau(hdc, r, _mau(0xDA, 0x29, 0x1C));
      _toMau(
        hdc,
        Rect.fromLTWH(
          r.center.dx - r.width * 0.13,
          r.top + r.height * 0.18,
          r.width * 0.26,
          r.height * 0.64,
        ),
        _trang,
      );
      _toMau(
        hdc,
        Rect.fromLTWH(
          r.left + r.width * 0.22,
          r.center.dy - r.height * 0.12,
          r.width * 0.56,
          r.height * 0.24,
        ),
        _trang,
      );
    case 'au':
      _toMau(hdc, r, _mau(0x00, 0x24, 0x7D));
      _co(
        hdc,
        'uk',
        Rect.fromLTWH(r.left, r.top, r.width * 0.5, r.height * 0.5),
      );
    case 'ca':
      soc([_mau(0xFF, 0, 0), _trang, _trang, _mau(0xFF, 0, 0)], doc: true);
      _hinhTron(
        hdc,
        Rect.fromCircle(center: r.center, radius: r.height * 0.22),
        _mau(0xFF, 0, 0),
      );
    case 'jp':
      _toMau(hdc, r, _trang);
      _hinhTron(
        hdc,
        Rect.fromCircle(center: r.center, radius: r.height * 0.30),
        _mau(0xBC, 0x00, 0x2D),
      );
    case 'pl':
      soc([_trang, _mau(0xDC, 0x14, 0x3C)]);
    case 'hu':
      soc([_mau(0xCE, 0x29, 0x39), _trang, _mau(0x47, 0x70, 0x50)]);
    case 'ua':
      soc([_mau(0x00, 0x5B, 0xBB), _mau(0xFF, 0xD5, 0x00)]);
    case 'ro':
      soc([
        _mau(0x00, 0x2B, 0x7F),
        _mau(0xFC, 0xD1, 0x16),
        _mau(0xCE, 0x11, 0x26),
      ], doc: true);
    case 'tr':
      _toMau(hdc, r, _mau(0xE3, 0x0A, 0x17));
      _hinhTron(
        hdc,
        Rect.fromCircle(
          center: Offset(r.left + r.width * 0.42, r.center.dy),
          radius: r.height * 0.30,
        ),
        _trang,
      );
      _hinhTron(
        hdc,
        Rect.fromCircle(
          center: Offset(r.left + r.width * 0.50, r.center.dy),
          radius: r.height * 0.24,
        ),
        _mau(0xE3, 0x0A, 0x17),
      );
    case 'cn':
      _toMau(hdc, r, _mau(0xDE, 0x29, 0x10));
      _hinhTron(
        hdc,
        Rect.fromCircle(
          center: Offset(r.left + r.width * 0.20, r.top + r.height * 0.25),
          radius: r.height * 0.14,
        ),
        _mau(0xFF, 0xDE, 0x00),
      );
    case 'dk':
      thapBacAu(_mau(0xC8, 0x10, 0x2E), _trang);
    case 'se':
      thapBacAu(_mau(0x00, 0x6A, 0xA7), _mau(0xFE, 0xCC, 0x00));
    case 'no':
      thapBacAu(_mau(0xBA, 0x0C, 0x2F), _trang, _mau(0x00, 0x20, 0x5B));
    default:
      break; // 'none'/mã lạ: không vẽ cờ
  }
}

/// Vẽ toàn bộ bảng trong khung client [rong]x[cao], bố cục thiết kế
/// 1920x1080 như rate_board.dart.
void _veBang(int hdc, double rong, double cao) {
  _toMau(hdc, Rect.fromLTWH(0, 0, rong, cao), _nenDau);
  final khung = khungVe16x9(rong, cao);
  final s = khung.width / 1920;
  Rect o(double x, double y, double w, double h) =>
      Rect.fromLTWH(khung.left + x * s, khung.top + y * s, w * s, h * s);
  final cd = _caiDat;
  var y = 0.0;

  // Đầu bảng: trái | tên công ty | phải; dưới: IČ giữa, web phải.
  final coDau =
      cd.headerLeft.trim().isNotEmpty ||
      cd.companyName.trim().isNotEmpty ||
      cd.headerRight.trim().isNotEmpty ||
      cd.companyId.trim().isNotEmpty ||
      cd.website.trim().isNotEmpty;
  if (coDau) {
    _chu(hdc, cd.headerLeft.trim(), o(60, 30, 450, 80), 48, s, _maroon);
    _chu(
      hdc,
      cd.companyName.trim(),
      o(510, 22, 900, 96),
      64,
      s,
      _maroon,
      canLe: 1,
    );
    _chu(
      hdc,
      cd.headerRight.trim(),
      o(1410, 30, 450, 80),
      48,
      s,
      _maroon,
      canLe: 2,
    );
    if (cd.companyId.trim().isNotEmpty) {
      _chu(
        hdc,
        'IČ / Company ID: ${cd.companyId.trim()}',
        o(510, 118, 900, 64),
        44,
        s,
        _maroon,
        canLe: 1,
      );
    }
    _chu(
      hdc,
      cd.website.trim(),
      o(1410, 118, 450, 64),
      44,
      s,
      _maroon,
      canLe: 2,
    );
    y = 200;
  }

  // Hàng tiêu đề cột.
  _toMau(hdc, o(0, y, 1920, 76), _navy);
  _chu(
    hdc,
    'Kurzovní lístek / exchange rate: ${formatBoardDate(DateTime.now())}',
    o(24, y, 852, 76),
    30,
    s,
    _trang,
  );
  _chu(hdc, 'kód měny', o(900, y, 330, 76), 28, s, _cyan, canLe: 1);
  _chu(
    hdc,
    'my nakupujeme / we buy',
    o(1230, y, 345, 76),
    28,
    s,
    _cyan,
    canLe: 1,
  );
  _chu(
    hdc,
    'my prodáváme / we sell',
    o(1575, y, 345, 76),
    28,
    s,
    _cyan,
    canLe: 1,
  );
  y += 76;

  // Footer đỏ ở đáy (chữ dài tự cắt bớt dòng như bản Flutter thu nhỏ).
  final coCuoi = cd.footerCz.trim().isNotEmpty || cd.footerEn.trim().isNotEmpty;
  final caoCuoi = coCuoi ? 92.0 : 0.0;
  final dong = cd.currencies;
  final caoDong = dong.isEmpty ? 0.0 : (1080 - y - caoCuoi) / dong.length;
  for (var i = 0; i < dong.length; i++) {
    final tien = dong[i];
    final dy = y + i * caoDong;
    _toMau(hdc, o(0, dy, 1920, caoDong), i.isOdd ? _doDongLe : _doDong);
    _toMau(hdc, o(0, dy, 1920, 2), _keCot);
    for (final x in [900.0, 1230.0, 1575.0]) {
      _toMau(hdc, o(x, dy, 2, caoDong), _keCot);
    }
    final coChu = (caoDong * 0.40).clamp(20.0, 50.0);
    final caoCo = (caoDong * 0.72).clamp(24.0, 94.0);
    _co(
      hdc,
      tien.flag,
      o(90 - caoCo * 0.75, dy + (caoDong - caoCo) / 2, caoCo * 1.5, caoCo),
    );
    _chu(hdc, tien.name, o(200, dy, 680, caoDong), coChu, s, _trang);
    _toMau(hdc, o(1040, dy, 2, caoDong), _keCot);
    _chu(
      hdc,
      '${tien.amount}',
      o(900, dy, 124, caoDong),
      coChu * 0.88,
      s,
      _trang,
      canLe: 2,
    );
    _chu(
      hdc,
      '${tien.code} ->>',
      o(1042, dy, 188, caoDong),
      coChu * 0.88,
      s,
      _trang,
      canLe: 1,
    );
    _chu(
      hdc,
      '${formatRate(tien.buy)} CZK',
      o(1260, dy, 315, caoDong),
      coChu,
      s,
      _trang,
    );
    _chu(
      hdc,
      '${formatRate(tien.sell)} CZK',
      o(1605, dy, 315, caoDong),
      coChu,
      s,
      _trang,
    );
  }

  if (coCuoi) {
    final dy = 1080 - caoCuoi;
    _toMau(hdc, o(0, dy, 1920, caoCuoi), _doCuoi);
    _chu(hdc, cd.footerCz.trim(), o(24, dy + 8, 1872, 36), 19, s, _trang);
    _chu(hdc, cd.footerEn.trim(), o(24, dy + 48, 1872, 36), 19, s, _trang);
  }
}

/// Phủ lớp đen trong suốt alpha [doMo]/255 lên toàn khung: mọi
/// điểm ảnh đổi giá trị thật theo nhịp "thở" của bảng.
void _phuMo(int hdc, double rong, double cao, int doMo) {
  if (doMo <= 0) return;
  final dcNho = _createCompatibleDc(hdc);
  final bitmap = _createCompatibleBitmap(hdc, 1, 1);
  if (dcNho == 0 || bitmap == 0) {
    if (bitmap != 0) _deleteObject(bitmap);
    if (dcNho != 0) _deleteDc(dcNho);
    return;
  }
  final bitmapCu = _selectObject(dcNho, bitmap);
  _toMau(dcNho, const Rect.fromLTWH(0, 0, 1, 1), _mau(0, 0, 0));
  final blend = calloc<_BlendFunction>();
  blend.ref
    ..blendOp =
        0 // AC_SRC_OVER
    ..sourceConstantAlpha = doMo;
  _alphaBlend(
    hdc,
    0,
    0,
    rong.round(),
    cao.round(),
    dcNho,
    0,
    0,
    1,
    1,
    blend.ref,
  );
  calloc.free(blend);
  _selectObject(dcNho, bitmapCu);
  _deleteObject(bitmap);
  _deleteDc(dcNho);
}

int _wndProc(int hWnd, int msg, int wParam, int lParam) {
  switch (msg) {
    case 0x000F: // WM_PAINT: vẽ lại TOÀN bảng + lớp mờ "thở"
      final ps = calloc<_PaintStruct>();
      final hdc = _beginPaint(hWnd, ps);
      final rect = calloc<_Rect>();
      _getClientRect(hWnd, rect);
      final rong = (rect.ref.right - rect.ref.left).toDouble();
      final cao = (rect.ref.bottom - rect.ref.top).toDouble();
      _veBang(hdc, rong, cao);
      _phuMo(hdc, rong, cao, doMoBangGia(_dongHoMo.elapsed));
      calloc.free(rect);
      _endPaint(hWnd, ps);
      calloc.free(ps);
      return 0;
    case 0x0113: // WM_TIMER 200ms: vẽ lại toàn khung (bảng "thở"
      // như slide ảnh mờ dần), đọc dữ liệu mỗi 5 nhịp = 1 giây.
      _nhipTimer++;
      if (_nhipTimer % 5 == 0) _docLaiDuLieu();
      _invalidateRect(hWnd, nullptr, 0);
      return 0;
    case 0x0100: // WM_KEYDOWN
      if (wParam == 0x1B) _destroyWindow(hWnd); // Esc
      return 0;
    case 0x0002: // WM_DESTROY
      _postQuitMessage(0);
      return 0;
    default:
      return _defWindowProc(hWnd, msg, wParam, lParam);
  }
}

/// Chạy cửa sổ bảng giá GDI tới khi tắt (Esc/nút tắt giết tiến
/// trình). Trả true khi đã chạy xong bình thường, false khi GDI
/// không mở được để main() dự phòng đường Flutter cũ.
Future<bool> chayBangGiaGdi(String duongDanDuLieu, String manChieu) async {
  if (!Platform.isWindows) return false;
  _duongDanDuLieu = duongDanDuLieu;
  try {
    _docLaiDuLieu();
    final cacMan = await docDanhSachManHinh();
    if (cacMan.isEmpty) return false;
    final man = cacMan[chonManChieu(cacMan, manChieu)];
    final dich = Rect.fromLTWH(
      man.rect.left,
      man.rect.top,
      man.rect.width,
      man.rect.height - 1,
    );

    // Ẩn cửa sổ Flutter của runner (không runApp ở tiến trình này).
    final hwndFlutter = await timCuaSoCuaTienTrinhNay();
    if (hwndFlutter != 0) _showWindow(hwndFlutter, 0); // SW_HIDE

    final tenLop = 'SmenarnaBangGiaGdi'.toNativeUtf16();
    final tieuDe = 'Bảng Giá'.toNativeUtf16();
    // isolateLocal: callback chạy đồng bộ trên chính thread gọi
    // DispatchMessage (main isolate đang chặn ở GetMessage).
    final wndProc =
        NativeCallable<
          IntPtr Function(IntPtr, Uint32, IntPtr, IntPtr)
        >.isolateLocal(_wndProc, exceptionalReturn: 0);
    final wc = calloc<_WndClassEx>();
    wc.ref
      ..cbSize = sizeOf<_WndClassEx>()
      ..style =
          0x0003 // CS_HREDRAW | CS_VREDRAW
      ..lpfnWndProc = wndProc.nativeFunction
      ..hInstance = _getModuleHandle(nullptr)
      ..hCursor =
          _loadCursor(0, 32512) // IDC_ARROW
      ..hbrBackground = _createSolidBrush(_nenDau)
      ..lpszClassName = tenLop;
    final daDangKy = _registerClassEx(wc);
    calloc.free(wc);
    if (daDangKy == 0) {
      wndProc.close();
      calloc.free(tenLop);
      calloc.free(tieuDe);
      return false;
    }
    // WS_POPUP | WS_VISIBLE, không topmost, chừa 1px đáy như cũ.
    _hwndBang = _createWindowEx(
      0,
      tenLop,
      tieuDe,
      0x80000000 | 0x10000000,
      dich.left.toInt(),
      dich.top.toInt(),
      dich.width.toInt(),
      dich.height.toInt(),
      0,
      0,
      _getModuleHandle(nullptr),
      nullptr,
    );
    calloc.free(tenLop);
    calloc.free(tieuDe);
    if (_hwndBang == 0) {
      wndProc.close();
      return false;
    }
    _showWindow(_hwndBang, 5); // SW_SHOW
    _dongHoMo
      ..reset()
      ..start();
    _setTimer(_hwndBang, 1, 200, nullptr);
    ghiLogBangGia(
      duongDanDuLieu,
      'Bang gia GDI Win32 ve lai toan khung chu ky 8s: '
      'dich=${moTaKhung(dich)} manChieu=$manChieu hwnd=$_hwndBang',
    );
    final msg = calloc<_Msg>();
    while (_getMessage(msg, 0, 0, 0) > 0) {
      _translateMessage(msg);
      _dispatchMessage(msg);
    }
    calloc.free(msg);
    wndProc.close();
    return true;
  } catch (e) {
    ghiLogBangGia(duongDanDuLieu, 'Bang gia GDI loi, ve Flutter: $e');
    return false;
  }
}
