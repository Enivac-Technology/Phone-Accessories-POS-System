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

enum _ServiceReportRange {
  today('Today'),
  week('Last 7 Days'),
  month('This Month'),
  year('This Year'),
  all('All Time'),
  custom('Custom Range');

  final String label;
  const _ServiceReportRange(this.label);
}

class ServiceReportsScreen extends StatefulWidget {
  const ServiceReportsScreen({super.key});

  @override
  State<ServiceReportsScreen> createState() => _ServiceReportsScreenState();
}

class _ServiceReportsScreenState extends State<ServiceReportsScreen> {
  _ServiceReportRange _range = _ServiceReportRange.month;
  DateTimeRange? _customRange;
  bool _exporting = false;

  bool _matchesRange(DateTime dt) {
    final now = DateTime.now();
    switch (_range) {
      case _ServiceReportRange.today:
        return dt.year == now.year && dt.month == now.month && dt.day == now.day;
      case _ServiceReportRange.week:
        return dt.isAfter(now.subtract(const Duration(days: 7)));
      case _ServiceReportRange.month:
        return dt.year == now.year && dt.month == now.month;
      case _ServiceReportRange.year:
        return dt.year == now.year;
      case _ServiceReportRange.all:
        return true;
      case _ServiceReportRange.custom:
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
    if (_range == _ServiceReportRange.custom && _customRange != null) {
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
        _range = _ServiceReportRange.custom;
      });
    }
  }

  Future<void> _exportPdf({
    required SettingsProvider settings,
    required List<RepairJob> repairs,
    required List<RepairJob> paidRepairs,
    required double totalRev,
    required double serviceProfit60,
    required double adminShare40,
    required Map<String, double> paymentTotals,
  }) async {
    setState(() => _exporting = true);
    try {
      await Printing.layoutPdf(
        name: 'Service_Report_${DateTime.now().millisecondsSinceEpoch}',
        format: PdfPageFormat.a4,
        onLayout: (_) => _buildReportPdf(
          settings: settings,
          repairs: repairs,
          paidRepairs: paidRepairs,
          totalRev: totalRev,
          serviceProfit60: serviceProfit60,
          adminShare40: adminShare40,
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
    required List<RepairJob> repairs,
    required List<RepairJob> paidRepairs,
    required double totalRev,
    required double serviceProfit60,
    required double adminShare40,
    required Map<String, double> paymentTotals,
  }) async {
    final doc = pw.Document();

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
                    'SERVICE REVENUE REPORT',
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
              _pdfKpi('Total Service Revenue', Formatters.currency(totalRev)),
              pw.SizedBox(width: 8),
              _pdfKpi(
                'Service Profit (60%)',
                Formatters.currency(serviceProfit60),
              ),
              pw.SizedBox(width: 8),
              _pdfKpi('Admin Share (40%)', Formatters.currency(adminShare40)),
              pw.SizedBox(width: 8),
              _pdfKpi('Tickets', '${paidRepairs.length} paid / ${repairs.length} total'),
            ],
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
            'Service Tickets (${repairs.length})',
            style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold),
          ),
          pw.SizedBox(height: 6),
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

  pw.Widget _pdfKpi(String label, String value) {
    return pw.Expanded(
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
              style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey700),
            ),
            pw.SizedBox(height: 3),
            pw.Text(
              value,
              style: pw.TextStyle(fontSize: 10.5, fontWeight: pw.FontWeight.bold),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final firestore = context.read<FirestoreService>();
    final settings = context.watch<SettingsProvider>();

    return StreamBuilder<List<RepairJob>>(
      stream: firestore.watchRepairJobs(limit: 500),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return Center(child: Text('Error: ${snapshot.error}'));
        }

        final repairs = (snapshot.data ?? [])
            .where((r) => _matchesRange(r.createdAt))
            .toList();
        final paidRepairs = repairs
            .where((r) => r.isPaid && r.status != RepairStatus.cancelled)
            .toList();
        final totalRev =
            paidRepairs.fold<double>(0, (sum, r) => sum + r.effectiveTotal);
        final serviceProfit60 =
            paidRepairs.fold<double>(0, (sum, r) => sum + r.serviceProfit);
        final adminShare40 =
            paidRepairs.fold<double>(0, (sum, r) => sum + r.adminProfit);

        final paymentTotals = <String, double>{
          for (final m in PaymentMethods.all) m: 0,
        };
        for (final r in paidRepairs) {
          paymentTotals[r.paymentMethod] =
              (paymentTotals[r.paymentMethod] ?? 0) + r.effectiveTotal;
        }

        return ListView(
          padding: const EdgeInsets.all(20),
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
                  children: _ServiceReportRange.values.map((r) {
                    final selected = _range == r;
                    return ChoiceChip(
                      label: Text(
                        r == _ServiceReportRange.custom && _customRange != null
                            ? _rangeSubtitle
                            : r.label,
                      ),
                      selected: selected,
                      onSelected: (_) {
                        if (r == _ServiceReportRange.custom) {
                          _pickCustomRange();
                        } else {
                          setState(() => _range = r);
                        }
                      },
                    );
                  }).toList(),
                ),
                FilledButton.icon(
                  onPressed: _exporting
                      ? null
                      : () => _exportPdf(
                            settings: settings,
                            repairs: repairs,
                            paidRepairs: paidRepairs,
                            totalRev: totalRev,
                            serviceProfit60: serviceProfit60,
                            adminShare40: adminShare40,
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
                final cols = constraints.maxWidth >= 960
                    ? 4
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
                      title: 'Total Service Revenue',
                      value: Formatters.currency(totalRev),
                      subtitle: '${paidRepairs.length} paid tickets',
                      icon: Icons.account_balance_wallet_rounded,
                      color: AppTheme.success,
                    ),
                    StatCard(
                      title: 'Service Profit (60%)',
                      value: Formatters.currency(serviceProfit60),
                      subtitle: _rangeSubtitle,
                      icon: Icons.trending_up_rounded,
                      color: AppTheme.secondary,
                    ),
                    StatCard(
                      title: 'Admin Share (40%)',
                      value: Formatters.currency(adminShare40),
                      subtitle: '40% of paid service charges',
                      icon: Icons.admin_panel_settings_outlined,
                      color: AppTheme.primary,
                    ),
                    StatCard(
                      title: 'Total Tickets',
                      value: '${repairs.length}',
                      subtitle:
                          '${repairs.length - paidRepairs.length} unpaid / pending',
                      icon: Icons.build_circle_outlined,
                      color: AppTheme.accent,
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
                      final ratio = totalRev > 0
                          ? (entry.value / totalRev).clamp(0.0, 1.0)
                          : 0.0;
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  entry.key,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                Text(
                                  Formatters.currency(entry.value),
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(6),
                              child: LinearProgressIndicator(
                                value: ratio,
                                minHeight: 8,
                                backgroundColor: Colors.grey.shade200,
                                valueColor: const AlwaysStoppedAnimation(
                                  AppTheme.secondary,
                                ),
                              ),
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
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Service Tickets (${repairs.length})',
                      style: Theme.of(context)
                          .textTheme
                          .titleMedium
                          ?.copyWith(fontWeight: FontWeight.bold),
                    ),
                    const Divider(height: 16),
                    if (repairs.isEmpty)
                      const Padding(
                        padding: EdgeInsets.all(16),
                        child: Text('No repair tickets in this period.'),
                      )
                    else
                      ...repairs.map(
                        (r) => ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          title: Text(
                            '${r.ticketNo} • ${r.deviceBrand} ${r.deviceModel}',
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                          subtitle: Text(
                            '${r.customerName} • ${Formatters.dateTime(r.createdAt)}',
                          ),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              StatusBadge.fromRepairStatus(r.status),
                              const SizedBox(width: 10),
                              Text(
                                Formatters.currency(r.effectiveTotal),
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ],
                          ),
                          onTap: () => showDialog<void>(
                            context: context,
                            builder: (_) => RepairReceiptDialog(job: r),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
