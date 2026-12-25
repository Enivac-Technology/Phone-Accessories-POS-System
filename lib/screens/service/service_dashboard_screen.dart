import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../models/repair_job.dart';
import '../../providers/auth_provider.dart';
import '../../services/firestore_service.dart';
import '../../widgets/receipt_dialog.dart';
import '../../widgets/revenue_chart_card.dart';
import '../../widgets/stat_card.dart';
import '../../widgets/status_badge.dart';

class ServiceDashboardScreen extends StatelessWidget {
  final VoidCallback? onOpenServicePos;

  const ServiceDashboardScreen({super.key, this.onOpenServicePos});

  bool _isSameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  @override
  Widget build(BuildContext context) {
    final firestore = context.read<FirestoreService>();
    final userName = context.watch<AuthProvider>().user?.name ?? 'Service Staff';

    return StreamBuilder<List<RepairJob>>(
      stream: firestore.watchRepairJobs(limit: 200),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Center(
            child: Text(
              'Error loading service dashboard: ${snapshot.error}',
              style: const TextStyle(color: AppTheme.danger),
            ),
          );
        }
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }

        final repairs = snapshot.data ?? [];
        final now = DateTime.now();

        final paidRepairs = repairs
            .where((r) => r.isPaid && r.status != RepairStatus.cancelled)
            .toList();
        final totalServiceCharges =
            paidRepairs.fold<double>(0, (sum, r) => sum + r.effectiveTotal);
        final serviceProfit60 =
            paidRepairs.fold<double>(0, (sum, r) => sum + r.serviceProfit);
        final adminProfit40 =
            paidRepairs.fold<double>(0, (sum, r) => sum + r.adminProfit);

        final todayPaid =
            paidRepairs.where((r) => _isSameDay(r.updatedAt, now)).toList();
        final todayTotalRevenue =
            todayPaid.fold<double>(0, (sum, r) => sum + r.effectiveTotal);
        final todayServiceProfit60 =
            todayPaid.fold<double>(0, (sum, r) => sum + r.serviceProfit);

        final activeRepairs = repairs
            .where((r) =>
                r.status != RepairStatus.delivered &&
                r.status != RepairStatus.cancelled)
            .toList();
        final readyCount =
            repairs.where((r) => r.status == RepairStatus.ready).length;

        return ListView(
          padding: const EdgeInsets.all(20),
          children: [
            _buildBanner(context, userName, now),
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
                      title: 'Total Service Revenue',
                      value: Formatters.currency(totalServiceCharges),
                      subtitle:
                          '${paidRepairs.length} paid • Today: ${Formatters.currency(todayTotalRevenue)}',
                      icon: Icons.account_balance_wallet_rounded,
                      color: AppTheme.success,
                    ),
                    StatCard(
                      title: 'Service Profit (60%)',
                      value: Formatters.currency(serviceProfit60),
                      subtitle:
                          'Today: ${Formatters.currency(todayServiceProfit60)} (${todayPaid.length} jobs)',
                      icon: Icons.trending_up_rounded,
                      color: AppTheme.secondary,
                    ),
                    StatCard(
                      title: 'Admin Share (40%)',
                      value: Formatters.currency(adminProfit40),
                      subtitle: '40% of paid service charges',
                      icon: Icons.admin_panel_settings_outlined,
                      color: AppTheme.primary,
                    ),
                    StatCard(
                      title: 'Active Repair Jobs',
                      value: '${activeRepairs.length}',
                      subtitle: '$readyCount ready for pickup',
                      icon: Icons.handyman_outlined,
                      color: AppTheme.accent,
                    ),
                  ],
                );
              },
            ),
            const SizedBox(height: 18),
            RevenueChartCard(
              title: 'Service Revenue Chart',
              subtitle: 'Paid phone repair service sales',
              entries: paidRepairs
                  .map(
                    (r) => RevenueEntry(
                      date: r.updatedAt,
                      amount: r.effectiveTotal,
                    ),
                  )
                  .toList(),
              primaryColor: AppTheme.secondary,
              accentColor: const Color(0xFF2DD4BF),
            ),
            const SizedBox(height: 18),
            _buildRecentTicketsCard(context, repairs.take(10).toList()),
          ],
        );
      },
    );
  }

  Widget _buildBanner(BuildContext context, String userName, DateTime now) {
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF0F172A), AppTheme.secondary],
        ),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Wrap(
        spacing: 16,
        runSpacing: 14,
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                DateFormat('EEEE, dd MMM yyyy').format(now),
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.8),
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Service & Repair Dashboard • $userName',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Profit Split: 60% Service Team • 40% Admin',
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.85),
                  fontSize: 13.5,
                ),
              ),
            ],
          ),
          if (onOpenServicePos != null)
            ElevatedButton.icon(
              onPressed: onOpenServicePos,
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.white,
                foregroundColor: AppTheme.secondary,
              ),
              icon: const Icon(Icons.point_of_sale_rounded, size: 18),
              label: const Text('Open Service POS'),
            ),
        ],
      ),
    );
  }

  Widget _buildRecentTicketsCard(
    BuildContext context,
    List<RepairJob> tickets,
  ) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Recent Service Tickets & Profit Split',
              style: Theme.of(context)
                  .textTheme
                  .titleMedium
                  ?.copyWith(fontWeight: FontWeight.bold),
            ),
            const Divider(height: 20),
            if (tickets.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 18),
                child: Center(child: Text('No repair tickets recorded yet.')),
              )
            else
              ListView.separated(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: tickets.length,
                separatorBuilder: (_, __) => const Divider(height: 1),
                itemBuilder: (context, index) {
                  final job = tickets[index];
                  return ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      '${job.ticketNo} • ${job.deviceBrand} ${job.deviceModel}',
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    subtitle: Text(
                      '${job.customerName} • Service 60%: ${Formatters.currency(job.serviceProfit)} | Admin 40%: ${Formatters.currency(job.adminProfit)}',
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
                  );
                },
              ),
          ],
        ),
      ),
    );
  }
}
