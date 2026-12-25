import 'package:flutter/material.dart';
import 'package:printing/printing.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../providers/auth_provider.dart';
import '../../providers/settings_provider.dart';
import '../../services/cash_drawer_service.dart';
import '../../services/demo_data_service.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late final TextEditingController _shopNameCtrl;
  late final TextEditingController _addressCtrl;
  late final TextEditingController _phoneCtrl;
  late final TextEditingController _headerNoteCtrl;
  bool _initialized = false;
  List<Printer> _printers = [];
  bool _loadingPrinters = false;
  bool _seedingDemo = false;
  bool _clearingDemo = false;

  @override
  void initState() {
    super.initState();
    _loadPrinters();
  }

  Future<void> _loadPrinters() async {
    setState(() => _loadingPrinters = true);
    try {
      final list = await Printing.listPrinters();
      if (mounted) {
        setState(() => _printers = list);
      }
    } catch (_) {
      // Ignore on unsupported platforms
    } finally {
      if (mounted) setState(() => _loadingPrinters = false);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_initialized) {
      final settings = context.read<SettingsProvider>();
      _shopNameCtrl = TextEditingController(text: settings.receiptShopName);
      _addressCtrl = TextEditingController(text: settings.receiptAddress);
      _phoneCtrl = TextEditingController(text: settings.receiptPhone);
      _headerNoteCtrl = TextEditingController(text: settings.receiptHeaderNote);
      _initialized = true;
    }
  }

  @override
  void dispose() {
    _shopNameCtrl.dispose();
    _addressCtrl.dispose();
    _phoneCtrl.dispose();
    _headerNoteCtrl.dispose();
    super.dispose();
  }

  void _saveReceiptHeader() {
    context.read<SettingsProvider>().updateReceiptHeader(
          shopName: _shopNameCtrl.text,
          address: _addressCtrl.text,
          phone: _phoneCtrl.text,
          headerNote: _headerNoteCtrl.text,
        );
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('POS bill header details saved')),
    );
  }

  Future<void> _loadDemoData() async {
    final user = context.read<AuthProvider>().user;
    if (user == null) return;

    setState(() => _seedingDemo = true);
    try {
      final summary = await DemoDataService().seedDemoData(
        actorId: user.uid,
        actorName: user.name,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Demo data loaded: ${summary.products} products, '
            '${summary.customers} customers, ${summary.sales} sales, '
            '${summary.repairJobs} repair jobs.',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to load demo data: $e')),
      );
    } finally {
      if (mounted) setState(() => _seedingDemo = false);
    }
  }

  Future<void> _clearDemoData() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Clear Demo Data?'),
        content: const Text(
          'This will remove only the sample demo products, customers, sales, '
          'and repair jobs. Any real records you created will remain untouched.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            child: const Text('Clear Demo Data'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _clearingDemo = true);
    try {
      await DemoDataService().clearDemoData();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Demo data cleared successfully.')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to clear demo data: $e')),
      );
    } finally {
      if (mounted) setState(() => _clearingDemo = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>();

    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: AppTheme.primary.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(
                        Icons.qr_code_2_rounded,
                        color: AppTheme.primary,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Barcode Label Format',
                            style: Theme.of(context)
                                .textTheme
                                .titleMedium
                                ?.copyWith(fontWeight: FontWeight.bold),
                          ),
                          Text(
                            'Choose the paper layout used when printing product barcodes.',
                            style: TextStyle(
                              color: Colors.grey.shade600,
                              fontSize: 13,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const Divider(height: 28),
                ...LabelPaperMode.values.map((mode) {
                  final selected = settings.labelPaperMode == mode;
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: InkWell(
                      onTap: () => settings.setLabelPaperMode(mode),
                      borderRadius: BorderRadius.circular(12),
                      child: Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: selected
                              ? AppTheme.primary.withValues(alpha: 0.06)
                              : Colors.white,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: selected
                                ? AppTheme.primary
                                : Colors.grey.shade300,
                            width: selected ? 1.6 : 1,
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              mode == LabelPaperMode.sticker50x30
                                  ? Icons.label_outline
                                  : Icons.grid_view_rounded,
                              color: selected
                                  ? AppTheme.primary
                                  : Colors.grey.shade600,
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    mode.title,
                                    style: TextStyle(
                                      fontWeight: FontWeight.w700,
                                      color: selected
                                          ? AppTheme.primary
                                          : const Color(0xFF0F172A),
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    mode.subtitle,
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      color: Colors.grey.shade600,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Icon(
                              selected
                                  ? Icons.radio_button_checked
                                  : Icons.radio_button_off,
                              color: selected
                                  ? AppTheme.primary
                                  : Colors.grey.shade400,
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                }),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: AppTheme.primary.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(
                        Icons.receipt_long_rounded,
                        color: AppTheme.primary,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'POS Sales Bill Header',
                            style: Theme.of(context)
                                .textTheme
                                .titleMedium
                                ?.copyWith(fontWeight: FontWeight.bold),
                          ),
                          Text(
                            'Customize the shop header and paper size printed on POS sales bills.',
                            style: TextStyle(
                              color: Colors.grey.shade600,
                              fontSize: 13,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const Divider(height: 28),
                TextField(
                  controller: _shopNameCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Shop / Business Name',
                    hintText: 'e.g. MOBILE & ACCESSORIES POS',
                    prefixIcon: Icon(Icons.store_rounded),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _addressCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Address',
                    hintText: 'e.g. No. 123, Main Street, Colombo',
                    prefixIcon: Icon(Icons.location_on_outlined),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _phoneCtrl,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(
                    labelText: 'Phone Number',
                    hintText: 'e.g. 077 123 4567',
                    prefixIcon: Icon(Icons.phone_outlined),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _headerNoteCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Header Note / Tagline (optional)',
                    hintText: 'e.g. Original Accessories & Expert Repairs',
                    prefixIcon: Icon(Icons.short_text_rounded),
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        isExpanded: true,
                        initialValue: settings.receiptPrinter != null &&
                                _printers.any(
                                  (p) => p.url == settings.receiptPrinter!.url,
                                )
                            ? settings.receiptPrinter!.url
                            : null,
                        hint: const Text(
                          'Auto-detect POS / Default',
                          overflow: TextOverflow.ellipsis,
                        ),
                        decoration: const InputDecoration(
                          labelText: 'POS Bill Printer',
                          prefixIcon: Icon(Icons.print_rounded),
                        ),
                        items: _printers
                            .map(
                              (p) => DropdownMenuItem<String>(
                                value: p.url,
                                child: Text(
                                  p.isDefault ? '${p.name} (Default)' : p.name,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            )
                            .toList(),
                        onChanged: (url) {
                          if (url == null) return;
                          final picked =
                              _printers.firstWhere((p) => p.url == url);
                          settings.setReceiptPrinter(picked);
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton(
                      tooltip: 'Refresh printers',
                      onPressed: _loadingPrinters ? null : _loadPrinters,
                      icon: _loadingPrinters
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.refresh_rounded),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.grey.shade200),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text(
                          'Auto-Open Cash Drawer',
                          style: TextStyle(
                            fontWeight: FontWeight.w600,
                            fontSize: 14,
                          ),
                        ),
                        subtitle: const Text(
                          'Automatically kick the RJ11 cash drawer via POS printer on cash sales.',
                          style: TextStyle(fontSize: 12),
                        ),
                        value: settings.autoOpenCashDrawer,
                        onChanged: settings.setAutoOpenCashDrawer,
                      ),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: OutlinedButton.icon(
                          onPressed: () async {
                            final ok = await CashDrawerService.openDrawer(
                              printerName: settings.receiptPrinter?.name,
                            );
                            if (!context.mounted) return;
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  ok
                                      ? 'Cash drawer open signal sent.'
                                      : 'Could not open cash drawer. Check POS printer connection.',
                                ),
                              ),
                            );
                          },
                          icon: const Icon(Icons.point_of_sale_rounded, size: 17),
                          label: const Text('Test Open Cash Drawer'),
                        ),
                      ),
                      const SizedBox(height: 4),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        const Text(
                          'Bill Paper Width:',
                          style: TextStyle(fontWeight: FontWeight.w600),
                        ),
                        ChoiceChip(
                          label: const Text('80 mm'),
                          selected: settings.receiptPaperWidthMm >= 80,
                          onSelected: (_) =>
                              settings.setReceiptPaperWidthMm(80),
                        ),
                        ChoiceChip(
                          label: const Text('58 mm'),
                          selected: settings.receiptPaperWidthMm < 80,
                          onSelected: (_) =>
                              settings.setReceiptPaperWidthMm(58),
                        ),
                      ],
                    ),
                    FilledButton.icon(
                      onPressed: _saveReceiptHeader,
                      icon: const Icon(Icons.save_rounded, size: 18),
                      label: const Text('Save Header'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: AppTheme.primary.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(
                        Icons.dataset_outlined,
                        color: AppTheme.primary,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Demo Data',
                            style: Theme.of(context)
                                .textTheme
                                .titleMedium
                                ?.copyWith(fontWeight: FontWeight.bold),
                          ),
                          Text(
                            'Populate sample products, customers, POS sales, and repair jobs for testing or presentation.',
                            style: TextStyle(
                              color: Colors.grey.shade600,
                              fontSize: 13,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const Divider(height: 28),
                Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  children: [
                    FilledButton.icon(
                      onPressed:
                          (_seedingDemo || _clearingDemo) ? null : _loadDemoData,
                      icon: _seedingDemo
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(Icons.auto_fix_high_rounded, size: 18),
                      label: Text(
                        _seedingDemo ? 'Loading Demo Data...' : 'Load Demo Data',
                      ),
                    ),
                    OutlinedButton.icon(
                      onPressed: (_seedingDemo || _clearingDemo)
                          ? null
                          : _clearDemoData,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.red.shade700,
                        side: BorderSide(color: Colors.red.shade300),
                      ),
                      icon: _clearingDemo
                          ? SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.red.shade700,
                              ),
                            )
                          : const Icon(Icons.delete_outline_rounded, size: 18),
                      label: Text(
                        _clearingDemo ? 'Clearing...' : 'Clear Demo Data',
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
