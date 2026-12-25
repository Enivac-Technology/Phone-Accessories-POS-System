import 'package:cloud_firestore/cloud_firestore.dart';

class ProductCategories {
  static const List<String> all = [
    'Cases & Covers',
    'Tempered Glass',
    'Chargers & Adapters',
    'Cables',
    'Earphones & Audio',
    'Power Banks',
    'Smart Watches',
    'Spare Parts',
    'Other',
  ];
}

class Product {
  final String id;
  final String name;
  final String sku;
  final String category;
  final String brand;
  final double price;
  final double costPrice;
  final double discount;
  final String warrantyPeriod;
  final int stockQty;
  final int lowStockThreshold;
  final bool isActive;
  final DateTime updatedAt;

  const Product({
    required this.id,
    required this.name,
    required this.sku,
    required this.category,
    required this.brand,
    required this.price,
    required this.costPrice,
    this.discount = 0,
    this.warrantyPeriod = '',
    required this.stockQty,
    this.lowStockThreshold = 5,
    this.isActive = true,
    required this.updatedAt,
  });

  bool get isLowStock => stockQty <= lowStockThreshold;
  bool get isOutOfStock => stockQty <= 0;
  bool get hasDiscount => discount > 0;
  double get effectivePrice => (price - discount).clamp(0, double.infinity);

  factory Product.fromMap(String id, Map<String, dynamic> data) {
    final updated = data['updatedAt'];
    return Product(
      id: id,
      name: (data['name'] ?? '') as String,
      sku: (data['sku'] ?? '') as String,
      category: (data['category'] ?? 'Other') as String,
      brand: (data['brand'] ?? '') as String,
      price: (data['price'] as num? ?? 0).toDouble(),
      costPrice: (data['costPrice'] as num? ?? 0).toDouble(),
      discount: (data['discount'] as num? ?? 0).toDouble(),
      warrantyPeriod: (data['warrantyPeriod'] ?? '') as String,
      stockQty: (data['stockQty'] as num? ?? 0).toInt(),
      lowStockThreshold: (data['lowStockThreshold'] as num? ?? 5).toInt(),
      isActive: (data['isActive'] ?? true) as bool,
      updatedAt: updated is Timestamp ? updated.toDate() : DateTime.now(),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'name': name,
      'sku': sku,
      'category': category,
      'brand': brand,
      'price': price,
      'costPrice': costPrice,
      'discount': discount,
      'warrantyPeriod': warrantyPeriod,
      'stockQty': stockQty,
      'lowStockThreshold': lowStockThreshold,
      'isActive': isActive,
      'updatedAt': Timestamp.fromDate(updatedAt),
    };
  }
}
