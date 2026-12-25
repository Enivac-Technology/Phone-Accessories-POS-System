import 'package:cloud_firestore/cloud_firestore.dart';

enum RepairStatus {
  pending,
  diagnosing,
  repairing,
  ready,
  delivered,
  cancelled;

  String get label {
    switch (this) {
      case RepairStatus.pending:
        return 'Pending';
      case RepairStatus.diagnosing:
        return 'Diagnosing';
      case RepairStatus.repairing:
        return 'In Repair';
      case RepairStatus.ready:
        return 'Ready for Pickup';
      case RepairStatus.delivered:
        return 'Delivered & Paid';
      case RepairStatus.cancelled:
        return 'Cancelled';
    }
  }

  static RepairStatus fromString(String? value) {
    return RepairStatus.values.firstWhere(
      (s) => s.name == value,
      orElse: () => RepairStatus.pending,
    );
  }
}

class RepairJob {
  final String id;
  final String ticketNo;
  final String customerName;
  final String customerPhone;
  final String deviceBrand;
  final String deviceModel;
  final String imeiOrSerial;
  final String issueDescription;
  final String technicianNotes;
  final double estimatedCost;
  final double finalCost;
  final double advancePaid;
  final double cashGiven;
  final double cashBalance;
  final RepairStatus status;
  final String paymentMethod;
  final bool isPaid;
  final String createdById;
  final String createdByName;
  final DateTime createdAt;
  final DateTime updatedAt;

  const RepairJob({
    required this.id,
    required this.ticketNo,
    required this.customerName,
    required this.customerPhone,
    required this.deviceBrand,
    required this.deviceModel,
    this.imeiOrSerial = '',
    required this.issueDescription,
    this.technicianNotes = '',
    required this.estimatedCost,
    required this.finalCost,
    this.advancePaid = 0,
    this.cashGiven = 0,
    this.cashBalance = 0,
    this.status = RepairStatus.pending,
    this.paymentMethod = 'Cash',
    this.isPaid = false,
    required this.createdById,
    required this.createdByName,
    required this.createdAt,
    required this.updatedAt,
  });

  static const double serviceProfitShare = 0.60;
  static const double adminProfitShare = 0.40;

  double get effectiveTotal => finalCost > 0 ? finalCost : estimatedCost;
  double get serviceProfit => effectiveTotal * serviceProfitShare;
  double get adminProfit => effectiveTotal * adminProfitShare;
  double get balanceDue =>
      isPaid ? 0 : (effectiveTotal - advancePaid).clamp(0, double.infinity);

  factory RepairJob.fromMap(String id, Map<String, dynamic> data) {
    final created = data['createdAt'];
    final updated = data['updatedAt'];
    return RepairJob(
      id: id,
      ticketNo: (data['ticketNo'] ?? '') as String,
      customerName: (data['customerName'] ?? '') as String,
      customerPhone: (data['customerPhone'] ?? '') as String,
      deviceBrand: (data['deviceBrand'] ?? '') as String,
      deviceModel: (data['deviceModel'] ?? '') as String,
      imeiOrSerial: (data['imeiOrSerial'] ?? '') as String,
      issueDescription: (data['issueDescription'] ?? '') as String,
      technicianNotes: (data['technicianNotes'] ?? '') as String,
      estimatedCost: (data['estimatedCost'] as num? ?? 0).toDouble(),
      finalCost: (data['finalCost'] as num? ?? 0).toDouble(),
      advancePaid: (data['advancePaid'] as num? ?? 0).toDouble(),
      cashGiven: (data['cashGiven'] as num? ?? 0).toDouble(),
      cashBalance: (data['cashBalance'] as num? ?? 0).toDouble(),
      status: RepairStatus.fromString(data['status'] as String?),
      paymentMethod: (data['paymentMethod'] ?? 'Cash') as String,
      isPaid: (data['isPaid'] ?? false) as bool,
      createdById: (data['createdById'] ?? '') as String,
      createdByName: (data['createdByName'] ?? '') as String,
      createdAt: created is Timestamp ? created.toDate() : DateTime.now(),
      updatedAt: updated is Timestamp ? updated.toDate() : DateTime.now(),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'ticketNo': ticketNo,
      'customerName': customerName,
      'customerPhone': customerPhone,
      'deviceBrand': deviceBrand,
      'deviceModel': deviceModel,
      'imeiOrSerial': imeiOrSerial,
      'issueDescription': issueDescription,
      'technicianNotes': technicianNotes,
      'estimatedCost': estimatedCost,
      'finalCost': finalCost,
      'advancePaid': advancePaid,
      'cashGiven': cashGiven,
      'cashBalance': cashBalance,
      'status': status.name,
      'paymentMethod': paymentMethod,
      'isPaid': isPaid,
      'createdById': createdById,
      'createdByName': createdByName,
      'createdAt': Timestamp.fromDate(createdAt),
      'updatedAt': Timestamp.fromDate(updatedAt),
    };
  }
}
