import 'package:flutter/foundation.dart';

import '../models/product.dart';
import '../models/sale.dart';

class CartLine {
  final Product product;
  int quantity;
  double? customDiscount;

  CartLine({required this.product, this.quantity = 1, this.customDiscount});

  double get effectiveDiscount =>
      (customDiscount ?? product.discount).clamp(0, product.price).toDouble();

  double get effectiveUnitPrice =>
      (product.price - effectiveDiscount).clamp(0, double.infinity).toDouble();

  double get totalLineDiscount => effectiveDiscount * quantity;

  double get lineTotal => effectiveUnitPrice * quantity;
}

class CartProvider extends ChangeNotifier {
  final Map<String, CartLine> _items = {};
  double _discount = 0;
  double _cashGiven = 0;
  String _paymentMethod = PaymentMethods.cash;
  String _customerName = '';
  String _customerPhone = '';

  List<CartLine> get items => _items.values.toList();
  bool get isEmpty => _items.isEmpty;
  int get totalUnits =>
      _items.values.fold<int>(0, (sum, line) => sum + line.quantity);
  double get grossSubtotal => _items.values
      .fold<double>(0, (sum, line) => sum + (line.product.price * line.quantity));
  double get subtotal =>
      _items.values.fold<double>(0, (sum, line) => sum + line.lineTotal);
  double get totalItemDiscounts =>
      _items.values.fold<double>(0, (sum, line) => sum + line.totalLineDiscount);
  double get discount => _discount;
  double get total => (subtotal - _discount).clamp(0, double.infinity);
  double get cashGiven => _cashGiven;
  double get balance => _cashGiven > 0 ? (_cashGiven - total) : 0;
  String get paymentMethod => _paymentMethod;
  String get customerName => _customerName;
  String get customerPhone => _customerPhone;

  /// Returns an error message if stock is exceeded, or null on success.
  String? addProduct(Product product) {
    if (product.stockQty <= 0) {
      return '${product.name} is out of stock.';
    }
    final existing = _items[product.id];
    if (existing != null) {
      if (existing.quantity >= product.stockQty) {
        return 'Only ${product.stockQty} units of ${product.name} in stock.';
      }
      existing.quantity += 1;
    } else {
      _items[product.id] = CartLine(product: product, quantity: 1);
    }
    notifyListeners();
    return null;
  }

  /// Sets an arbitrary quantity for a cart item. Removes it if <= 0.
  /// Returns an error message if stock is exceeded, or null on success.
  String? setQuantity(String productId, int quantity) {
    final existing = _items[productId];
    if (existing == null) return null;
    if (quantity <= 0) {
      _items.remove(productId);
    } else if (quantity > existing.product.stockQty) {
      return 'Only ${existing.product.stockQty} units of ${existing.product.name} in stock.';
    } else {
      existing.quantity = quantity;
    }
    if (_discount > subtotal) _discount = subtotal;
    notifyListeners();
    return null;
  }

  void setItemDiscount(String productId, double discount) {
    final existing = _items[productId];
    if (existing == null) return;
    existing.customDiscount =
        discount.clamp(0, existing.product.price).toDouble();
    if (_discount > subtotal) _discount = subtotal;
    notifyListeners();
  }

  void decrementProduct(String productId) {
    final existing = _items[productId];
    if (existing == null) return;
    if (existing.quantity <= 1) {
      _items.remove(productId);
    } else {
      existing.quantity -= 1;
    }
    if (_discount > subtotal) _discount = subtotal;
    notifyListeners();
  }

  void removeProduct(String productId) {
    _items.remove(productId);
    if (_discount > subtotal) _discount = subtotal;
    notifyListeners();
  }

  void setDiscount(double value) {
    _discount = value.clamp(0, subtotal);
    notifyListeners();
  }

  void setCashGiven(double value) {
    _cashGiven = value < 0 ? 0 : value;
    notifyListeners();
  }

  void setPaymentMethod(String method) {
    _paymentMethod = method;
    notifyListeners();
  }

  void setCustomer({String? name, String? phone}) {
    if (name != null) _customerName = name;
    if (phone != null) _customerPhone = phone;
    notifyListeners();
  }

  void clear() {
    _items.clear();
    _discount = 0;
    _cashGiven = 0;
    _paymentMethod = PaymentMethods.cash;
    _customerName = '';
    _customerPhone = '';
    notifyListeners();
  }
}
