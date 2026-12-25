import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/confirm_dialogs.dart';
import '../../core/utils/formatters.dart';
import '../../models/repair_job.dart';
import '../../models/sale.dart';
import '../../providers/auth_provider.dart';
import '../../services/firestore_service.dart';
import '../../widgets/receipt_dialog.dart';
import '../../widgets/stat_card.dart';
import '../../widgets/status_badge.dart';

enum _RepairPeriod {
  daily('Daily'),
  monthly('Monthly'),
  yearly('Yearly'),
  all('All');

  final String label;
  const _RepairPeriod(this.label);
}

class RepairJobsScreen extends StatefulWidget {
  final bool allowDelete;

  const RepairJobsScreen({super.key, this.allowDelete = false});

  @override
  State<RepairJobsScreen> createState() => _RepairJobsScreenState();
}

class _RepairJobsScreenState extends State<RepairJobsScreen> {
  final _searchCtrl = TextEditingController();
  RepairStatus? _statusFilter;
  _RepairPeriod _period = _RepairPeriod.all;
  late final Stream<List<RepairJob>> _jobsStream;

  @override
  void initState() {
    super.initState();
    _jobsStream = context.read<FirestoreService>().watchRepairJobs(limit: 500);
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  bool _matchesPeriod(DateTime dt) {
    final now = DateTime.now();
    switch (_period) {
      case _RepairPeriod.daily:
        return dt.year == now.year && dt.month == now.month && dt.day == now.day;
      case _RepairPeriod.monthly:
        return dt.year == now.year && dt.month == now.month;
      case _RepairPeriod.yearly:
        return dt.year == now.year;
      case _RepairPeriod.all:
        return true;
    }
  }

  Future<void> _openCreateDialog() async {
    final user = context.read<AuthProvider>().user;
    final firestore = context.read<FirestoreService>();
    if (user == null) return;

    final createdJob = await showDialog<RepairJob>(
      context: context,
      builder: (_) => _RepairFormDialog(
        onSave: (job) => firestore.createRepairJob(job),
        userId: user.uid,
        userName: user.name,
      ),
    );

    if (createdJob != null && mounted) {
      await showDialog<void>(
        context: context,
        builder: (_) => RepairReceiptDialog(job: createdJob),
      );
    }
  }

  Future<void> _openEditDialog(RepairJob job) async {
    final firestore = context.read<FirestoreService>();
    await showDialog<void>(
      context: context,
      builder: (_) => _RepairUpdateDialog(
        job: job,
        allowDelete: widget.allowDelete,
        onUpdate: (updated) => firestore.updateRepairJob(updated),
        onDelete: () => firestore.deleteRepairJob(job.id),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Column(
        children: [
          Container(
            color: Colors.white,
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
            child: Column(
              children: [
                LayoutBuilder(
                  builder: (context, constraints) {
                    final compact = constraints.maxWidth < 540;
                    final searchField = TextField(
                      controller: _searchCtrl,
                      onChanged: (_) => setState(() {}),
                      decoration: const InputDecoration(
                        hintText:
                            'Search by ticket no, customer, phone, or device...',
                        prefixIcon: Icon(Icons.search),
                      ),
                    );
                    final newBtn = ElevatedButton.icon(
                      onPressed: _openCreateDialog,
                      icon: const Icon(Icons.add),
                      label: const Text('New Repair Ticket'),
                    );
                    if (compact) {
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          searchField,
                          const SizedBox(height: 8),
                          newBtn,
                        ],
                      );
                    }
                    return Row(
                      children: [
                        Expanded(child: searchField),
                        const SizedBox(width: 12),
                        newBtn,
                      ],
                    );
                  },
                ),
                const SizedBox(height: 10),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: _RepairPeriod.values.map((p) {
                      return ChoiceChip(
                        label: Text(p.label),
                        selected: _period == p,
                        onSelected: (_) => setState(() => _period = p),
                      );
                    }).toList(),
                  ),
                ),
                const SizedBox(height: 8),
                SizedBox(
                  height: 36,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    children: [
                      ChoiceChip(
                        label: const Text('All Status'),
                        selected: _statusFilter == null,
                        onSelected: (_) =>
                            setState(() => _statusFilter = null),
                      ),
                      const SizedBox(width: 8),
                      ...RepairStatus.values.map(
                        (s) => Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: ChoiceChip(
                            label: Text(s.label),
                            selected: _statusFilter == s,
                            onSelected: (_) =>
                                setState(() => _statusFilter = s),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: StreamBuilder<List<RepairJob>>(
              stream: _jobsStream,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (snapshot.hasError) {
                  return Center(
                    child: Text('Error loading repairs: ${snapshot.error}'),
                  );
                }

                final allJobs = snapshot.data ?? [];
                final q = _searchCtrl.text.trim().toLowerCase();
                final periodJobs = allJobs
                    .where((job) => _matchesPeriod(job.createdAt))
                    .toList();
                final filtered = periodJobs.where((job) {
                  final matchesStatus =
                      _statusFilter == null || job.status == _statusFilter;
                  final matchesQuery = q.isEmpty ||
                      job.ticketNo.toLowerCase().contains(q) ||
                      job.customerName.toLowerCase().contains(q) ||
                      job.customerPhone.toLowerCase().contains(q) ||
                      job.deviceBrand.toLowerCase().contains(q) ||
                      job.deviceModel.toLowerCase().contains(q);
                  return matchesStatus && matchesQuery;
                }).toList();

                final paidInScope = filtered
                    .where((j) => j.isPaid && j.status != RepairStatus.cancelled)
                    .toList();
                final paidRevenue = paidInScope.fold<double>(
                  0,
                  (sum, j) => sum + j.effectiveTotal,
                );
                final serviceProfit60 = paidInScope.fold<double>(
                  0,
                  (sum, j) => sum + j.serviceProfit,
                );
                final adminShare40 = paidInScope.fold<double>(
                  0,
                  (sum, j) => sum + j.adminProfit,
                );

                return ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    LayoutBuilder(
                      builder: (context, constraints) {
                        final cols = constraints.maxWidth >= 900
                            ? 3
                            : constraints.maxWidth >= 560
                                ? 2
                                : 1;
                        return GridView(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          gridDelegate:
                              SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: cols,
                            mainAxisExtent: 108,
                            crossAxisSpacing: 12,
                            mainAxisSpacing: 12,
                          ),
                          children: [
                            StatCard(
                              title: 'Paid Repair Revenue (${_period.label})',
                              value: Formatters.currency(paidRevenue),
                              subtitle:
                                  '${paidInScope.length} paid / ${filtered.length} tickets',
                              icon: Icons.account_balance_wallet_rounded,
                              color: AppTheme.success,
                            ),
                            StatCard(
                              title: 'Service Profit (60%)',
                              value: Formatters.currency(serviceProfit60),
                              subtitle: '${_period.label} technician share',
                              icon: Icons.trending_up_rounded,
                              color: AppTheme.secondary,
                            ),
                            StatCard(
                              title: 'Admin Share (40%)',
                              value: Formatters.currency(adminShare40),
                              subtitle: '${_period.label} shop share',
                              icon: Icons.admin_panel_settings_outlined,
                              color: AppTheme.primary,
                            ),
                          ],
                        );
                      },
                    ),
                    const SizedBox(height: 14),
                    if (filtered.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 40),
                        child: Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.build_circle_outlined,
                                size: 56,
                                color: Colors.grey.shade400,
                              ),
                              const SizedBox(height: 12),
                              Text(
                                'No phone repair tickets found.',
                                style: TextStyle(color: Colors.grey.shade600),
                              ),
                            ],
                          ),
                        ),
                      )
                    else
                      ...filtered.map((job) {
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: Card(
                            child: InkWell(
                              borderRadius: BorderRadius.circular(14),
                              onTap: () => _openEditDialog(job),
                              child: Padding(
                                padding: const EdgeInsets.all(16),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Wrap(
                                      spacing: 8,
                                      runSpacing: 6,
                                      alignment: WrapAlignment.spaceBetween,
                                      crossAxisAlignment:
                                          WrapCrossAlignment.center,
                                      children: [
                                        Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Text(
                                              job.ticketNo,
                                              style: const TextStyle(
                                                fontWeight: FontWeight.bold,
                                                color: AppTheme.primary,
                                              ),
                                            ),
                                            const SizedBox(width: 8),
                                            StatusBadge.fromRepairStatus(
                                              job.status,
                                            ),
                                          ],
                                        ),
                                        Text(
                                          Formatters.dateTime(job.createdAt),
                                          style: TextStyle(
                                            fontSize: 12,
                                            color: Colors.grey.shade600,
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 10),
                                    Text(
                                      '${job.deviceBrand} ${job.deviceModel}',
                                      style: const TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 15,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      'Customer: ${job.customerName} • ${job.customerPhone}',
                                      style: TextStyle(
                                        color: Colors.grey.shade700,
                                        fontSize: 13,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      'Issue: ${job.issueDescription}',
                                      style: const TextStyle(fontSize: 13),
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    const Divider(height: 16),
                                    Wrap(
                                      spacing: 12,
                                      runSpacing: 6,
                                      alignment: WrapAlignment.spaceBetween,
                                      crossAxisAlignment:
                                          WrapCrossAlignment.center,
                                      children: [
                                        Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Text(
                                              Formatters.currency(
                                                job.effectiveTotal,
                                              ),
                                              style: const TextStyle(
                                                fontWeight: FontWeight.bold,
                                                fontSize: 16,
                                              ),
                                            ),
                                            const SizedBox(width: 10),
                                            Text(
                                              job.isPaid
                                                  ? 'Paid (${job.paymentMethod})'
                                                  : 'Due: ${Formatters.currency(job.balanceDue)}',
                                              style: TextStyle(
                                                fontSize: 12,
                                                fontWeight: FontWeight.w600,
                                                color: job.isPaid
                                                    ? AppTheme.success
                                                    : AppTheme.danger,
                                              ),
                                            ),
                                          ],
                                        ),
                                        Text(
                                          '60%: ${Formatters.currency(job.serviceProfit)} • 40%: ${Formatters.currency(job.adminProfit)}',
                                          style: const TextStyle(
                                            fontSize: 11.5,
                                            fontWeight: FontWeight.w600,
                                            color: AppTheme.secondary,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        );
                      }),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _RepairFormDialog extends StatefulWidget {
  final Future<RepairJob> Function(RepairJob job) onSave;
  final String userId;
  final String userName;

  const _RepairFormDialog({
    required this.onSave,
    required this.userId,
    required this.userName,
  });

  @override
  State<_RepairFormDialog> createState() => _RepairFormDialogState();
}

class _RepairFormDialogState extends State<_RepairFormDialog> {
  final _formKey = GlobalKey<FormState>();
  final _customerNameCtrl = TextEditingController();
  final _customerPhoneCtrl = TextEditingController();
  final _brandCtrl = TextEditingController();
  final _modelCtrl = TextEditingController();
  final _imeiCtrl = TextEditingController();
  final _issueCtrl = TextEditingController();
  final _estimatedCtrl = TextEditingController();
  final _advanceCtrl = TextEditingController(text: '0');
  String _paymentMethod = PaymentMethods.cash;
  bool _saving = false;

  @override
  void dispose() {
    _customerNameCtrl.dispose();
    _customerPhoneCtrl.dispose();
    _brandCtrl.dispose();
    _modelCtrl.dispose();
    _imeiCtrl.dispose();
    _issueCtrl.dispose();
    _estimatedCtrl.dispose();
    _advanceCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      final now = DateTime.now();
      final est = double.tryParse(_estimatedCtrl.text.trim()) ?? 0;
      final adv = double.tryParse(_advanceCtrl.text.trim()) ?? 0;
      final job = RepairJob(
        id: '',
        ticketNo: FirestoreService.generateTicketNo(),
        customerName: _customerNameCtrl.text.trim(),
        customerPhone: _customerPhoneCtrl.text.trim(),
        deviceBrand: _brandCtrl.text.trim(),
        deviceModel: _modelCtrl.text.trim(),
        imeiOrSerial: _imeiCtrl.text.trim(),
        issueDescription: _issueCtrl.text.trim(),
        estimatedCost: est,
        finalCost: est,
        advancePaid: adv,
        status: RepairStatus.pending,
        paymentMethod: _paymentMethod,
        isPaid: adv >= est && est > 0,
        createdById: widget.userId,
        createdByName: widget.userName,
        createdAt: now,
        updatedAt: now,
      );
      final saved = await widget.onSave(job);
      if (mounted) Navigator.of(context).pop(saved);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to create ticket: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('New Phone Repair / Service Ticket'),
      content: SizedBox(
        width: 500,
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _customerNameCtrl,
                        decoration:
                            const InputDecoration(labelText: 'Customer Name *'),
                        validator: (v) => (v == null || v.trim().isEmpty)
                            ? 'Required'
                            : null,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextFormField(
                        controller: _customerPhoneCtrl,
                        keyboardType: TextInputType.phone,
                        decoration:
                            const InputDecoration(labelText: 'Phone Number *'),
                        validator: (v) => (v == null || v.trim().isEmpty)
                            ? 'Required'
                            : null,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _brandCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Device Brand *',
                          hintText: 'e.g. Apple, Samsung',
                        ),
                        validator: (v) => (v == null || v.trim().isEmpty)
                            ? 'Required'
                            : null,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextFormField(
                        controller: _modelCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Device Model *',
                          hintText: 'e.g. iPhone 14 Pro',
                        ),
                        validator: (v) => (v == null || v.trim().isEmpty)
                            ? 'Required'
                            : null,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _imeiCtrl,
                  decoration: const InputDecoration(
                    labelText: 'IMEI / Serial Number (Optional)',
                  ),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _issueCtrl,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Issue / Service Description *',
                    hintText: 'e.g. Cracked display replacement, charging port...',
                  ),
                  validator: (v) =>
                      (v == null || v.trim().isEmpty) ? 'Required' : null,
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _estimatedCtrl,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: const InputDecoration(
                          labelText: 'Estimated Cost (Rs.) *',
                        ),
                        validator: (v) {
                          final val = double.tryParse(v ?? '');
                          if (val == null || val < 0) return 'Enter valid amount';
                          return null;
                        },
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextFormField(
                        controller: _advanceCtrl,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: const InputDecoration(
                          labelText: 'Advance Paid (Rs.)',
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: _paymentMethod,
                  decoration:
                      const InputDecoration(labelText: 'Payment Method'),
                  items: PaymentMethods.all
                      .map((m) => DropdownMenuItem(value: m, child: Text(m)))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setState(() => _paymentMethod = v);
                  },
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: _saving ? null : _submit,
          child: Text(_saving ? 'Saving...' : 'Create Ticket'),
        ),
      ],
    );
  }
}

class _RepairUpdateDialog extends StatefulWidget {
  final RepairJob job;
  final bool allowDelete;
  final Future<void> Function(RepairJob updated) onUpdate;
  final Future<void> Function() onDelete;

  const _RepairUpdateDialog({
    required this.job,
    required this.allowDelete,
    required this.onUpdate,
    required this.onDelete,
  });

  @override
  State<_RepairUpdateDialog> createState() => _RepairUpdateDialogState();
}

class _RepairUpdateDialogState extends State<_RepairUpdateDialog> {
  late RepairStatus _status;
  late String _paymentMethod;
  late bool _isPaid;
  late final TextEditingController _notesCtrl;
  late final TextEditingController _finalCostCtrl;
  late final TextEditingController _advanceCtrl;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _status = widget.job.status;
    _paymentMethod = widget.job.paymentMethod;
    _isPaid = widget.job.isPaid;
    _notesCtrl = TextEditingController(text: widget.job.technicianNotes);
    _finalCostCtrl =
        TextEditingController(text: widget.job.effectiveTotal.toStringAsFixed(0));
    _advanceCtrl =
        TextEditingController(text: widget.job.advancePaid.toStringAsFixed(0));
  }

  @override
  void dispose() {
    _notesCtrl.dispose();
    _finalCostCtrl.dispose();
    _advanceCtrl.dispose();
    super.dispose();
  }

  Future<void> _save({bool markDeliveredAndPaid = false}) async {
    setState(() => _saving = true);
    try {
      final finalCost =
          double.tryParse(_finalCostCtrl.text.trim()) ?? widget.job.finalCost;
      final advance =
          double.tryParse(_advanceCtrl.text.trim()) ?? widget.job.advancePaid;

      final updated = RepairJob(
        id: widget.job.id,
        ticketNo: widget.job.ticketNo,
        customerName: widget.job.customerName,
        customerPhone: widget.job.customerPhone,
        deviceBrand: widget.job.deviceBrand,
        deviceModel: widget.job.deviceModel,
        imeiOrSerial: widget.job.imeiOrSerial,
        issueDescription: widget.job.issueDescription,
        technicianNotes: _notesCtrl.text.trim(),
        estimatedCost: widget.job.estimatedCost,
        finalCost: finalCost,
        advancePaid: markDeliveredAndPaid ? finalCost : advance,
        status: markDeliveredAndPaid ? RepairStatus.delivered : _status,
        paymentMethod: _paymentMethod,
        isPaid: markDeliveredAndPaid ? true : _isPaid,
        createdById: widget.job.createdById,
        createdByName: widget.job.createdByName,
        createdAt: widget.job.createdAt,
        updatedAt: DateTime.now(),
      );
      await widget.onUpdate(updated);
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Update failed: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final job = widget.job;
    return AlertDialog(
      title: Row(
        children: [
          Expanded(child: Text('${job.ticketNo} • ${job.deviceBrand} ${job.deviceModel}')),
          IconButton(
            tooltip: 'View Ticket Receipt',
            icon: const Icon(Icons.receipt_long),
            onPressed: () {
              showDialog<void>(
                context: context,
                builder: (_) => RepairReceiptDialog(job: job),
              );
            },
          ),
        ],
      ),
      content: SizedBox(
        width: 480,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Customer: ${job.customerName} (${job.customerPhone})'),
              if (job.imeiOrSerial.isNotEmpty)
                Text('IMEI / Serial: ${job.imeiOrSerial}'),
              const SizedBox(height: 4),
              Text('Issue: ${job.issueDescription}'),
              const Divider(height: 22),
              DropdownButtonFormField<RepairStatus>(
                initialValue: _status,
                decoration: const InputDecoration(labelText: 'Repair Status'),
                items: RepairStatus.values
                    .map((s) => DropdownMenuItem(value: s, child: Text(s.label)))
                    .toList(),
                onChanged: (v) {
                  if (v != null) setState(() => _status = v);
                },
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _notesCtrl,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Technician Notes / Parts Used',
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _finalCostCtrl,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration:
                          const InputDecoration(labelText: 'Final Cost (Rs.)'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: _advanceCtrl,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: const InputDecoration(
                          labelText: 'Advance Paid (Rs.)'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: _paymentMethod,
                decoration: const InputDecoration(labelText: 'Payment Method'),
                items: PaymentMethods.all
                    .map((m) => DropdownMenuItem(value: m, child: Text(m)))
                    .toList(),
                onChanged: (v) {
                  if (v != null) setState(() => _paymentMethod = v);
                },
              ),
              const SizedBox(height: 8),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Marked as Fully Paid'),
                value: _isPaid,
                onChanged: (v) => setState(() => _isPaid = v),
              ),
            ],
          ),
        ),
      ),
      actions: [
        if (widget.allowDelete)
          TextButton(
            onPressed: _saving
                ? null
                : () async {
                    final confirmed = await confirmDeleteTwice(
                      context,
                      itemName: widget.job.ticketNo,
                      itemType: 'Repair Ticket',
                    );
                    if (!confirmed) return;
                    await widget.onDelete();
                    if (context.mounted) Navigator.of(context).pop();
                  },
            style: TextButton.styleFrom(foregroundColor: AppTheme.danger),
            child: const Text('Delete'),
          ),
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        if (!_isPaid || _status != RepairStatus.delivered)
          OutlinedButton.icon(
            onPressed: _saving ? null : () => _save(markDeliveredAndPaid: true),
            icon: const Icon(Icons.payments_outlined, size: 18),
            label: const Text('Deliver & Mark Paid'),
          ),
        ElevatedButton(
          onPressed: _saving ? null : () => _save(),
          child: Text(_saving ? 'Saving...' : 'Save Changes'),
        ),
      ],
    );
  }
}
