import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/confirm_dialogs.dart';
import '../../core/utils/formatters.dart';
import '../../models/repair_job.dart';
import '../../models/sale.dart';
import '../../providers/auth_provider.dart';
import '../../providers/settings_provider.dart';
import '../../services/cash_drawer_service.dart';
import '../../services/firestore_service.dart';
import '../../widgets/receipt_dialog.dart';
import '../../widgets/status_badge.dart';

class ServicePosScreen extends StatefulWidget {
  final bool allowDelete;

  const ServicePosScreen({super.key, this.allowDelete = false});

  @override
  State<ServicePosScreen> createState() => _ServicePosScreenState();
}

class _ServicePosScreenState extends State<ServicePosScreen> {
  final _searchCtrl = TextEditingController();
  final _formKey = GlobalKey<FormState>();

  final _customerNameCtrl = TextEditingController();
  final _customerPhoneCtrl = TextEditingController();
  final _brandCtrl = TextEditingController();
  final _modelCtrl = TextEditingController();
  final _imeiCtrl = TextEditingController();
  final _issueCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();
  final _chargeCtrl = TextEditingController();
  final _advanceCtrl = TextEditingController(text: '0');
  final _cashGivenCtrl = TextEditingController();

  RepairStatus? _statusFilter;
  RepairJob? _selectedJob;
  RepairStatus _editStatus = RepairStatus.pending;
  String _paymentMethod = PaymentMethods.cash;
  bool _isPaid = false;
  bool _saving = false;

  final StringBuffer _scanBuffer = StringBuffer();
  DateTime _lastScanKeyTime = DateTime.fromMillisecondsSinceEpoch(0);
  List<RepairJob> _latestJobs = const [];
  late final Stream<List<RepairJob>> _jobsStream;

  @override
  void initState() {
    super.initState();
    _jobsStream = context.read<FirestoreService>().watchRepairJobs(limit: 200);
    HardwareKeyboard.instance.addHandler(_handleHardwareKey);
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_handleHardwareKey);
    _searchCtrl.dispose();
    _customerNameCtrl.dispose();
    _customerPhoneCtrl.dispose();
    _brandCtrl.dispose();
    _modelCtrl.dispose();
    _imeiCtrl.dispose();
    _issueCtrl.dispose();
    _notesCtrl.dispose();
    _chargeCtrl.dispose();
    _advanceCtrl.dispose();
    _cashGivenCtrl.dispose();
    super.dispose();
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
        _scanTicketByCode(scanned);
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

  bool _scanTicketByCode(String rawCode) {
    final q = rawCode.trim().toLowerCase();
    if (q.isEmpty) return false;

    final matches = _latestJobs
        .where((j) => j.ticketNo.trim().toLowerCase() == q)
        .toList();
    if (matches.length == 1) {
      final job = matches.first;
      _loadJobIntoPanel(job);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Loaded ticket ${job.ticketNo} (${job.customerName})'),
          duration: const Duration(seconds: 2),
        ),
      );
      return true;
    }

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('No ticket found for barcode: ${rawCode.trim()}'),
        backgroundColor: AppTheme.danger,
        duration: const Duration(seconds: 2),
      ),
    );
    return false;
  }

  void _resetToNewTicket() {
    setState(() {
      _selectedJob = null;
      _editStatus = RepairStatus.pending;
      _paymentMethod = PaymentMethods.cash;
      _isPaid = false;
      _customerNameCtrl.clear();
      _customerPhoneCtrl.clear();
      _brandCtrl.clear();
      _modelCtrl.clear();
      _imeiCtrl.clear();
      _issueCtrl.clear();
      _notesCtrl.clear();
      _chargeCtrl.clear();
      _advanceCtrl.text = '0';
      _cashGivenCtrl.clear();
    });
  }

  void _loadJobIntoPanel(RepairJob job) {
    setState(() {
      _selectedJob = job;
      _editStatus = job.status;
      _paymentMethod = job.paymentMethod;
      _isPaid = job.isPaid;
      _customerNameCtrl.text = job.customerName;
      _customerPhoneCtrl.text = job.customerPhone;
      _brandCtrl.text = job.deviceBrand;
      _modelCtrl.text = job.deviceModel;
      _imeiCtrl.text = job.imeiOrSerial;
      _issueCtrl.text = job.issueDescription;
      _notesCtrl.text = job.technicianNotes;
      _chargeCtrl.text = job.effectiveTotal.toStringAsFixed(0);
      _advanceCtrl.text = job.advancePaid.toStringAsFixed(0);
      // Clear cashGiven when loading an unpaid ticket so the cashier enters
      // the new cash received at completion; preserve it if already paid.
      _cashGivenCtrl.text =
          (job.isPaid && job.cashGiven > 0) ? job.cashGiven.toStringAsFixed(0) : '';
    });
  }

  Future<void> _submit({bool markDeliveredAndPaid = false}) async {
    if (!_formKey.currentState!.validate()) return;
    final user = context.read<AuthProvider>().user;
    final firestore = context.read<FirestoreService>();
    if (user == null) return;

    setState(() => _saving = true);
    try {
      final charge = double.tryParse(_chargeCtrl.text.trim()) ?? 0;
      final advance = double.tryParse(_advanceCtrl.text.trim()) ?? 0;
      final dueAmount = (charge - advance).clamp(0, double.infinity).toDouble();
      // When completing & marking paid, customer pays the remaining dueAmount
      // (or full charge if new ticket with no advance). When saving/creating an
      // unpaid ticket with an advance, customer is paying the advance now.
      final payableNow = markDeliveredAndPaid
          ? dueAmount
          : (advance > 0 ? advance : dueAmount);
      final cashGiven = _paymentMethod == PaymentMethods.cash
          ? (double.tryParse(_cashGivenCtrl.text.trim()) ?? 0)
          : 0.0;
      final cashBalance = cashGiven > 0
          ? (cashGiven - payableNow).clamp(0, double.infinity).toDouble()
          : 0.0;

      if (_selectedJob == null) {
        final job = RepairJob(
          id: '',
          ticketNo: FirestoreService.generateTicketNo(),
          customerName: _customerNameCtrl.text.trim(),
          customerPhone: _customerPhoneCtrl.text.trim(),
          deviceBrand: _brandCtrl.text.trim(),
          deviceModel: _modelCtrl.text.trim(),
          imeiOrSerial: _imeiCtrl.text.trim(),
          issueDescription: _issueCtrl.text.trim(),
          technicianNotes: _notesCtrl.text.trim(),
          estimatedCost: charge,
          finalCost: markDeliveredAndPaid ? charge : 0,
          advancePaid: advance,
          cashGiven: cashGiven,
          cashBalance: cashBalance,
          status: markDeliveredAndPaid
              ? RepairStatus.delivered
              : RepairStatus.pending,
          paymentMethod: _paymentMethod,
          isPaid: markDeliveredAndPaid ? true : _isPaid,
          createdById: user.uid,
          createdByName: user.name,
          createdAt: DateTime.now(),
          updatedAt: DateTime.now(),
        );
        final saved = await firestore.createRepairJob(job);
        final settings = mounted ? context.read<SettingsProvider>() : null;
        if (settings != null &&
            settings.autoOpenCashDrawer &&
            _paymentMethod == PaymentMethods.cash &&
            (markDeliveredAndPaid || advance > 0)) {
          CashDrawerService.openDrawer(
            printerName: settings.receiptPrinter?.name,
          );
        }
        _resetToNewTicket();
        if (mounted) {
          await showDialog<void>(
            context: context,
            builder: (_) => RepairReceiptDialog(job: saved),
          );
        }
      } else {
        final existing = _selectedJob!;
        final updated = RepairJob(
          id: existing.id,
          ticketNo: existing.ticketNo,
          customerName: _customerNameCtrl.text.trim(),
          customerPhone: _customerPhoneCtrl.text.trim(),
          deviceBrand: _brandCtrl.text.trim(),
          deviceModel: _modelCtrl.text.trim(),
          imeiOrSerial: _imeiCtrl.text.trim(),
          issueDescription: _issueCtrl.text.trim(),
          technicianNotes: _notesCtrl.text.trim(),
          estimatedCost: existing.estimatedCost > 0
              ? existing.estimatedCost
              : charge,
          finalCost: charge,
          advancePaid: advance,
          cashGiven: cashGiven,
          cashBalance: cashBalance,
          status: markDeliveredAndPaid ? RepairStatus.delivered : _editStatus,
          paymentMethod: _paymentMethod,
          isPaid: markDeliveredAndPaid ? true : _isPaid,
          createdById: existing.createdById,
          createdByName: existing.createdByName,
          createdAt: existing.createdAt,
          updatedAt: DateTime.now(),
        );
        await firestore.updateRepairJob(updated);
        final settings = mounted ? context.read<SettingsProvider>() : null;
        if (settings != null &&
            settings.autoOpenCashDrawer &&
            _paymentMethod == PaymentMethods.cash &&
            markDeliveredAndPaid) {
          CashDrawerService.openDrawer(
            printerName: settings.receiptPrinter?.name,
          );
        }
        _resetToNewTicket();
        if (mounted) {
          if (markDeliveredAndPaid) {
            await showDialog<void>(
              context: context,
              builder: (_) => RepairReceiptDialog(job: updated),
            );
          } else {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text('Updated ticket ${updated.ticketNo}')),
            );
          }
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to save service ticket: $e'),
            backgroundColor: AppTheme.danger,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _deleteSelected() async {
    final job = _selectedJob;
    if (job == null) return;
    final confirmed = await confirmDeleteTwice(
      context,
      itemName: job.ticketNo,
      itemType: 'Repair Ticket',
    );
    if (!confirmed || !mounted) return;
    await context.read<FirestoreService>().deleteRepairJob(job.id);
    _resetToNewTicket();
  }

  @override
  Widget build(BuildContext context) {
    final isWide = MediaQuery.of(context).size.width >= 980;

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: StreamBuilder<List<RepairJob>>(
        stream: _jobsStream,
        builder: (context, snapshot) {
          final allJobs = snapshot.data ?? [];
          _latestJobs = allJobs;
          final q = _searchCtrl.text.trim().toLowerCase();
          final filtered = allJobs.where((j) {
            final matchStatus =
                _statusFilter == null || j.status == _statusFilter;
            final matchQuery = q.isEmpty ||
                j.ticketNo.toLowerCase().contains(q) ||
                j.customerName.toLowerCase().contains(q) ||
                j.customerPhone.toLowerCase().contains(q) ||
                j.deviceBrand.toLowerCase().contains(q) ||
                j.deviceModel.toLowerCase().contains(q);
            return matchStatus && matchQuery;
          }).toList();

          return Row(
            children: [
              Expanded(
                flex: 7,
                child: Column(
                  children: [
                    _buildFilters(filtered.length),
                    Expanded(
                      child: _buildTicketGrid(snapshot, allJobs, filtered),
                    ),
                  ],
                ),
              ),
              if (isWide) ...[
                Container(width: 1, color: Colors.grey.shade200),
                SizedBox(
                  width: 420,
                  child: _buildServiceBillPanel(context),
                ),
              ],
            ],
          );
        },
      ),
      floatingActionButton: isWide
          ? null
          : FloatingActionButton.extended(
              backgroundColor: AppTheme.secondary,
              foregroundColor: Colors.white,
              onPressed: () {
                showModalBottomSheet<void>(
                  context: context,
                  isScrollControlled: true,
                  builder: (sheetCtx) => SizedBox(
                    height: MediaQuery.of(context).size.height * 0.9,
                    child: _buildServiceBillPanel(
                      sheetCtx,
                      onDone: () => Navigator.of(sheetCtx).pop(),
                    ),
                  ),
                );
              },
              icon: const Icon(Icons.build_circle_outlined),
              label: Text(
                _selectedJob == null
                    ? 'New Service Bill'
                    : 'Edit ${_selectedJob!.ticketNo}',
              ),
            ),
    );
  }

  Widget _buildFilters(int count) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border(bottom: BorderSide(color: Colors.grey.shade200)),
      ),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _searchCtrl,
                  onChanged: (_) => setState(() {}),
                  onSubmitted: (value) {
                    if (_scanTicketByCode(value)) {
                      _searchCtrl.clear();
                      setState(() {});
                    }
                  },
                  decoration: InputDecoration(
                    hintText:
                        'Scan ticket barcode or search ticket #, phone, device...',
                    hintStyle: TextStyle(color: Colors.grey.shade400),
                    filled: true,
                    fillColor: const Color(0xFFF8FAFC),
                    prefixIcon: const Icon(
                      Icons.search_rounded,
                      color: AppTheme.secondary,
                    ),
                    suffixIcon: _searchCtrl.text.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.clear_rounded, size: 19),
                            onPressed: () {
                              _searchCtrl.clear();
                              setState(() {});
                            },
                          )
                        : null,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
                decoration: BoxDecoration(
                  color: AppTheme.secondary.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  '$count tickets',
                  style: const TextStyle(
                    color: AppTheme.secondary,
                    fontWeight: FontWeight.w700,
                    fontSize: 12.5,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 36,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                _statusPill('All', _statusFilter == null,
                    () => setState(() => _statusFilter = null)),
                const SizedBox(width: 8),
                ...RepairStatus.values.map(
                  (s) => Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: _statusPill(
                      s.label,
                      _statusFilter == s,
                      () => setState(() => _statusFilter = s),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _statusPill(String label, bool selected, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          gradient: selected
              ? const LinearGradient(
                  colors: [AppTheme.secondary, Color(0xFF0F766E)],
                )
              : null,
          color: selected ? null : const Color(0xFFF1F5F9),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: selected ? Colors.white : const Color(0xFF334155),
            fontSize: 12.5,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
          ),
        ),
      ),
    );
  }

  Widget _buildTicketGrid(
    AsyncSnapshot<List<RepairJob>> snapshot,
    List<RepairJob> allJobs,
    List<RepairJob> filtered,
  ) {
    if (snapshot.connectionState == ConnectionState.waiting) {
      return const Center(child: CircularProgressIndicator());
    }
    if (snapshot.hasError) {
      return Center(
        child: Text(
          'Error loading tickets: ${snapshot.error}',
          style: const TextStyle(color: AppTheme.danger),
        ),
      );
    }
    if (filtered.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.build_circle_outlined,
                size: 54, color: Colors.grey.shade400),
            const SizedBox(height: 12),
            Text(
              allJobs.isEmpty
                  ? 'No repair tickets yet. Create one on the right panel.'
                  : 'No matching repair tickets.',
              style: TextStyle(color: Colors.grey.shade600),
            ),
          ],
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final cols = constraints.maxWidth >= 880
            ? 3
            : constraints.maxWidth >= 560
                ? 2
                : 1;
        return GridView.builder(
          padding: const EdgeInsets.all(16),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: cols,
            mainAxisExtent: 170,
            crossAxisSpacing: 12,
            mainAxisSpacing: 12,
          ),
          itemCount: filtered.length,
          itemBuilder: (context, index) {
            final job = filtered[index];
            final isSelected = _selectedJob?.id == job.id;
            return _ServiceTicketCard(
              job: job,
              isSelected: isSelected,
              onTap: () => _loadJobIntoPanel(job),
              onPrint: () => showDialog<void>(
                context: context,
                builder: (_) => RepairReceiptDialog(job: job),
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildServiceBillPanel(
    BuildContext context, {
    VoidCallback? onDone,
  }) {
    final isEdit = _selectedJob != null;
    final charge = double.tryParse(_chargeCtrl.text.trim()) ?? 0;
    final advance = double.tryParse(_advanceCtrl.text.trim()) ?? 0;
    final balance = (charge - advance).clamp(0, double.infinity);

    return Container(
      color: Colors.white,
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(16, 14, 12, 12),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  AppTheme.secondary.withValues(alpha: 0.1),
                  AppTheme.primary.withValues(alpha: 0.06),
                ],
              ),
              border: Border(bottom: BorderSide(color: Colors.grey.shade200)),
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: AppTheme.secondary,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(
                    Icons.build_rounded,
                    color: Colors.white,
                    size: 18,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        isEdit
                            ? 'Ticket ${_selectedJob!.ticketNo}'
                            : 'New Service Bill',
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 15.5,
                        ),
                      ),
                      Text(
                        isEdit
                            ? 'Update repair status or collect payment'
                            : '60% Service • 40% Admin split',
                        style: TextStyle(
                          fontSize: 11.5,
                          color: Colors.grey.shade600,
                        ),
                      ),
                    ],
                  ),
                ),
                if (isEdit)
                  TextButton.icon(
                    onPressed: _resetToNewTicket,
                    icon: const Icon(Icons.add_rounded, size: 17),
                    label: const Text('New'),
                  ),
              ],
            ),
          ),
          Expanded(
            child: Form(
              key: _formKey,
              child: ListView(
                padding: const EdgeInsets.all(14),
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: TextFormField(
                          controller: _customerNameCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Customer Name *',
                            isDense: true,
                          ),
                          validator: (v) => (v == null || v.trim().isEmpty)
                              ? 'Required'
                              : null,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextFormField(
                          controller: _customerPhoneCtrl,
                          keyboardType: TextInputType.phone,
                          decoration: const InputDecoration(
                            labelText: 'Phone *',
                            isDense: true,
                          ),
                          validator: (v) => (v == null || v.trim().isEmpty)
                              ? 'Required'
                              : null,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: TextFormField(
                          controller: _brandCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Device Brand *',
                            isDense: true,
                          ),
                          validator: (v) => (v == null || v.trim().isEmpty)
                              ? 'Required'
                              : null,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextFormField(
                          controller: _modelCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Model *',
                            isDense: true,
                          ),
                          validator: (v) => (v == null || v.trim().isEmpty)
                              ? 'Required'
                              : null,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  TextFormField(
                    controller: _issueCtrl,
                    maxLines: 2,
                    decoration: const InputDecoration(
                      labelText: 'Service / Repair Issue *',
                      isDense: true,
                    ),
                    validator: (v) =>
                        (v == null || v.trim().isEmpty) ? 'Required' : null,
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: TextFormField(
                          controller: _chargeCtrl,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          onChanged: (_) => setState(() {}),
                          decoration: const InputDecoration(
                            labelText: 'Service Charge (Rs.) *',
                            isDense: true,
                          ),
                          validator: (v) {
                            final val = double.tryParse(v?.trim() ?? '');
                            if (val == null || val <= 0) return 'Enter charge';
                            return null;
                          },
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextFormField(
                          controller: _advanceCtrl,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          onChanged: (_) => setState(() {}),
                          decoration: const InputDecoration(
                            labelText: 'Advance Paid (Rs.)',
                            isDense: true,
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (isEdit) ...[
                    const SizedBox(height: 10),
                    DropdownButtonFormField<RepairStatus>(
                      initialValue: _editStatus,
                      isDense: true,
                      decoration: const InputDecoration(
                        labelText: 'Repair Status',
                        isDense: true,
                      ),
                      items: RepairStatus.values
                          .map((s) => DropdownMenuItem(
                                value: s,
                                child: Text(s.label),
                              ))
                          .toList(),
                      onChanged: (v) {
                        if (v != null) setState(() => _editStatus = v);
                      },
                    ),
                  ],
                  const SizedBox(height: 10),
                  Row(
                    children: PaymentMethods.all.map((method) {
                      final selected = _paymentMethod == method;
                      return Expanded(
                        child: Padding(
                          padding: EdgeInsets.only(
                            right: method == PaymentMethods.all.last ? 0 : 6,
                          ),
                          child: InkWell(
                            onTap: () =>
                                setState(() => _paymentMethod = method),
                            borderRadius: BorderRadius.circular(10),
                            child: Container(
                              padding: const EdgeInsets.symmetric(vertical: 8),
                              decoration: BoxDecoration(
                                color: selected
                                    ? AppTheme.secondary
                                    : const Color(0xFFF8FAFC),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: selected
                                      ? AppTheme.secondary
                                      : Colors.grey.shade300,
                                ),
                              ),
                              child: Text(
                                method == PaymentMethods.bankTransfer
                                    ? 'Transfer'
                                    : method,
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: selected
                                      ? Colors.white
                                      : const Color(0xFF334155),
                                ),
                              ),
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 12),
                  // Balance Due Card
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Colors.grey.shade200),
                    ),
                    child: Column(
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text(
                              'Balance Due',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 14,
                              ),
                            ),
                            Text(
                              Formatters.currency(_isPaid ? 0 : balance),
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 16,
                                color: Color(0xFF0F172A),
                              ),
                            ),
                          ],
                        ),
                        if (_paymentMethod == PaymentMethods.cash) ...[
                          const SizedBox(height: 10),
                          Builder(
                            builder: (_) {
                              final cashGiven =
                                  double.tryParse(_cashGivenCtrl.text.trim()) ??
                                      0;
                              // New ticket with advance -> paying advance now;
                              // existing ticket -> paying remaining balance due.
                              final payableNow = (!isEdit && advance > 0)
                                  ? advance
                                  : balance;
                              final change = cashGiven > 0
                                  ? cashGiven - payableNow
                                  : 0.0;
                              return Row(
                                children: [
                                  Expanded(
                                    child: TextField(
                                      controller: _cashGivenCtrl,
                                      keyboardType:
                                          const TextInputType.numberWithOptions(
                                        decimal: true,
                                      ),
                                      onChanged: (_) => setState(() {}),
                                      decoration: const InputDecoration(
                                        labelText: 'Cash Given (Rs.)',
                                        isDense: true,
                                        prefixIcon: Icon(
                                          Icons.payments_outlined,
                                          size: 18,
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 8,
                                    ),
                                    decoration: BoxDecoration(
                                      color: cashGiven <= 0
                                          ? Colors.white
                                          : (change >= 0
                                              ? const Color(0xFFDCFCE7)
                                              : const Color(0xFFFEE2E2)),
                                      borderRadius: BorderRadius.circular(10),
                                      border: Border.all(
                                        color: cashGiven <= 0
                                            ? Colors.grey.shade300
                                            : (change >= 0
                                                ? const Color(0xFF16A34A)
                                                : AppTheme.danger),
                                      ),
                                    ),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.end,
                                      children: [
                                        Text(
                                          cashGiven > 0 && change < 0
                                              ? 'Short'
                                              : 'Balance',
                                          style: TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w600,
                                            color: cashGiven <= 0
                                                ? Colors.grey.shade600
                                                : (change >= 0
                                                    ? const Color(0xFF15803D)
                                                    : AppTheme.danger),
                                          ),
                                        ),
                                        Text(
                                          Formatters.currency(
                                            cashGiven <= 0 ? 0 : change.abs(),
                                          ),
                                          style: TextStyle(
                                            fontSize: 14,
                                            fontWeight: FontWeight.w800,
                                            color: cashGiven <= 0
                                                ? const Color(0xFF0F172A)
                                                : (change >= 0
                                                    ? const Color(0xFF15803D)
                                                    : AppTheme.danger),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              );
                            },
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: const Color(0xFFF8FAFC),
              border: Border(top: BorderSide(color: Colors.grey.shade200)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ElevatedButton.icon(
                  onPressed: _saving
                      ? null
                      : () async {
                          await _submit();
                          onDone?.call();
                        },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppTheme.primary,
                    minimumSize: const Size.fromHeight(44),
                  ),
                  icon: const Icon(Icons.save_outlined, size: 18),
                  label: Text(
                    _saving
                        ? 'Saving...'
                        : (isEdit ? 'Save Ticket' : 'Create Ticket & Print'),
                  ),
                ),
                const SizedBox(height: 8),
                ElevatedButton.icon(
                  onPressed: _saving
                      ? null
                      : () async {
                          await _submit(markDeliveredAndPaid: true);
                          onDone?.call();
                        },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppTheme.secondary,
                    minimumSize: const Size.fromHeight(44),
                  ),
                  icon: const Icon(Icons.payments_outlined, size: 18),
                  label: const Text('Complete & Mark Paid'),
                ),
                if (isEdit && widget.allowDelete) ...[
                  const SizedBox(height: 6),
                  TextButton.icon(
                    onPressed: _saving ? null : _deleteSelected,
                    style:
                        TextButton.styleFrom(foregroundColor: AppTheme.danger),
                    icon: const Icon(Icons.delete_outline, size: 18),
                    label: const Text('Delete Ticket'),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ServiceTicketCard extends StatelessWidget {
  final RepairJob job;
  final bool isSelected;
  final VoidCallback onTap;
  final VoidCallback onPrint;

  const _ServiceTicketCard({
    required this.job,
    required this.isSelected,
    required this.onTap,
    required this.onPrint,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isSelected ? AppTheme.secondary : Colors.grey.shade200,
          width: isSelected ? 1.8 : 1,
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0F172A).withValues(alpha: 0.04),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.all(13),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      job.ticketNo,
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 13,
                        color: AppTheme.primary,
                      ),
                    ),
                  ),
                  StatusBadge.fromRepairStatus(job.status),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                '${job.deviceBrand} ${job.deviceModel}',
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 14.5,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 2),
              Text(
                '${job.customerName} • ${job.customerPhone}',
                style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 4),
              Text(
                job.issueDescription,
                style: TextStyle(fontSize: 12, color: Colors.grey.shade700),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              const Spacer(),
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          Formatters.currency(job.effectiveTotal),
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 14.5,
                            color: Color(0xFF0F172A),
                          ),
                        ),
                        Text(
                          job.isPaid
                              ? 'Paid • ${job.paymentMethod}'
                              : 'Balance Due: ${Formatters.currency(job.balanceDue)}',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: job.isPaid
                                ? const Color(0xFF15803D)
                                : AppTheme.accent,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Print receipt',
                    icon: const Icon(Icons.print_outlined, size: 19),
                    onPressed: onPrint,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
