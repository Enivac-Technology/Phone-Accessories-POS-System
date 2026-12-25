import 'package:flutter/foundation.dart';
import 'package:printing/printing.dart';

enum LabelPaperMode {
  sticker50x30('Sticker 50×30mm', 'Thermal sticker label printer (1 label per page)'),
  a4Grid('A4 Grid (3×8)', 'Standard A4 sheet with 24 labels per page');

  final String title;
  final String subtitle;

  const LabelPaperMode(this.title, this.subtitle);
}

class SettingsProvider extends ChangeNotifier {
  LabelPaperMode _labelPaperMode = LabelPaperMode.sticker50x30;

  LabelPaperMode get labelPaperMode => _labelPaperMode;

  void setLabelPaperMode(LabelPaperMode mode) {
    if (_labelPaperMode == mode) return;
    _labelPaperMode = mode;
    notifyListeners();
  }

  /// Full print-head width of the label printer (MHT-L80G = 80mm).
  static const double printerWidthMm = 80;

  /// Sticker label width in mm.
  static const double stickerWidthMm = 50;

  /// Horizontal fine-tune offset (mm) from the detected center.
  double _labelOffsetMm = 0;

  double get labelOffsetMm => _labelOffsetMm;

  void setLabelOffsetMm(double value) {
    final clamped = value.clamp(-20.0, 20.0).toDouble();
    if (clamped == _labelOffsetMm) return;
    _labelOffsetMm = clamped;
    notifyListeners();
  }

  // POS Sales Bill / Receipt Header settings
  String _receiptShopName = 'TECNO MOBILE';
  String _receiptAddress = '';
  String _receiptPhone = '';
  String _receiptHeaderNote = '';
  double _receiptPaperWidthMm = 80;
  Printer? _receiptPrinter;
  Printer? _labelPrinter;
  bool _autoOpenCashDrawer = true;

  String get receiptShopName => _receiptShopName;
  String get receiptAddress => _receiptAddress;
  String get receiptPhone => _receiptPhone;
  String get receiptHeaderNote => _receiptHeaderNote;
  double get receiptPaperWidthMm => _receiptPaperWidthMm;
  Printer? get receiptPrinter => _receiptPrinter;
  Printer? get labelPrinter => _labelPrinter;
  bool get autoOpenCashDrawer => _autoOpenCashDrawer;

  void setAutoOpenCashDrawer(bool value) {
    if (_autoOpenCashDrawer == value) return;
    _autoOpenCashDrawer = value;
    notifyListeners();
  }

  void setReceiptPrinter(Printer? printer) {
    _receiptPrinter = printer;
    notifyListeners();
  }

  void setLabelPrinter(Printer? printer) {
    _labelPrinter = printer;
    notifyListeners();
  }

  void updateReceiptHeader({
    required String shopName,
    required String address,
    required String phone,
    required String headerNote,
  }) {
    _receiptShopName = shopName.trim().isEmpty
        ? 'TECNO MOBILE'
        : shopName.trim();
    _receiptAddress = address.trim();
    _receiptPhone = phone.trim();
    _receiptHeaderNote = headerNote.trim();
    notifyListeners();
  }

  void setReceiptPaperWidthMm(double widthMm) {
    if (_receiptPaperWidthMm == widthMm) return;
    _receiptPaperWidthMm = widthMm;
    notifyListeners();
  }
}
