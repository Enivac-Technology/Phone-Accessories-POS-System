import 'package:cloud_firestore/cloud_firestore.dart';

class StockBatch {
  final String id;
  final String batchNo;
  final int quantity;
  final double costPrice;
  final double sellingPrice;
  final String supplier;
  final String notes;
  final DateTime receivedAt;

  const StockBatch({
    required this.id,
    required this.batchNo,
    required this.quantity,
    required this.costPrice,
    this.sellingPrice = 0,
    this.supplier = '',
    this.notes = '',
    required this.receivedAt,
  });

  factory StockBatch.fromMap(String id, Map<String, dynamic> data) {
    final ts = data['receivedAt'];
    return StockBatch(
      id: id,
      batchNo: (data['batchNo'] ?? '') as String,
      quantity: (data['quantity'] as num? ?? 0).toInt(),
      costPrice: (data['costPrice'] as num? ?? 0).toDouble(),
      sellingPrice: (data['sellingPrice'] as num? ?? 0).toDouble(),
      supplier: (data['supplier'] ?? '') as String,
      notes: (data['notes'] ?? '') as String,
      receivedAt: ts is Timestamp ? ts.toDate() : DateTime.now(),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'batchNo': batchNo,
      'quantity': quantity,
      'costPrice': costPrice,
      'sellingPrice': sellingPrice,
      'supplier': supplier,
      'notes': notes,
      'receivedAt': Timestamp.fromDate(receivedAt),
    };
  }
}
