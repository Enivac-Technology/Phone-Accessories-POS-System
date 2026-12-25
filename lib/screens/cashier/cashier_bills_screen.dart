import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../models/sale.dart';
import '../../services/firestore_service.dart';
import '../../widgets/receipt_dialog.dart';
import '../../widgets/sale_return_dialog.dart';
import '../../widgets/stat_card.dart';

enum _BillFilter {
  all('All Bills'),
  today('Today'),
  returned('Returned');

  final String label;
  const _BillFilter(this.label);
}

class CashierBillsScreen extends StatefulWidget {
  const CashierBillsScreen({super.key});

  @override
  State<CashierBillsScreen> createState() => _CashierBillsScreenState();
}

class _CashierBillsScreenState extends State<CashierBillsScreen> {
  final _searchCtrl = TextEditingController();
  _BillFilter _filter = _BillFilter.all;

  final StringBuffer _scanBuffer = StringBuffer();
  DateTime _lastScanKeyTime = DateTime.fromMillisecondsSinceEpoch(0);
  List<Sale> _latestSales = const [];
  late final Stream<List<Sale>> _salesStream;

  @override
  void initState() {
    super.initState();
    _salesStream = context.read<FirestoreService>().watchSales(limit: 500);
    HardwareKeyboard.instance.addHandler(_handleHardwareKey);
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_handleHardwareKey);
    _searchCtrl.dispose();
    super.dispose();
  }

  bool _isToday(DateTime dt) {
    final now = DateTime.now();
    return dt.year == now.year && dt.month == now.month && dt.day == now.day;
  }

  bool _handleHardwareKey(KeyEvent event) {
    if (event is! KeyDownEvent || !mounted) return false;
    if (!(ModalRoute.of(context)?.isCurrent ?? true)) return false;

    final focusedWidget = FocusManager.instance.primaryFocus?.context?.widget;
    if (focusedWidget is EditableText) return false;

    if (HardwareKeyboard.instance.isControlPressed ||
        HardwareKeyboard.instance.isAltPressed ||
        HardwareKeyboard.instance.isMetaPressed) {
      return false;
    }

    final now = DateTime.now();
    if (now.difference(_lastScanKeyTime).inMilliseconds > 200) {
      _scanBuffer.clear();
    }

    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter) {
      final scanned = _scanBuffer.toString().trim();
      _scanBuffer.clear();
      if (scanned.length >= 3) {
        _openBillByBarcode(scanned);
        return true;
      }
      return false;
    }

    final ch = event.character;
    if (ch != null && ch.length == 1) {
      final code = ch.codeUnitAt(0);
      if (code >= 32 && code <= 126) {
        _scanBuffer.write(ch);
        _lastScanKeyTime = now;
      }
    }
    return false;
  }

  Future<bool> _openBillByBarcode(String rawCode) async {
    final q = rawCode.trim().toLowerCase();
    if (q.isEmpty) return false;

    final matches = _latestSales
        .where((s) => s.invoiceNo.trim().toLowerCase() == q)
        .toList();

    if (matches.length == 1) {
      final sale = matches.first;
      if (sale.isFullyReturned) {
        await showDialog<void>(
          context: context,
          builder: (_) => SaleReceiptDialog(sale: sale),
        );
      } else {
        await showDialog<Sale?>(
          context: context,
          builder: (_) => SaleReturnDialog(sale: sale),
        );
      }
      return true;
    }

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('No bill found for barcode: ${rawCode.trim()}'),
        backgroundColor: AppTheme.danger,
        duration: const Duration(seconds: 2),
      ),
    );
    return false;
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<Sale>>(
      stream: _salesStream,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return Center(child: Text('Error loading bills: ${snapshot.error}'));
        }

        final allSales = snapshot.data ?? [];
        _latestSales = allSales;

        final q = _searchCtrl.text.trim().toLowerCase();
        final filtered = allSales.where((s) {
          final matchFilter = switch (_filter) {
            _BillFilter.all => true,
            _BillFilter.today => _isToday(s.createdAt),
            _BillFilter.returned => s.hasReturns,
          };
          final matchQuery = q.isEmpty ||
              s.invoiceNo.toLowerCase().contains(q) ||
              s.customerName.toLowerCase().contains(q) ||
              s.customerPhone.toLowerCase().contains(q) ||
              s.cashierName.toLowerCase().contains(q);
          return matchFilter && matchQuery;
        }).toList();

        final totalRevenue =
            allSales.fold<double>(0, (sum, s) => sum + s.total);
        final totalRefunded =
            allSales.fold<double>(0, (sum, s) => sum + s.totalRefunded);
        final returnedBillsCount = allSales.where((s) => s.hasReturns).length;

        return Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              LayoutBuilder(
                builder: (context, constraints) {
                  final cols = constraints.maxWidth >= 760 ? 3 : 1;
                  return GridView(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: cols,
                      mainAxisExtent: 108,
                      crossAxisSpacing: 12,
                      mainAxisSpacing: 12,
                    ),
                    children: [
                      StatCard(
                        title: 'All Previous Bills',
                        value: '${allSales.length}',
                        subtitle: 'Scan any bill barcode to return',
                        icon: Icons.receipt_long_rounded,
                        color: AppTheme.primary,
                      ),
                      StatCard(
                        title: 'Total Sales Value',
                        value: Formatters.currency(totalRevenue),
                        subtitle: 'Across all bills',
                        icon: Icons.payments_rounded,
                        color: AppTheme.success,
                      ),
                      StatCard(
                        title: 'Total Returned / Refunded',
                        value: Formatters.currency(totalRefunded),
                        subtitle: '$returnedBillsCount bills with returns',
                        icon: Icons.assignment_return_rounded,
                        color: AppTheme.accent,
                      ),
                    ],
                  );
                },
              ),
              const SizedBox(height: 14),
              LayoutBuilder(
                builder: (context, constraints) {
                  final compact = constraints.maxWidth < 680;
                  final searchField = TextField(
                    controller: _searchCtrl,
                    onChanged: (_) => setState(() {}),
                    onSubmitted: (value) async {
                      if (await _openBillByBarcode(value)) {
                        _searchCtrl.clear();
                        setState(() {});
                      }
                    },
                    decoration: InputDecoration(
                      hintText:
                          'Scan bill barcode (INV-...) or search invoice, customer, phone...',
                      prefixIcon: const Icon(Icons.qr_code_scanner_rounded),
                      suffixIcon: _searchCtrl.text.isEmpty
                          ? null
                          : IconButton(
                              icon: const Icon(Icons.clear),
                              onPressed: () {
                                _searchCtrl.clear();
                                setState(() {});
                              },
                            ),
                    ),
                  );
                  final filterChips = Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: _BillFilter.values.map((f) {
                      return ChoiceChip(
                        label: Text(f.label),
                        selected: _filter == f,
                        onSelected: (_) => setState(() => _filter = f),
                      );
                    }).toList(),
                  );
                  if (compact) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        searchField,
                        const SizedBox(height: 8),
                        filterChips,
                      ],
                    );
                  }
                  return Row(
                    children: [
                      Expanded(child: searchField),
                      const SizedBox(width: 12),
                      filterChips,
                    ],
                  );
                },
              ),
              const SizedBox(height: 14),
              Expanded(
                child: filtered.isEmpty
                    ? Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.receipt_long_outlined,
                              size: 48,
                              color: Colors.grey.shade400,
                            ),
                            const SizedBox(height: 10),
                            const Text(
                              'No matching bills found',
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      )
                    : ListView.separated(
                        itemCount: filtered.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 8),
                        itemBuilder: (context, index) {
                          final sale = filtered[index];
                          return Card(
                            child: InkWell(
                              borderRadius: BorderRadius.circular(14),
                              onTap: () => showDialog<void>(
                                context: context,
                                builder: (_) => SaleReceiptDialog(sale: sale),
                              ),
                              child: Padding(
                                padding: const EdgeInsets.all(14),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        CircleAvatar(
                                          radius: 18,
                                          backgroundColor: sale.hasReturns
                                              ? const Color(0xFFFEF3C7)
                                              : const Color(0xFFE0E7FF),
                                          child: Icon(
                                            sale.hasReturns
                                                ? Icons.assignment_return_rounded
                                                : Icons.receipt_long_rounded,
                                            size: 18,
                                            color: sale.hasReturns
                                                ? AppTheme.accent
                                                : AppTheme.primary,
                                          ),
                                        ),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          child: Wrap(
                                            spacing: 8,
                                            runSpacing: 4,
                                            crossAxisAlignment:
                                                WrapCrossAlignment.center,
                                            children: [
                                              Text(
                                                sale.invoiceNo,
                                                style: const TextStyle(
                                                  fontWeight: FontWeight.bold,
                                                  fontSize: 14,
                                                ),
                                              ),
                                              Text(
                                                '• ${sale.totalItemCount} items',
                                                style: TextStyle(
                                                  fontSize: 12,
                                                  color: Colors.grey.shade700,
                                                ),
                                              ),
                                              if (sale.hasReturns)
                                                Container(
                                                  padding: const EdgeInsets.symmetric(
                                                    horizontal: 8,
                                                    vertical: 2,
                                                  ),
                                                  decoration: BoxDecoration(
                                                    color:
                                                        const Color(0xFFFEF3C7),
                                                    borderRadius:
                                                        BorderRadius.circular(12),
                                                  ),
                                                  child: Text(
                                                    sale.isFullyReturned
                                                        ? 'Fully Returned'
                                                        : 'Returned (${sale.totalReturnedUnits})',
                                                    style: const TextStyle(
                                                      fontSize: 11,
                                                      fontWeight: FontWeight.w700,
                                                      color: Color(0xFFB45309),
                                                    ),
                                                  ),
                                                ),
                                            ],
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Text(
                                          Formatters.currency(sale.total),
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w800,
                                            fontSize: 15,
                                            color: Color(0xFF0F172A),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 8),
                                    Wrap(
                                      spacing: 10,
                                      runSpacing: 6,
                                      alignment: WrapAlignment.spaceBetween,
                                      crossAxisAlignment:
                                          WrapCrossAlignment.center,
                                      children: [
                                        Text(
                                          '${Formatters.dateTime(sale.createdAt)} • ${sale.paymentMethod} • '
                                          'Cashier: ${sale.cashierName}'
                                          '${sale.customerName.isNotEmpty ? " • ${sale.customerName}" : ""}'
                                          '${sale.hasReturns ? " • Refunded: ${Formatters.currency(sale.totalRefunded)}" : ""}',
                                          style: TextStyle(
                                            fontSize: 12,
                                            color: Colors.grey.shade600,
                                          ),
                                        ),
                                        Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            OutlinedButton.icon(
                                              onPressed: sale.isFullyReturned
                                                  ? null
                                                  : () => showDialog<Sale?>(
                                                        context: context,
                                                        builder: (_) =>
                                                            SaleReturnDialog(
                                                          sale: sale,
                                                        ),
                                                      ),
                                              icon: const Icon(
                                                Icons.assignment_return_rounded,
                                                size: 16,
                                              ),
                                              label: const Text('Return'),
                                            ),
                                            const SizedBox(width: 6),
                                            IconButton(
                                              tooltip: 'View / Print Receipt',
                                              icon: const Icon(
                                                Icons.print_outlined,
                                              ),
                                              onPressed: () => showDialog<void>(
                                                context: context,
                                                builder: (_) =>
                                                    SaleReceiptDialog(
                                                  sale: sale,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        );
      },
    );
  }
}
