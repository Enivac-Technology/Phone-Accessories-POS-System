import 'package:cloud_firestore/cloud_firestore.dart';

class Customer {
  final String id; // Normalized phone number (unique key)
  final String name;
  final String phone;
  final String notes;
  final int totalPurchases;
  final double totalSpent;
  final int totalRepairs;
  final DateTime createdAt;
  final DateTime lastVisitAt;

  const Customer({
    required this.id,
    required this.name,
    required this.phone,
    this.notes = '',
    this.totalPurchases = 0,
    this.totalSpent = 0,
    this.totalRepairs = 0,
    required this.createdAt,
    required this.lastVisitAt,
  });

  /// Normalizes a phone number to digits-only so formatting differences
  /// (spaces, dashes) still resolve to the same unique customer record.
  static String normalizePhone(String raw) {
    return raw.replaceAll(RegExp(r'[^0-9]'), '').trim();
  }

  factory Customer.fromMap(String id, Map<String, dynamic> data) {
    final created = data['createdAt'];
    final lastVisit = data['lastVisitAt'];
    return Customer(
      id: id,
      name: (data['name'] ?? '') as String,
      phone: (data['phone'] ?? id) as String,
      notes: (data['notes'] ?? '') as String,
      totalPurchases: (data['totalPurchases'] as num? ?? 0).toInt(),
      totalSpent: (data['totalSpent'] as num? ?? 0).toDouble(),
      totalRepairs: (data['totalRepairs'] as num? ?? 0).toInt(),
      createdAt: created is Timestamp ? created.toDate() : DateTime.now(),
      lastVisitAt: lastVisit is Timestamp ? lastVisit.toDate() : DateTime.now(),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'name': name,
      'phone': phone,
      'notes': notes,
      'totalPurchases': totalPurchases,
      'totalSpent': totalSpent,
      'totalRepairs': totalRepairs,
      'createdAt': Timestamp.fromDate(createdAt),
      'lastVisitAt': Timestamp.fromDate(lastVisitAt),
    };
  }
}
