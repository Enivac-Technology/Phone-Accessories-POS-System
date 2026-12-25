import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Prompts the user twice before performing a destructive delete action.
Future<bool> confirmDeleteTwice(
  BuildContext context, {
  required String itemName,
  String itemType = 'item',
}) async {
  final firstConfirm = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text('Delete $itemType?'),
      content: Text('Are you sure you want to delete "$itemName"?'),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(false),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(true),
          style: TextButton.styleFrom(foregroundColor: AppTheme.danger),
          child: const Text('Delete'),
        ),
      ],
    ),
  );

  if (firstConfirm != true || !context.mounted) return false;

  final secondConfirm = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Row(
        children: [
          Icon(Icons.warning_amber_rounded, color: AppTheme.danger),
          SizedBox(width: 8),
          Text('Confirm Permanent Delete'),
        ],
      ),
      content: Text(
        'This action cannot be undone. Permanently delete "$itemName"?',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(false),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: () => Navigator.of(ctx).pop(true),
          style: ElevatedButton.styleFrom(
            backgroundColor: AppTheme.danger,
            foregroundColor: Colors.white,
          ),
          child: const Text('Yes, Delete Permanently'),
        ),
      ],
    ),
  );

  return secondConfirm == true;
}
