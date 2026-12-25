import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/theme/app_theme.dart';
import '../core/utils/formatters.dart';
import '../models/sale.dart';
import '../providers/auth_provider.dart';
import '../services/firestore_service.dart';

class SaleReturnDialog extends StatefulWidget {
  final Sale sale;

  const SaleReturnDialog({super.key, required this.sale});

  @override
  State<SaleReturnDialog> createState() => _SaleReturnDialogState();
}

class _SaleReturnDialogState extends State<SaleReturnDialog> {
  final Map<String, int> _returnQty = {};
  final Map<String, ReturnCondition> _condition = {};
  final _noteCtrl = TextEditingController();
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    for (final item in widget.sale.items) {
      _returnQty[item.productId] = 0;
      _condition[item.productId] = ReturnCondition.good;
    }
  }

  @override
  void dispose() {
    _noteCtrl.dispose();
    super.dispose();
  }

  double _netUnitPrice(SaleItem item) {
    return (item.unitPrice - item.itemDiscount).clamp(0, double.infinity);
  }

  int get _selectedTotalUnits =>
      _returnQty.values.fold<int>(0, (sum, q) => sum + q);

  double get _totalRefund {
    double total = 0;
    for (final item in widget.sale.items) {
      final q = _returnQty[item.productId] ?? 0;
      if (q > 0) {
        total += _netUnitPrice(item) * q;
      }
    }
    return total;
  }

  Future<void> _submit() async {
    if (_selectedTotalUnits <= 0) return;
    setState(() => _submitting = true);
    try {
      final firestore = context.read<FirestoreService>();
      final user = context.read<AuthProvider>().user;
      final now = DateTime.now();
      final note = _noteCtrl.text.trim();

      final records = <SaleReturnRecord>[];
      for (final item in widget.sale.items) {
        final q = _returnQty[item.productId] ?? 0;
        if (q <= 0) continue;
        final cond = _condition[item.productId] ?? ReturnCondition.good;
        final unitNet = _netUnitPrice(item);
        records.add(
          SaleReturnRecord(
            productId: item.productId,
            productName: item.productName,
            sku: item.sku,
            unitPrice: unitNet,
            quantity: q,
            condition: cond,
            refundAmount: unitNet * q,
            note: note,
            returnedByName: user?.name ?? 'Cashier',
            returnedAt: now,
          ),
        );
      }

      final updated = await firestore.processSaleReturn(
        sale: widget.sale,
        newReturns: records,
      );

      final restocked = records
          .where((r) => r.condition.restockInventory)
          .fold<int>(0, (s, r) => s + r.quantity);
      final nonRestocked = records
          .where((r) => !r.condition.restockInventory)
          .fold<int>(0, (s, r) => s + r.quantity);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Return saved (${Formatters.currency(_totalRefund)}). '
              'Restocked: $restocked • Damaged/Expired (not restocked): $nonRestocked',
            ),
          ),
        );
        Navigator.of(context).pop(updated);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Return failed: $e'),
            backgroundColor: AppTheme.danger,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final sale = widget.sale;

    return AlertDialog(
      title: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: AppTheme.accent.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(
              Icons.assignment_return_rounded,
              color: AppTheme.accent,
              size: 20,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Return Items',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17),
                ),
                Text(
                  'Invoice: ${sale.invoiceNo} • ${Formatters.dateTime(sale.createdAt)}',
                  style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                ),
              ],
            ),
          ),
        ],
      ),
      content: SizedBox(
        width: 520,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              ...sale.items.map((item) {
                final alreadyReturned = sale.returnedQtyFor(item.productId);
                final remaining = (item.quantity - alreadyReturned).clamp(0, item.quantity);
                final qty = _returnQty[item.productId] ?? 0;
                final cond = _condition[item.productId] ?? ReturnCondition.good;

                return Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: qty > 0
                        ? const Color(0xFFFFFBEB)
                        : const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: qty > 0 ? AppTheme.accent : Colors.grey.shade200,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  item.productName,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 13.5,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  'Sold: ${item.quantity} • Returned: $alreadyReturned • '
                                  'Remaining: $remaining • ${Formatters.currency(_netUnitPrice(item))}/ea',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    color: Colors.grey.shade700,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (remaining == 0)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.grey.shade200,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: const Text(
                                'Fully Returned',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            )
                          else
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton(
                                  visualDensity: VisualDensity.compact,
                                  onPressed: qty <= 0
                                      ? null
                                      : () => setState(
                                            () => _returnQty[item.productId] =
                                                qty - 1,
                                          ),
                                  icon: const Icon(Icons.remove_circle_outline),
                                ),
                                SizedBox(
                                  width: 28,
                                  child: Text(
                                    '$qty',
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 15,
                                    ),
                                  ),
                                ),
                                IconButton(
                                  visualDensity: VisualDensity.compact,
                                  onPressed: qty >= remaining
                                      ? null
                                      : () => setState(
                                            () => _returnQty[item.productId] =
                                                qty + 1,
                                          ),
                                  icon: const Icon(Icons.add_circle_outline),
                                ),
                              ],
                            ),
                        ],
                      ),
                      if (qty > 0) ...[
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            ...ReturnCondition.values.map((c) {
                              final selected = cond == c;
                              final isGood = c == ReturnCondition.good;
                              return ChoiceChip(
                                label: Text(
                                  c.label,
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: selected
                                        ? FontWeight.w700
                                        : FontWeight.w500,
                                  ),
                                ),
                                selectedColor: isGood
                                    ? const Color(0xFFDCFCE7)
                                    : const Color(0xFFFEE2E2),
                                selected: selected,
                                onSelected: (_) => setState(
                                  () => _condition[item.productId] = c,
                                ),
                              );
                            }),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          cond.restockInventory
                              ? 'Good condition — will be added back to inventory stock.'
                              : 'Marked ${cond.label} — will NOT be added back to inventory.',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: cond.restockInventory
                                ? const Color(0xFF15803D)
                                : AppTheme.danger,
                          ),
                        ),
                      ],
                    ],
                  ),
                );
              }),
              const SizedBox(height: 8),
              TextField(
                controller: _noteCtrl,
                decoration: const InputDecoration(
                  labelText: 'Return Reason / Note (optional)',
                  hintText: 'e.g. Defective cable, customer exchange, expired',
                  isDense: true,
                ),
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFF0F172A),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Refund Total ($_selectedTotalUnits items)',
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      Formatters.currency(_totalRefund),
                      style: const TextStyle(
                        color: Color(0xFFFBBF24),
                        fontWeight: FontWeight.w800,
                        fontSize: 16,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _submitting ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton.icon(
          onPressed: (_submitting || _selectedTotalUnits <= 0) ? null : _submit,
          style: FilledButton.styleFrom(backgroundColor: AppTheme.accent),
          icon: _submitting
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : const Icon(Icons.assignment_return_rounded, size: 18),
          label: Text(_submitting ? 'Processing...' : 'Confirm Return'),
        ),
      ],
    );
  }
}
