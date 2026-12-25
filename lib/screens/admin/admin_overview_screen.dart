import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../models/product.dart';
import '../../models/repair_job.dart';
import '../../models/sale.dart';
import '../../providers/auth_provider.dart';
import '../../services/firestore_service.dart';
import '../../widgets/receipt_dialog.dart';
import '../../widgets/revenue_chart_card.dart';
import '../../widgets/stat_card.dart';
import '../../widgets/status_badge.dart';

class AdminOverviewScreen extends StatelessWidget {
  final ValueChanged<int>? onNavigateTab;

  const AdminOverviewScreen({super.key, this.onNavigateTab});

  bool _isSameDay(DateTime a, DateTime b) {
    return a.year == b.year && a.month == b.month && a.day == b.day;
  }

  @override
  Widget build(BuildContext context) {
    final firestore = context.read<FirestoreService>();
    final userName = context.watch<AuthProvider>().user?.name ?? 'Admin';

    return StreamBuilder<List<Product>>(
      stream: firestore.watchProducts(),
      builder: (context, prodSnap) {
        return StreamBuilder<List<Sale>>(
          stream: firestore.watchSales(limit: 200),
          builder: (context, salesSnap) {
            return StreamBuilder<List<RepairJob>>(
              stream: firestore.watchRepairJobs(limit: 200),
              builder: (context, repairSnap) {
                if (prodSnap.hasError ||
                    salesSnap.hasError ||
                    repairSnap.hasError) {
                  final err = prodSnap.error ??
                      salesSnap.error ??
                      repairSnap.error;
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                        'Failed to load dashboard data: $err',
                        style: const TextStyle(color: AppTheme.danger),
                      ),
                    ),
                  );
                }

                if (prodSnap.connectionState == ConnectionState.waiting ||
                    salesSnap.connectionState == ConnectionState.waiting ||
                    repairSnap.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }

                final products = prodSnap.data ?? [];
                final sales = salesSnap.data ?? [];
                final repairs = repairSnap.data ?? [];

                final now = DateTime.now();
                final allSalesTotal =
                    sales.fold<double>(0, (sum, s) => sum + s.total);
                final todaySales =
                    sales.where((s) => _isSameDay(s.createdAt, now)).toList();
                final todaySalesTotal =
                    todaySales.fold<double>(0, (sum, s) => sum + s.total);

                final paidRepairs = repairs
                    .where((r) => r.isPaid && r.status != RepairStatus.cancelled)
                    .toList();
                final paidRepairsTotal = paidRepairs.fold<double>(
                    0, (sum, r) => sum + r.effectiveTotal);
                final todayPaidRepairs = paidRepairs
                    .where((r) => _isSameDay(r.updatedAt, now))
                    .toList();
                final todayPaidRepairsTotal = todayPaidRepairs.fold<double>(
                    0, (sum, r) => sum + r.effectiveTotal);
                final adminServiceProfit40 = paidRepairs.fold<double>(
                    0, (sum, r) => sum + r.adminProfit);

                final totalAllRevenue = allSalesTotal + paidRepairsTotal;
                final todayAllRevenue = todaySalesTotal + todayPaidRepairsTotal;

                final activeRepairs = repairs
                    .where(
                      (r) =>
                          r.status != RepairStatus.delivered &&
                          r.status != RepairStatus.cancelled,
                    )
                    .toList();

                final readyRepairsCount = repairs
                    .where((r) => r.status == RepairStatus.ready)
                    .length;

                final activeProducts =
                    products.where((p) => p.isActive).toList();
                final lowStockProducts =
                    activeProducts.where((p) => p.isLowStock).toList();

                return ListView(
                  padding: const EdgeInsets.all(20),
                  children: [
                    _buildHeroBanner(context, userName, now),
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
                          gridDelegate:
                              SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: cols,
                            mainAxisExtent: 110,
                            crossAxisSpacing: 12,
                            mainAxisSpacing: 12,
                          ),
                          children: [
                            StatCard(
                              title: 'Total Revenue (All)',
                              value: Formatters.currency(totalAllRevenue),
                              subtitle:
                                  'POS: ${Formatters.currency(allSalesTotal)} • Repairs: ${Formatters.currency(paidRepairsTotal)}',
                              icon: Icons.account_balance_wallet_rounded,
                              color: const Color(0xFF16A34A),
                            ),
                            StatCard(
                              title: "Today's Total Revenue",
                              value: Formatters.currency(todayAllRevenue),
                              subtitle:
                                  '${todaySales.length} POS bills • ${todayPaidRepairs.length} paid repairs',
                              icon: Icons.point_of_sale_rounded,
                              color: AppTheme.primary,
                            ),
                            StatCard(
                              title: 'Paid Repair Revenue',
                              value: Formatters.currency(paidRepairsTotal),
                              subtitle:
                                  'Admin 40%: ${Formatters.currency(adminServiceProfit40)}',
                              icon: Icons.build_circle_outlined,
                              color: AppTheme.secondary,
                            ),
                            StatCard(
                              title: 'Active Repairs & Stock',
                              value: '${activeRepairs.length} jobs',
                              subtitle:
                                  '$readyRepairsCount ready • ${lowStockProducts.length} low stock (${activeProducts.length} items)',
                              icon: Icons.handyman_outlined,
                              color: lowStockProducts.isEmpty
                                  ? AppTheme.accent
                                  : AppTheme.danger,
                            ),
                          ],
                        );
                      },
                    ),
                    const SizedBox(height: 18),
                    LayoutBuilder(
                      builder: (context, constraints) {
                        final twoCols = constraints.maxWidth >= 920;
                        final trendCard = RevenueChartCard(
                          title: 'Sales & Revenue Chart',
                          subtitle: 'POS sales + paid repair revenue',
                          entries: [
                            ...sales.map(
                              (s) => RevenueEntry(
                                date: s.createdAt,
                                amount: s.total,
                              ),
                            ),
                            ...paidRepairs.map(
                              (r) => RevenueEntry(
                                date: r.updatedAt,
                                amount: r.effectiveTotal,
                              ),
                            ),
                          ],
                          primaryColor: AppTheme.primary,
                          accentColor: AppTheme.secondary,
                        );
                        final pipelineCard = _buildRepairAndPaymentCard(
                          context,
                          repairs,
                          sales,
                        );
                        if (twoCols) {
                          return Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(flex: 6, child: trendCard),
                              const SizedBox(width: 16),
                              Expanded(flex: 5, child: pipelineCard),
                            ],
                          );
                        }
                        return Column(
                          children: [
                            trendCard,
                            const SizedBox(height: 16),
                            pipelineCard,
                          ],
                        );
                      },
                    ),
                    const SizedBox(height: 18),
                    LayoutBuilder(
                      builder: (context, constraints) {
                        final twoCols = constraints.maxWidth >= 920;
                        final recentSalesCard = _buildRecentSalesCard(
                          context,
                          sales.take(6).toList(),
                        );
                        final lowStockCard = _buildLowStockCard(
                          context,
                          lowStockProducts,
                        );

                        if (twoCols) {
                          return Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(child: recentSalesCard),
                              const SizedBox(width: 16),
                              Expanded(child: lowStockCard),
                            ],
                          );
                        }
                        return Column(
                          children: [
                            recentSalesCard,
                            const SizedBox(height: 16),
                            lowStockCard,
                          ],
                        );
                      },
                    ),
                    const SizedBox(height: 16),
                    _buildActiveRepairsCard(
                      context,
                      activeRepairs.take(6).toList(),
                    ),
                  ],
                );
              },
            );
          },
        );
      },
    );
  }

  Widget _buildHeroBanner(
    BuildContext context,
    String userName,
    DateTime now,
  ) {
    final isWide = MediaQuery.of(context).size.width >= 760;

    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color(0xFF0F172A),
            AppTheme.primary,
            Color(0xFF0F766E),
          ],
        ),
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: AppTheme.primary.withValues(alpha: 0.18),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Wrap(
        spacing: 16,
        runSpacing: 16,
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      DateFormat('EEEE, dd MMM yyyy').format(now),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                'Welcome back, $userName',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: isWide ? 24 : 20,
                  fontWeight: FontWeight.bold,
                  letterSpacing: -0.3,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Monitor live sales, repair tickets, and stock health at a glance.',
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.8),
                  fontSize: 13.5,
                ),
              ),
            ],
          ),
          if (onNavigateTab != null)
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _quickActionButton(
                  icon: Icons.receipt_long_rounded,
                  label: 'POS Bills',
                  onTap: () => onNavigateTab!(1),
                ),
                _quickActionButton(
                  icon: Icons.design_services_rounded,
                  label: 'Services',
                  onTap: () => onNavigateTab!(2),
                ),
                _quickActionButton(
                  icon: Icons.inventory_2_outlined,
                  label: 'Inventory',
                  onTap: () => onNavigateTab!(3),
                ),
                _quickActionButton(
                  icon: Icons.build_outlined,
                  label: 'Repairs',
                  onTap: () => onNavigateTab!(4),
                ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _quickActionButton({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
  }) {
    return Material(
      color: Colors.white.withValues(alpha: 0.14),
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, color: Colors.white, size: 17),
              const SizedBox(width: 6),
              Text(
                label,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildRepairAndPaymentCard(
    BuildContext context,
    List<RepairJob> repairs,
    List<Sale> sales,
  ) {
    final totalRepairs = repairs.length;
    final statuses = [
      (
        label: 'Pending',
        count: repairs.where((r) => r.status == RepairStatus.pending).length,
        color: AppTheme.accent,
      ),
      (
        label: 'Diagnosing / In Repair',
        count: repairs
            .where((r) =>
                r.status == RepairStatus.diagnosing ||
                r.status == RepairStatus.repairing)
            .length,
        color: AppTheme.primary,
      ),
      (
        label: 'Ready for Pickup',
        count: repairs.where((r) => r.status == RepairStatus.ready).length,
        color: AppTheme.secondary,
      ),
      (
        label: 'Delivered',
        count: repairs.where((r) => r.status == RepairStatus.delivered).length,
        color: AppTheme.success,
      ),
    ];

    final paymentTotals = <String, double>{
      for (final m in PaymentMethods.all) m: 0,
    };
    for (final s in sales) {
      paymentTotals[s.paymentMethod] =
          (paymentTotals[s.paymentMethod] ?? 0) + s.total;
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Repair Pipeline & Payments',
              style: Theme.of(context)
                  .textTheme
                  .titleMedium
                  ?.copyWith(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 14),
            ...statuses.map((st) {
              final fraction =
                  totalRepairs > 0 ? st.count / totalRepairs : 0.0;
              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          st.label,
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        Text(
                          '${st.count}',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.bold,
                            color: st.color,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 5),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: LinearProgressIndicator(
                        value: fraction,
                        minHeight: 7,
                        backgroundColor: Colors.grey.shade100,
                        valueColor: AlwaysStoppedAnimation<Color>(st.color),
                      ),
                    ),
                  ],
                ),
              );
            }),
            const Divider(height: 20),
            Text(
              'Sales by Payment Method',
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: Colors.grey.shade700,
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: paymentTotals.entries.map((entry) {
                return Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: AppTheme.surfaceBg,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: Colors.grey.shade200),
                  ),
                  child: Text(
                    '${entry.key}: ${Formatters.currency(entry.value)}',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                );
              }).toList(),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRecentSalesCard(BuildContext context, List<Sale> sales) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Recent Accessory Sales',
                    style: Theme.of(context)
                        .textTheme
                        .titleMedium
                        ?.copyWith(fontWeight: FontWeight.bold),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (onNavigateTab != null)
                  TextButton(
                    onPressed: () => onNavigateTab!(1),
                    child: const Text('POS Bills'),
                  ),
              ],
            ),
            const Divider(height: 16),
            if (sales.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 16),
                child: Text('No sales recorded yet.'),
              )
            else
              ...sales.map(
                (s) => ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: CircleAvatar(
                    radius: 18,
                    backgroundColor: AppTheme.primary.withValues(alpha: 0.1),
                    child: const Icon(
                      Icons.receipt_long_rounded,
                      size: 18,
                      color: AppTheme.primary,
                    ),
                  ),
                  title: Text(
                    '${s.invoiceNo} (${s.totalItemCount} items)',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  subtitle: Text(
                    '${Formatters.dateTime(s.createdAt)} • ${s.cashierName}',
                  ),
                  trailing: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        Formatters.currency(s.total),
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      Text(
                        s.paymentMethod,
                        style: TextStyle(
                          fontSize: 11,
                          color: Colors.grey.shade600,
                        ),
                      ),
                    ],
                  ),
                  onTap: () => showDialog<void>(
                    context: context,
                    builder: (_) => SaleReceiptDialog(sale: s),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildLowStockCard(BuildContext context, List<Product> products) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        'Low Stock Alerts',
                        style: Theme.of(context)
                            .textTheme
                            .titleMedium
                            ?.copyWith(fontWeight: FontWeight.bold),
                      ),
                      if (products.isNotEmpty)
                        StatusBadge(
                          label: '${products.length} items',
                          color: AppTheme.danger,
                        ),
                    ],
                  ),
                ),
                if (onNavigateTab != null)
                  TextButton(
                    onPressed: () => onNavigateTab!(3),
                    child: const Text('Stock'),
                  ),
              ],
            ),
            const Divider(height: 16),
            if (products.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 16),
                child: Text('All active products are sufficiently stocked.'),
              )
            else
              ...products.take(6).map(
                (p) => ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    p.name,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  subtitle: Text('${p.category} • SKU: ${p.sku}'),
                  trailing: StatusBadge(
                    label: p.isOutOfStock ? 'Out of stock' : 'Qty: ${p.stockQty}',
                    color: p.isOutOfStock ? AppTheme.danger : AppTheme.accent,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildActiveRepairsCard(BuildContext context, List<RepairJob> jobs) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Active Phone Repair Tickets',
                    style: Theme.of(context)
                        .textTheme
                        .titleMedium
                        ?.copyWith(fontWeight: FontWeight.bold),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (onNavigateTab != null)
                  TextButton(
                    onPressed: () => onNavigateTab!(2),
                    child: const Text('Services'),
                  ),
              ],
            ),
            const Divider(height: 16),
            if (jobs.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 16),
                child: Text('No active phone repair tickets right now.'),
              )
            else
              ...jobs.map(
                (job) => ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    '${job.ticketNo} • ${job.deviceBrand} ${job.deviceModel}',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  subtitle: Text(
                    '${job.customerName} (${job.customerPhone}) — ${job.issueDescription}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      StatusBadge.fromRepairStatus(job.status),
                      const SizedBox(width: 12),
                      Text(
                        Formatters.currency(job.effectiveTotal),
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ],
                  ),
                  onTap: () => showDialog<void>(
                    context: context,
                    builder: (_) => RepairReceiptDialog(job: job),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
