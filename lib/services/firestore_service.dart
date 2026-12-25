import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/app_user.dart';
import '../models/customer.dart';
import '../models/product.dart';
import '../models/repair_job.dart';
import '../models/sale.dart';
import '../models/stock_batch.dart';

class FirestoreService {
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  CollectionReference<Map<String, dynamic>> get _productsRef =>
      _db.collection('products');
  CollectionReference<Map<String, dynamic>> get _salesRef =>
      _db.collection('sales');
  CollectionReference<Map<String, dynamic>> get _repairsRef =>
      _db.collection('repair_jobs');
  CollectionReference<Map<String, dynamic>> get _usersRef =>
      _db.collection('users');
  CollectionReference<Map<String, dynamic>> get _customersRef =>
      _db.collection('customers');

  // ==================== PRODUCTS ====================

  Stream<List<Product>> watchProducts({bool onlyActive = false}) {
    Query<Map<String, dynamic>> query = _productsRef.orderBy('name');
    return query.snapshots().map((snap) {
      final list = snap.docs
          .map((d) => Product.fromMap(d.id, d.data()))
          .toList();
      if (onlyActive) {
        return list.where((p) => p.isActive).toList();
      }
      return list;
    });
  }

  Future<void> addProduct(Product product) async {
    final prodRef = _productsRef.doc();
    final writeBatch = _db.batch();
    writeBatch.set(prodRef, product.toMap());
    if (product.stockQty > 0) {
      final initialBatch = StockBatch(
        id: '',
        batchNo: 'Initial Batch',
        quantity: product.stockQty,
        costPrice: product.costPrice,
        sellingPrice: product.price,
        receivedAt: product.updatedAt,
      );
      writeBatch.set(prodRef.collection('batches').doc(), initialBatch.toMap());
    }
    await writeBatch.commit();
  }

  Future<void> updateProduct(Product product) async {
    await _productsRef.doc(product.id).update(product.toMap());
  }

  Future<void> adjustStock(String productId, int delta) async {
    await _productsRef.doc(productId).update({
      'stockQty': FieldValue.increment(delta),
      'updatedAt': Timestamp.now(),
    });
  }

  Stream<List<StockBatch>> watchProductBatches(String productId) {
    return _productsRef
        .doc(productId)
        .collection('batches')
        .orderBy('receivedAt', descending: true)
        .snapshots()
        .map((snap) => snap.docs
            .map((d) => StockBatch.fromMap(d.id, d.data()))
            .toList());
  }

  Future<void> addStockBatch(Product product, StockBatch batch) async {
    final prodRef = _productsRef.doc(product.id);
    final batchesRef = prodRef.collection('batches');
    final existingSnap = await batchesRef.get();

    final hasInitial = existingSnap.docs.any(
      (d) => d.data()['batchNo'] == 'Initial Batch',
    );
    final recordedQty = existingSnap.docs.fold<int>(
      0,
      (sum, d) => sum + (d.data()['quantity'] as num? ?? 0).toInt(),
    );

    final writeBatch = _db.batch();

    // Persist the original initial stock as a real batch before updating product prices.
    if (!hasInitial && product.stockQty > recordedQty) {
      final initialBatch = StockBatch(
        id: '',
        batchNo: 'Initial Batch',
        quantity: product.stockQty - recordedQty,
        costPrice: product.costPrice,
        sellingPrice: product.price,
        receivedAt: product.updatedAt,
      );
      writeBatch.set(batchesRef.doc(), initialBatch.toMap());
    }

    writeBatch.set(batchesRef.doc(), batch.toMap());
    writeBatch.update(prodRef, {
      'stockQty': FieldValue.increment(batch.quantity),
      'costPrice': batch.costPrice,
      if (batch.sellingPrice > 0) 'price': batch.sellingPrice,
      'updatedAt': Timestamp.now(),
    });
    await writeBatch.commit();
  }

  Future<void> deleteProduct(String productId) async {
    await _productsRef.doc(productId).delete();
  }

  // ==================== SALES ====================

  Stream<List<Sale>> watchSales({int limit = 200}) {
    return _salesRef
        .orderBy('createdAt', descending: true)
        .limit(limit)
        .snapshots()
        .map((snap) =>
            snap.docs.map((d) => Sale.fromMap(d.id, d.data())).toList());
  }

  /// Creates a sale record and atomically deducts product stock quantities.
  Future<Sale> createSale(Sale sale) async {
    final saleDocRef = _salesRef.doc();

    await _db.runTransaction((transaction) async {
      // 1. Validate stock availability for all items first.
      final snapshots = <DocumentReference<Map<String, dynamic>>, int>{};
      for (final item in sale.items) {
        final prodRef = _productsRef.doc(item.productId);
        final prodSnap = await transaction.get(prodRef);
        if (!prodSnap.exists) {
          throw Exception('Product "${item.productName}" no longer exists.');
        }
        final currentStock = (prodSnap.data()?['stockQty'] as num? ?? 0).toInt();
        if (currentStock < item.quantity) {
          throw Exception(
            'Insufficient stock for "${item.productName}" (Available: $currentStock).',
          );
        }
        snapshots[prodRef] = currentStock - item.quantity;
      }

      // 2. Write stock updates and create sale record.
      for (final entry in snapshots.entries) {
        transaction.update(entry.key, {
          'stockQty': entry.value,
          'updatedAt': Timestamp.now(),
        });
      }
      transaction.set(saleDocRef, sale.toMap());
    });

    await _upsertCustomerFromActivity(
      phone: sale.customerPhone,
      name: sale.customerName,
      purchaseCountDelta: 1,
      spentDelta: sale.total,
    );

    return Sale(
      id: saleDocRef.id,
      invoiceNo: sale.invoiceNo,
      items: sale.items,
      subtotal: sale.subtotal,
      discount: sale.discount,
      total: sale.total,
      cashGiven: sale.cashGiven,
      balance: sale.balance,
      paymentMethod: sale.paymentMethod,
      customerName: sale.customerName,
      customerPhone: sale.customerPhone,
      cashierId: sale.cashierId,
      cashierName: sale.cashierName,
      createdAt: sale.createdAt,
      returns: sale.returns,
    );
  }

  /// Records returned items on a sale. Only items marked [ReturnCondition.good]
  /// are added back to product inventory; damaged or expired items are excluded
  /// from restocking.
  Future<Sale> processSaleReturn({
    required Sale sale,
    required List<SaleReturnRecord> newReturns,
  }) async {
    if (newReturns.isEmpty) return sale;

    final saleRef = _salesRef.doc(sale.id);
    late Sale updatedSale;

    await _db.runTransaction((transaction) async {
      final saleSnap = await transaction.get(saleRef);
      if (!saleSnap.exists || saleSnap.data() == null) {
        throw Exception('Sale invoice ${sale.invoiceNo} not found.');
      }

      final current = Sale.fromMap(saleSnap.id, saleSnap.data()!);

      // Validate return quantities against remaining unreturned quantities.
      for (final ret in newReturns) {
        final soldQty = current.items
            .where((i) => i.productId == ret.productId)
            .fold<int>(0, (sum, i) => sum + i.quantity);
        final alreadyReturned = current.returnedQtyFor(ret.productId);
        final remaining = soldQty - alreadyReturned;
        if (ret.quantity <= 0 || ret.quantity > remaining) {
          throw Exception(
            'Cannot return ${ret.quantity} of "${ret.productName}" (remaining: $remaining).',
          );
        }
      }

      // Check which products exist before restocking good items.
      final restockRefs = <DocumentReference<Map<String, dynamic>>, int>{};
      for (final ret in newReturns) {
        if (ret.condition.restockInventory && ret.productId.isNotEmpty) {
          final prodRef = _productsRef.doc(ret.productId);
          final prodSnap = await transaction.get(prodRef);
          if (prodSnap.exists) {
            restockRefs[prodRef] = (restockRefs[prodRef] ?? 0) + ret.quantity;
          }
        }
      }

      // Apply restock only for good items (damaged/expired are NOT restocked).
      for (final entry in restockRefs.entries) {
        transaction.update(entry.key, {
          'stockQty': FieldValue.increment(entry.value),
          'updatedAt': Timestamp.now(),
        });
      }

      final mergedReturns = [...current.returns, ...newReturns];
      transaction.update(saleRef, {
        'returns': mergedReturns.map((r) => r.toMap()).toList(),
      });

      updatedSale = Sale(
        id: current.id,
        invoiceNo: current.invoiceNo,
        items: current.items,
        subtotal: current.subtotal,
        discount: current.discount,
        total: current.total,
        cashGiven: current.cashGiven,
        balance: current.balance,
        paymentMethod: current.paymentMethod,
        customerName: current.customerName,
        customerPhone: current.customerPhone,
        cashierId: current.cashierId,
        cashierName: current.cashierName,
        createdAt: current.createdAt,
        returns: mergedReturns,
      );
    });

    return updatedSale;
  }

  // ==================== REPAIR JOBS ====================

  Stream<List<RepairJob>> watchRepairJobs({int limit = 200}) {
    return _repairsRef
        .orderBy('createdAt', descending: true)
        .limit(limit)
        .snapshots()
        .map((snap) =>
            snap.docs.map((d) => RepairJob.fromMap(d.id, d.data())).toList());
  }

  Future<RepairJob> createRepairJob(RepairJob job) async {
    final docRef = await _repairsRef.add(job.toMap());
    await _upsertCustomerFromActivity(
      phone: job.customerPhone,
      name: job.customerName,
      repairCountDelta: 1,
    );
    return RepairJob(
      id: docRef.id,
      ticketNo: job.ticketNo,
      customerName: job.customerName,
      customerPhone: job.customerPhone,
      deviceBrand: job.deviceBrand,
      deviceModel: job.deviceModel,
      imeiOrSerial: job.imeiOrSerial,
      issueDescription: job.issueDescription,
      technicianNotes: job.technicianNotes,
      estimatedCost: job.estimatedCost,
      finalCost: job.finalCost,
      advancePaid: job.advancePaid,
      cashGiven: job.cashGiven,
      cashBalance: job.cashBalance,
      status: job.status,
      paymentMethod: job.paymentMethod,
      isPaid: job.isPaid,
      createdById: job.createdById,
      createdByName: job.createdByName,
      createdAt: job.createdAt,
      updatedAt: job.updatedAt,
    );
  }

  Future<void> updateRepairJob(RepairJob job) async {
    await _repairsRef.doc(job.id).update({
      ...job.toMap(),
      'updatedAt': Timestamp.now(),
    });
  }

  Future<void> deleteRepairJob(String jobId) async {
    await _repairsRef.doc(jobId).delete();
  }

  // ==================== STAFF / USERS ====================

  Stream<List<AppUser>> watchUsers() {
    return _usersRef.orderBy('createdAt', descending: true).snapshots().map(
          (snap) => snap.docs
              .map((d) => AppUser.fromMap(d.id, d.data()))
              .toList(),
        );
  }

  Future<void> updateUserRole(String uid, UserRole role) async {
    await _usersRef.doc(uid).update({'role': role.name});
  }

  Future<void> setUserActive(String uid, bool isActive) async {
    await _usersRef.doc(uid).update({'isActive': isActive});
  }

  // ==================== CUSTOMERS ====================

  Stream<List<Customer>> watchCustomers() {
    return _customersRef
        .orderBy('lastVisitAt', descending: true)
        .snapshots()
        .map(
          (snap) => snap.docs
              .map((d) => Customer.fromMap(d.id, d.data()))
              .toList(),
        );
  }

  Future<Customer?> findCustomerByPhone(String phone) async {
    final key = Customer.normalizePhone(phone);
    if (key.isEmpty) return null;
    final snap = await _customersRef.doc(key).get();
    if (!snap.exists || snap.data() == null) return null;
    return Customer.fromMap(snap.id, snap.data()!);
  }

  Future<void> saveCustomer({
    required String phone,
    required String name,
    String notes = '',
  }) async {
    final cleanPhone = phone.trim();
    final key = Customer.normalizePhone(cleanPhone);
    if (key.isEmpty) {
      throw Exception('A valid phone number is required.');
    }

    final docRef = _customersRef.doc(key);
    final existing = await docRef.get();
    final now = Timestamp.now();

    if (existing.exists) {
      await docRef.update({
        if (name.trim().isNotEmpty) 'name': name.trim(),
        'phone': cleanPhone,
        'notes': notes.trim(),
        'lastVisitAt': now,
      });
    } else {
      await docRef.set({
        'name': name.trim().isEmpty ? 'Walk-in Customer' : name.trim(),
        'phone': cleanPhone,
        'notes': notes.trim(),
        'totalPurchases': 0,
        'totalSpent': 0.0,
        'totalRepairs': 0,
        'createdAt': now,
        'lastVisitAt': now,
      });
    }
  }

  Future<void> deleteCustomer(String id) async {
    await _customersRef.doc(id).delete();
  }

  Future<void> _upsertCustomerFromActivity({
    required String phone,
    required String name,
    int purchaseCountDelta = 0,
    double spentDelta = 0,
    int repairCountDelta = 0,
  }) async {
    final cleanPhone = phone.trim();
    final key = Customer.normalizePhone(cleanPhone);
    if (key.isEmpty) return;

    try {
      final docRef = _customersRef.doc(key);
      final snap = await docRef.get();
      final now = Timestamp.now();

      if (snap.exists) {
        await docRef.update({
          if (name.trim().isNotEmpty) 'name': name.trim(),
          'phone': cleanPhone,
          if (purchaseCountDelta != 0)
            'totalPurchases': FieldValue.increment(purchaseCountDelta),
          if (spentDelta != 0) 'totalSpent': FieldValue.increment(spentDelta),
          if (repairCountDelta != 0)
            'totalRepairs': FieldValue.increment(repairCountDelta),
          'lastVisitAt': now,
        });
      } else {
        await docRef.set({
          'name': name.trim().isEmpty ? 'Walk-in Customer' : name.trim(),
          'phone': cleanPhone,
          'notes': '',
          'totalPurchases': purchaseCountDelta,
          'totalSpent': spentDelta,
          'totalRepairs': repairCountDelta,
          'createdAt': now,
          'lastVisitAt': now,
        });
      }
    } catch (_) {
      // Do not fail a sale/repair if customer profile upsert fails.
    }
  }

  // ==================== HELPERS ====================

  static String generateInvoiceNo() {
    final now = DateTime.now();
    final stamp =
        '${now.year.toString().substring(2)}${now.month.toString().padLeft(2, '0')}${now.day.toString().padLeft(2, '0')}';
    final rand = (now.millisecondsSinceEpoch % 10000).toString().padLeft(4, '0');
    return 'INV-$stamp-$rand';
  }

  static String generateTicketNo() {
    final now = DateTime.now();
    final stamp =
        '${now.year.toString().substring(2)}${now.month.toString().padLeft(2, '0')}${now.day.toString().padLeft(2, '0')}';
    final rand = (now.millisecondsSinceEpoch % 10000).toString().padLeft(4, '0');
    return 'SRV-$stamp-$rand';
  }
}
