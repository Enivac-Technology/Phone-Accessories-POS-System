import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/customer.dart';
import '../models/product.dart';
import '../models/repair_job.dart';
import '../models/sale.dart';
import '../models/stock_batch.dart';

class DemoSeedSummary {
  final int products;
  final int customers;
  final int sales;
  final int repairJobs;

  const DemoSeedSummary({
    required this.products,
    required this.customers,
    required this.sales,
    required this.repairJobs,
  });
}

class DemoDataService {
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  static const List<String> _demoProductIds = [
    'demo_prod_01',
    'demo_prod_02',
    'demo_prod_03',
    'demo_prod_04',
    'demo_prod_05',
    'demo_prod_06',
    'demo_prod_07',
    'demo_prod_08',
    'demo_prod_09',
    'demo_prod_10',
    'demo_prod_11',
    'demo_prod_12',
  ];

  static const List<String> _demoCustomerIds = [
    '0771234567',
    '0712345678',
    '0763456789',
    '0754567890',
    '0705678901',
    '0786789012',
  ];

  static const List<String> _demoSaleIds = [
    'demo_sale_01',
    'demo_sale_02',
    'demo_sale_03',
    'demo_sale_04',
    'demo_sale_05',
    'demo_sale_06',
    'demo_sale_07',
    'demo_sale_08',
  ];

  static const List<String> _demoRepairIds = [
    'demo_repair_01',
    'demo_repair_02',
    'demo_repair_03',
    'demo_repair_04',
    'demo_repair_05',
    'demo_repair_06',
  ];

  /// Seeds realistic demo products, batches, customers, sales, and repair jobs
  /// using deterministic IDs so running it multiple times won't duplicate data.
  Future<DemoSeedSummary> seedDemoData({
    required String actorId,
    required String actorName,
  }) async {
    final now = DateTime.now();
    final batch = _db.batch();

    // 1. Products & Initial Stock Batches
    final products = <Product>[
      Product(
        id: 'demo_prod_01',
        name: 'iPhone 15 Pro MagSafe Clear Case',
        sku: 'CASE-IP15P-01',
        category: 'Cases & Covers',
        brand: 'Spigen',
        price: 3800,
        costPrice: 2200,
        discount: 300,
        warrantyPeriod: '3 Months',
        stockQty: 24,
        lowStockThreshold: 5,
        updatedAt: now.subtract(const Duration(days: 5)),
      ),
      Product(
        id: 'demo_prod_02',
        name: 'Samsung S24 Ultra Matte Silicone Case',
        sku: 'CASE-S24U-02',
        category: 'Cases & Covers',
        brand: 'Nillkin',
        price: 2900,
        costPrice: 1650,
        warrantyPeriod: '3 Months',
        stockQty: 18,
        lowStockThreshold: 5,
        updatedAt: now.subtract(const Duration(days: 4)),
      ),
      Product(
        id: 'demo_prod_03',
        name: '9D Full Glue Tempered Glass (iPhone 15)',
        sku: 'TG-IP15-9D',
        category: 'Tempered Glass',
        brand: 'Baseus',
        price: 1200,
        costPrice: 450,
        stockQty: 42,
        lowStockThreshold: 10,
        updatedAt: now.subtract(const Duration(days: 6)),
      ),
      Product(
        id: 'demo_prod_04',
        name: 'UV Curved Tempered Glass (S24 Ultra)',
        sku: 'TG-S24U-UV',
        category: 'Tempered Glass',
        brand: 'Whitestone',
        price: 2400,
        costPrice: 1100,
        stockQty: 4, // Low stock demo
        lowStockThreshold: 6,
        updatedAt: now.subtract(const Duration(days: 2)),
      ),
      Product(
        id: 'demo_prod_05',
        name: 'Anker 30W GaN USB-C Fast Charger',
        sku: 'CHG-ANK-30W',
        category: 'Chargers & Adapters',
        brand: 'Anker',
        price: 6500,
        costPrice: 4300,
        discount: 500,
        warrantyPeriod: '1 Year',
        stockQty: 15,
        lowStockThreshold: 5,
        updatedAt: now.subtract(const Duration(days: 5)),
      ),
      Product(
        id: 'demo_prod_06',
        name: 'Samsung 45W Super Fast Charger + Cable',
        sku: 'CHG-SAM-45W',
        category: 'Chargers & Adapters',
        brand: 'Samsung',
        price: 8900,
        costPrice: 6100,
        warrantyPeriod: '6 Months',
        stockQty: 3, // Low stock demo
        lowStockThreshold: 5,
        updatedAt: now.subtract(const Duration(days: 3)),
      ),
      Product(
        id: 'demo_prod_07',
        name: 'Baseus 100W Braided USB-C Cable (2m)',
        sku: 'CBL-BAS-100W',
        category: 'Cables',
        brand: 'Baseus',
        price: 2200,
        costPrice: 1150,
        warrantyPeriod: '6 Months',
        stockQty: 30,
        lowStockThreshold: 8,
        updatedAt: now.subtract(const Duration(days: 4)),
      ),
      Product(
        id: 'demo_prod_08',
        name: 'Anker Soundcore R50i True Wireless Earbuds',
        sku: 'AUD-ANK-R50I',
        category: 'Earphones & Audio',
        brand: 'Anker',
        price: 7800,
        costPrice: 5400,
        discount: 400,
        warrantyPeriod: '1 Year',
        stockQty: 11,
        lowStockThreshold: 4,
        updatedAt: now.subtract(const Duration(days: 3)),
      ),
      Product(
        id: 'demo_prod_09',
        name: 'Oraimo 20000mAh 22.5W Fast Power Bank',
        sku: 'PB-ORA-20K',
        category: 'Power Banks',
        brand: 'Oraimo',
        price: 9500,
        costPrice: 6800,
        warrantyPeriod: '1 Year',
        stockQty: 9,
        lowStockThreshold: 4,
        updatedAt: now.subtract(const Duration(days: 5)),
      ),
      Product(
        id: 'demo_prod_10',
        name: 'Amazfit Bip 5 Smart Watch (Black)',
        sku: 'SW-AMZ-BIP5',
        category: 'Smart Watches',
        brand: 'Amazfit',
        price: 18500,
        costPrice: 14200,
        discount: 1000,
        warrantyPeriod: '1 Year',
        stockQty: 6,
        lowStockThreshold: 3,
        updatedAt: now.subtract(const Duration(days: 2)),
      ),
      Product(
        id: 'demo_prod_11',
        name: 'iPhone 13 OLED Replacement Display',
        sku: 'SP-IP13-OLED',
        category: 'Spare Parts',
        brand: 'OEM',
        price: 24500,
        costPrice: 17500,
        warrantyPeriod: '3 Months',
        stockQty: 2, // Low stock demo
        lowStockThreshold: 3,
        updatedAt: now.subtract(const Duration(days: 1)),
      ),
      Product(
        id: 'demo_prod_12',
        name: 'Samsung A54 Original Battery (5000mAh)',
        sku: 'SP-A54-BAT',
        category: 'Spare Parts',
        brand: 'Samsung',
        price: 6200,
        costPrice: 3900,
        warrantyPeriod: '3 Months',
        stockQty: 7,
        lowStockThreshold: 3,
        updatedAt: now.subtract(const Duration(days: 1)),
      ),
    ];

    for (final p in products) {
      final prodRef = _db.collection('products').doc(p.id);
      batch.set(prodRef, p.toMap());
      final initBatch = StockBatch(
        id: 'demo_batch_init',
        batchNo: 'BCH-DEMO-${p.sku}',
        quantity: p.stockQty,
        costPrice: p.costPrice,
        sellingPrice: p.price,
        supplier: 'Colombo Mobile Wholesale',
        notes: 'Demo initial stock',
        receivedAt: p.updatedAt,
      );
      batch.set(
        prodRef.collection('batches').doc('demo_batch_init'),
        initBatch.toMap(),
      );
    }

    // 2. Customers
    final customers = <Customer>[
      Customer(
        id: '0771234567',
        name: 'Kasun Perera',
        phone: '0771234567',
        notes: 'Regular customer - prefers Anker accessories',
        totalPurchases: 2,
        totalSpent: 16200,
        totalRepairs: 1,
        createdAt: now.subtract(const Duration(days: 20)),
        lastVisitAt: now.subtract(const Duration(hours: 3)),
      ),
      Customer(
        id: '0712345678',
        name: 'Nimali Silva',
        phone: '0712345678',
        notes: 'iPhone 15 Pro owner',
        totalPurchases: 2,
        totalSpent: 12100,
        totalRepairs: 1,
        createdAt: now.subtract(const Duration(days: 15)),
        lastVisitAt: now.subtract(const Duration(days: 1)),
      ),
      Customer(
        id: '0763456789',
        name: 'Tharindu Jayasinghe',
        phone: '0763456789',
        notes: 'Corporate bulk buyer',
        totalPurchases: 2,
        totalSpent: 34800,
        totalRepairs: 1,
        createdAt: now.subtract(const Duration(days: 12)),
        lastVisitAt: now.subtract(const Duration(days: 1)),
      ),
      Customer(
        id: '0754567890',
        name: 'Dilani Fernando',
        phone: '0754567890',
        notes: '',
        totalPurchases: 1,
        totalSpent: 9500,
        totalRepairs: 1,
        createdAt: now.subtract(const Duration(days: 9)),
        lastVisitAt: now.subtract(const Duration(days: 2)),
      ),
      Customer(
        id: '0705678901',
        name: 'Sahan Bandara',
        phone: '0705678901',
        notes: 'Repair drop-off customer',
        totalPurchases: 1,
        totalSpent: 5100,
        totalRepairs: 1,
        createdAt: now.subtract(const Duration(days: 7)),
        lastVisitAt: now.subtract(const Duration(days: 3)),
      ),
      Customer(
        id: '0786789012',
        name: 'Ravindu Wickramasinghe',
        phone: '0786789012',
        notes: 'VIP customer',
        totalPurchases: 0,
        totalSpent: 0,
        totalRepairs: 1,
        createdAt: now.subtract(const Duration(days: 4)),
        lastVisitAt: now.subtract(const Duration(hours: 6)),
      ),
    ];

    for (final c in customers) {
      batch.set(_db.collection('customers').doc(c.id), c.toMap());
    }

    // 3. Sales (spread across the last 7 days for dashboard charts)
    final sales = <Sale>[
      Sale(
        id: 'demo_sale_01',
        invoiceNo: 'INV-DEMO-1001',
        items: const [
          SaleItem(
            productId: 'demo_prod_05',
            productName: 'Anker 30W GaN USB-C Fast Charger',
            sku: 'CHG-ANK-30W',
            unitPrice: 6000,
            itemDiscount: 500,
            warrantyPeriod: '1 Year',
            quantity: 1,
          ),
          SaleItem(
            productId: 'demo_prod_07',
            productName: 'Baseus 100W Braided USB-C Cable (2m)',
            sku: 'CBL-BAS-100W',
            unitPrice: 2200,
            warrantyPeriod: '6 Months',
            quantity: 1,
          ),
        ],
        subtotal: 8200,
        discount: 0,
        total: 8200,
        cashGiven: 10000,
        balance: 1800,
        paymentMethod: PaymentMethods.cash,
        customerName: 'Kasun Perera',
        customerPhone: '0771234567',
        cashierId: actorId,
        cashierName: actorName,
        createdAt: now.subtract(const Duration(hours: 3)),
      ),
      Sale(
        id: 'demo_sale_02',
        invoiceNo: 'INV-DEMO-1002',
        items: const [
          SaleItem(
            productId: 'demo_prod_01',
            productName: 'iPhone 15 Pro MagSafe Clear Case',
            sku: 'CASE-IP15P-01',
            unitPrice: 3500,
            itemDiscount: 300,
            warrantyPeriod: '3 Months',
            quantity: 1,
          ),
          SaleItem(
            productId: 'demo_prod_03',
            productName: '9D Full Glue Tempered Glass (iPhone 15)',
            sku: 'TG-IP15-9D',
            unitPrice: 1200,
            quantity: 1,
          ),
        ],
        subtotal: 4700,
        discount: 0,
        total: 4700,
        paymentMethod: PaymentMethods.card,
        customerName: 'Nimali Silva',
        customerPhone: '0712345678',
        cashierId: actorId,
        cashierName: actorName,
        createdAt: now.subtract(const Duration(hours: 6)),
      ),
      Sale(
        id: 'demo_sale_03',
        invoiceNo: 'INV-DEMO-1003',
        items: const [
          SaleItem(
            productId: 'demo_prod_10',
            productName: 'Amazfit Bip 5 Smart Watch (Black)',
            sku: 'SW-AMZ-BIP5',
            unitPrice: 17500,
            itemDiscount: 1000,
            warrantyPeriod: '1 Year',
            quantity: 1,
          ),
          SaleItem(
            productId: 'demo_prod_08',
            productName: 'Anker Soundcore R50i True Wireless Earbuds',
            sku: 'AUD-ANK-R50I',
            unitPrice: 7400,
            itemDiscount: 400,
            warrantyPeriod: '1 Year',
            quantity: 1,
          ),
        ],
        subtotal: 24900,
        discount: 900,
        total: 24000,
        paymentMethod: PaymentMethods.bankTransfer,
        customerName: 'Tharindu Jayasinghe',
        customerPhone: '0763456789',
        cashierId: actorId,
        cashierName: actorName,
        createdAt: now.subtract(const Duration(days: 1, hours: 2)),
      ),
      Sale(
        id: 'demo_sale_04',
        invoiceNo: 'INV-DEMO-1004',
        items: const [
          SaleItem(
            productId: 'demo_prod_09',
            productName: 'Oraimo 20000mAh 22.5W Fast Power Bank',
            sku: 'PB-ORA-20K',
            unitPrice: 9500,
            warrantyPeriod: '1 Year',
            quantity: 1,
          ),
        ],
        subtotal: 9500,
        discount: 0,
        total: 9500,
        cashGiven: 10000,
        balance: 500,
        paymentMethod: PaymentMethods.cash,
        customerName: 'Dilani Fernando',
        customerPhone: '0754567890',
        cashierId: actorId,
        cashierName: actorName,
        createdAt: now.subtract(const Duration(days: 2, hours: 4)),
      ),
      Sale(
        id: 'demo_sale_05',
        invoiceNo: 'INV-DEMO-1005',
        items: const [
          SaleItem(
            productId: 'demo_prod_02',
            productName: 'Samsung S24 Ultra Matte Silicone Case',
            sku: 'CASE-S24U-02',
            unitPrice: 2900,
            warrantyPeriod: '3 Months',
            quantity: 1,
          ),
          SaleItem(
            productId: 'demo_prod_07',
            productName: 'Baseus 100W Braided USB-C Cable (2m)',
            sku: 'CBL-BAS-100W',
            unitPrice: 2200,
            warrantyPeriod: '6 Months',
            quantity: 1,
          ),
        ],
        subtotal: 5100,
        discount: 0,
        total: 5100,
        paymentMethod: PaymentMethods.cash,
        cashGiven: 5500,
        balance: 400,
        customerName: 'Sahan Bandara',
        customerPhone: '0705678901',
        cashierId: actorId,
        cashierName: actorName,
        createdAt: now.subtract(const Duration(days: 3, hours: 1)),
        returns: [
          SaleReturnRecord(
            productId: 'demo_prod_07',
            productName: 'Baseus 100W Braided USB-C Cable (2m)',
            sku: 'CBL-BAS-100W',
            unitPrice: 2200,
            quantity: 1,
            condition: ReturnCondition.good,
            refundAmount: 2200,
            note: 'Customer needed Lightning cable instead',
            returnedByName: actorName,
            returnedAt: now.subtract(const Duration(days: 2, hours: 20)),
          ),
        ],
      ),
      Sale(
        id: 'demo_sale_06',
        invoiceNo: 'INV-DEMO-1006',
        items: const [
          SaleItem(
            productId: 'demo_prod_06',
            productName: 'Samsung 45W Super Fast Charger + Cable',
            sku: 'CHG-SAM-45W',
            unitPrice: 8900,
            warrantyPeriod: '6 Months',
            quantity: 1,
          ),
          SaleItem(
            productId: 'demo_prod_04',
            productName: 'UV Curved Tempered Glass (S24 Ultra)',
            sku: 'TG-S24U-UV',
            unitPrice: 2400,
            quantity: 1,
          ),
        ],
        subtotal: 11300,
        discount: 500,
        total: 10800,
        paymentMethod: PaymentMethods.card,
        customerName: 'Tharindu Jayasinghe',
        customerPhone: '0763456789',
        cashierId: actorId,
        cashierName: actorName,
        createdAt: now.subtract(const Duration(days: 4, hours: 3)),
      ),
      Sale(
        id: 'demo_sale_07',
        invoiceNo: 'INV-DEMO-1007',
        items: const [
          SaleItem(
            productId: 'demo_prod_08',
            productName: 'Anker Soundcore R50i True Wireless Earbuds',
            sku: 'AUD-ANK-R50I',
            unitPrice: 7400,
            itemDiscount: 400,
            warrantyPeriod: '1 Year',
            quantity: 1,
          ),
        ],
        subtotal: 7400,
        discount: 0,
        total: 7400,
        paymentMethod: PaymentMethods.card,
        customerName: 'Nimali Silva',
        customerPhone: '0712345678',
        cashierId: actorId,
        cashierName: actorName,
        createdAt: now.subtract(const Duration(days: 5, hours: 2)),
      ),
      Sale(
        id: 'demo_sale_08',
        invoiceNo: 'INV-DEMO-1008',
        items: const [
          SaleItem(
            productId: 'demo_prod_05',
            productName: 'Anker 30W GaN USB-C Fast Charger',
            sku: 'CHG-ANK-30W',
            unitPrice: 6000,
            itemDiscount: 500,
            warrantyPeriod: '1 Year',
            quantity: 1,
          ),
          SaleItem(
            productId: 'demo_prod_03',
            productName: '9D Full Glue Tempered Glass (iPhone 15)',
            sku: 'TG-IP15-9D',
            unitPrice: 1200,
            quantity: 2,
          ),
        ],
        subtotal: 8400,
        discount: 400,
        total: 8000,
        cashGiven: 8000,
        balance: 0,
        paymentMethod: PaymentMethods.cash,
        customerName: 'Kasun Perera',
        customerPhone: '0771234567',
        cashierId: actorId,
        cashierName: actorName,
        createdAt: now.subtract(const Duration(days: 6, hours: 5)),
      ),
    ];

    for (final s in sales) {
      batch.set(_db.collection('sales').doc(s.id), s.toMap());
    }

    // 4. Repair Jobs (covering all main workflow statuses)
    final repairs = <RepairJob>[
      RepairJob(
        id: 'demo_repair_01',
        ticketNo: 'SRV-DEMO-2001',
        customerName: 'Kasun Perera',
        customerPhone: '0771234567',
        deviceBrand: 'Apple',
        deviceModel: 'iPhone 13',
        imeiOrSerial: '356789104523109',
        issueDescription: 'Cracked OLED display, touch unresponsive on lower half',
        technicianNotes: 'Replaced OLED panel and transferred True Tone data.',
        estimatedCost: 26000,
        finalCost: 26000,
        advancePaid: 5000,
        cashGiven: 21000,
        cashBalance: 0,
        status: RepairStatus.delivered,
        paymentMethod: PaymentMethods.cash,
        isPaid: true,
        createdById: actorId,
        createdByName: actorName,
        createdAt: now.subtract(const Duration(days: 5)),
        updatedAt: now.subtract(const Duration(days: 3)),
      ),
      RepairJob(
        id: 'demo_repair_02',
        ticketNo: 'SRV-DEMO-2002',
        customerName: 'Nimali Silva',
        customerPhone: '0712345678',
        deviceBrand: 'Samsung',
        deviceModel: 'Galaxy A54 5G',
        imeiOrSerial: '358912098734211',
        issueDescription: 'Battery draining rapidly and swelling slightly',
        technicianNotes: 'Installed new original 5000mAh battery, tested overnight.',
        estimatedCost: 7500,
        finalCost: 7500,
        advancePaid: 2000,
        status: RepairStatus.ready,
        paymentMethod: PaymentMethods.card,
        isPaid: false,
        createdById: actorId,
        createdByName: actorName,
        createdAt: now.subtract(const Duration(days: 2)),
        updatedAt: now.subtract(const Duration(hours: 4)),
      ),
      RepairJob(
        id: 'demo_repair_03',
        ticketNo: 'SRV-DEMO-2003',
        customerName: 'Tharindu Jayasinghe',
        customerPhone: '0763456789',
        deviceBrand: 'Xiaomi',
        deviceModel: 'Redmi Note 13 Pro',
        imeiOrSerial: '864219053218744',
        issueDescription: 'USB-C charging port loose, intermittent fast charging',
        technicianNotes: 'Replacing charging sub-board and cleaning flex connector.',
        estimatedCost: 4800,
        finalCost: 0,
        advancePaid: 1000,
        status: RepairStatus.repairing,
        paymentMethod: PaymentMethods.cash,
        isPaid: false,
        createdById: actorId,
        createdByName: actorName,
        createdAt: now.subtract(const Duration(days: 1, hours: 5)),
        updatedAt: now.subtract(const Duration(hours: 2)),
      ),
      RepairJob(
        id: 'demo_repair_04',
        ticketNo: 'SRV-DEMO-2004',
        customerName: 'Dilani Fernando',
        customerPhone: '0754567890',
        deviceBrand: 'Apple',
        deviceModel: 'iPhone 14',
        imeiOrSerial: '352910448812390',
        issueDescription: 'No sound from earpiece speaker during calls',
        technicianNotes: 'Checking earpiece flex cable and audio IC.',
        estimatedCost: 8500,
        finalCost: 0,
        advancePaid: 0,
        status: RepairStatus.diagnosing,
        paymentMethod: PaymentMethods.cash,
        isPaid: false,
        createdById: actorId,
        createdByName: actorName,
        createdAt: now.subtract(const Duration(hours: 10)),
        updatedAt: now.subtract(const Duration(hours: 5)),
      ),
      RepairJob(
        id: 'demo_repair_05',
        ticketNo: 'SRV-DEMO-2005',
        customerName: 'Sahan Bandara',
        customerPhone: '0705678901',
        deviceBrand: 'Google',
        deviceModel: 'Pixel 7',
        imeiOrSerial: '359012340019283',
        issueDescription: 'Rear camera glass shattered',
        technicianNotes: 'Queued for technician inspection.',
        estimatedCost: 5500,
        finalCost: 0,
        advancePaid: 1500,
        status: RepairStatus.pending,
        paymentMethod: PaymentMethods.bankTransfer,
        isPaid: false,
        createdById: actorId,
        createdByName: actorName,
        createdAt: now.subtract(const Duration(hours: 3)),
        updatedAt: now.subtract(const Duration(hours: 3)),
      ),
      RepairJob(
        id: 'demo_repair_06',
        ticketNo: 'SRV-DEMO-2006',
        customerName: 'Ravindu Wickramasinghe',
        customerPhone: '0786789012',
        deviceBrand: 'Samsung',
        deviceModel: 'Galaxy S23',
        imeiOrSerial: '354498761230987',
        issueDescription: 'Water damage - device not powering on',
        technicianNotes: 'Ultrasonic motherboard cleaning completed, device boots normally.',
        estimatedCost: 12000,
        finalCost: 11500,
        advancePaid: 3000,
        cashGiven: 9000,
        cashBalance: 500,
        status: RepairStatus.delivered,
        paymentMethod: PaymentMethods.cash,
        isPaid: true,
        createdById: actorId,
        createdByName: actorName,
        createdAt: now.subtract(const Duration(days: 4)),
        updatedAt: now.subtract(const Duration(days: 1)),
      ),
    ];

    for (final r in repairs) {
      batch.set(_db.collection('repair_jobs').doc(r.id), r.toMap());
    }

    await batch.commit();

    return DemoSeedSummary(
      products: products.length,
      customers: customers.length,
      sales: sales.length,
      repairJobs: repairs.length,
    );
  }

  /// Removes only the seeded demo records (leaves any real user records untouched).
  Future<void> clearDemoData() async {
    final batch = _db.batch();

    for (final id in _demoProductIds) {
      final prodRef = _db.collection('products').doc(id);
      batch.delete(prodRef.collection('batches').doc('demo_batch_init'));
      batch.delete(prodRef);
    }
    for (final id in _demoCustomerIds) {
      batch.delete(_db.collection('customers').doc(id));
    }
    for (final id in _demoSaleIds) {
      batch.delete(_db.collection('sales').doc(id));
    }
    for (final id in _demoRepairIds) {
      batch.delete(_db.collection('repair_jobs').doc(id));
    }

    await batch.commit();
  }
}
