import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../models/repair_job.dart';
import '../../models/sale.dart';
import '../../providers/settings_provider.dart';
import '../../services/firestore_service.dart';
import '../../widgets/receipt_dialog.dart';
import '../../widgets/stat_card.dart';
import '../../widgets/status_badge.dart';

enum _ReportRange {
  today('Today'),
  week('Last 7 Days'),
  month('This Month'),
  year('This Year'),
  all('All Time'),
  custom('Custom Range');

  final String label;
  const _ReportRange(this.label);
}

class ReportsScreen extends StatefulWidget {
  const ReportsScreen({super.key});

  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen> {
  _ReportRange _range = _ReportRange.month;
  DateTimeRange? _customRange;
  bool _exporting = false;

  bool _matchesRange(DateTime dt) {
    final now = DateTime.now();
    switch (_range) {
      case _ReportRange.today:
        return dt.year == now.year && dt.month == now.month && dt.day == now.day;
      case _ReportRange.week:
        return dt.isAfter(now.subtract(const Duration(days: 7)));
      case _ReportRange.month:
        return dt.year == now.year && dt.month == now.month;
      case _ReportRange.year:
        return dt.year == now.year;
      case _ReportRange.all:
        return true;
      case _ReportRange.custom:
        if (_customRange == null) return true;
        final start = DateTime(
          _customRange!.start.year,
          _customRange!.start.month,
          _customRange!.start.day,
        );
        final end = DateTime(
          _customRange!.end.year,
          _customRange!.end.month,
          _customRange!.end.day,
          23,
          59,
          59,
        );
        return !dt.isBefore(start) && !dt.isAfter(end);
    }
  }

  String get _rangeSubtitle {
    if (_range == _ReportRange.custom && _customRange != null) {
      return '${Formatters.date(_customRange!.start)} – ${Formatters.date(_customRange!.end)}';
    }
    return _range.label;
  }

  Future<void> _pickCustomRange() async {
    final now = DateTime.now();
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime(now.year + 1),
      initialDateRange: _customRange ??
          DateTimeRange(
            start: now.subtract(const Duration(days: 30)),
            end: now,
          ),
    );
    if (picked != null) {
      setState(() {
        _customRange = picked;
        _range = _ReportRange.custom;
      });
    }
  }

  Future<void> _exportPdf({
    required SettingsProvider settings,
    required List<Sale> sales,
    required List<RepairJob> repairs,
    required double accessoryRev,
    required double serviceRev,
    required double serviceProfit60,
    required double adminServiceProfit40,
    required double combinedRev,
    required Map<String, double> paymentTotals,
  }) async {
    setState(() => _exporting = true);
    try {
      await Printing.layoutPdf(
        name: 'Business_Report_${DateTime.now().millisecondsSinceEpoch}',
        format: PdfPageFormat.a4,
        onLayout: (_) => _buildReportPdf(
          settings: settings,
          sales: sales,
          repairs: repairs,
          accessoryRev: accessoryRev,
          serviceRev: serviceRev,
          serviceProfit60: serviceProfit60,
          adminServiceProfit40: adminServiceProfit40,
          combinedRev: combinedRev,
          paymentTotals: paymentTotals,
        ),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to generate report PDF: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  Future<Uint8List> _buildReportPdf({
    required SettingsProvider settings,
    required List<Sale> sales,
    required List<RepairJob> repairs,
    required double accessoryRev,
    required double serviceRev,
    required double serviceProfit60,
    required double adminServiceProfit40,
    required double combinedRev,
    required Map<String, double> paymentTotals,
  }) async {
    final doc = pw.Document();

    pw.Widget kpi(String label, String value) => pw.Expanded(
          child: pw.Container(
            padding: const pw.EdgeInsets.all(8),
            decoration: pw.BoxDecoration(
              border: pw.Border.all(color: PdfColors.grey400, width: 0.7),
              borderRadius: pw.BorderRadius.circular(4),
            ),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(
                  label,
                  style: const pw.TextStyle(
                    fontSize: 8,
                    color: PdfColors.grey700,
                  ),
                ),
                pw.SizedBox(height: 3),
                pw.Text(
                  value,
                  style: pw.TextStyle(
                    fontSize: 10.5,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
              ],
            ),
          ),
        );

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(24),
        build: (_) => [
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(
                    settings.receiptShopName.toUpperCase(),
                    style: pw.TextStyle(
                      fontSize: 16,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                  if (settings.receiptAddress.isNotEmpty)
                    pw.Text(
                      settings.receiptAddress,
                      style: const pw.TextStyle(fontSize: 9.5),
                    ),
                  if (settings.receiptPhone.isNotEmpty)
                    pw.Text(
                      'Tel: ${settings.receiptPhone}',
                      style: const pw.TextStyle(fontSize: 9.5),
                    ),
                ],
              ),
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.end,
                children: [
                  pw.Text(
                    'SALES & SERVICE REPORT',
                    style: pw.TextStyle(
                      fontSize: 13,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                  pw.Text(
                    'Period: $_rangeSubtitle',
                    style: const pw.TextStyle(fontSize: 9.5),
                  ),
                  pw.Text(
                    'Generated: ${Formatters.dateTime(DateTime.now())}',
                    style: const pw.TextStyle(
                      fontSize: 8.5,
                      color: PdfColors.grey700,
                    ),
                  ),
                ],
              ),
            ],
          ),
          pw.Divider(height: 18),
          pw.Row(
            children: [
              kpi('Combined Revenue', Formatters.currency(combinedRev)),
              pw.SizedBox(width: 8),
              kpi('POS Accessory Sales', Formatters.currency(accessoryRev)),
              pw.SizedBox(width: 8),
              kpi('Paid Repair Revenue', Formatters.currency(serviceRev)),
              pw.SizedBox(width: 8),
              kpi('Admin Repair 40%', Formatters.currency(adminServiceProfit40)),
            ],
          ),
          pw.SizedBox(height: 6),
          pw.Text(
            'Service Technician Share (60%): ${Formatters.currency(serviceProfit60)}',
            style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey700),
          ),
          pw.SizedBox(height: 14),
          pw.Text(
            'Payment Method Breakdown',
            style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold),
          ),
          pw.SizedBox(height: 6),
          pw.TableHelper.fromTextArray(
            headers: const ['Payment Method', 'Amount'],
            headerStyle: pw.TextStyle(
              fontWeight: pw.FontWeight.bold,
              fontSize: 9.5,
            ),
            cellStyle: const pw.TextStyle(fontSize: 9.5),
            headerDecoration: const pw.BoxDecoration(color: PdfColors.grey200),
            data: paymentTotals.entries
                .map((e) => [e.key, Formatters.currency(e.value)])
                .toList(),
          ),
          pw.SizedBox(height: 16),
          pw.Text(
            'POS Accessory Sales (${sales.length})',
            style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold),
          ),
          pw.SizedBox(height: 6),
          if (sales.isEmpty)
            pw.Text('No POS sales in this period.',
                style: const pw.TextStyle(fontSize: 9))
          else
            pw.TableHelper.fromTextArray(
              headers: const ['Invoice #', 'Date', 'Cashier', 'Payment', 'Total'],
              headerStyle: pw.TextStyle(
                fontWeight: pw.FontWeight.bold,
                fontSize: 8.5,
              ),
              cellStyle: const pw.TextStyle(fontSize: 8.5),
              headerDecoration: const pw.BoxDecoration(color: PdfColors.grey200),
              data: sales
                  .map(
                    (s) => [
                      s.invoiceNo,
                      Formatters.date(s.createdAt),
                      s.cashierName,
                      s.paymentMethod,
                      Formatters.currency(s.total),
                    ],
                  )
                  .toList(),
            ),
          pw.SizedBox(height: 16),
          pw.Text(
            'Repair Tickets (${repairs.length})',
            style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold),
          ),
          pw.SizedBox(height: 6),
          if (repairs.isEmpty)
            pw.Text('No repair tickets in this period.',
                style: const pw.TextStyle(fontSize: 9))
          else
            pw.TableHelper.fromTextArray(
              headers: const [
                'Ticket #',
                'Date',
                'Customer',
                'Device',
                'Status',
                'Charge',
              ],
              headerStyle: pw.TextStyle(
                fontWeight: pw.FontWeight.bold,
                fontSize: 8.5,
              ),
              cellStyle: const pw.TextStyle(fontSize: 8.5),
              headerDecoration: const pw.BoxDecoration(color: PdfColors.grey200),
              data: repairs
                  .map(
                    (r) => [
                      r.ticketNo,
                      Formatters.date(r.createdAt),
                      r.customerName,
                      '${r.deviceBrand} ${r.deviceModel}',
                      r.status.label,
                      Formatters.currency(r.effectiveTotal),
                    ],
                  )
                  .toList(),
            ),
        ],
      ),
    );

    return doc.save();
  }

  @override
  Widget build(BuildContext context) {
    final firestore = context.read<FirestoreService>();
    final settings = context.watch<SettingsProvider>();

    return StreamBuilder<List<Sale>>(
      stream: firestore.watchSales(limit: 500),
      builder: (context, salesSnap) {
        return StreamBuilder<List<RepairJob>>(
          stream: firestore.watchRepairJobs(limit: 500),
          builder: (context, repairsSnap) {
            if (salesSnap.connectionState == ConnectionState.waiting ||
                repairsSnap.connectionState == ConnectionState.waiting) {
              return const Center(child: CircularProgressIndicator());
            }

            final sales = (salesSnap.data ?? [])
                .where((s) => _matchesRange(s.createdAt))
                .toList();
            final repairs = (repairsSnap.data ?? [])
                .where((r) => _matchesRange(r.createdAt))
                .toList();

            final accessoryRev =
                sales.fold<double>(0, (sum, s) => sum + s.total);
            final paidRepairs = repairs
                .where((r) => r.isPaid && r.status != RepairStatus.cancelled)
                .toList();
            final serviceRev = paidRepairs.fold<double>(
                0, (sum, r) => sum + r.effectiveTotal);
            final serviceProfit60 = paidRepairs.fold<double>(
                0, (sum, r) => sum + r.serviceProfit);
            final adminServiceProfit40 = paidRepairs.fold<double>(
                0, (sum, r) => sum + r.adminProfit);
            final combinedRev = accessoryRev + serviceRev;

            final paymentTotals = <String, double>{
              for (final m in PaymentMethods.all) m: 0,
            };
            for (final s in sales) {
              paymentTotals[s.paymentMethod] =
                  (paymentTotals[s.paymentMethod] ?? 0) + s.total;
            }
            for (final r in repairs.where(
              (r) => r.isPaid && r.status != RepairStatus.cancelled,
            )) {
              paymentTotals[r.paymentMethod] =
                  (paymentTotals[r.paymentMethod] ?? 0) + r.effectiveTotal;
            }

            return ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: _ReportRange.values
                          .map(
                            (r) => ChoiceChip(
                              label: Text(
                                r == _ReportRange.custom && _customRange != null
                                    ? _rangeSubtitle
                                    : r.label,
                              ),
                              selected: _range == r,
                              onSelected: (_) {
                                if (r == _ReportRange.custom) {
                                  _pickCustomRange();
                                } else {
                                  setState(() => _range = r);
                                }
                              },
                            ),
                          )
                          .toList(),
                    ),
                    FilledButton.icon(
                      onPressed: _exporting
                          ? null
                          : () => _exportPdf(
                                settings: settings,
                                sales: sales,
                                repairs: repairs,
                                accessoryRev: accessoryRev,
                                serviceRev: serviceRev,
                                serviceProfit60: serviceProfit60,
                                adminServiceProfit40: adminServiceProfit40,
                                combinedRev: combinedRev,
                                paymentTotals: paymentTotals,
                              ),
                      icon: _exporting
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(Icons.picture_as_pdf_rounded, size: 18),
                      label: Text(
                        _exporting ? 'Generating...' : 'Print / Save PDF Report',
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                LayoutBuilder(
                  builder: (context, constraints) {
                    final cols = constraints.maxWidth >= 900
                        ? 3
                        : constraints.maxWidth >= 600
                            ? 2
                            : 1;
                    return GridView(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: cols,
                        mainAxisExtent: 110,
                        crossAxisSpacing: 12,
                        mainAxisSpacing: 12,
                      ),
                      children: [
                        StatCard(
                          title: 'Accessory Sales Revenue',
                          value: Formatters.currency(accessoryRev),
                          subtitle: '${sales.length} invoices',
                          icon: Icons.shopping_bag_outlined,
                          color: AppTheme.primary,
                        ),
                        StatCard(
                          title: 'Paid Repair Revenue',
                          value: Formatters.currency(serviceRev),
                          subtitle:
                              'Service 60%: ${Formatters.currency(serviceProfit60)} | Admin 40%: ${Formatters.currency(adminServiceProfit40)}',
                          icon: Icons.build_outlined,
                          color: AppTheme.secondary,
                        ),
                        StatCard(
                          title: 'Combined Total Revenue',
                          value: Formatters.currency(combinedRev),
                          subtitle: _rangeSubtitle,
                          icon: Icons.trending_up,
                          color: AppTheme.success,
                        ),
                      ],
                    );
                  },
                ),
                const SizedBox(height: 16),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Payment Method Breakdown',
                          style: Theme.of(context)
                              .textTheme
                              .titleMedium
                              ?.copyWith(fontWeight: FontWeight.bold),
                        ),
                        const Divider(height: 20),
                        ...paymentTotals.entries.map((entry) {
                          final ratio = combinedRev > 0
                              ? (entry.value / combinedRev).clamp(0.0, 1.0)
                              : 0.0;
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Text(entry.key,
                                        style: const TextStyle(
                                            fontWeight: FontWeight.w600)),
                                    Text(Formatters.currency(entry.value)),
                                  ],
                                ),
                                const SizedBox(height: 6),
                                LinearProgressIndicator(
                                  value: ratio,
                                  minHeight: 8,
                                  borderRadius: BorderRadius.circular(4),
                                ),
                              ],
                            ),
                          );
                        }),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  'Sales History (${sales.length})',
                  style: Theme.of(context)
                      .textTheme
                      .titleMedium
                      ?.copyWith(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                if (sales.isEmpty)
                  const Card(
                    child: Padding(
                      padding: EdgeInsets.all(16),
                      child: Text('No sales in this period.'),
                    ),
                  )
                else
                  ...sales.map(
                    (s) => Card(
                      margin: const EdgeInsets.only(bottom: 8),
                      child: ListTile(
                        title: Text(
                          '${s.invoiceNo} • ${s.totalItemCount} items',
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        subtitle: Text(
                          '${Formatters.dateTime(s.createdAt)} • ${s.paymentMethod} • Cashier: ${s.cashierName}',
                        ),
                        trailing: Text(
                          Formatters.currency(s.total),
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                        onTap: () => showDialog<void>(
                          context: context,
                          builder: (_) => SaleReceiptDialog(sale: s),
                        ),
                      ),
                    ),
                  ),
                const SizedBox(height: 16),
                Text(
                  'Repair Tickets (${repairs.length})',
                  style: Theme.of(context)
                      .textTheme
                      .titleMedium
                      ?.copyWith(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                if (repairs.isEmpty)
                  const Card(
                    child: Padding(
                      padding: EdgeInsets.all(16),
                      child: Text('No repair tickets in this period.'),
                    ),
                  )
                else
                  ...repairs.map(
                    (r) => Card(
                      margin: const EdgeInsets.only(bottom: 8),
                      child: ListTile(
                        title: Text(
                          '${r.ticketNo} • ${r.deviceBrand} ${r.deviceModel}',
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        subtitle: Row(
                          children: [
                            Text('${r.customerName} • '),
                            StatusBadge.fromRepairStatus(r.status),
                          ],
                        ),
                        trailing: Text(
                          Formatters.currency(r.effectiveTotal),
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                        onTap: () => showDialog<void>(
                          context: context,
                          builder: (_) => RepairReceiptDialog(job: r),
                        ),
                      ),
                    ),
                  ),
              ],
            );
          },
        );
      },
    );
  }
}
