import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../models/app_user.dart';
import '../../providers/auth_provider.dart';
import '../../services/auth_service.dart';
import '../../services/firestore_service.dart';
import '../../widgets/status_badge.dart';

class StaffScreen extends StatelessWidget {
  const StaffScreen({super.key});

  Future<void> _openCreateStaffDialog(BuildContext context) async {
    final authService = context.read<AuthService>();
    await showDialog<void>(
      context: context,
      builder: (_) => _CreateStaffDialog(authService: authService),
    );
  }

  @override
  Widget build(BuildContext context) {
    final firestore = context.read<FirestoreService>();
    final currentUid = context.watch<AuthProvider>().user?.uid;

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Column(
        children: [
          Container(
            color: Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Staff & Access Control',
                        style: Theme.of(context)
                            .textTheme
                            .titleMedium
                            ?.copyWith(fontWeight: FontWeight.bold),
                      ),
                      Text(
                        'Manage Admin and Cashier accounts for your shop.',
                        style: TextStyle(
                          color: Colors.grey.shade600,
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                ),
                ElevatedButton.icon(
                  onPressed: () => _openCreateStaffDialog(context),
                  icon: const Icon(Icons.person_add_alt_1),
                  label: const Text('Add Staff'),
                ),
              ],
            ),
          ),
          Expanded(
            child: StreamBuilder<List<AppUser>>(
              stream: firestore.watchUsers(),
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (snapshot.hasError) {
                  return Center(child: Text('Error: ${snapshot.error}'));
                }

                final users = snapshot.data ?? [];
                if (users.isEmpty) {
                  return const Center(child: Text('No users found.'));
                }

                return ListView.separated(
                  padding: const EdgeInsets.all(16),
                  itemCount: users.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 8),
                  itemBuilder: (context, index) {
                    final u = users[index];
                    final isSelf = u.uid == currentUid;

                    return Card(
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                CircleAvatar(
                                  backgroundColor: u.isAdmin
                                      ? AppTheme.primary.withValues(alpha: 0.14)
                                      : AppTheme.secondary
                                          .withValues(alpha: 0.14),
                                  child: Icon(
                                    u.isAdmin ? Icons.shield : Icons.person,
                                    color: u.isAdmin
                                        ? AppTheme.primary
                                        : AppTheme.secondary,
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Wrap(
                                        spacing: 8,
                                        runSpacing: 4,
                                        crossAxisAlignment:
                                            WrapCrossAlignment.center,
                                        children: [
                                          Text(
                                            u.name,
                                            style: const TextStyle(
                                              fontWeight: FontWeight.bold,
                                              fontSize: 15,
                                            ),
                                          ),
                                          if (isSelf)
                                            const StatusBadge(
                                              label: 'You',
                                              color: AppTheme.primary,
                                            ),
                                        ],
                                      ),
                                      const SizedBox(height: 3),
                                      Text(
                                        '${u.email} • Joined ${Formatters.date(u.createdAt)}',
                                        style: TextStyle(
                                          fontSize: 12.5,
                                          color: Colors.grey.shade600,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                if (!isSelf)
                                  PopupMenuButton<String>(
                                    onSelected: (action) async {
                                      if (action == 'role_admin') {
                                        await firestore.updateUserRole(
                                          u.uid,
                                          UserRole.admin,
                                        );
                                      } else if (action == 'role_cashier') {
                                        await firestore.updateUserRole(
                                          u.uid,
                                          UserRole.cashier,
                                        );
                                      } else if (action == 'role_service') {
                                        await firestore.updateUserRole(
                                          u.uid,
                                          UserRole.service,
                                        );
                                      } else if (action == 'toggle_active') {
                                        await firestore.setUserActive(
                                          u.uid,
                                          !u.isActive,
                                        );
                                      }
                                    },
                                    itemBuilder: (_) => [
                                      if (u.role != UserRole.admin)
                                        const PopupMenuItem(
                                          value: 'role_admin',
                                          child: Text('Set as Admin'),
                                        ),
                                      if (u.role != UserRole.cashier)
                                        const PopupMenuItem(
                                          value: 'role_cashier',
                                          child: Text('Set as Cashier / Staff'),
                                        ),
                                      if (u.role != UserRole.service)
                                        const PopupMenuItem(
                                          value: 'role_service',
                                          child:
                                              Text('Set as Service & Repair'),
                                        ),
                                      PopupMenuItem(
                                        value: 'toggle_active',
                                        child: Text(
                                          u.isActive
                                              ? 'Deactivate Account'
                                              : 'Reactivate Account',
                                        ),
                                      ),
                                    ],
                                  ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Wrap(
                              spacing: 8,
                              runSpacing: 6,
                              children: [
                                StatusBadge(
                                  label: u.role.label,
                                  color: u.isAdmin
                                      ? AppTheme.primary
                                      : AppTheme.secondary,
                                ),
                                if (!u.isActive)
                                  const StatusBadge(
                                    label: 'Inactive',
                                    color: AppTheme.danger,
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _CreateStaffDialog extends StatefulWidget {
  final AuthService authService;

  const _CreateStaffDialog({required this.authService});

  @override
  State<_CreateStaffDialog> createState() => _CreateStaffDialogState();
}

class _CreateStaffDialogState extends State<_CreateStaffDialog> {
  final _formKey = GlobalKey<FormState>();
  final _nameCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  UserRole _role = UserRole.cashier;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _emailCtrl.dispose();
    _passwordCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.authService.createStaffAccount(
        name: _nameCtrl.text,
        email: _emailCtrl.text,
        password: _passwordCtrl.text,
        role: _role,
      );
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Add Staff Account'),
      content: SizedBox(
        width: 420,
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (_error != null) ...[
                Text(_error!, style: const TextStyle(color: AppTheme.danger)),
                const SizedBox(height: 10),
              ],
              TextFormField(
                controller: _nameCtrl,
                decoration: const InputDecoration(labelText: 'Full Name *'),
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? 'Required' : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _emailCtrl,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(labelText: 'Email Address *'),
                validator: (v) => (v == null || !v.contains('@'))
                    ? 'Enter a valid email'
                    : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _passwordCtrl,
                obscureText: true,
                decoration: const InputDecoration(
                  labelText: 'Temporary Password *',
                  hintText: 'Minimum 6 characters',
                ),
                validator: (v) =>
                    (v == null || v.length < 6) ? 'Min 6 characters' : null,
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<UserRole>(
                initialValue: _role,
                decoration: const InputDecoration(labelText: 'Dashboard Role'),
                items: UserRole.values
                    .map((r) => DropdownMenuItem(value: r, child: Text(r.label)))
                    .toList(),
                onChanged: (v) {
                  if (v != null) setState(() => _role = v);
                },
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: _saving ? null : _submit,
          child: Text(_saving ? 'Creating...' : 'Create Account'),
        ),
      ],
    );
  }
}
