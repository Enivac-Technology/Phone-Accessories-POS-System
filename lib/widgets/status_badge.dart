import 'package:flutter/material.dart';

import '../models/repair_job.dart';

class StatusBadge extends StatelessWidget {
  final String label;
  final Color color;

  const StatusBadge({
    super.key,
    required this.label,
    required this.color,
  });

  factory StatusBadge.fromRepairStatus(RepairStatus status) {
    Color color;
    switch (status) {
      case RepairStatus.pending:
        color = const Color(0xFFD97706); // Amber
        break;
      case RepairStatus.diagnosing:
        color = const Color(0xFF7C3AED); // Purple
        break;
      case RepairStatus.repairing:
        color = const Color(0xFF2563EB); // Blue
        break;
      case RepairStatus.ready:
        color = const Color(0xFF0D9488); // Teal
        break;
      case RepairStatus.delivered:
        color = const Color(0xFF16A34A); // Green
        break;
      case RepairStatus.cancelled:
        color = const Color(0xFFDC2626); // Red
        break;
    }
    return StatusBadge(label: status.label, color: color);
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
