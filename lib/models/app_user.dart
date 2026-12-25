import 'package:cloud_firestore/cloud_firestore.dart';

enum UserRole {
  admin,
  cashier,
  service;

  String get label {
    switch (this) {
      case UserRole.admin:
        return 'Admin';
      case UserRole.cashier:
        return 'Cashier / Staff';
      case UserRole.service:
        return 'Service & Repair';
    }
  }

  static UserRole fromString(String? value) {
    switch (value?.toLowerCase()) {
      case 'admin':
        return UserRole.admin;
      case 'service':
        return UserRole.service;
      default:
        return UserRole.cashier;
    }
  }
}

class AppUser {
  final String uid;
  final String name;
  final String email;
  final UserRole role;
  final bool isActive;
  final DateTime createdAt;

  const AppUser({
    required this.uid,
    required this.name,
    required this.email,
    required this.role,
    this.isActive = true,
    required this.createdAt,
  });

  bool get isAdmin => role == UserRole.admin;
  bool get isService => role == UserRole.service;

  factory AppUser.fromMap(String uid, Map<String, dynamic> data) {
    final created = data['createdAt'];
    return AppUser(
      uid: uid,
      name: (data['name'] ?? '') as String,
      email: (data['email'] ?? '') as String,
      role: UserRole.fromString(data['role'] as String?),
      isActive: (data['isActive'] ?? true) as bool,
      createdAt: created is Timestamp ? created.toDate() : DateTime.now(),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'name': name,
      'email': email,
      'role': role.name,
      'isActive': isActive,
      'createdAt': Timestamp.fromDate(createdAt),
    };
  }
}
