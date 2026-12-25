import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../models/sale.dart';
import '../../services/firestore_service.dart';
import '../../widgets/receipt_dialog.dart';
import '../../widgets/stat_card.dart';

class PosBillsDashboardScreen extends StatefulWidget {
  const PosBillsDashboardScreen({super.key});

  @override
  State<PosBillsDashboardScreen> createState() =>
      _PosBillsDashboardScreenState();
}

class _PosBillsDashboardScreenState extends State<PosBillsDashboardScreen> {
  final _searchCtrl = TextEditingController();
  String _paymentFilter = 'All';

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  bool _isSameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  @override
  Widget build(BuildContext context) {
    final firestore = context.read<FirestoreService>();

    return StreamBuilder<List<Sale>>(
      stream: firestore.watchSales(limit: 200),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Center(
            child: Text(
              'Error loading POS bills: ${snapshot.error}',
              style: const TextStyle(color: AppTheme.danger),
            ),
          );
        }
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }

        final sales = snapshot.data ?? [];
        final now = DateTime.now();
        final todaySales =
            sales.where((s) => _isSameDay(s.createdAt, now)).toList();
        final todayTotal =
            todaySales.fold<double>(0, (sum, s) => sum + s.total);
        final totalRevenue =
            sales.fold<double>(0, (sum, s) => sum + s.total);
        final totalItemsSold =
            sales.fold<int>(0, (sum, s) => sum + s.totalItemCount);
        final avgBill = sales.isEmpty ? 0.0 : totalRevenue / sales.length;

        final q = _searchCtrl.text.trim().toLowerCase();
        final filtered = sales.where((s) {
          final matchPay =
              _paymentFilter == 'All' || s.paymentMethod == _paymentFilter;
          final matchQuery = q.isEmpty ||
              s.invoiceNo.toLowerCase().contains(q) ||
              s.cashierName.toLowerCase().contains(q) ||
              s.customerName.toLowerCase().contains(q) ||
              s.customerPhone.toLowerCase().contains(q);
          return matchPay && matchQuery;
        }).toList();

        return ListView(
          padding: const EdgeInsets.all(20),
          children: [
            _buildHeader(context, sales.length, totalRevenue),
            const SizedBox(height: 18),
            LayoutBuilder(
              builder: (context, constraints) {
                final cols = constraints.maxWidth >= 1050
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
                      title: "Today's POS Sales",
                      value: Formatters.currency(todayTotal),
                      subtitle: '${todaySales.length} bills today',
                      icon: Icons.point_of_sale_rounded,
                      color: AppTheme.primary,
                    ),
                    StatCard(
                      title: 'Total POS Revenue',
                      value: Formatters.currency(totalRevenue),
                      subtitle: '${sales.length} total bills',
                      icon: Icons.payments_outlined,
                      color: AppTheme.secondary,
                    ),
                    StatCard(
                      title: 'Average Bill Value',
                      value: Formatters.currency(avgBill),
                      subtitle: 'Per POS invoice',
                      icon: Icons.receipt_long_rounded,
                      color: AppTheme.accent,
                    ),
                    StatCard(
                      title: 'Accessories Sold',
                      value: '$totalItemsSold',
                      subtitle: 'Total units billed',
                      icon: Icons.shopping_bag_outlined,
                      color: AppTheme.success,
                    ),
                  ],
                );
              },
            ),
            const SizedBox(height: 18),
            LayoutBuilder(
              builder: (context, constraints) {
                final twoCols = constraints.maxWidth >= 900;
                final trend = _build7DayTrend(context, sales, now);
                final paySplit = _buildPaymentBreakdown(context, sales);
                if (twoCols) {
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(flex: 6, child: trend),
                      const SizedBox(width: 16),
                      Expanded(flex: 5, child: paySplit),
                    ],
                  );
                }
                return Column(
                  children: [
                    trend,
                    const SizedBox(height: 16),
                    paySplit,
                  ],
                );
              },
            ),
            const SizedBox(height: 18),
            _buildBillsListCard(context, filtered),
          ],
        );
      },
    );
  }

  Widget _buildHeader(BuildContext context, int billCount, double total) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [AppTheme.primary, Color(0xFF2563EB)],
        ),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(
              Icons.receipt_long_rounded,
              color: Colors.white,
              size: 28,
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'POS Bills Dashboard',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 21,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '$billCount accessory invoices • ${Formatters.currency(total)} total billed',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.85),
                    fontSize: 13.5,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _build7DayTrend(
    BuildContext context,
    List<Sale> sales,
    DateTime now,
  ) {
    final days = List.generate(7, (i) {
      final d = DateTime(now.year, now.month, now.day)
          .subtract(Duration(days: 6 - i));
      final total = sales
          .where((s) => _isSameDay(s.createdAt, d))
          .fold<double>(0, (sum, s) => sum + s.total);
      return (date: d, total: total);
    });
    final maxDay =
        days.fold<double>(0, (m, d) => d.total > m ? d.total : m);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '7-Day POS Sales Trend',
              style: Theme.of(context)
                  .textTheme
                  .titleMedium
                  ?.copyWith(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 18),
            SizedBox(
              height: 145,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: days.map((d) {
                  final ratio = maxDay > 0 ? d.total / maxDay : 0.0;
                  final h = maxDay > 0 ? (95 * ratio).clamp(6.0, 95.0) : 6.0;
                  final isToday = _isSameDay(d.date, now);
                  return Expanded(
                    child: Tooltip(
                      message:
                          '${Formatters.date(d.date)}: ${Formatters.currency(d.total)}',
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          Container(
                            width: 24,
                            height: h,
                            decoration: BoxDecoration(
                              color: isToday
                                  ? AppTheme.primary
                                  : AppTheme.primary.withValues(alpha: 0.45),
                              borderRadius: BorderRadius.circular(8),
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            DateFormat('EEE').format(d.date),
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight:
                                  isToday ? FontWeight.bold : FontWeight.w500,
                              color: isToday
                                  ? AppTheme.primary
                                  : Colors.grey.shade600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                }).toList(),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPaymentBreakdown(BuildContext context, List<Sale> sales) {
    final total = sales.fold<double>(0, (sum, s) => sum + s.total);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Bills by Payment Method',
              style: Theme.of(context)
                  .textTheme
                  .titleMedium
                  ?.copyWith(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 16),
            ...PaymentMethods.all.map((method) {
              final methodSales =
                  sales.where((s) => s.paymentMethod == method).toList();
              final amt =
                  methodSales.fold<double>(0, (sum, s) => sum + s.total);
              final frac = total > 0 ? amt / total : 0.0;
              return Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          '$method (${methodSales.length})',
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        Text(
                          Formatters.currency(amt),
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                            color: AppTheme.primary,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 5),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: LinearProgressIndicator(
                        value: frac,
                        minHeight: 7,
                        backgroundColor: Colors.grey.shade100,
                        valueColor: const AlwaysStoppedAnimation<Color>(
                          AppTheme.primary,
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
    );
  }

  Widget _buildBillsListCard(BuildContext context, List<Sale> filtered) {
    final filters = ['All', ...PaymentMethods.all];
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 12,
              runSpacing: 10,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  'All POS Bills (${filtered.length})',
                  style: Theme.of(context)
                      .textTheme
                      .titleMedium
                      ?.copyWith(fontWeight: FontWeight.bold),
                ),
                SizedBox(
                  width: 280,
                  child: TextField(
                    controller: _searchCtrl,
                    onChanged: (_) => setState(() {}),
                    decoration: const InputDecoration(
                      hintText: 'Search invoice, cashier, customer...',
                      prefixIcon: Icon(Icons.search, size: 19),
                      isDense: true,
                    ),
                  ),
                ),
                Wrap(
                  spacing: 6,
                  children: filters.map((f) {
                    return ChoiceChip(
                      label: Text(f),
                      selected: _paymentFilter == f,
                      onSelected: (_) => setState(() => _paymentFilter = f),
                    );
                  }).toList(),
                ),
              ],
            ),
            const Divider(height: 20),
            if (filtered.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 20),
                child: Center(child: Text('No POS bills match your filter.')),
              )
            else
              ListView.separated(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: filtered.length,
                separatorBuilder: (_, __) => const Divider(height: 1),
                itemBuilder: (context, index) {
                  final s = filtered[index];
                  return ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: CircleAvatar(
                      backgroundColor: AppTheme.primary.withValues(alpha: 0.1),
                      child: const Icon(
                        Icons.receipt_long_rounded,
                        color: AppTheme.primary,
                        size: 20,
                      ),
                    ),
                    title: Text(
                      '${s.invoiceNo} • ${s.totalItemCount} items',
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    subtitle: Text(
                      '${Formatters.dateTime(s.createdAt)} • Cashier: ${s.cashierName}'
                      '${s.customerName.isNotEmpty ? " • ${s.customerName}" : ""}',
                    ),
                    trailing: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          Formatters.currency(s.total),
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            color: AppTheme.primary,
                          ),
                        ),
                        Text(
                          s.paymentMethod,
                          style: TextStyle(
                            fontSize: 11.5,
                            color: Colors.grey.shade600,
                          ),
                        ),
                      ],
                    ),
                    onTap: () => showDialog<void>(
                      context: context,
                      builder: (_) => SaleReceiptDialog(sale: s),
                    ),
                  );
                },
              ),
          ],
        ),
      ),
    );
  }
}
