import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../models/repair_job.dart';
import '../../models/sale.dart';
import '../../services/firestore_service.dart';
import '../../widgets/receipt_dialog.dart';
import '../../widgets/stat_card.dart';
import '../../widgets/status_badge.dart';

class CashierHistoryScreen extends StatelessWidget {
  const CashierHistoryScreen({super.key});

  bool _isToday(DateTime dt) {
    final now = DateTime.now();
    return dt.year == now.year && dt.month == now.month && dt.day == now.day;
  }

  @override
  Widget build(BuildContext context) {
    final firestore = context.read<FirestoreService>();

    return StreamBuilder<List<Sale>>(
      stream: firestore.watchSales(limit: 100),
      builder: (context, salesSnap) {
        return StreamBuilder<List<RepairJob>>(
          stream: firestore.watchRepairJobs(limit: 100),
          builder: (context, repairsSnap) {
            if (salesSnap.connectionState == ConnectionState.waiting ||
                repairsSnap.connectionState == ConnectionState.waiting) {
              return const Center(child: CircularProgressIndicator());
            }

            final todaySales = (salesSnap.data ?? [])
                .where((s) => _isToday(s.createdAt))
                .toList();
            final todayRepairs = (repairsSnap.data ?? [])
                .where((r) => _isToday(r.updatedAt) || _isToday(r.createdAt))
                .toList();

            final salesTotal =
                todaySales.fold<double>(0, (sum, s) => sum + s.total);
            final repairCollected = todayRepairs
                .where((r) => r.isPaid && r.status != RepairStatus.cancelled)
                .fold<double>(0, (sum, r) => sum + r.effectiveTotal);

            return ListView(
              padding: const EdgeInsets.all(16),
              children: [
                LayoutBuilder(
                  builder: (context, constraints) {
                    final cols = constraints.maxWidth >= 700 ? 3 : 1;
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
                          title: "Today's Accessory Sales",
                          value: Formatters.currency(salesTotal),
                          subtitle: '${todaySales.length} invoices',
                          icon: Icons.shopping_bag_outlined,
                          color: AppTheme.primary,
                        ),
                        StatCard(
                          title: "Today's Paid Repairs",
                          value: Formatters.currency(repairCollected),
                          subtitle: '${todayRepairs.length} tickets touched',
                          icon: Icons.build_outlined,
                          color: AppTheme.secondary,
                        ),
                        StatCard(
                          title: "Today's Combined Total",
                          value: Formatters.currency(salesTotal + repairCollected),
                          subtitle: Formatters.date(DateTime.now()),
                          icon: Icons.account_balance_wallet_outlined,
                          color: AppTheme.success,
                        ),
                      ],
                    );
                  },
                ),
                const SizedBox(height: 20),
                Text(
                  "Today's Accessory Invoices",
                  style: Theme.of(context)
                      .textTheme
                      .titleMedium
                      ?.copyWith(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                if (todaySales.isEmpty)
                  const Card(
                    child: Padding(
                      padding: EdgeInsets.all(20),
                      child: Text('No accessory sales recorded today yet.'),
                    ),
                  )
                else
                  ...todaySales.map(
                    (sale) => Card(
                      margin: const EdgeInsets.only(bottom: 8),
                      child: ListTile(
                        leading: const CircleAvatar(
                          backgroundColor: Color(0xFFE0E7FF),
                          child: Icon(Icons.receipt, color: AppTheme.primary),
                        ),
                        title: Text(
                          '${sale.invoiceNo} • ${sale.totalItemCount} items',
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        subtitle: Text(
                          '${Formatters.time(sale.createdAt)} • ${sale.paymentMethod} • ${sale.cashierName}',
                        ),
                        trailing: Text(
                          Formatters.currency(sale.total),
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 15,
                          ),
                        ),
                        onTap: () => showDialog<void>(
                          context: context,
                          builder: (_) => SaleReceiptDialog(sale: sale),
                        ),
                      ),
                    ),
                  ),
                const SizedBox(height: 20),
                Text(
                  "Today's Repair Tickets",
                  style: Theme.of(context)
                      .textTheme
                      .titleMedium
                      ?.copyWith(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                if (todayRepairs.isEmpty)
                  const Card(
                    child: Padding(
                      padding: EdgeInsets.all(20),
                      child: Text('No repair tickets updated today yet.'),
                    ),
                  )
                else
                  ...todayRepairs.map(
                    (job) => Card(
                      margin: const EdgeInsets.only(bottom: 8),
                      child: ListTile(
                        leading: const CircleAvatar(
                          backgroundColor: Color(0xFFCCFBF1),
                          child: Icon(Icons.build, color: AppTheme.secondary),
                        ),
                        title: Text(
                          '${job.ticketNo} • ${job.deviceBrand} ${job.deviceModel}',
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        subtitle: Row(
                          children: [
                            Text(job.customerName),
                            const SizedBox(width: 8),
                            StatusBadge.fromRepairStatus(job.status),
                          ],
                        ),
                        trailing: Text(
                          Formatters.currency(job.effectiveTotal),
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 15,
                          ),
                        ),
                        onTap: () => showDialog<void>(
                          context: context,
                          builder: (_) => RepairReceiptDialog(job: job),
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
