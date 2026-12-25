import 'package:cloud_firestore/cloud_firestore.dart';

class PaymentMethods {
  static const String cash = 'Cash';
  static const String card = 'Card';
  static const String bankTransfer = 'Bank Transfer';

  static const List<String> all = [cash, card, bankTransfer];
}

enum ReturnCondition {
  good('Good (Restock)'),
  damaged('Damaged'),
  expired('Expired');

  final String label;
  const ReturnCondition(this.label);

  bool get restockInventory => this == ReturnCondition.good;

  static ReturnCondition fromString(String? value) {
    return ReturnCondition.values.firstWhere(
      (c) => c.name == value,
      orElse: () => ReturnCondition.good,
    );
  }
}

class SaleReturnRecord {
  final String productId;
  final String productName;
  final String sku;
  final double unitPrice;
  final int quantity;
  final ReturnCondition condition;
  final double refundAmount;
  final String note;
  final String returnedByName;
  final DateTime returnedAt;

  const SaleReturnRecord({
    required this.productId,
    required this.productName,
    required this.sku,
    required this.unitPrice,
    required this.quantity,
    required this.condition,
    required this.refundAmount,
    this.note = '',
    required this.returnedByName,
    required this.returnedAt,
  });

  factory SaleReturnRecord.fromMap(Map<String, dynamic> data) {
    final ts = data['returnedAt'];
    return SaleReturnRecord(
      productId: (data['productId'] ?? '') as String,
      productName: (data['productName'] ?? '') as String,
      sku: (data['sku'] ?? '') as String,
      unitPrice: (data['unitPrice'] as num? ?? 0).toDouble(),
      quantity: (data['quantity'] as num? ?? 1).toInt(),
      condition: ReturnCondition.fromString(data['condition'] as String?),
      refundAmount: (data['refundAmount'] as num? ?? 0).toDouble(),
      note: (data['note'] ?? '') as String,
      returnedByName: (data['returnedByName'] ?? '') as String,
      returnedAt: ts is Timestamp ? ts.toDate() : DateTime.now(),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'productId': productId,
      'productName': productName,
      'sku': sku,
      'unitPrice': unitPrice,
      'quantity': quantity,
      'condition': condition.name,
      'refundAmount': refundAmount,
      'note': note,
      'returnedByName': returnedByName,
      'returnedAt': Timestamp.fromDate(returnedAt),
    };
  }
}

class SaleItem {
  final String productId;
  final String productName;
  final String sku;
  final double unitPrice;
  final double itemDiscount;
  final String warrantyPeriod;
  final int quantity;

  const SaleItem({
    required this.productId,
    required this.productName,
    required this.sku,
    required this.unitPrice,
    this.itemDiscount = 0,
    this.warrantyPeriod = '',
    required this.quantity,
  });

  double get lineTotal => unitPrice * quantity;

  factory SaleItem.fromMap(Map<String, dynamic> data) {
    return SaleItem(
      productId: (data['productId'] ?? '') as String,
      productName: (data['productName'] ?? '') as String,
      sku: (data['sku'] ?? '') as String,
      unitPrice: (data['unitPrice'] as num? ?? 0).toDouble(),
      itemDiscount: (data['itemDiscount'] as num? ?? 0).toDouble(),
      warrantyPeriod: (data['warrantyPeriod'] ?? '') as String,
      quantity: (data['quantity'] as num? ?? 1).toInt(),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'productId': productId,
      'productName': productName,
      'sku': sku,
      'unitPrice': unitPrice,
      'itemDiscount': itemDiscount,
      'warrantyPeriod': warrantyPeriod,
      'quantity': quantity,
      'lineTotal': lineTotal,
    };
  }
}

class Sale {
  final String id;
  final String invoiceNo;
  final List<SaleItem> items;
  final double subtotal;
  final double discount;
  final double total;
  final double cashGiven;
  final double balance;
  final String paymentMethod;
  final String customerName;
  final String customerPhone;
  final String cashierId;
  final String cashierName;
  final DateTime createdAt;
  final List<SaleReturnRecord> returns;

  const Sale({
    required this.id,
    required this.invoiceNo,
    required this.items,
    required this.subtotal,
    required this.discount,
    required this.total,
    this.cashGiven = 0,
    this.balance = 0,
    required this.paymentMethod,
    this.customerName = '',
    this.customerPhone = '',
    required this.cashierId,
    required this.cashierName,
    required this.createdAt,
    this.returns = const [],
  });

  int get totalItemCount =>
      items.fold<int>(0, (sum, item) => sum + item.quantity);

  int returnedQtyFor(String productId) => returns
      .where((r) => r.productId == productId)
      .fold<int>(0, (sum, r) => sum + r.quantity);

  int get totalReturnedUnits =>
      returns.fold<int>(0, (sum, r) => sum + r.quantity);

  double get totalRefunded =>
      returns.fold<double>(0, (sum, r) => sum + r.refundAmount);

  bool get hasReturns => returns.isNotEmpty;

  bool get isFullyReturned =>
      items.isNotEmpty &&
      items.every((item) => returnedQtyFor(item.productId) >= item.quantity);

  factory Sale.fromMap(String id, Map<String, dynamic> data) {
    final rawItems = (data['items'] as List<dynamic>? ?? []);
    final rawReturns = (data['returns'] as List<dynamic>? ?? []);
    final created = data['createdAt'];
    return Sale(
      id: id,
      invoiceNo: (data['invoiceNo'] ?? '') as String,
      items: rawItems
          .map((e) => SaleItem.fromMap(Map<String, dynamic>.from(e as Map)))
          .toList(),
      subtotal: (data['subtotal'] as num? ?? 0).toDouble(),
      discount: (data['discount'] as num? ?? 0).toDouble(),
      total: (data['total'] as num? ?? 0).toDouble(),
      cashGiven: (data['cashGiven'] as num? ?? 0).toDouble(),
      balance: (data['balance'] as num? ?? 0).toDouble(),
      paymentMethod: (data['paymentMethod'] ?? PaymentMethods.cash) as String,
      customerName: (data['customerName'] ?? '') as String,
      customerPhone: (data['customerPhone'] ?? '') as String,
      cashierId: (data['cashierId'] ?? '') as String,
      cashierName: (data['cashierName'] ?? '') as String,
      createdAt: created is Timestamp ? created.toDate() : DateTime.now(),
      returns: rawReturns
          .map(
            (e) =>
                SaleReturnRecord.fromMap(Map<String, dynamic>.from(e as Map)),
          )
          .toList(),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'invoiceNo': invoiceNo,
      'items': items.map((e) => e.toMap()).toList(),
      'subtotal': subtotal,
      'discount': discount,
      'total': total,
      'cashGiven': cashGiven,
      'balance': balance,
      'paymentMethod': paymentMethod,
      'customerName': customerName,
      'customerPhone': customerPhone,
      'cashierId': cashierId,
      'cashierName': cashierName,
      'createdAt': Timestamp.fromDate(createdAt),
      'returns': returns.map((e) => e.toMap()).toList(),
    };
  }
}
