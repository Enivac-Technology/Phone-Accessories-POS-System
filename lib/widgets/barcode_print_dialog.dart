import 'dart:math';
import 'dart:typed_data';

import 'package:barcode_widget/barcode_widget.dart';
import 'package:flutter/material.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:provider/provider.dart';

import '../core/theme/app_theme.dart';
import '../core/utils/formatters.dart';
import '../providers/settings_provider.dart';

/// Generates a unique 12-digit numeric barcode suitable for Code128 scanners.
String generateProductBarcode() {
  final millis = DateTime.now().millisecondsSinceEpoch.toString();
  final tail = millis.substring(millis.length - 8);
  final rand = Random().nextInt(90) + 10;
  return '89$tail$rand';
}

class BarcodePrintDialog extends StatefulWidget {
  final String productName;
  final String barcodeData;
  final double price;
  final int initialCopies;

  const BarcodePrintDialog({
    super.key,
    required this.productName,
    required this.barcodeData,
    required this.price,
    this.initialCopies = 1,
  });

  @override
  State<BarcodePrintDialog> createState() => _BarcodePrintDialogState();
}

class _BarcodePrintDialogState extends State<BarcodePrintDialog> {
  late final TextEditingController _copiesCtrl;
  late int _copies;
  bool _printing = false;

  @override
  void initState() {
    super.initState();
    _copies = widget.initialCopies < 1 ? 1 : widget.initialCopies;
    _copiesCtrl = TextEditingController(text: '$_copies');
  }

  @override
  void dispose() {
    _copiesCtrl.dispose();
    super.dispose();
  }

  void _setCopies(int value) {
    final clamped = value < 1 ? 1 : value;
    setState(() {
      _copies = clamped;
      _copiesCtrl.text = '$clamped';
      _copiesCtrl.selection = TextSelection.fromPosition(
        TextPosition(offset: _copiesCtrl.text.length),
      );
    });
  }

  Future<Printer?> _resolveLabelPrinter(SettingsProvider settings) async {
    if (settings.labelPrinter != null) return settings.labelPrinter;

    final printers = await Printing.listPrinters();
    if (printers.isEmpty) return null;

    Printer? picked;
    for (final p in printers) {
      final upper = p.name.toUpperCase();
      if (upper.contains('MHT') ||
          upper.contains('L80') ||
          upper.contains('LABEL') ||
          upper.contains('TSC')) {
        picked = p;
        break;
      }
    }
    picked ??= printers.firstWhere(
      (p) => p.isDefault,
      orElse: () => printers.first,
    );
    settings.setLabelPrinter(picked);
    return picked;
  }

  Future<void> _printLabels(
    SettingsProvider settings,
    LabelPaperMode paperMode,
    double offsetMm,
  ) async {
    setState(() => _printing = true);
    try {
      final isSticker = paperMode == LabelPaperMode.sticker50x30;
      final format = isSticker ? _stickerPageFormat : PdfPageFormat.a4;
      final printer = await _resolveLabelPrinter(settings);

      if (printer != null) {
        final ok = await Printing.directPrintPdf(
          printer: printer,
          name: 'Barcode_${widget.barcodeData}',
          format: format,
          dynamicLayout: false,
          usePrinterSettings: false,
          onLayout: (_) => _buildPdf(paperMode, offsetMm: offsetMm),
        );
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                ok
                    ? 'Labels sent to ${printer.name}'
                    : 'Print job cancelled for ${printer.name}',
              ),
            ),
          );
        }
      } else {
        await Printing.layoutPdf(
          name: 'Barcode_${widget.barcodeData}',
          format: format,
          dynamicLayout: false,
          usePrinterSettings: false,
          onLayout: (_) => _buildPdf(paperMode, offsetMm: offsetMm),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to print barcode: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _printing = false);
    }
  }

  static const double _stickerW = SettingsProvider.stickerWidthMm * PdfPageFormat.mm;
  static const double _stickerH = 30 * PdfPageFormat.mm;

  /// Exact 50x30mm sticker page with usePrinterSettings=false so the printer
  /// stops after 1 sticker (no extra feed) and prints centered on the 50mm roll.
  static const PdfPageFormat _stickerPageFormat = PdfPageFormat(
    _stickerW,
    _stickerH,
    marginAll: 0,
  );

  Future<Uint8List> _buildPdf(
    LabelPaperMode paperMode, {
    PdfPageFormat? printerFormat,
    double offsetMm = 0,
  }) async {
    final doc = pw.Document();
    final name = widget.productName.trim().isEmpty
        ? 'Accessory Item'
        : widget.productName.trim();
    final priceText = Formatters.currency(widget.price);

    pw.Widget buildPdfLabel({
      required double width,
      required double height,
      double fontSize = 8,
    }) {
      return pw.Container(
        width: width,
        height: height,
        padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        decoration: paperMode == LabelPaperMode.a4Grid
            ? pw.BoxDecoration(
                border: pw.Border.all(color: PdfColors.grey300, width: 0.5),
                borderRadius: pw.BorderRadius.circular(4),
              )
            : null,
        child: pw.Column(
          mainAxisAlignment: pw.MainAxisAlignment.center,
          crossAxisAlignment: pw.CrossAxisAlignment.center,
          children: [
            pw.Text(
              name,
              maxLines: 1,
              overflow: pw.TextOverflow.clip,
              textAlign: pw.TextAlign.center,
              style: pw.TextStyle(
                color: PdfColors.black,
                fontSize: fontSize,
                fontWeight: pw.FontWeight.bold,
              ),
            ),
            if (widget.price > 0) ...[
              pw.SizedBox(height: 1),
              pw.Text(
                priceText,
                style: pw.TextStyle(
                  color: PdfColors.black,
                  fontSize: fontSize + 0.5,
                  fontWeight: pw.FontWeight.bold,
                ),
              ),
            ],
            pw.SizedBox(height: 2),
            pw.Expanded(
              child: pw.BarcodeWidget(
                barcode: pw.Barcode.code128(),
                data: widget.barcodeData,
                color: PdfColors.black,
                drawText: true,
                textStyle: pw.TextStyle(
                  color: PdfColors.black,
                  fontSize: fontSize - 0.5,
                  fontWeight: pw.FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
      );
    }

    if (paperMode == LabelPaperMode.sticker50x30) {
      // Exact 50x30mm page with usePrinterSettings=false:
      // - 30mm height prevents extra blank label feeding
      // - 50mm width with 0mm base left offset centers on the 50mm sticker roll
      const inset = 1.5 * PdfPageFormat.mm;
      final shift = offsetMm * PdfPageFormat.mm;

      for (var i = 0; i < _copies; i++) {
        doc.addPage(
          pw.Page(
            pageFormat: _stickerPageFormat,
            margin: pw.EdgeInsets.zero,
            build: (_) => pw.Padding(
              padding: pw.EdgeInsets.only(
                left: (inset + shift).clamp(0.0, 20 * PdfPageFormat.mm),
                right: (inset - shift).clamp(0.0, 20 * PdfPageFormat.mm),
                top: inset,
                bottom: inset,
              ),
              child: pw.Center(
                child: buildPdfLabel(
                  width: _stickerW - inset * 2,
                  height: _stickerH - inset * 2,
                  fontSize: 8.5,
                ),
              ),
            ),
          ),
        );
      }
    } else {
      const labelsPerPage = 24; // 3 columns x 8 rows
      final totalPages = (_copies / labelsPerPage).ceil();
      var remaining = _copies;

      for (var p = 0; p < totalPages; p++) {
        final countOnPage =
            remaining > labelsPerPage ? labelsPerPage : remaining;
        remaining -= countOnPage;

        doc.addPage(
          pw.Page(
            pageFormat: PdfPageFormat.a4,
            margin: const pw.EdgeInsets.all(12 * PdfPageFormat.mm),
            build: (_) => pw.Wrap(
              spacing: 6 * PdfPageFormat.mm,
              runSpacing: 5 * PdfPageFormat.mm,
              children: List.generate(
                countOnPage,
                (_) => buildPdfLabel(
                  width: 58 * PdfPageFormat.mm,
                  height: 30 * PdfPageFormat.mm,
                  fontSize: 8,
                ),
              ),
            ),
          ),
        );
      }
    }

    return doc.save();
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>();
    final paperMode = settings.labelPaperMode;
    final offsetMm = settings.labelOffsetMm;
    final name = widget.productName.trim().isEmpty
        ? 'Accessory Item'
        : widget.productName.trim();

    return AlertDialog(
      title: const Row(
        children: [
          Icon(Icons.qr_code_2_rounded, color: AppTheme.primary),
          SizedBox(width: 10),
          Text('Print Barcode Label'),
        ],
      ),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Live Label Preview: Name & Price on top, Barcode below
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: Colors.grey.shade300),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.04),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Column(
                children: [
                  Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 14.5,
                      color: Color(0xFF0F172A),
                    ),
                  ),
                  if (widget.price > 0) ...[
                    const SizedBox(height: 3),
                    Text(
                      Formatters.currency(widget.price),
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                        color: AppTheme.primary,
                      ),
                    ),
                  ],
                  const SizedBox(height: 10),
                  BarcodeWidget(
                    barcode: Barcode.code128(),
                    data: widget.barcodeData,
                    width: 260,
                    height: 68,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 1.2,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            // Copies
            Row(
              children: [
                const Text(
                  'Number of Barcodes',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                ),
                const Spacer(),
                IconButton(
                  onPressed:
                      _copies <= 1 ? null : () => _setCopies(_copies - 1),
                  icon: const Icon(Icons.remove_circle_outline),
                ),
                SizedBox(
                  width: 72,
                  child: TextField(
                    controller: _copiesCtrl,
                    keyboardType: TextInputType.number,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                    ),
                    decoration: const InputDecoration(
                      isDense: true,
                      contentPadding: EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 8,
                      ),
                    ),
                    onChanged: (v) {
                      final parsed = int.tryParse(v.trim());
                      if (parsed != null && parsed >= 1) {
                        setState(() => _copies = parsed);
                      }
                    },
                  ),
                ),
                IconButton(
                  onPressed: () => _setCopies(_copies + 1),
                  icon: const Icon(Icons.add_circle_outline),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [1, 5, 10, 20, 50].map((n) {
                return ChoiceChip(
                  label: Text('$n'),
                  selected: _copies == n,
                  onSelected: (_) => _setCopies(n),
                );
              }).toList(),
            ),
            if (paperMode == LabelPaperMode.sticker50x30) ...[
              const SizedBox(height: 14),
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Label position (move left / right)',
                      style:
                          TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Move left 1mm',
                    onPressed: offsetMm <= -15
                        ? null
                        : () => settings.setLabelOffsetMm(offsetMm - 1),
                    icon: const Icon(Icons.arrow_back_rounded),
                  ),
                  Text(
                    offsetMm == 0
                        ? 'Center'
                        : '${offsetMm > 0 ? "+" : ""}${offsetMm.toStringAsFixed(0)} mm',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  IconButton(
                    tooltip: 'Move right 1mm',
                    onPressed: offsetMm >= 15
                        ? null
                        : () => settings.setLabelOffsetMm(offsetMm + 1),
                    icon: const Icon(Icons.arrow_forward_rounded),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                children: [-6, -3, 0, 3, 6].map((mm) {
                  return ChoiceChip(
                    label: Text(mm == 0 ? 'Center' : '${mm > 0 ? "+" : ""}${mm}mm'),
                    selected: offsetMm.round() == mm,
                    onSelected: (_) => settings.setLabelOffsetMm(mm.toDouble()),
                  );
                }).toList(),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _printing ? null : () => Navigator.of(context).pop(),
          child: const Text('Close'),
        ),
        ElevatedButton.icon(
          onPressed: _printing
              ? null
              : () => _printLabels(settings, paperMode, offsetMm),
          icon: _printing
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : const Icon(Icons.print_rounded, size: 18),
          label: Text(_printing ? 'Preparing...' : 'Print Labels'),
        ),
      ],
    );
  }
}
