import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../models/customer.dart';
import '../../services/firestore_service.dart';

class CustomersScreen extends StatefulWidget {
  const CustomersScreen({super.key});

  @override
  State<CustomersScreen> createState() => _CustomersScreenState();
}

class _CustomersScreenState extends State<CustomersScreen> {
  final _searchCtrl = TextEditingController();

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _openCustomerDialog(
    BuildContext context, {
    Customer? existing,
  }) async {
    final phoneCtrl = TextEditingController(text: existing?.phone ?? '');
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final notesCtrl = TextEditingController(text: existing?.notes ?? '');
    final firestore = context.read<FirestoreService>();
    final formKey = GlobalKey<FormState>();
    bool saving = false;

    await showDialog<void>(
      context: context,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Row(
            children: [
              Icon(
                existing == null
                    ? Icons.person_add_alt_1_rounded
                    : Icons.edit_rounded,
                color: AppTheme.primary,
              ),
              const SizedBox(width: 10),
              Text(existing == null ? 'Add Customer' : 'Edit Customer'),
            ],
          ),
          content: SizedBox(
            width: 400,
            child: Form(
              key: formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextFormField(
                    controller: phoneCtrl,
                    enabled: existing == null,
                    keyboardType: TextInputType.phone,
                    decoration: InputDecoration(
                      labelText: 'Phone Number (Unique ID) *',
                      hintText: 'e.g. 0713892928',
                      prefixIcon: const Icon(Icons.phone_outlined),
                      suffixIcon: existing == null
                          ? IconButton(
                              tooltip: 'Check existing phone',
                              icon: const Icon(Icons.search_rounded),
                              onPressed: () async {
                                final found = await firestore
                                    .findCustomerByPhone(phoneCtrl.text);
                                if (found != null && ctx.mounted) {
                                  nameCtrl.text = found.name;
                                  notesCtrl.text = found.notes;
                                  ScaffoldMessenger.of(ctx).showSnackBar(
                                    SnackBar(
                                      content: Text(
                                        'Customer found: ${found.name}. Saving will update this record.',
                                      ),
                                    ),
                                  );
                                }
                              },
                            )
                          : null,
                    ),
                    validator: (v) {
                      if (Customer.normalizePhone(v ?? '').isEmpty) {
                        return 'Enter a valid phone number';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: nameCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Customer Name *',
                      hintText: 'e.g. Kasun Perera',
                      prefixIcon: Icon(Icons.person_outline),
                    ),
                    validator: (v) {
                      if ((v ?? '').trim().isEmpty) {
                        return 'Enter customer name';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: notesCtrl,
                    maxLines: 2,
                    decoration: const InputDecoration(
                      labelText: 'Notes (optional)',
                      hintText: 'Device preference, loyalty note, etc.',
                      prefixIcon: Icon(Icons.notes_rounded),
                    ),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: saving ? null : () => Navigator.of(dialogCtx).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton.icon(
              onPressed: saving
                  ? null
                  : () async {
                      if (!formKey.currentState!.validate()) return;
                      setDialogState(() => saving = true);
                      try {
                        await firestore.saveCustomer(
                          phone: phoneCtrl.text,
                          name: nameCtrl.text,
                          notes: notesCtrl.text,
                        );
                        if (dialogCtx.mounted) Navigator.of(dialogCtx).pop();
                      } catch (e) {
                        if (ctx.mounted) {
                          ScaffoldMessenger.of(ctx).showSnackBar(
                            SnackBar(
                              content: Text('Failed to save customer: $e'),
                              backgroundColor: AppTheme.danger,
                            ),
                          );
                        }
                      } finally {
                        if (ctx.mounted) setDialogState(() => saving = false);
                      }
                    },
              icon: saving
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.save_rounded, size: 18),
              label: Text(saving ? 'Saving...' : 'Save Customer'),
            ),
          ],
        ),
      ),
    );

    phoneCtrl.dispose();
    nameCtrl.dispose();
    notesCtrl.dispose();
  }

  Future<void> _confirmDelete(BuildContext context, Customer customer) async {
    final firestore = context.read<FirestoreService>();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Customer?'),
        content: Text(
          'Remove "${customer.name}" (${customer.phone}) from the customers directory?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppTheme.danger),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok == true) {
      await firestore.deleteCustomer(customer.id);
    }
  }

  @override
  Widget build(BuildContext context) {
    final firestore = context.read<FirestoreService>();

    return StreamBuilder<List<Customer>>(
      stream: firestore.watchCustomers(),
      builder: (context, snapshot) {
        final customers = snapshot.data ?? [];
        final rawQuery = _searchCtrl.text.trim().toLowerCase();
        final phoneQuery = Customer.normalizePhone(_searchCtrl.text);

        final filtered = customers.where((c) {
          if (rawQuery.isEmpty) return true;
          final matchesName = c.name.toLowerCase().contains(rawQuery);
          final matchesPhone = c.phone.toLowerCase().contains(rawQuery) ||
              (phoneQuery.isNotEmpty && c.id.contains(phoneQuery));
          return matchesName || matchesPhone;
        }).toList();

        final totalSpent = customers.fold<double>(
          0,
          (sum, c) => sum + c.totalSpent,
        );
        final repeatCount = customers
            .where((c) => (c.totalPurchases + c.totalRepairs) > 1)
            .length;

        return Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Summary Row
              Wrap(
                spacing: 14,
                runSpacing: 14,
                children: [
                  _StatCard(
                    icon: Icons.people_alt_rounded,
                    color: AppTheme.primary,
                    label: 'Total Customers',
                    value: '${customers.length}',
                  ),
                  _StatCard(
                    icon: Icons.repeat_rounded,
                    color: AppTheme.secondary,
                    label: 'Repeat Customers',
                    value: '$repeatCount',
                  ),
                  _StatCard(
                    icon: Icons.payments_rounded,
                    color: const Color(0xFF16A34A),
                    label: 'Customer Sales Total',
                    value: Formatters.currency(totalSpent),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              // Search & Add Toolbar
              LayoutBuilder(
                builder: (context, constraints) {
                  final compact = constraints.maxWidth < 540;
                  final searchField = TextField(
                    controller: _searchCtrl,
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(
                      hintText: 'Find customer by phone number or name...',
                      prefixIcon: const Icon(Icons.search_rounded),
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
                  final addBtn = FilledButton.icon(
                    onPressed: () => _openCustomerDialog(context),
                    icon: const Icon(Icons.person_add_alt_1_rounded, size: 18),
                    label: const Text('Add Customer'),
                  );
                  if (compact) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        searchField,
                        const SizedBox(height: 8),
                        addBtn,
                      ],
                    );
                  }
                  return Row(
                    children: [
                      Expanded(child: searchField),
                      const SizedBox(width: 12),
                      addBtn,
                    ],
                  );
                },
              ),
              const SizedBox(height: 16),
              // Customers List
              Expanded(
                child: Card(
                  child: snapshot.connectionState == ConnectionState.waiting
                      ? const Center(child: CircularProgressIndicator())
                      : filtered.isEmpty
                          ? Center(
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.contacts_outlined,
                                    size: 48,
                                    color: Colors.grey.shade400,
                                  ),
                                  const SizedBox(height: 10),
                                  Text(
                                    customers.isEmpty
                                        ? 'No customers saved yet'
                                        : 'No matching customer found',
                                    style: const TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    'Customers entered in POS or Repairs are saved automatically by phone number.',
                                    style: TextStyle(
                                      color: Colors.grey.shade600,
                                      fontSize: 13,
                                    ),
                                  ),
                                ],
                              ),
                            )
                          : ListView.separated(
                              padding: const EdgeInsets.all(12),
                              itemCount: filtered.length,
                              separatorBuilder: (_, __) =>
                                  const Divider(height: 1),
                              itemBuilder: (context, index) {
                                final c = filtered[index];
                                return ListTile(
                                  leading: CircleAvatar(
                                    backgroundColor:
                                        AppTheme.primary.withValues(alpha: 0.1),
                                    child: Text(
                                      c.name.isEmpty
                                          ? '?'
                                          : c.name[0].toUpperCase(),
                                      style: const TextStyle(
                                        color: AppTheme.primary,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                  title: Wrap(
                                    spacing: 8,
                                    runSpacing: 4,
                                    crossAxisAlignment:
                                        WrapCrossAlignment.center,
                                    children: [
                                      Text(
                                        c.name,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                          vertical: 2,
                                        ),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFFF1F5F9),
                                          borderRadius:
                                              BorderRadius.circular(12),
                                        ),
                                        child: Text(
                                          c.phone,
                                          style: const TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w600,
                                            color: Color(0xFF0F172A),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  subtitle: Padding(
                                    padding: const EdgeInsets.only(top: 4),
                                    child: Text(
                                      'Bills: ${c.totalPurchases}  •  Repairs: ${c.totalRepairs}  •  '
                                      'Spent: ${Formatters.currency(c.totalSpent)}  •  '
                                      'Last visit: ${Formatters.dateTime(c.lastVisitAt)}'
                                      '${c.notes.isNotEmpty ? "  •  ${c.notes}" : ""}',
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: Colors.grey.shade600,
                                      ),
                                    ),
                                  ),
                                  trailing: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      IconButton(
                                        tooltip: 'Edit',
                                        icon: const Icon(Icons.edit_outlined),
                                        onPressed: () => _openCustomerDialog(
                                          context,
                                          existing: c,
                                        ),
                                      ),
                                      IconButton(
                                        tooltip: 'Delete',
                                        icon: const Icon(
                                          Icons.delete_outline,
                                          color: AppTheme.danger,
                                        ),
                                        onPressed: () =>
                                            _confirmDelete(context, c),
                                      ),
                                    ],
                                  ),
                                );
                              },
                            ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _StatCard extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String label;
  final String value;

  const _StatCard({
    required this.icon,
    required this.color,
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 240,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: color),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.grey.shade600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      value,
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFF0F172A),
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
