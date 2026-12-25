import 'package:barcode_widget/barcode_widget.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/confirm_dialogs.dart';
import '../../core/utils/formatters.dart';
import '../../models/product.dart';
import '../../models/stock_batch.dart';
import '../../services/firestore_service.dart';
import '../../widgets/barcode_print_dialog.dart';
import '../../widgets/status_badge.dart';

class InventoryScreen extends StatefulWidget {
  const InventoryScreen({super.key});

  @override
  State<InventoryScreen> createState() => _InventoryScreenState();
}

class _InventoryScreenState extends State<InventoryScreen> {
  final _searchCtrl = TextEditingController();
  String _categoryFilter = 'All';
  bool _lowStockOnly = false;

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _openProductForm([Product? existing]) async {
    final firestore = context.read<FirestoreService>();
    final createdProduct = await showDialog<Product?>(
      context: context,
      builder: (_) => _ProductFormDialog(
        existing: existing,
        onSave: (product) async {
          if (existing == null) {
            await firestore.addProduct(product);
          } else {
            await firestore.updateProduct(product);
          }
        },
        onDelete: existing == null
            ? null
            : () => firestore.deleteProduct(existing.id),
      ),
    );

    if (createdProduct != null && mounted) {
      await showDialog<void>(
        context: context,
        builder: (_) => BarcodePrintDialog(
          productName: createdProduct.name,
          barcodeData: createdProduct.sku,
          price: createdProduct.price,
        ),
      );
    }
  }

  Future<void> _openBatchesDialog(Product product) async {
    await showDialog<void>(
      context: context,
      builder: (_) => _ProductBatchesDialog(product: product),
    );
  }

  @override
  Widget build(BuildContext context) {
    final firestore = context.read<FirestoreService>();
    final categories = ['All', ...ProductCategories.all];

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
                    final compact = constraints.maxWidth < 580;
                    final searchField = TextField(
                      controller: _searchCtrl,
                      onChanged: (_) => setState(() {}),
                      decoration: const InputDecoration(
                        hintText: 'Search inventory by name, SKU, or brand...',
                        prefixIcon: Icon(Icons.search),
                      ),
                    );
                    final controls = Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        FilterChip(
                          label: const Text('Low Stock'),
                          selected: _lowStockOnly,
                          onSelected: (v) => setState(() => _lowStockOnly = v),
                        ),
                        ElevatedButton.icon(
                          onPressed: () => _openProductForm(),
                          icon: const Icon(Icons.add),
                          label: const Text('Add Product'),
                        ),
                      ],
                    );
                    if (compact) {
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          searchField,
                          const SizedBox(height: 8),
                          controls,
                        ],
                      );
                    }
                    return Row(
                      children: [
                        Expanded(child: searchField),
                        const SizedBox(width: 12),
                        controls,
                      ],
                    );
                  },
                ),
                const SizedBox(height: 10),
                SizedBox(
                  height: 36,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: categories.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 8),
                    itemBuilder: (context, index) {
                      final cat = categories[index];
                      return ChoiceChip(
                        label: Text(cat),
                        selected: _categoryFilter == cat,
                        onSelected: (_) =>
                            setState(() => _categoryFilter = cat),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: StreamBuilder<List<Product>>(
              stream: firestore.watchProducts(),
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (snapshot.hasError) {
                  return Center(child: Text('Error: ${snapshot.error}'));
                }

                final all = snapshot.data ?? [];
                final q = _searchCtrl.text.trim().toLowerCase();
                final filtered = all.where((p) {
                  final matchCat =
                      _categoryFilter == 'All' || p.category == _categoryFilter;
                  final matchLow = !_lowStockOnly || p.isLowStock;
                  final matchQuery = q.isEmpty ||
                      p.name.toLowerCase().contains(q) ||
                      p.sku.toLowerCase().contains(q) ||
                      p.brand.toLowerCase().contains(q);
                  return matchCat && matchLow && matchQuery;
                }).toList();

                if (filtered.isEmpty) {
                  return Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.inventory_2_outlined,
                            size: 56, color: Colors.grey.shade400),
                        const SizedBox(height: 12),
                        Text(
                          'No products found. Tap "Add Product" to stock your shop.',
                          style: TextStyle(color: Colors.grey.shade600),
                        ),
                      ],
                    ),
                  );
                }

                return ListView.separated(
                  padding: const EdgeInsets.all(16),
                  itemCount: filtered.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 8),
                  itemBuilder: (context, index) {
                    final p = filtered[index];
                    return _InventoryProductCard(
                      product: p,
                      onOpenBatches: () => _openBatchesDialog(p),
                      onEdit: () => _openProductForm(p),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _InventoryProductCard extends StatelessWidget {
  final Product product;
  final VoidCallback onOpenBatches;
  final VoidCallback onEdit;

  const _InventoryProductCard({
    required this.product,
    required this.onOpenBatches,
    required this.onEdit,
  });

  @override
  Widget build(BuildContext context) {
    final p = product;
    final firestore = context.read<FirestoreService>();

    return Card(
      clipBehavior: Clip.antiAlias,
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          tilePadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
          childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          title: Row(
            children: [
              Expanded(
                child: Text(
                  p.name,
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
              if (!p.isActive)
                const StatusBadge(
                  label: 'Hidden',
                  color: Colors.grey,
                ),
            ],
          ),
          subtitle: Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${p.category}'
                  '${p.brand.isNotEmpty ? " • ${p.brand}" : ""}'
                  '${p.sku.isNotEmpty ? " • SKU: ${p.sku}" : ""}'
                  '\nSell: ${Formatters.currency(p.price)}'
                  '${p.hasDiscount ? " (Disc: -${Formatters.currency(p.discount)})" : ""}'
                  ' • Cost: ${Formatters.currency(p.costPrice)}'
                  '${p.warrantyPeriod.isNotEmpty ? " • Warranty: ${p.warrantyPeriod}" : ""}',
                ),
                if (MediaQuery.of(context).size.width < 640) ...[
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      StatusBadge(
                        label: 'Qty: ${p.stockQty}',
                        color: p.isOutOfStock
                            ? AppTheme.danger
                            : p.isLowStock
                                ? AppTheme.accent
                                : AppTheme.success,
                      ),
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        tooltip: 'Stock batches (Add batch)',
                        icon: const Icon(Icons.layers_outlined, size: 20),
                        onPressed: onOpenBatches,
                      ),
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        tooltip: 'Print barcode',
                        icon: const Icon(Icons.qr_code_2_rounded, size: 20),
                        onPressed: p.sku.trim().isEmpty
                            ? null
                            : () => showDialog<void>(
                                  context: context,
                                  builder: (_) => BarcodePrintDialog(
                                    productName: p.name,
                                    barcodeData: p.sku.trim(),
                                    price: p.price,
                                  ),
                                ),
                      ),
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        tooltip: 'Edit product',
                        icon: const Icon(Icons.edit_outlined, size: 20),
                        onPressed: onEdit,
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          trailing: MediaQuery.of(context).size.width < 640
              ? const Icon(Icons.expand_more_rounded)
              : Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    StatusBadge(
                      label: 'Qty: ${p.stockQty}',
                      color: p.isOutOfStock
                          ? AppTheme.danger
                          : p.isLowStock
                              ? AppTheme.accent
                              : AppTheme.success,
                    ),
                    const SizedBox(width: 6),
                    IconButton(
                      tooltip: 'Stock batches (Add batch)',
                      icon: const Icon(Icons.layers_outlined),
                      onPressed: onOpenBatches,
                    ),
                    IconButton(
                      tooltip: 'Print barcode',
                      icon: const Icon(Icons.qr_code_2_rounded),
                      onPressed: p.sku.trim().isEmpty
                          ? null
                          : () => showDialog<void>(
                                context: context,
                                builder: (_) => BarcodePrintDialog(
                                  productName: p.name,
                                  barcodeData: p.sku.trim(),
                                  price: p.price,
                                ),
                              ),
                    ),
                    IconButton(
                      tooltip: 'Edit product',
                      icon: const Icon(Icons.edit_outlined),
                      onPressed: onEdit,
                    ),
                    const Icon(Icons.expand_more_rounded),
                  ],
                ),
          children: [
            const Divider(height: 1),
            const SizedBox(height: 8),
            StreamBuilder<List<StockBatch>>(
              stream: firestore.watchProductBatches(p.id),
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Padding(
                    padding: EdgeInsets.symmetric(vertical: 12),
                    child: Center(
                      child: SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    ),
                  );
                }
                if (snapshot.hasError) {
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Text(
                      'Failed to load batches: ${snapshot.error}',
                      style: const TextStyle(color: AppTheme.danger),
                    ),
                  );
                }

                final batches = List<StockBatch>.from(snapshot.data ?? []);
                final recordedQty =
                    batches.fold<int>(0, (sum, b) => sum + b.quantity);
                final hasInitial =
                    batches.any((b) => b.batchNo == 'Initial Batch');

                // For products created before batch tracking, show remaining initial stock.
                if (!hasInitial && p.stockQty > recordedQty) {
                  batches.add(
                    StockBatch(
                      id: 'initial',
                      batchNo: 'Initial Batch',
                      quantity: p.stockQty - recordedQty,
                      costPrice: p.costPrice,
                      sellingPrice: p.price,
                      receivedAt: p.updatedAt,
                    ),
                  );
                }

                if (batches.isEmpty) {
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Row(
                      children: [
                        Text(
                          'No batches recorded yet.',
                          style: TextStyle(
                            color: Colors.grey.shade600,
                            fontSize: 13,
                          ),
                        ),
                        const Spacer(),
                        TextButton.icon(
                          onPressed: onOpenBatches,
                          icon: const Icon(Icons.add_rounded, size: 18),
                          label: const Text('Add Batch'),
                        ),
                      ],
                    ),
                  );
                }

                return Container(
                  decoration: BoxDecoration(
                    color: const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: Colors.grey.shade200),
                  ),
                  child: Column(
                    children: [
                      for (var i = 0; i < batches.length; i++) ...[
                        if (i > 0) const Divider(height: 1),
                        _buildBatchRow(context, p, batches[i]),
                      ],
                    ],
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBatchRow(
    BuildContext context,
    Product product,
    StockBatch batch,
  ) {
    final effectivePrice =
        batch.sellingPrice > 0 ? batch.sellingPrice : product.price;
    final barcodeValue = product.sku.trim().isNotEmpty
        ? product.sku.trim()
        : (batch.batchNo.trim().isNotEmpty ? batch.batchNo.trim() : product.id);
    final isInitial = batch.batchNo == 'Initial Batch';

    return ListTile(
      dense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
      leading: Icon(
        isInitial ? Icons.inventory_2_outlined : Icons.layers_outlined,
        size: 19,
        color: isInitial ? AppTheme.secondary : AppTheme.primary,
      ),
      title: Text(
        batch.batchNo.isNotEmpty ? batch.batchNo : 'Stock Batch',
        style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5),
      ),
      subtitle: Text(
        '${Formatters.dateTime(batch.receivedAt)}'
        '${batch.supplier.isNotEmpty ? " • ${batch.supplier}" : ""}'
        ' • Cost: ${Formatters.currency(batch.costPrice)}'
        ' • Sell: ${Formatters.currency(effectivePrice)}',
        style: const TextStyle(fontSize: 12),
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          StatusBadge(
            label: '+${batch.quantity}',
            color: AppTheme.success,
          ),
          const SizedBox(width: 6),
          IconButton(
            tooltip: 'Print barcodes for this batch',
            icon: const Icon(Icons.qr_code_2_rounded, size: 20),
            onPressed: () => showDialog<void>(
              context: context,
              builder: (_) => BarcodePrintDialog(
                productName: product.name,
                barcodeData: barcodeValue,
                price: effectivePrice,
                initialCopies: batch.quantity,
              ),
            ),
          ),
        ],
      ),
      onTap: () => showDialog<void>(
        context: context,
        builder: (_) => _BatchDetailsDialog(
          product: product,
          batch: batch,
        ),
      ),
    );
  }
}

class _ProductFormDialog extends StatefulWidget {
  final Product? existing;
  final Future<void> Function(Product product) onSave;
  final Future<void> Function()? onDelete;

  const _ProductFormDialog({
    this.existing,
    required this.onSave,
    this.onDelete,
  });

  @override
  State<_ProductFormDialog> createState() => _ProductFormDialogState();
}

class _ProductFormDialogState extends State<_ProductFormDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameCtrl;
  late final TextEditingController _skuCtrl;
  late final TextEditingController _brandCtrl;
  late final TextEditingController _priceCtrl;
  late final TextEditingController _costCtrl;
  late final TextEditingController _discountCtrl;
  late final TextEditingController _warrantyCtrl;
  late final TextEditingController _stockCtrl;
  late final TextEditingController _lowStockCtrl;
  late String _category;
  late bool _isActive;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _nameCtrl = TextEditingController(text: e?.name ?? '');
    _skuCtrl = TextEditingController(text: e?.sku ?? '');
    _brandCtrl = TextEditingController(text: e?.brand ?? '');
    _priceCtrl = TextEditingController(
      text: e != null ? e.price.toStringAsFixed(0) : '',
    );
    _costCtrl = TextEditingController(
      text: e != null ? e.costPrice.toStringAsFixed(0) : '0',
    );
    _discountCtrl = TextEditingController(
      text: e != null && e.discount > 0 ? e.discount.toStringAsFixed(0) : '0',
    );
    _warrantyCtrl = TextEditingController(text: e?.warrantyPeriod ?? '');
    _stockCtrl = TextEditingController(text: '${e?.stockQty ?? 10}');
    _lowStockCtrl = TextEditingController(text: '${e?.lowStockThreshold ?? 5}');
    _category = e?.category ?? ProductCategories.all.first;
    _isActive = e?.isActive ?? true;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _skuCtrl.dispose();
    _brandCtrl.dispose();
    _priceCtrl.dispose();
    _costCtrl.dispose();
    _discountCtrl.dispose();
    _warrantyCtrl.dispose();
    _stockCtrl.dispose();
    _lowStockCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      final isNew = widget.existing == null;
      final rawSku = _skuCtrl.text.trim();
      final sku = (isNew && rawSku.isEmpty)
          ? generateProductBarcode()
          : rawSku;

      final product = Product(
        id: widget.existing?.id ?? '',
        name: _nameCtrl.text.trim(),
        sku: sku,
        category: _category,
        brand: _brandCtrl.text.trim(),
        price: double.tryParse(_priceCtrl.text.trim()) ?? 0,
        costPrice: double.tryParse(_costCtrl.text.trim()) ?? 0,
        discount: (double.tryParse(_discountCtrl.text.trim()) ?? 0)
            .clamp(0, double.infinity)
            .toDouble(),
        warrantyPeriod: _warrantyCtrl.text.trim(),
        stockQty: int.tryParse(_stockCtrl.text.trim()) ?? 0,
        lowStockThreshold: int.tryParse(_lowStockCtrl.text.trim()) ?? 5,
        isActive: _isActive,
        updatedAt: DateTime.now(),
      );
      await widget.onSave(product);
      if (mounted) Navigator.of(context).pop(isNew ? product : null);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to save product: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isEdit = widget.existing != null;
    return AlertDialog(
      title: Text(isEdit ? 'Edit Product' : 'Add Accessory Product'),
      content: SizedBox(
        width: 480,
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: _nameCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Product Name *',
                    hintText: 'e.g. iPhone 15 MagSafe Silicon Case',
                  ),
                  validator: (v) =>
                      (v == null || v.trim().isEmpty) ? 'Required' : null,
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: ProductCategories.all.contains(_category)
                      ? _category
                      : ProductCategories.all.last,
                  decoration: const InputDecoration(labelText: 'Category'),
                  items: ProductCategories.all
                      .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setState(() => _category = v);
                  },
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _brandCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Brand',
                          hintText: 'e.g. Anker, Spigen',
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextFormField(
                        controller: _skuCtrl,
                        decoration: const InputDecoration(
                          labelText: 'SKU / Barcode (auto if empty)',
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _priceCtrl,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: const InputDecoration(
                          labelText: 'Selling Price (Rs.) *',
                        ),
                        validator: (v) {
                          final val = double.tryParse(v ?? '');
                          if (val == null || val <= 0) return 'Enter price';
                          return null;
                        },
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextFormField(
                        controller: _costCtrl,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: const InputDecoration(
                          labelText: 'Cost Price (Rs.)',
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _discountCtrl,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: const InputDecoration(
                          labelText: 'Product Discount (Rs.)',
                          hintText: '0',
                        ),
                        validator: (v) {
                          final disc = double.tryParse(v ?? '') ?? 0;
                          final price =
                              double.tryParse(_priceCtrl.text.trim()) ?? 0;
                          if (disc < 0) return 'Invalid';
                          if (price > 0 && disc > price) {
                            return 'Exceeds price';
                          }
                          return null;
                        },
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextFormField(
                        controller: _warrantyCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Warranty Period',
                          hintText: 'e.g. 6 Months, 1 Year',
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: ['No Warranty', '3 Months', '6 Months', '1 Year']
                        .map(
                          (preset) => ActionChip(
                            label: Text(
                              preset,
                              style: const TextStyle(fontSize: 11.5),
                            ),
                            visualDensity: VisualDensity.compact,
                            onPressed: () {
                              _warrantyCtrl.text =
                                  preset == 'No Warranty' ? '' : preset;
                            },
                          ),
                        )
                        .toList(),
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _stockCtrl,
                        keyboardType: TextInputType.number,
                        decoration:
                            const InputDecoration(labelText: 'Stock Quantity *'),
                        validator: (v) {
                          final val = int.tryParse(v ?? '');
                          if (val == null || val < 0) return 'Invalid qty';
                          return null;
                        },
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextFormField(
                        controller: _lowStockCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Low Stock Alert At',
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Active (visible in Cashier POS)'),
                  value: _isActive,
                  onChanged: (v) => setState(() => _isActive = v),
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        if (widget.onDelete != null)
          TextButton(
            onPressed: _saving
                ? null
                : () async {
                    final confirmed = await confirmDeleteTwice(
                      context,
                      itemName: widget.existing?.name ?? 'this product',
                      itemType: 'Product',
                    );
                    if (!confirmed) return;
                    await widget.onDelete!();
                    if (context.mounted) Navigator.of(context).pop();
                  },
            style: TextButton.styleFrom(foregroundColor: AppTheme.danger),
            child: const Text('Delete'),
          ),
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: _saving ? null : _submit,
          child: Text(_saving ? 'Saving...' : (isEdit ? 'Save' : 'Add Product')),
        ),
      ],
    );
  }
}

class _ProductBatchesDialog extends StatefulWidget {
  final Product product;

  const _ProductBatchesDialog({required this.product});

  @override
  State<_ProductBatchesDialog> createState() => _ProductBatchesDialogState();
}

class _ProductBatchesDialogState extends State<_ProductBatchesDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _batchNoCtrl;
  final _qtyCtrl = TextEditingController();
  late final TextEditingController _costCtrl;
  late final TextEditingController _sellingPriceCtrl;
  final _supplierCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _batchNoCtrl = TextEditingController(text: _defaultBatchNo());
    _costCtrl = TextEditingController(
      text: widget.product.costPrice.toStringAsFixed(0),
    );
    _sellingPriceCtrl = TextEditingController(
      text: widget.product.price.toStringAsFixed(0),
    );
  }

  String _defaultBatchNo() {
    final now = DateTime.now();
    final tail = '${now.millisecondsSinceEpoch}'.substring(8);
    return 'B-${now.year}${now.month.toString().padLeft(2, '0')}${now.day.toString().padLeft(2, '0')}-$tail';
  }

  @override
  void dispose() {
    _batchNoCtrl.dispose();
    _qtyCtrl.dispose();
    _costCtrl.dispose();
    _sellingPriceCtrl.dispose();
    _supplierCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  Future<void> _addBatch() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      final firestore = context.read<FirestoreService>();
      final qty = int.parse(_qtyCtrl.text.trim());
      final cost = double.tryParse(_costCtrl.text.trim()) ?? widget.product.costPrice;
      final sellingPrice =
          double.tryParse(_sellingPriceCtrl.text.trim()) ?? widget.product.price;

      final batch = StockBatch(
        id: '',
        batchNo: _batchNoCtrl.text.trim().isEmpty
            ? _defaultBatchNo()
            : _batchNoCtrl.text.trim(),
        quantity: qty,
        costPrice: cost,
        sellingPrice: sellingPrice,
        supplier: _supplierCtrl.text.trim(),
        notes: _notesCtrl.text.trim(),
        receivedAt: DateTime.now(),
      );

      await firestore.addStockBatch(widget.product, batch);

      if (mounted) {
        _qtyCtrl.clear();
        _supplierCtrl.clear();
        _notesCtrl.clear();
        _batchNoCtrl.text = _defaultBatchNo();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Added batch (+$qty) to ${widget.product.name}.')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to add batch: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final firestore = context.read<FirestoreService>();

    return AlertDialog(
      title: Row(
        children: [
          const Icon(Icons.layers_outlined, color: AppTheme.primary),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Batches • ${widget.product.name}',
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
      content: SizedBox(
        width: 540,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Add Batch Form
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.grey.shade200),
                ),
                child: Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Text(
                        'Add New Stock Batch',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            flex: 3,
                            child: TextFormField(
                              controller: _batchNoCtrl,
                              decoration: const InputDecoration(
                                labelText: 'Batch No.',
                                isDense: true,
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            flex: 2,
                            child: TextFormField(
                              controller: _qtyCtrl,
                              keyboardType: TextInputType.number,
                              decoration: const InputDecoration(
                                labelText: 'Quantity *',
                                isDense: true,
                              ),
                              validator: (v) {
                                final val = int.tryParse(v?.trim() ?? '');
                                if (val == null || val <= 0) return 'Enter qty';
                                return null;
                              },
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: TextFormField(
                              controller: _costCtrl,
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                decimal: true,
                              ),
                              decoration: const InputDecoration(
                                labelText: 'Cost Price (Rs.)',
                                isDense: true,
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: TextFormField(
                              controller: _sellingPriceCtrl,
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                decimal: true,
                              ),
                              decoration: const InputDecoration(
                                labelText: 'Selling Price (Rs.) *',
                                isDense: true,
                              ),
                              validator: (v) {
                                final val = double.tryParse(v?.trim() ?? '');
                                if (val == null || val <= 0) {
                                  return 'Enter price';
                                }
                                return null;
                              },
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: TextFormField(
                              controller: _supplierCtrl,
                              decoration: const InputDecoration(
                                labelText: 'Supplier (optional)',
                                isDense: true,
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: TextFormField(
                              controller: _notesCtrl,
                              decoration: const InputDecoration(
                                labelText: 'Notes (optional)',
                                isDense: true,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Align(
                        alignment: Alignment.centerRight,
                        child: ElevatedButton.icon(
                          onPressed: _saving ? null : _addBatch,
                          icon: const Icon(Icons.add_rounded, size: 18),
                          label: Text(_saving ? 'Adding...' : 'Add Batch'),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              const Text(
                'Batch History',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
              ),
              const SizedBox(height: 8),
              SizedBox(
                height: 220,
                child: StreamBuilder<List<StockBatch>>(
                  stream: firestore.watchProductBatches(widget.product.id),
                  builder: (context, snapshot) {
                    if (snapshot.connectionState == ConnectionState.waiting) {
                      return const Center(child: CircularProgressIndicator());
                    }
                    if (snapshot.hasError) {
                      return Center(
                        child: Text('Error: ${snapshot.error}'),
                      );
                    }
                    final batches = snapshot.data ?? [];
                    if (batches.isEmpty) {
                      return Center(
                        child: Text(
                          'No batches recorded yet.',
                          style: TextStyle(color: Colors.grey.shade600),
                        ),
                      );
                    }
                    return ListView.separated(
                      itemCount: batches.length,
                      separatorBuilder: (_, __) => const Divider(height: 1),
                      itemBuilder: (context, index) {
                        final b = batches[index];
                        return ListTile(
                          dense: true,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 4,
                            vertical: 2,
                          ),
                          title: Text(
                            b.batchNo.isNotEmpty ? b.batchNo : 'Stock Batch',
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                          subtitle: Text(
                            '${Formatters.dateTime(b.receivedAt)}'
                            '${b.supplier.isNotEmpty ? " • ${b.supplier}" : ""}'
                            '\nCost: ${Formatters.currency(b.costPrice)}'
                            '${b.sellingPrice > 0 ? " • Sell: ${Formatters.currency(b.sellingPrice)}" : ""}',
                          ),
                          isThreeLine: true,
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              StatusBadge(
                                label: '+${b.quantity}',
                                color: AppTheme.success,
                              ),
                              const SizedBox(width: 6),
                              Icon(
                                Icons.chevron_right_rounded,
                                color: Colors.grey.shade500,
                              ),
                            ],
                          ),
                          onTap: () => showDialog<void>(
                            context: context,
                            builder: (_) => _BatchDetailsDialog(
                              product: widget.product,
                              batch: b,
                            ),
                          ),
                        );
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Close'),
        ),
      ],
    );
  }
}

class _BatchDetailsDialog extends StatelessWidget {
  final Product product;
  final StockBatch batch;

  const _BatchDetailsDialog({
    required this.product,
    required this.batch,
  });

  @override
  Widget build(BuildContext context) {
    final effectivePrice =
        batch.sellingPrice > 0 ? batch.sellingPrice : product.price;
    final barcodeValue = product.sku.trim().isNotEmpty
        ? product.sku.trim()
        : (batch.batchNo.trim().isNotEmpty ? batch.batchNo.trim() : product.id);

    return AlertDialog(
      title: Row(
        children: [
          const Icon(Icons.receipt_long_rounded, color: AppTheme.primary),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              batch.batchNo.isNotEmpty ? batch.batchNo : 'Batch Details',
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.grey.shade200),
                ),
                child: Column(
                  children: [
                    _detailRow('Product', product.name),
                    _detailRow(
                      'Batch No.',
                      batch.batchNo.isNotEmpty ? batch.batchNo : '—',
                    ),
                    _detailRow(
                      'Received At',
                      Formatters.dateTime(batch.receivedAt),
                    ),
                    _detailRow('Quantity Added', '+${batch.quantity}'),
                    _detailRow(
                      'Cost Price',
                      Formatters.currency(batch.costPrice),
                    ),
                    _detailRow(
                      'Selling Price',
                      Formatters.currency(effectivePrice),
                    ),
                    if (batch.supplier.isNotEmpty)
                      _detailRow('Supplier', batch.supplier),
                    if (batch.notes.isNotEmpty)
                      _detailRow('Notes', batch.notes),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.grey.shade300),
                ),
                child: Column(
                  children: [
                    Text(
                      product.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 13.5,
                      ),
                    ),
                    if (effectivePrice > 0) ...[
                      const SizedBox(height: 2),
                      Text(
                        Formatters.currency(effectivePrice),
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 13,
                          color: AppTheme.primary,
                        ),
                      ),
                    ],
                    const SizedBox(height: 8),
                    BarcodeWidget(
                      barcode: Barcode.code128(),
                      data: barcodeValue,
                      width: 240,
                      height: 58,
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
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
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Close'),
        ),
        ElevatedButton.icon(
          onPressed: () => showDialog<void>(
            context: context,
            builder: (_) => BarcodePrintDialog(
              productName: product.name,
              barcodeData: barcodeValue,
              price: effectivePrice,
              initialCopies: batch.quantity,
            ),
          ),
          icon: const Icon(Icons.print_rounded, size: 18),
          label: const Text('Print Barcodes'),
        ),
      ],
    );
  }

  Widget _detailRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 115,
            child: Text(
              label,
              style: TextStyle(
                color: Colors.grey.shade600,
                fontSize: 13,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: Color(0xFF0F172A),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
