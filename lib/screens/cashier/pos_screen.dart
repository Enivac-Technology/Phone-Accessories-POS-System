import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../models/product.dart';
import '../../models/sale.dart';
import '../../providers/auth_provider.dart';
import '../../providers/cart_provider.dart';
import '../../providers/settings_provider.dart';
import '../../services/cash_drawer_service.dart';
import '../../services/firestore_service.dart';
import '../../widgets/receipt_dialog.dart';

class PosScreen extends StatefulWidget {
  const PosScreen({super.key});

  @override
  State<PosScreen> createState() => _PosScreenState();
}

class _PosScreenState extends State<PosScreen> {
  final _searchCtrl = TextEditingController();
  final _discountCtrl = TextEditingController();
  final _cashGivenCtrl = TextEditingController();
  final _customerNameCtrl = TextEditingController();
  final _customerPhoneCtrl = TextEditingController();

  String _selectedCategory = 'All';
  bool _isCheckingOut = false;

  final StringBuffer _scanBuffer = StringBuffer();
  DateTime _lastScanKeyTime = DateTime.fromMillisecondsSinceEpoch(0);
  List<Product> _latestProducts = const [];
  late final Stream<List<Product>> _productsStream;

  @override
  void initState() {
    super.initState();
    _productsStream =
        context.read<FirestoreService>().watchProducts(onlyActive: true);
    HardwareKeyboard.instance.addHandler(_handleHardwareKey);
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_handleHardwareKey);
    _searchCtrl.dispose();
    _discountCtrl.dispose();
    _cashGivenCtrl.dispose();
    _customerNameCtrl.dispose();
    _customerPhoneCtrl.dispose();
    super.dispose();
  }

  bool _handleHardwareKey(KeyEvent event) {
    if (event is! KeyDownEvent || !mounted) return false;
    if (!(ModalRoute.of(context)?.isCurrent ?? true)) return false;

    // Let active text fields (search, discount, customer info, dialogs) handle typing normally.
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
        _submitBarcodeCode(context, scanned, _latestProducts);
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

  Future<void> _showItemDiscountDialog(
    BuildContext context,
    CartLine line,
  ) async {
    final ctrl = TextEditingController(
      text: line.effectiveDiscount > 0
          ? line.effectiveDiscount.toStringAsFixed(0)
          : '',
    );
    final cart = context.read<CartProvider>();
    final result = await showDialog<double>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: const Text(
          'Item Discount',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              line.product.name,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 4),
            Text(
              'Unit Price: ${Formatters.currency(line.product.price)}',
              style: TextStyle(fontSize: 12.5, color: Colors.grey.shade600),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: ctrl,
              autofocus: true,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(
                labelText: 'Discount per item (Rs.)',
                hintText: '0',
              ),
              onSubmitted: (v) {
                Navigator.of(dialogCtx).pop(double.tryParse(v.trim()) ?? 0);
              },
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              Navigator.of(dialogCtx).pop(
                double.tryParse(ctrl.text.trim()) ?? 0,
              );
            },
            child: const Text('Apply'),
          ),
        ],
      ),
    );
    ctrl.dispose();

    if (result != null && context.mounted) {
      cart.setItemDiscount(line.product.id, result);
    }
  }

  Future<void> _showQuantityDialog(BuildContext context, CartLine line) async {
    final ctrl = TextEditingController(text: '${line.quantity}');
    final cart = context.read<CartProvider>();
    final result = await showDialog<int>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: Text(
          'Set Quantity',
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              line.product.name,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 4),
            Text(
              'Available stock: ${line.product.stockQty}',
              style: TextStyle(fontSize: 12.5, color: Colors.grey.shade600),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: ctrl,
              autofocus: true,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: const InputDecoration(
                labelText: 'Quantity',
                hintText: 'Enter quantity (0 to remove)',
              ),
              onSubmitted: (v) {
                final parsed = int.tryParse(v.trim());
                Navigator.of(dialogCtx).pop(parsed);
              },
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              final parsed = int.tryParse(ctrl.text.trim());
              Navigator.of(dialogCtx).pop(parsed);
            },
            child: const Text('Apply'),
          ),
        ],
      ),
    );
    ctrl.dispose();

    if (result != null && context.mounted) {
      final err = cart.setQuantity(line.product.id, result);
      if (err != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(err), backgroundColor: AppTheme.danger),
        );
      }
    }
  }

  void _addProductToCart(BuildContext context, Product product) {
    final err = context.read<CartProvider>().addProduct(product);
    if (err != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(err),
          backgroundColor: AppTheme.danger,
        ),
      );
    }
  }

  bool _submitBarcodeCode(
    BuildContext context,
    String rawCode,
    List<Product> products,
  ) {
    final q = rawCode.trim().toLowerCase();
    if (q.isEmpty) return false;

    final exactMatch = products.where((p) => p.sku.toLowerCase() == q).toList();
    if (exactMatch.length == 1) {
      _addProductToCart(context, exactMatch.first);
      return true;
    }

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('No product found for barcode: ${rawCode.trim()}'),
        backgroundColor: AppTheme.danger,
        duration: const Duration(seconds: 2),
      ),
    );
    return false;
  }

  void _handleBarcodeSubmit(BuildContext context, List<Product> products) {
    final q = _searchCtrl.text.trim();
    if (q.isEmpty) return;

    if (_submitBarcodeCode(context, q, products)) {
      _searchCtrl.clear();
      setState(() {});
    }
  }

  Future<void> _checkout(BuildContext context) async {
    final cart = context.read<CartProvider>();
    final user = context.read<AuthProvider>().user;
    final firestore = context.read<FirestoreService>();

    if (cart.isEmpty || user == null) return;

    setState(() => _isCheckingOut = true);
    try {
      final sale = Sale(
        id: '',
        invoiceNo: FirestoreService.generateInvoiceNo(),
        items: cart.items
            .map(
              (line) => SaleItem(
                productId: line.product.id,
                productName: line.product.name,
                sku: line.product.sku,
                unitPrice: line.product.price,
                itemDiscount: line.effectiveDiscount,
                warrantyPeriod: line.product.warrantyPeriod,
                quantity: line.quantity,
              ),
            )
            .toList(),
        subtotal: cart.grossSubtotal,
        discount: cart.discount + cart.totalItemDiscounts,
        total: cart.total,
        cashGiven: cart.paymentMethod == PaymentMethods.cash
            ? cart.cashGiven
            : 0,
        balance: cart.paymentMethod == PaymentMethods.cash && cart.cashGiven > 0
            ? (cart.cashGiven - cart.total).clamp(0, double.infinity).toDouble()
            : 0,
        paymentMethod: cart.paymentMethod,
        customerName: _customerNameCtrl.text.trim(),
        customerPhone: _customerPhoneCtrl.text.trim(),
        cashierId: user.uid,
        cashierName: user.name,
        createdAt: DateTime.now(),
      );

      final savedSale = await firestore.createSale(sale);
      final settings = context.mounted ? context.read<SettingsProvider>() : null;
      if (settings != null &&
          settings.autoOpenCashDrawer &&
          sale.paymentMethod == PaymentMethods.cash) {
        CashDrawerService.openDrawer(
          printerName: settings.receiptPrinter?.name,
        );
      }
      cart.clear();
      _discountCtrl.clear();
      _cashGivenCtrl.clear();
      _customerNameCtrl.clear();
      _customerPhoneCtrl.clear();

      if (context.mounted) {
        await showDialog<void>(
          context: context,
          builder: (_) => SaleReceiptDialog(sale: savedSale),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Checkout failed: $e'),
            backgroundColor: AppTheme.danger,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isCheckingOut = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cart = context.watch<CartProvider>();
    final isWide = MediaQuery.of(context).size.width >= 960;

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: StreamBuilder<List<Product>>(
        stream: _productsStream,
        builder: (context, snapshot) {
          final allProducts = snapshot.data ?? [];
          _latestProducts = allProducts;
          final query = _searchCtrl.text.trim().toLowerCase();
          final filtered = allProducts.where((p) {
            final matchesCat =
                _selectedCategory == 'All' || p.category == _selectedCategory;
            final matchesQuery = query.isEmpty ||
                p.name.toLowerCase().contains(query) ||
                p.sku.toLowerCase().contains(query) ||
                p.brand.toLowerCase().contains(query);
            return matchesCat && matchesQuery;
          }).toList();

          return Row(
            children: [
              Expanded(
                flex: 7,
                child: Column(
                  children: [
                    _buildFilters(context, allProducts, filtered.length),
                    Expanded(
                      child: _buildProductArea(
                        context,
                        snapshot,
                        allProducts,
                        filtered,
                        cart,
                      ),
                    ),
                  ],
                ),
              ),
              if (isWide) ...[
                Container(width: 1, color: Colors.grey.shade200),
                SizedBox(
                  width: 400,
                  child: _buildCartPanel(context, cart),
                ),
              ],
            ],
          );
        },
      ),
      floatingActionButton: isWide
          ? null
          : FloatingActionButton.extended(
              backgroundColor: AppTheme.primary,
              foregroundColor: Colors.white,
              onPressed: () {
                showModalBottomSheet<void>(
                  context: context,
                  isScrollControlled: true,
                  builder: (sheetCtx) => SizedBox(
                    height: MediaQuery.of(context).size.height * 0.88,
                    child: Consumer<CartProvider>(
                      builder: (ctx, c, _) => _buildCartPanel(
                        ctx,
                        c,
                        onCheckoutSuccess: () => Navigator.of(sheetCtx).pop(),
                      ),
                    ),
                  ),
                );
              },
              icon: const Icon(Icons.shopping_cart_checkout_rounded),
              label: Text(
                'Bill (${cart.totalUnits}) • ${Formatters.currency(cart.total)}',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
    );
  }

  Widget _buildProductArea(
    BuildContext context,
    AsyncSnapshot<List<Product>> snapshot,
    List<Product> allProducts,
    List<Product> filtered,
    CartProvider cart,
  ) {
    if (snapshot.connectionState == ConnectionState.waiting) {
      return const Center(child: CircularProgressIndicator());
    }
    if (snapshot.hasError) {
      return Center(
        child: Text(
          'Error loading products: ${snapshot.error}',
          style: const TextStyle(color: AppTheme.danger),
        ),
      );
    }
    if (filtered.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(22),
              decoration: BoxDecoration(
                color: AppTheme.primary.withValues(alpha: 0.06),
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.inventory_2_outlined,
                size: 48,
                color: AppTheme.primary.withValues(alpha: 0.6),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              allProducts.isEmpty
                  ? 'No products added yet'
                  : 'No matching products found',
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: Color(0xFF0F172A),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              allProducts.isEmpty
                  ? 'Ask an Admin to add accessories to Inventory.'
                  : 'Try another search term or switch category.',
              style: TextStyle(color: Colors.grey.shade600, fontSize: 13.5),
            ),
          ],
        ),
      );
    }

    final qtyInCart = <String, int>{
      for (final line in cart.items) line.product.id: line.quantity,
    };

    return LayoutBuilder(
      builder: (context, constraints) {
        final crossAxisCount = constraints.maxWidth >= 920
            ? 4
            : constraints.maxWidth >= 620
                ? 3
                : 2;
        return GridView.builder(
          padding: const EdgeInsets.all(16),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: crossAxisCount,
            mainAxisExtent: 232,
            crossAxisSpacing: 12,
            mainAxisSpacing: 12,
          ),
          itemCount: filtered.length,
          itemBuilder: (context, index) {
            final p = filtered[index];
            return _ProductCard(
              product: p,
              inCartQty: qtyInCart[p.id] ?? 0,
              onTap: () => _addProductToCart(context, p),
            );
          },
        );
      },
    );
  }

  Widget _buildFilters(
    BuildContext context,
    List<Product> allProducts,
    int visibleCount,
  ) {
    final categories = ['All', ...ProductCategories.all];
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border(
          bottom: BorderSide(color: Colors.grey.shade200),
        ),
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
                  onSubmitted: (_) => _handleBarcodeSubmit(context, allProducts),
                  decoration: InputDecoration(
                    hintText:
                        'Scan barcode or search by name, SKU, or brand...',
                    hintStyle: TextStyle(color: Colors.grey.shade400),
                    filled: true,
                    fillColor: const Color(0xFFF8FAFC),
                    prefixIcon: const Icon(
                      Icons.qr_code_scanner_rounded,
                      color: AppTheme.primary,
                      size: 20,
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
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 11,
                ),
                decoration: BoxDecoration(
                  color: AppTheme.primary.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  '$visibleCount items',
                  style: const TextStyle(
                    color: AppTheme.primary,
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
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: categories.length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (context, index) {
                final cat = categories[index];
                final selected = _selectedCategory == cat;
                return InkWell(
                  onTap: () => setState(() => _selectedCategory = cat),
                  borderRadius: BorderRadius.circular(20),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 160),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      gradient: selected
                          ? const LinearGradient(
                              colors: [AppTheme.primary, Color(0xFF2563EB)],
                            )
                          : null,
                      color: selected ? null : const Color(0xFFF1F5F9),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      cat,
                      style: TextStyle(
                        color: selected ? Colors.white : const Color(0xFF334155),
                        fontSize: 12.5,
                        fontWeight:
                            selected ? FontWeight.w700 : FontWeight.w500,
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCartPanel(
    BuildContext context,
    CartProvider cart, {
    VoidCallback? onCheckoutSuccess,
  }) {
    return Container(
      color: Colors.white,
      child: Column(
        children: [
          // Cart Header
          Container(
            padding: const EdgeInsets.fromLTRB(18, 16, 12, 14),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  AppTheme.primary.withValues(alpha: 0.06),
                  AppTheme.secondary.withValues(alpha: 0.05),
                ],
              ),
              border: Border(
                bottom: BorderSide(color: Colors.grey.shade200),
              ),
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: AppTheme.primary,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(
                    Icons.receipt_long_rounded,
                    color: Colors.white,
                    size: 18,
                  ),
                ),
                const SizedBox(width: 10),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Current Bill',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                        color: Color(0xFF0F172A),
                      ),
                    ),
                    Text(
                      '${cart.totalUnits} item${cart.totalUnits == 1 ? '' : 's'} in cart',
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.grey.shade600,
                      ),
                    ),
                  ],
                ),
                const Spacer(),
                IconButton(
                  tooltip: 'Open Cash Drawer',
                  icon: const Icon(
                    Icons.point_of_sale_rounded,
                    size: 20,
                    color: AppTheme.primary,
                  ),
                  onPressed: () async {
                    final settings = context.read<SettingsProvider>();
                    final ok = await CashDrawerService.openDrawer(
                      printerName: settings.receiptPrinter?.name,
                    );
                    if (!context.mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          ok
                              ? 'Cash drawer opened'
                              : 'Could not open cash drawer',
                        ),
                        duration: const Duration(seconds: 2),
                      ),
                    );
                  },
                ),
                if (!cart.isEmpty)
                  TextButton.icon(
                    onPressed: () {
                      cart.clear();
                      _discountCtrl.clear();
                      _cashGivenCtrl.clear();
                    },
                    icon: const Icon(Icons.delete_sweep_outlined, size: 18),
                    label: const Text('Clear'),
                    style: TextButton.styleFrom(
                      foregroundColor: AppTheme.danger,
                    ),
                  ),
              ],
            ),
          ),
          // Cart Items
          Expanded(
            child: cart.isEmpty
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(18),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF8FAFC),
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.grey.shade200),
                          ),
                          child: Icon(
                            Icons.add_shopping_cart_rounded,
                            size: 38,
                            color: Colors.grey.shade400,
                          ),
                        ),
                        const SizedBox(height: 12),
                        const Text(
                          'Bill is empty',
                          style: TextStyle(
                            fontWeight: FontWeight.w600,
                            color: Color(0xFF334155),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Tap products or scan a barcode to add',
                          style: TextStyle(
                            color: Colors.grey.shade500,
                            fontSize: 12.5,
                          ),
                        ),
                      ],
                    ),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.all(12),
                    itemCount: cart.items.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 8),
                    itemBuilder: (context, index) {
                      final line = cart.items[index];
                      return Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF8FAFC),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: Colors.grey.shade200),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    line.product.name,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w600,
                                      fontSize: 13,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  const SizedBox(height: 2),
                                  Row(
                                    children: [
                                      Flexible(
                                        child: Text(
                                          '${Formatters.currency(line.product.price)} each'
                                          '${line.product.warrantyPeriod.isNotEmpty ? " • ${line.product.warrantyPeriod}" : ""}',
                                          style: TextStyle(
                                            color: Colors.grey.shade600,
                                            fontSize: 11.5,
                                          ),
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                      const SizedBox(width: 6),
                                      InkWell(
                                        onTap: () => _showItemDiscountDialog(
                                          context,
                                          line,
                                        ),
                                        borderRadius: BorderRadius.circular(6),
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 6,
                                            vertical: 2,
                                          ),
                                          decoration: BoxDecoration(
                                            color: line.effectiveDiscount > 0
                                                ? const Color(0xFFFEE2E2)
                                                : const Color(0xFFF1F5F9),
                                            borderRadius:
                                                BorderRadius.circular(6),
                                          ),
                                          child: Text(
                                            line.effectiveDiscount > 0
                                                ? '-${Formatters.currency(line.effectiveDiscount)}'
                                                : '+ Disc',
                                            style: TextStyle(
                                              fontSize: 10.5,
                                              fontWeight: FontWeight.w700,
                                              color: line.effectiveDiscount > 0
                                                  ? AppTheme.danger
                                                  : AppTheme.primary,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              icon: const Icon(
                                Icons.remove_circle_outline,
                                size: 20,
                              ),
                              onPressed: () =>
                                  cart.decrementProduct(line.product.id),
                            ),
                            InkWell(
                              onTap: () => _showQuantityDialog(context, line),
                              borderRadius: BorderRadius.circular(6),
                              child: Container(
                                constraints: const BoxConstraints(minWidth: 34),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFF1F5F9),
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(
                                    color: Colors.grey.shade300,
                                  ),
                                ),
                                child: Text(
                                  '${line.quantity}',
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 13.5,
                                  ),
                                ),
                              ),
                            ),
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              icon: const Icon(
                                Icons.add_circle_outline,
                                size: 20,
                              ),
                              onPressed: () =>
                                  _addProductToCart(context, line.product),
                            ),
                            SizedBox(
                              width: 78,
                              child: Text(
                                Formatters.currency(
                                  line.product.price * line.quantity,
                                ),
                                textAlign: TextAlign.right,
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 13,
                                  color: AppTheme.primary,
                                ),
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
          ),
          // Checkout Footer
          Container(
            decoration: BoxDecoration(
              color: const Color(0xFFF8FAFC),
              border: Border(
                top: BorderSide(color: Colors.grey.shade200),
              ),
            ),
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _customerNameCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Customer',
                          isDense: true,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: _customerPhoneCtrl,
                        keyboardType: TextInputType.phone,
                        onChanged: (v) async {
                          final digits = v.replaceAll(RegExp(r'[^0-9]'), '');
                          if (digits.length >= 9) {
                            final found = await context
                                .read<FirestoreService>()
                                .findCustomerByPhone(digits);
                            if (found != null &&
                                mounted &&
                                _customerNameCtrl.text.trim().isEmpty) {
                              _customerNameCtrl.text = found.name;
                            }
                          }
                        },
                        decoration: const InputDecoration(
                          labelText: 'Phone',
                          isDense: true,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    SizedBox(
                      width: 105,
                      child: TextField(
                        controller: _discountCtrl,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        onChanged: (v) {
                          final val = double.tryParse(v) ?? 0;
                          cart.setDiscount(val);
                        },
                        decoration: const InputDecoration(
                          labelText: 'Disc (Rs.)',
                          isDense: true,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                // Payment Method Pills
                Row(
                  children: PaymentMethods.all.map((method) {
                    final selected = cart.paymentMethod == method;
                    return Expanded(
                      child: Padding(
                        padding: EdgeInsets.only(
                          right: method == PaymentMethods.all.last ? 0 : 6,
                        ),
                        child: InkWell(
                          onTap: () => cart.setPaymentMethod(method),
                          borderRadius: BorderRadius.circular(10),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 150),
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            decoration: BoxDecoration(
                              color: selected
                                  ? AppTheme.primary
                                  : Colors.white,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: selected
                                    ? AppTheme.primary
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
                if (cart.paymentMethod == PaymentMethods.cash) ...[
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _cashGivenCtrl,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          onChanged: (v) {
                            final val = double.tryParse(v.trim()) ?? 0;
                            cart.setCashGiven(val);
                          },
                          decoration: const InputDecoration(
                            labelText: 'Cash Given (Rs.)',
                            isDense: true,
                            prefixIcon: Icon(Icons.payments_outlined, size: 18),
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
                          color: cart.cashGiven <= 0
                              ? Colors.white
                              : (cart.balance >= 0
                                  ? const Color(0xFFDCFCE7)
                                  : const Color(0xFFFEE2E2)),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: cart.cashGiven <= 0
                                ? Colors.grey.shade300
                                : (cart.balance >= 0
                                    ? const Color(0xFF16A34A)
                                    : AppTheme.danger),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(
                              cart.cashGiven > 0 && cart.balance < 0
                                  ? 'Short'
                                  : 'Balance',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: cart.cashGiven <= 0
                                    ? Colors.grey.shade600
                                    : (cart.balance >= 0
                                        ? const Color(0xFF15803D)
                                        : AppTheme.danger),
                              ),
                            ),
                            Text(
                              Formatters.currency(
                                cart.cashGiven <= 0 ? 0 : cart.balance.abs(),
                              ),
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w800,
                                color: cart.cashGiven <= 0
                                    ? const Color(0xFF0F172A)
                                    : (cart.balance >= 0
                                        ? const Color(0xFF15803D)
                                        : AppTheme.danger),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                ],
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Subtotal',
                      style: TextStyle(
                        color: Colors.grey.shade700,
                        fontSize: 13,
                      ),
                    ),
                    Text(
                      Formatters.currency(cart.grossSubtotal),
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
                if (cart.totalItemDiscounts > 0) ...[
                  const SizedBox(height: 4),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Item Discounts',
                        style: TextStyle(
                          color: Colors.grey.shade700,
                          fontSize: 12.5,
                        ),
                      ),
                      Text(
                        '- ${Formatters.currency(cart.totalItemDiscounts)}',
                        style: const TextStyle(
                          color: AppTheme.danger,
                          fontWeight: FontWeight.w600,
                          fontSize: 12.5,
                        ),
                      ),
                    ],
                  ),
                ],
                if (cart.discount > 0) ...[
                  const SizedBox(height: 4),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Discount',
                        style: TextStyle(
                          color: Colors.grey.shade700,
                          fontSize: 13,
                        ),
                      ),
                      Text(
                        '- ${Formatters.currency(cart.discount)}',
                        style: const TextStyle(
                          color: AppTheme.danger,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 6),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'Total Payable',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                      ),
                    ),
                    Text(
                      Formatters.currency(cart.total),
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 19,
                        color: AppTheme.primary,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                SizedBox(
                  height: 48,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: (cart.isEmpty || _isCheckingOut)
                          ? null
                          : const LinearGradient(
                              colors: [AppTheme.primary, AppTheme.secondary],
                            ),
                      color: (cart.isEmpty || _isCheckingOut)
                          ? Colors.grey.shade300
                          : null,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: ElevatedButton.icon(
                      onPressed: (cart.isEmpty || _isCheckingOut)
                          ? null
                          : () async {
                              await _checkout(context);
                              onCheckoutSuccess?.call();
                            },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.transparent,
                        shadowColor: Colors.transparent,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      icon: _isCheckingOut
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(Icons.check_circle_outline_rounded),
                      label: Text(
                        _isCheckingOut
                            ? 'Processing...'
                            : 'Complete Sale • ${Formatters.currency(cart.total)}',
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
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
}

class _ProductCard extends StatelessWidget {
  final Product product;
  final int inCartQty;
  final VoidCallback onTap;

  const _ProductCard({
    required this.product,
    required this.inCartQty,
    required this.onTap,
  });

  IconData _categoryIcon(String category) {
    switch (category) {
      case 'Cases & Covers':
        return Icons.phone_android_rounded;
      case 'Tempered Glass':
        return Icons.shield_outlined;
      case 'Chargers & Adapters':
        return Icons.power_rounded;
      case 'Cables':
        return Icons.cable_rounded;
      case 'Earphones & Audio':
        return Icons.headphones_rounded;
      case 'Power Banks':
        return Icons.battery_charging_full_rounded;
      case 'Smart Watches':
        return Icons.watch_rounded;
      case 'Spare Parts':
        return Icons.memory_rounded;
      default:
        return Icons.devices_other_rounded;
    }
  }

  @override
  Widget build(BuildContext context) {
    final outOfStock = product.isOutOfStock;
    final inCart = inCartQty > 0;

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: inCart ? AppTheme.primary : Colors.grey.shade200,
          width: inCart ? 1.6 : 1,
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0F172A).withValues(alpha: 0.04),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          onTap: outOfStock ? null : onTap,
          borderRadius: BorderRadius.circular(16),
          child: Padding(
            padding: const EdgeInsets.all(13),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: AppTheme.primary.withValues(alpha: 0.09),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(
                        _categoryIcon(product.category),
                        size: 18,
                        color: AppTheme.primary,
                      ),
                    ),
                    const Spacer(),
                    if (inCart)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: AppTheme.primary,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          '×$inCartQty',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      )
                    else
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: (outOfStock
                                  ? AppTheme.danger
                                  : product.isLowStock
                                      ? AppTheme.accent
                                      : AppTheme.success)
                              .withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          outOfStock ? 'Out' : 'Qty: ${product.stockQty}',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: outOfStock
                                ? AppTheme.danger
                                : product.isLowStock
                                    ? AppTheme.accent
                                    : AppTheme.success,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  product.name,
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                    color: outOfStock
                        ? Colors.grey.shade500
                        : const Color(0xFF0F172A),
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                if (product.brand.isNotEmpty || product.sku.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    [product.brand, product.sku]
                        .where((s) => s.isNotEmpty)
                        .join(' • '),
                    style: TextStyle(fontSize: 11.5, color: Colors.grey.shade600),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF1F5F9),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        product.category,
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w600,
                          color: Colors.grey.shade700,
                        ),
                      ),
                    ),
                    if (product.warrantyPeriod.isNotEmpty)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFCCFBF1),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          'Warranty: ${product.warrantyPeriod}',
                          style: const TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFF0F766E),
                          ),
                        ),
                      ),
                    if (product.hasDiscount)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFEE2E2),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          'Disc: -${Formatters.currency(product.discount)}',
                          style: const TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            color: AppTheme.danger,
                          ),
                        ),
                      ),
                  ],
                ),
                const Spacer(),
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            Formatters.currency(product.price),
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 15,
                              color:
                                  outOfStock ? Colors.grey : AppTheme.primary,
                            ),
                          ),
                          if (product.hasDiscount)
                            Text(
                              'Net: ${Formatters.currency(product.effectivePrice)}',
                              style: const TextStyle(
                                fontSize: 11,
                                color: Color(0xFF15803D),
                                fontWeight: FontWeight.w700,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                        ],
                      ),
                    ),
                    if (!outOfStock)
                      Container(
                        padding: const EdgeInsets.all(6),
                        decoration: BoxDecoration(
                          color: AppTheme.secondary.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Icon(
                          Icons.add_rounded,
                          size: 18,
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
  }
}
