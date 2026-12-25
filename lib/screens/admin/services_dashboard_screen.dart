import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../models/repair_job.dart';
import '../../services/firestore_service.dart';
import '../../widgets/receipt_dialog.dart';
import '../../widgets/stat_card.dart';
import '../../widgets/status_badge.dart';

class ServicesDashboardScreen extends StatefulWidget {
  final VoidCallback? onOpenRepairsManager;

  const ServicesDashboardScreen({super.key, this.onOpenRepairsManager});

  @override
  State<ServicesDashboardScreen> createState() =>
      _ServicesDashboardScreenState();
}

class _ServicesDashboardScreenState extends State<ServicesDashboardScreen> {
  final _searchCtrl = TextEditingController();
  RepairStatus? _statusFilter;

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

    return StreamBuilder<List<RepairJob>>(
      stream: firestore.watchRepairJobs(limit: 200),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Center(
            child: Text(
              'Error loading services: ${snapshot.error}',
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
        final totalServiceRevenue =
            paidRepairs.fold<double>(0, (sum, r) => sum + r.effectiveTotal);
        final serviceProfit60 =
            paidRepairs.fold<double>(0, (sum, r) => sum + r.serviceProfit);
        final adminProfit40 =
            paidRepairs.fold<double>(0, (sum, r) => sum + r.adminProfit);
        final todayServiceRevenue = paidRepairs
            .where((r) => _isSameDay(r.updatedAt, now))
            .fold<double>(0, (sum, r) => sum + r.effectiveTotal);

        final activeRepairs = repairs
            .where(
              (r) =>
                  r.status != RepairStatus.delivered &&
                  r.status != RepairStatus.cancelled,
            )
            .toList();
        final readyCount =
            repairs.where((r) => r.status == RepairStatus.ready).length;

        final q = _searchCtrl.text.trim().toLowerCase();
        final filtered = repairs.where((r) {
          final matchStatus = _statusFilter == null || r.status == _statusFilter;
          final matchQuery = q.isEmpty ||
              r.ticketNo.toLowerCase().contains(q) ||
              r.customerName.toLowerCase().contains(q) ||
              r.customerPhone.toLowerCase().contains(q) ||
              r.deviceBrand.toLowerCase().contains(q) ||
              r.deviceModel.toLowerCase().contains(q);
          return matchStatus && matchQuery;
        }).toList();

        return ListView(
          padding: const EdgeInsets.all(20),
          children: [
            _buildHeader(context, repairs.length, totalServiceRevenue),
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
                      title: 'Paid Service Revenue',
                      value: Formatters.currency(totalServiceRevenue),
                      subtitle:
                          '${paidRepairs.length} paid • Today: ${Formatters.currency(todayServiceRevenue)}',
                      icon: Icons.build_circle_outlined,
                      color: AppTheme.secondary,
                    ),
                    StatCard(
                      title: 'Service Profit (60%)',
                      value: Formatters.currency(serviceProfit60),
                      subtitle: '60% of paid service charges',
                      icon: Icons.engineering_outlined,
                      color: AppTheme.success,
                    ),
                    StatCard(
                      title: 'Admin Profit (40%)',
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
            _buildStatusPipelineCard(context, repairs),
            const SizedBox(height: 18),
            _buildTicketsCard(context, filtered),
          ],
        );
      },
    );
  }

  Widget _buildHeader(BuildContext context, int totalJobs, double revenue) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [AppTheme.secondary, Color(0xFF0F766E)],
        ),
        borderRadius: BorderRadius.circular(16),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final compact = constraints.maxWidth < 540;
          final headerInfo = Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.build_rounded,
                  color: Colors.white,
                  size: 26,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Services & Repair Dashboard',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: compact ? 18 : 21,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '$totalJobs repair tickets • ${Formatters.currency(revenue)} paid service revenue',
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.85),
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          );
          final manageBtn = widget.onOpenRepairsManager == null
              ? null
              : OutlinedButton.icon(
                  onPressed: widget.onOpenRepairsManager,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.white,
                    side: BorderSide(color: Colors.white.withValues(alpha: 0.6)),
                  ),
                  icon: const Icon(Icons.edit_note_rounded, size: 18),
                  label: const Text('Manage Repairs'),
                );

          if (compact) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                headerInfo,
                if (manageBtn != null) ...[
                  const SizedBox(height: 12),
                  manageBtn,
                ],
              ],
            );
          }

          return Row(
            children: [
              Expanded(child: headerInfo),
              if (manageBtn != null) ...[
                const SizedBox(width: 12),
                manageBtn,
              ],
            ],
          );
        },
      ),
    );
  }

  Widget _buildStatusPipelineCard(
    BuildContext context,
    List<RepairJob> repairs,
  ) {
    final total = repairs.length;
    final items = [
      (status: RepairStatus.pending, color: AppTheme.accent),
      (status: RepairStatus.diagnosing, color: const Color(0xFF6366F1)),
      (status: RepairStatus.repairing, color: AppTheme.primary),
      (status: RepairStatus.ready, color: AppTheme.secondary),
      (status: RepairStatus.delivered, color: AppTheme.success),
      (status: RepairStatus.cancelled, color: AppTheme.danger),
    ];

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Service Status Pipeline',
              style: Theme.of(context)
                  .textTheme
                  .titleMedium
                  ?.copyWith(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 14),
            LayoutBuilder(
              builder: (context, constraints) {
                final cols = constraints.maxWidth >= 780
                    ? 3
                    : constraints.maxWidth >= 420
                        ? 2
                        : 1;
                return GridView(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: cols,
                    mainAxisExtent: 74,
                    crossAxisSpacing: 12,
                    mainAxisSpacing: 10,
                  ),
                  children: items.map((item) {
                    final count =
                        repairs.where((r) => r.status == item.status).length;
                    final frac = total > 0 ? count / total : 0.0;
                    return Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: Colors.grey.shade200),
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Expanded(
                                child: Text(
                                  item.status.label,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              Text(
                                '$count',
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  color: item.color,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(6),
                            child: LinearProgressIndicator(
                              value: frac,
                              minHeight: 6,
                              backgroundColor: Colors.grey.shade200,
                              valueColor:
                                  AlwaysStoppedAnimation<Color>(item.color),
                            ),
                          ),
                        ],
                      ),
                    );
                  }).toList(),
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTicketsCard(BuildContext context, List<RepairJob> filtered) {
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
                  'Service Tickets (${filtered.length})',
                  style: Theme.of(context)
                      .textTheme
                      .titleMedium
                      ?.copyWith(fontWeight: FontWeight.bold),
                ),
                SizedBox(
                  width: 260,
                  child: TextField(
                    controller: _searchCtrl,
                    onChanged: (_) => setState(() {}),
                    decoration: const InputDecoration(
                      hintText: 'Search ticket, customer, device...',
                      prefixIcon: Icon(Icons.search, size: 19),
                      isDense: true,
                    ),
                  ),
                ),
                Wrap(
                  spacing: 6,
                  children: [
                    ChoiceChip(
                      label: const Text('All'),
                      selected: _statusFilter == null,
                      onSelected: (_) => setState(() => _statusFilter = null),
                    ),
                    ...RepairStatus.values.map((st) {
                      return ChoiceChip(
                        label: Text(st.label),
                        selected: _statusFilter == st,
                        onSelected: (_) => setState(() => _statusFilter = st),
                      );
                    }),
                  ],
                ),
              ],
            ),
            const Divider(height: 20),
            if (filtered.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 20),
                child: Center(child: Text('No service tickets match your filter.')),
              )
            else
              ListView.separated(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: filtered.length,
                separatorBuilder: (_, __) => const Divider(height: 1),
                itemBuilder: (context, index) {
                  final job = filtered[index];
                  return InkWell(
                    onTap: () => showDialog<void>(
                      context: context,
                      builder: (_) => RepairReceiptDialog(job: job),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  '${job.ticketNo} • ${job.deviceBrand} ${job.deviceModel}',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                    fontSize: 14,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                Formatters.currency(job.effectiveTotal),
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 14,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              StatusBadge.fromRepairStatus(job.status),
                              Text(
                                '${job.customerName} • 60%: ${Formatters.currency(job.serviceProfit)} | 40%: ${Formatters.currency(job.adminProfit)}',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: Colors.grey.shade700,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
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
