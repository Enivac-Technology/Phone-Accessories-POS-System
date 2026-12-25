import 'dart:typed_data';

import 'package:barcode_widget/barcode_widget.dart';
import 'package:flutter/material.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:provider/provider.dart';

import '../core/utils/formatters.dart';
import '../models/repair_job.dart';
import '../models/sale.dart';
import '../providers/settings_provider.dart';
import 'sale_return_dialog.dart';

class SaleReceiptDialog extends StatefulWidget {
  final Sale sale;

  const SaleReceiptDialog({super.key, required this.sale});

  @override
  State<SaleReceiptDialog> createState() => _SaleReceiptDialogState();
}

class _SaleReceiptDialogState extends State<SaleReceiptDialog> {
  bool _printing = false;

  Future<Printer?> _resolvePrinter(SettingsProvider settings) async {
    if (settings.receiptPrinter != null) return settings.receiptPrinter;

    final printers = await Printing.listPrinters();
    if (printers.isEmpty) return null;

    // Prefer a POS receipt printer if available, otherwise the default printer.
    Printer? picked;
    for (final p in printers) {
      final upper = p.name.toUpperCase();
      if (upper.contains('POS') && !upper.contains('MHT')) {
        picked = p;
        break;
      }
    }
    picked ??= printers.firstWhere(
      (p) => p.isDefault,
      orElse: () => printers.first,
    );
    settings.setReceiptPrinter(picked);
    return picked;
  }

  Future<void> _printReceipt(SettingsProvider settings) async {
    setState(() => _printing = true);
    try {
      final widthMm = settings.receiptPaperWidthMm;
      // 80mm thermal printers (like MP-POS80) have a 72mm printable width;
      // 58mm printers have a 48mm printable width. Using the true printable
      // width prevents the right half from being clipped.
      final pageFormat = widthMm <= 58
          ? const PdfPageFormat(
              48 * PdfPageFormat.mm,
              double.infinity,
              marginLeft: 1.5 * PdfPageFormat.mm,
              marginRight: 2.5 * PdfPageFormat.mm,
              marginTop: 0,
              marginBottom: 0,
            )
          : const PdfPageFormat(
              72 * PdfPageFormat.mm,
              double.infinity,
              marginLeft: 2 * PdfPageFormat.mm,
              marginRight: 4 * PdfPageFormat.mm,
              marginTop: 0,
              marginBottom: 0,
            );

      final printer = await _resolvePrinter(settings);
      if (printer != null) {
        final ok = await Printing.directPrintPdf(
          printer: printer,
          name: 'Bill_${widget.sale.invoiceNo}',
          format: pageFormat,
          dynamicLayout: false,
          usePrinterSettings: true,
          onLayout: (format) => _buildReceiptPdf(format, settings),
        );
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                ok
                    ? 'Bill sent to ${printer.name}'
                    : 'Print job cancelled for ${printer.name}',
              ),
            ),
          );
        }
      } else {
        await Printing.layoutPdf(
          name: 'Bill_${widget.sale.invoiceNo}',
          format: pageFormat,
          dynamicLayout: false,
          onLayout: (_) => _buildReceiptPdf(pageFormat, settings),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to print bill: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _printing = false);
    }
  }

  Future<Uint8List> _buildReceiptPdf(
    PdfPageFormat pageFormat,
    SettingsProvider settings,
  ) async {
    final doc = pw.Document();
    final sale = widget.sale;
    final totalItemDiscounts = sale.items.fold<double>(
      0,
      (sum, i) => sum + (i.itemDiscount * i.quantity),
    );
    final billDiscount =
        (sale.discount - totalItemDiscounts).clamp(0, double.infinity);
    final isNarrow = settings.receiptPaperWidthMm <= 58;
    final baseFont = isNarrow ? 7.5 : 8.5;
    final titleFont = isNarrow ? 10.5 : 12.5;

    pw.Widget pdfRow(String label, String value, {bool isBold = false}) {
      final style = pw.TextStyle(
        fontSize: isBold ? baseFont + 1.5 : baseFont,
        fontWeight: isBold ? pw.FontWeight.bold : pw.FontWeight.normal,
      );
      return pw.Padding(
        padding: const pw.EdgeInsets.symmetric(vertical: 1.5),
        child: pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            pw.Text(label, style: style),
            pw.Text(value, style: style),
          ],
        ),
      );
    }

    pw.Widget dashedLine() => pw.Padding(
          padding: const pw.EdgeInsets.symmetric(vertical: 2),
          child: pw.Container(
            height: 0.7,
            decoration: const pw.BoxDecoration(
              border: pw.Border(
                bottom: pw.BorderSide(
                  color: PdfColors.black,
                  width: 0.7,
                  style: pw.BorderStyle.dashed,
                ),
              ),
            ),
          ),
        );

    final page = pageFormat.copyWith(
      marginTop: 0,
      marginBottom: 0,
      marginLeft: (isNarrow ? 1.5 : 2) * PdfPageFormat.mm,
      marginRight: (isNarrow ? 2.5 : 4) * PdfPageFormat.mm,
    );

    doc.addPage(
      pw.Page(
        pageFormat: page,
        margin: pw.EdgeInsets.zero,
        build: (_) => pw.Padding(
          padding: pw.EdgeInsets.only(
            left: page.marginLeft,
            right: page.marginRight,
          ),
          child: pw.Align(
            alignment: pw.Alignment.topCenter,
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.stretch,
              mainAxisSize: pw.MainAxisSize.min,
              children: [
            // Store Header Banner
            pw.Container(
              padding: const pw.EdgeInsets.symmetric(vertical: 3, horizontal: 4),
              decoration: pw.BoxDecoration(
                border: pw.Border.all(color: PdfColors.black, width: 1),
                borderRadius: pw.BorderRadius.circular(3),
              ),
              child: pw.Column(
                children: [
                  pw.Text(
                    settings.receiptShopName.toUpperCase(),
                    textAlign: pw.TextAlign.center,
                    style: pw.TextStyle(
                      fontSize: titleFont,
                      fontWeight: pw.FontWeight.bold,
                      letterSpacing: 0.6,
                    ),
                  ),
                  if (settings.receiptAddress.isNotEmpty) ...[
                    pw.SizedBox(height: 2),
                    pw.Text(
                      settings.receiptAddress,
                      textAlign: pw.TextAlign.center,
                      style: pw.TextStyle(fontSize: baseFont - 0.5),
                    ),
                  ],
                  if (settings.receiptPhone.isNotEmpty) ...[
                    pw.SizedBox(height: 1.5),
                    pw.Text(
                      'Tel: ${settings.receiptPhone}',
                      textAlign: pw.TextAlign.center,
                      style: pw.TextStyle(
                        fontSize: baseFont - 0.5,
                        fontWeight: pw.FontWeight.bold,
                      ),
                    ),
                  ],
                  if (settings.receiptHeaderNote.isNotEmpty) ...[
                    pw.SizedBox(height: 2),
                    pw.Text(
                      settings.receiptHeaderNote,
                      textAlign: pw.TextAlign.center,
                      style: pw.TextStyle(
                        fontSize: baseFont - 1,
                        fontStyle: pw.FontStyle.italic,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            pw.SizedBox(height: 3),
            pw.Text(
              'SALES RECEIPT',
              textAlign: pw.TextAlign.center,
              style: pw.TextStyle(
                fontSize: baseFont,
                fontWeight: pw.FontWeight.bold,
                letterSpacing: 1.2,
              ),
            ),
            dashedLine(),
            // Invoice & Meta Info
            pdfRow('Invoice No', sale.invoiceNo, isBold: true),
            pdfRow('Date', Formatters.dateTime(sale.createdAt)),
            pdfRow('Cashier', sale.cashierName),
            pdfRow('Payment', sale.paymentMethod),
            if (sale.customerName.isNotEmpty || sale.customerPhone.isNotEmpty)
              pdfRow(
                'Customer',
                '${sale.customerName.isEmpty ? "Walk-in" : sale.customerName}'
                '${sale.customerPhone.isNotEmpty ? " (${sale.customerPhone})" : ""}',
              ),
            dashedLine(),
            // Items Table Header
            pw.Container(
              padding: const pw.EdgeInsets.only(bottom: 3),
              decoration: const pw.BoxDecoration(
                border: pw.Border(
                  bottom: pw.BorderSide(color: PdfColors.black, width: 0.8),
                ),
              ),
              child: pw.Row(
                children: [
                  pw.Expanded(
                    flex: 5,
                    child: pw.Text(
                      'ITEM',
                      style: pw.TextStyle(
                        fontSize: baseFont - 0.5,
                        fontWeight: pw.FontWeight.bold,
                      ),
                    ),
                  ),
                  pw.SizedBox(
                    width: 24,
                    child: pw.Text(
                      'QTY',
                      textAlign: pw.TextAlign.center,
                      style: pw.TextStyle(
                        fontSize: baseFont - 0.5,
                        fontWeight: pw.FontWeight.bold,
                      ),
                    ),
                  ),
                  pw.Expanded(
                    flex: 3,
                    child: pw.Text(
                      'AMOUNT',
                      textAlign: pw.TextAlign.right,
                      style: pw.TextStyle(
                        fontSize: baseFont - 0.5,
                        fontWeight: pw.FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            pw.SizedBox(height: 3),
            ...sale.items.map(
              (item) => pw.Padding(
                padding: const pw.EdgeInsets.symmetric(vertical: 2.5),
                child: pw.Row(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Expanded(
                      flex: 5,
                      child: pw.Column(
                        crossAxisAlignment: pw.CrossAxisAlignment.start,
                        children: [
                          pw.Text(
                            item.productName,
                            style: pw.TextStyle(
                              fontSize: baseFont,
                              fontWeight: pw.FontWeight.bold,
                            ),
                          ),
                          pw.Text(
                            '${item.quantity} x ${Formatters.currency(item.unitPrice)}',
                            style: pw.TextStyle(
                              fontSize: baseFont - 0.5,
                              color: PdfColors.black,
                            ),
                          ),
                          if (item.itemDiscount > 0)
                            pw.Text(
                              'Disc: -${Formatters.currency(item.itemDiscount)}',
                              style: pw.TextStyle(
                                fontSize: baseFont - 0.8,
                                color: PdfColors.black,
                              ),
                            ),
                          if (item.warrantyPeriod.isNotEmpty)
                            pw.Text(
                              'Warranty: ${item.warrantyPeriod}',
                              style: pw.TextStyle(
                                fontSize: baseFont - 1,
                                color: PdfColors.black,
                              ),
                            ),
                        ],
                      ),
                    ),
                    pw.SizedBox(
                      width: 24,
                      child: pw.Text(
                        '${item.quantity}',
                        textAlign: pw.TextAlign.center,
                        style: pw.TextStyle(fontSize: baseFont),
                      ),
                    ),
                    pw.Expanded(
                      flex: 3,
                      child: pw.Text(
                        Formatters.currency(item.lineTotal),
                        textAlign: pw.TextAlign.right,
                        style: pw.TextStyle(
                          fontSize: baseFont,
                          fontWeight: pw.FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            dashedLine(),
            pdfRow(
              'Items (${sale.totalItemCount})',
              Formatters.currency(sale.subtotal),
            ),
            if (totalItemDiscounts > 0)
              pdfRow(
                'Item Disc',
                '- ${Formatters.currency(totalItemDiscounts)}',
              ),
            if (billDiscount > 0)
              pdfRow('Discount', '- ${Formatters.currency(billDiscount)}'),
            pw.SizedBox(height: 4),
            // Highlighted Total Box (solid black border for crisp thermal print)
            pw.Container(
              padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 5),
              decoration: pw.BoxDecoration(
                border: pw.Border.all(color: PdfColors.black, width: 1.2),
                borderRadius: pw.BorderRadius.circular(2),
              ),
              child: pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Text(
                    'TOTAL',
                    style: pw.TextStyle(
                      fontSize: baseFont + 2,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                  pw.Text(
                    Formatters.currency(sale.total),
                    style: pw.TextStyle(
                      fontSize: baseFont + 2,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                ],
              ),
            ),
            if (sale.cashGiven > 0) ...[
              pw.SizedBox(height: 4),
              pdfRow('Cash Given', Formatters.currency(sale.cashGiven)),
              pdfRow('Balance', Formatters.currency(sale.balance), isBold: true),
            ],
            if (sale.hasReturns) ...[
              dashedLine(),
              pw.Text(
                'RETURNED ITEMS',
                textAlign: pw.TextAlign.center,
                style: pw.TextStyle(
                  fontSize: baseFont - 0.5,
                  fontWeight: pw.FontWeight.bold,
                ),
              ),
              ...sale.returns.map(
                (r) => pdfRow(
                  '${r.productName} x${r.quantity} (${r.condition.label})',
                  '- ${Formatters.currency(r.refundAmount)}',
                ),
              ),
              pdfRow(
                'Total Refunded',
                Formatters.currency(sale.totalRefunded),
                isBold: true,
              ),
            ],
            pw.SizedBox(height: 4),
            pw.Center(
              child: pw.BarcodeWidget(
                barcode: pw.Barcode.code128(),
                data: sale.invoiceNo,
                width: (isNarrow ? 40 : 56) * PdfPageFormat.mm,
                height: 11 * PdfPageFormat.mm,
                color: PdfColors.black,
                drawText: true,
                textStyle: pw.TextStyle(
                  fontSize: baseFont - 0.8,
                  fontWeight: pw.FontWeight.bold,
                  color: PdfColors.black,
                ),
              ),
            ),
            pw.SizedBox(height: 3),
            pw.Text(
              'Thank you for shopping with us!',
              textAlign: pw.TextAlign.center,
              style: pw.TextStyle(
                fontSize: baseFont,
                fontWeight: pw.FontWeight.bold,
              ),
            ),
            pw.SizedBox(height: 1),
            pw.Text(
              'Please keep this receipt for warranty & exchanges.',
              textAlign: pw.TextAlign.center,
              style: pw.TextStyle(
                fontSize: baseFont - 0.8,
                color: PdfColors.black,
              ),
            ),
            pw.SizedBox(height: 2),
            pw.Text(
              'Powered by www.enivac.com  071-3892928',
              textAlign: pw.TextAlign.center,
              style: pw.TextStyle(
                fontSize: baseFont - 0.8,
                fontWeight: pw.FontWeight.bold,
                color: PdfColors.black,
              ),
            ),
              ],
            ),
          ),
        ),
      ),
    );

    return doc.save();
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>();
    final sale = widget.sale;
    final totalItemDiscounts = sale.items.fold<double>(
      0,
      (sum, i) => sum + (i.itemDiscount * i.quantity),
    );
    final billDiscount =
        (sale.discount - totalItemDiscounts).clamp(0, double.infinity);

    return AlertDialog(
      backgroundColor: const Color(0xFFF8FAFC),
      titlePadding: const EdgeInsets.fromLTRB(20, 18, 20, 8),
      contentPadding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
      title: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: const Color(0xFF16A34A).withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(
              Icons.receipt_long_rounded,
              color: Color(0xFF16A34A),
              size: 20,
            ),
          ),
          const SizedBox(width: 10),
          const Expanded(
            child: Text(
              'Sale Receipt',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: const Color(0xFF16A34A).withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              sale.paymentMethod,
              style: const TextStyle(
                color: Color(0xFF15803D),
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
      content: SizedBox(
        width: 400,
        child: SingleChildScrollView(
          child: Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: Colors.grey.shade200),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.04),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                // Store Header Box
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: Colors.grey.shade300),
                  ),
                  child: Column(
                    children: [
                      Text(
                        settings.receiptShopName.toUpperCase(),
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 15,
                          letterSpacing: 0.5,
                          color: Color(0xFF0F172A),
                        ),
                      ),
                      if (settings.receiptAddress.isNotEmpty) ...[
                        const SizedBox(height: 3),
                        Text(
                          settings.receiptAddress,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: Colors.grey.shade700,
                            fontSize: 12,
                          ),
                        ),
                      ],
                      if (settings.receiptPhone.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          'Tel: ${settings.receiptPhone}',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: Colors.grey.shade800,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                      if (settings.receiptHeaderNote.isNotEmpty) ...[
                        const SizedBox(height: 3),
                        Text(
                          settings.receiptHeaderNote,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: Colors.grey.shade600,
                            fontSize: 11.5,
                            fontStyle: FontStyle.italic,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                // Metadata
                _metaRow('Invoice No', sale.invoiceNo, bold: true),
                _metaRow('Date', Formatters.dateTime(sale.createdAt)),
                _metaRow('Cashier', sale.cashierName),
                if (sale.customerName.isNotEmpty ||
                    sale.customerPhone.isNotEmpty)
                  _metaRow(
                    'Customer',
                    '${sale.customerName.isEmpty ? "Walk-in" : sale.customerName}'
                    '${sale.customerPhone.isNotEmpty ? " (${sale.customerPhone})" : ""}',
                  ),
                const Divider(height: 20),
                // Items Header
                Row(
                  children: [
                    Expanded(
                      flex: 5,
                      child: Text(
                        'ITEM',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: Colors.grey.shade600,
                          letterSpacing: 0.6,
                        ),
                      ),
                    ),
                    SizedBox(
                      width: 38,
                      child: Text(
                        'QTY',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: Colors.grey.shade600,
                          letterSpacing: 0.6,
                        ),
                      ),
                    ),
                    Expanded(
                      flex: 3,
                      child: Text(
                        'AMOUNT',
                        textAlign: TextAlign.right,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: Colors.grey.shade600,
                          letterSpacing: 0.6,
                        ),
                      ),
                    ),
                  ],
                ),
                const Divider(height: 10),
                ...sale.items.map(
                  (item) => Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          flex: 5,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                item.productName,
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: Color(0xFF0F172A),
                                ),
                              ),
                              Text(
                                '@ ${Formatters.currency(item.unitPrice)}'
                                '${item.itemDiscount > 0 ? "  (Disc: -${Formatters.currency(item.itemDiscount)})" : ""}',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: Colors.grey.shade600,
                                ),
                              ),
                              if (item.warrantyPeriod.isNotEmpty)
                                Text(
                                  'Warranty: ${item.warrantyPeriod}',
                                  style: const TextStyle(
                                    fontSize: 11,
                                    color: Color(0xFF0F766E),
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                            ],
                          ),
                        ),
                        SizedBox(
                          width: 38,
                          child: Text(
                            '${item.quantity}',
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                        Expanded(
                          flex: 3,
                          child: Text(
                            Formatters.currency(item.lineTotal),
                            textAlign: TextAlign.right,
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const Divider(height: 20),
                _row(
                  'Subtotal (${sale.totalItemCount} items)',
                  Formatters.currency(sale.subtotal),
                ),
                if (totalItemDiscounts > 0)
                  _row(
                    'Item Discounts',
                    '- ${Formatters.currency(totalItemDiscounts)}',
                  ),
                if (billDiscount > 0)
                  _row('Discount', '- ${Formatters.currency(billDiscount)}'),
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFF0F172A),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'TOTAL',
                        style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w800,
                          fontSize: 15,
                          letterSpacing: 0.6,
                        ),
                      ),
                      Text(
                        Formatters.currency(sale.total),
                        style: const TextStyle(
                          color: Color(0xFF4ADE80),
                          fontWeight: FontWeight.w800,
                          fontSize: 17,
                        ),
                      ),
                    ],
                  ),
                ),
                if (sale.cashGiven > 0) ...[
                  const SizedBox(height: 8),
                  _row('Cash Given', Formatters.currency(sale.cashGiven)),
                  _row(
                    'Balance',
                    Formatters.currency(sale.balance),
                    isBold: true,
                  ),
                ],
                if (sale.hasReturns) ...[
                  const Divider(height: 18),
                  const Text(
                    'Returned Items',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 12.5,
                      color: Color(0xFFB45309),
                    ),
                  ),
                  const SizedBox(height: 4),
                  ...sale.returns.map(
                    (r) => Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Text(
                              '${r.productName} × ${r.quantity} (${r.condition.label})',
                              style: const TextStyle(fontSize: 12),
                            ),
                          ),
                          Text(
                            '- ${Formatters.currency(r.refundAmount)}',
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFFDC2626),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  _row(
                    'Total Refunded',
                    Formatters.currency(sale.totalRefunded),
                    isBold: true,
                  ),
                ],
                const SizedBox(height: 12),
                Center(
                  child: BarcodeWidget(
                    barcode: Barcode.code128(),
                    data: sale.invoiceNo,
                    width: 220,
                    height: 52,
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 1.0,
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  'Thank you for shopping with us!',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: Colors.grey.shade700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Powered by www.enivac.com  071-3892928',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: Colors.grey.shade600,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _printing ? null : () => Navigator.of(context).pop(),
          child: const Text('Done'),
        ),
        if (!sale.isFullyReturned)
          OutlinedButton.icon(
            onPressed: _printing
                ? null
                : () async {
                    final nav = Navigator.of(context);
                    final updated = await showDialog<Sale?>(
                      context: context,
                      builder: (_) => SaleReturnDialog(sale: sale),
                    );
                    if (updated != null && mounted) {
                      nav.pop();
                    }
                  },
            icon: const Icon(Icons.assignment_return_rounded, size: 18),
            label: const Text('Return'),
          ),
        FilledButton.icon(
          onPressed: _printing ? null : () => _printReceipt(settings),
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
          label: Text(_printing ? 'Printing...' : 'Print Bill'),
        ),
      ],
    );
  }

  Widget _metaRow(String label, String value, {bool bold = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
          ),
          Text(
            value,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
              color: const Color(0xFF0F172A),
            ),
          ),
        ],
      ),
    );
  }

  Widget _row(String label, String value, {bool isBold = false}) {
    final style = TextStyle(
      fontWeight: isBold ? FontWeight.bold : FontWeight.normal,
      fontSize: isBold ? 16 : 13,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [Text(label, style: style), Text(value, style: style)],
      ),
    );
  }
}

class RepairReceiptDialog extends StatefulWidget {
  final RepairJob job;

  const RepairReceiptDialog({super.key, required this.job});

  @override
  State<RepairReceiptDialog> createState() => _RepairReceiptDialogState();
}

class _RepairReceiptDialogState extends State<RepairReceiptDialog> {
  bool _printing = false;

  Future<Printer?> _resolvePrinter(SettingsProvider settings) async {
    if (settings.receiptPrinter != null) return settings.receiptPrinter;

    final printers = await Printing.listPrinters();
    if (printers.isEmpty) return null;

    Printer? picked;
    for (final p in printers) {
      final upper = p.name.toUpperCase();
      if (upper.contains('POS') && !upper.contains('MHT')) {
        picked = p;
        break;
      }
    }
    picked ??= printers.firstWhere(
      (p) => p.isDefault,
      orElse: () => printers.first,
    );
    settings.setReceiptPrinter(picked);
    return picked;
  }

  Future<void> _printTicket(SettingsProvider settings) async {
    setState(() => _printing = true);
    try {
      final widthMm = settings.receiptPaperWidthMm;
      final pageFormat = widthMm <= 58
          ? const PdfPageFormat(
              48 * PdfPageFormat.mm,
              double.infinity,
              marginLeft: 1.5 * PdfPageFormat.mm,
              marginRight: 2.5 * PdfPageFormat.mm,
              marginTop: 0,
              marginBottom: 0,
            )
          : const PdfPageFormat(
              72 * PdfPageFormat.mm,
              double.infinity,
              marginLeft: 2 * PdfPageFormat.mm,
              marginRight: 4 * PdfPageFormat.mm,
              marginTop: 0,
              marginBottom: 0,
            );

      final printer = await _resolvePrinter(settings);
      if (printer != null) {
        final ok = await Printing.directPrintPdf(
          printer: printer,
          name: 'Repair_${widget.job.ticketNo}',
          format: pageFormat,
          dynamicLayout: false,
          usePrinterSettings: true,
          onLayout: (format) => _buildRepairPdf(format, settings),
        );
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                ok
                    ? 'Repair receipt sent to ${printer.name}'
                    : 'Print job cancelled for ${printer.name}',
              ),
            ),
          );
        }
      } else {
        await Printing.layoutPdf(
          name: 'Repair_${widget.job.ticketNo}',
          format: pageFormat,
          dynamicLayout: false,
          onLayout: (_) => _buildRepairPdf(pageFormat, settings),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to print repair receipt: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _printing = false);
    }
  }

  Future<Uint8List> _buildRepairPdf(
    PdfPageFormat pageFormat,
    SettingsProvider settings,
  ) async {
    final doc = pw.Document();
    final job = widget.job;
    final isNarrow = settings.receiptPaperWidthMm <= 58;
    final baseFont = isNarrow ? 7.5 : 8.5;
    final titleFont = isNarrow ? 10.5 : 12.5;

    pw.Widget pdfRow(String label, String value, {bool isBold = false}) {
      final style = pw.TextStyle(
        fontSize: isBold ? baseFont + 1 : baseFont,
        fontWeight: isBold ? pw.FontWeight.bold : pw.FontWeight.normal,
        color: PdfColors.black,
      );
      return pw.Padding(
        padding: const pw.EdgeInsets.symmetric(vertical: 1.5),
        child: pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            pw.Text(label, style: style),
            pw.SizedBox(width: 6),
            pw.Expanded(
              child: pw.Text(
                value,
                textAlign: pw.TextAlign.right,
                style: style,
              ),
            ),
          ],
        ),
      );
    }

    pw.Widget dashedLine() => pw.Padding(
          padding: const pw.EdgeInsets.symmetric(vertical: 2),
          child: pw.Container(
            height: 0.7,
            decoration: const pw.BoxDecoration(
              border: pw.Border(
                bottom: pw.BorderSide(
                  color: PdfColors.black,
                  width: 0.7,
                  style: pw.BorderStyle.dashed,
                ),
              ),
            ),
          ),
        );

    final page = pageFormat.copyWith(
      marginTop: 0,
      marginBottom: 0,
      marginLeft: (isNarrow ? 1.5 : 2) * PdfPageFormat.mm,
      marginRight: (isNarrow ? 2.5 : 4) * PdfPageFormat.mm,
    );

    doc.addPage(
      pw.Page(
        pageFormat: page,
        margin: pw.EdgeInsets.zero,
        build: (_) => pw.Padding(
          padding: pw.EdgeInsets.only(
            left: page.marginLeft,
            right: page.marginRight,
          ),
          child: pw.Align(
            alignment: pw.Alignment.topCenter,
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.stretch,
              mainAxisSize: pw.MainAxisSize.min,
              children: [
                pw.Container(
                  padding: const pw.EdgeInsets.symmetric(
                    vertical: 3,
                    horizontal: 4,
                  ),
                  decoration: pw.BoxDecoration(
                    border: pw.Border.all(color: PdfColors.black, width: 1),
                    borderRadius: pw.BorderRadius.circular(3),
                  ),
                  child: pw.Column(
                    children: [
                      pw.Text(
                        settings.receiptShopName.toUpperCase(),
                        textAlign: pw.TextAlign.center,
                        style: pw.TextStyle(
                          fontSize: titleFont,
                          fontWeight: pw.FontWeight.bold,
                          letterSpacing: 0.6,
                        ),
                      ),
                      if (settings.receiptAddress.isNotEmpty) ...[
                        pw.SizedBox(height: 1.5),
                        pw.Text(
                          settings.receiptAddress,
                          textAlign: pw.TextAlign.center,
                          style: pw.TextStyle(fontSize: baseFont - 0.5),
                        ),
                      ],
                      if (settings.receiptPhone.isNotEmpty) ...[
                        pw.SizedBox(height: 1),
                        pw.Text(
                          'Tel: ${settings.receiptPhone}',
                          textAlign: pw.TextAlign.center,
                          style: pw.TextStyle(
                            fontSize: baseFont - 0.5,
                            fontWeight: pw.FontWeight.bold,
                          ),
                        ),
                      ],
                      if (settings.receiptHeaderNote.isNotEmpty) ...[
                        pw.SizedBox(height: 1.5),
                        pw.Text(
                          settings.receiptHeaderNote,
                          textAlign: pw.TextAlign.center,
                          style: pw.TextStyle(
                            fontSize: baseFont - 1,
                            fontStyle: pw.FontStyle.italic,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                pw.SizedBox(height: 3),
                pw.Text(
                  'REPAIR SERVICE RECEIPT',
                  textAlign: pw.TextAlign.center,
                  style: pw.TextStyle(
                    fontSize: baseFont,
                    fontWeight: pw.FontWeight.bold,
                    letterSpacing: 1.0,
                  ),
                ),
                dashedLine(),
                pdfRow('Ticket No', job.ticketNo, isBold: true),
                pdfRow('Date', Formatters.dateTime(job.createdAt)),
                pdfRow('Status', job.status.label),
                pdfRow('Payment', job.paymentMethod),
                dashedLine(),
                pdfRow(
                  'Customer',
                  '${job.customerName}${job.customerPhone.isNotEmpty ? " (${job.customerPhone})" : ""}',
                ),
                pdfRow('Device', '${job.deviceBrand} ${job.deviceModel}'),
                if (job.imeiOrSerial.isNotEmpty)
                  pdfRow('IMEI / Serial', job.imeiOrSerial),
                pdfRow('Issue', job.issueDescription),
                dashedLine(),
                pdfRow(
                  'Service Charge',
                  Formatters.currency(job.effectiveTotal),
                ),
                pdfRow('Advance Paid', Formatters.currency(job.advancePaid)),
                pw.SizedBox(height: 3),
                pw.Container(
                  padding: const pw.EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 4,
                  ),
                  decoration: pw.BoxDecoration(
                    border: pw.Border.all(color: PdfColors.black, width: 1.2),
                    borderRadius: pw.BorderRadius.circular(2),
                  ),
                  child: pw.Row(
                    mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                    children: [
                      pw.Text(
                        'BALANCE DUE',
                        style: pw.TextStyle(
                          fontSize: baseFont + 1.5,
                          fontWeight: pw.FontWeight.bold,
                        ),
                      ),
                      pw.Text(
                        job.isPaid ? 'PAID' : Formatters.currency(job.balanceDue),
                        style: pw.TextStyle(
                          fontSize: baseFont + 1.5,
                          fontWeight: pw.FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),
                if (job.cashGiven > 0) ...[
                  pw.SizedBox(height: 3),
                  pdfRow('Cash Given', Formatters.currency(job.cashGiven)),
                  pdfRow(
                    'Balance',
                    Formatters.currency(job.cashBalance),
                    isBold: true,
                  ),
                ],
                pw.SizedBox(height: 5),
                pw.Center(
                  child: pw.BarcodeWidget(
                    barcode: pw.Barcode.code128(),
                    data: job.ticketNo,
                    width: (isNarrow ? 40 : 56) * PdfPageFormat.mm,
                    height: 11 * PdfPageFormat.mm,
                    color: PdfColors.black,
                    drawText: true,
                    textStyle: pw.TextStyle(
                      fontSize: baseFont - 0.8,
                      fontWeight: pw.FontWeight.bold,
                      color: PdfColors.black,
                    ),
                  ),
                ),
                pw.SizedBox(height: 3),
                pw.Text(
                  'Please bring this ticket when collecting your device.',
                  textAlign: pw.TextAlign.center,
                  style: pw.TextStyle(
                    fontSize: baseFont - 0.8,
                    color: PdfColors.black,
                  ),
                ),
                pw.SizedBox(height: 2),
                pw.Text(
                  'Powered by www.enivac.com  071-3892928',
                  textAlign: pw.TextAlign.center,
                  style: pw.TextStyle(
                    fontSize: baseFont - 0.8,
                    fontWeight: pw.FontWeight.bold,
                    color: PdfColors.black,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    return doc.save();
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>();
    final job = widget.job;

    return AlertDialog(
      title: const Row(
        children: [
          Icon(Icons.build_circle, color: Color(0xFF1E3A8A)),
          SizedBox(width: 8),
          Text('Repair Job Ticket'),
        ],
      ),
      content: SizedBox(
        width: 390,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                settings.receiptShopName.toUpperCase(),
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 14,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Ticket: ${job.ticketNo}',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 15,
                ),
              ),
              Text(
                Formatters.dateTime(job.createdAt),
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.grey.shade600, fontSize: 12),
              ),
              const Divider(height: 20),
              _info('Customer', '${job.customerName} (${job.customerPhone})'),
              _info('Device', '${job.deviceBrand} ${job.deviceModel}'),
              if (job.imeiOrSerial.isNotEmpty)
                _info('IMEI / Serial', job.imeiOrSerial),
              _info('Issue', job.issueDescription),
              _info('Status', job.status.label),
              const Divider(height: 20),
              _info(
                'Estimated / Final Cost',
                Formatters.currency(job.effectiveTotal),
              ),
              _info('Advance Paid', Formatters.currency(job.advancePaid)),
              _info(
                'Balance Due',
                job.isPaid ? 'PAID' : Formatters.currency(job.balanceDue),
                bold: true,
              ),
              if (job.cashGiven > 0) ...[
                _info('Cash Given', Formatters.currency(job.cashGiven)),
                _info(
                  'Balance',
                  Formatters.currency(job.cashBalance),
                  bold: true,
                ),
              ],
              const SizedBox(height: 12),
              Center(
                child: BarcodeWidget(
                  barcode: Barcode.code128(),
                  data: job.ticketNo,
                  width: 220,
                  height: 54,
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 1.0,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _printing ? null : () => Navigator.of(context).pop(),
          child: const Text('Close'),
        ),
        FilledButton.icon(
          onPressed: _printing ? null : () => _printTicket(settings),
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
          label: Text(_printing ? 'Printing...' : 'Print Receipt'),
        ),
      ],
    );
  }

  Widget _info(String label, String value, {bool bold = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 140,
            child: Text(
              label,
              style: TextStyle(color: Colors.grey.shade700, fontSize: 13),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: TextStyle(
                fontWeight: bold ? FontWeight.bold : FontWeight.w500,
                fontSize: 13,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
