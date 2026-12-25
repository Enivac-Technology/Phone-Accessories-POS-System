import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../models/app_user.dart';
import '../../providers/auth_provider.dart';
import '../service/service_pos_screen.dart';
import 'cashier_bills_screen.dart';
import 'cashier_history_screen.dart';
import 'pos_screen.dart';

class CashierShell extends StatefulWidget {
  final VoidCallback? onSwitchToAdmin;

  const CashierShell({super.key, this.onSwitchToAdmin});

  @override
  State<CashierShell> createState() => _CashierShellState();
}

class _CashierShellState extends State<CashierShell> {
  int _selectedIndex = 0;

  static const _destinations = [
    (
      icon: Icons.point_of_sale_outlined,
      selectedIcon: Icons.point_of_sale_rounded,
      label: 'POS Sales',
    ),
    (
      icon: Icons.build_outlined,
      selectedIcon: Icons.build_rounded,
      label: 'Phone Repairs',
    ),
    (
      icon: Icons.assignment_return_outlined,
      selectedIcon: Icons.assignment_return_rounded,
      label: 'Bills & Returns',
    ),
    (
      icon: Icons.receipt_long_outlined,
      selectedIcon: Icons.receipt_long_rounded,
      label: 'Today',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AuthProvider>().user;
    final isWide = MediaQuery.of(context).size.width >= 880;

    final pages = const [
      PosScreen(),
      ServicePosScreen(),
      CashierBillsScreen(),
      CashierHistoryScreen(),
    ];

    return Scaffold(
      drawer: isWide
          ? null
          : Drawer(
              child: _CashierSidebar(
                destinations: _destinations,
                selectedIndex: _selectedIndex,
                user: user,
                onSelect: (i) {
                  setState(() => _selectedIndex = i);
                  Navigator.of(context).pop();
                },
                onSwitchToAdmin: widget.onSwitchToAdmin == null
                    ? null
                    : () {
                        Navigator.of(context).pop();
                        widget.onSwitchToAdmin!();
                      },
                onSignOut: () => context.read<AuthProvider>().signOut(),
              ),
            ),
      appBar: isWide
          ? null
          : AppBar(
              title: Row(
                children: [
                  const Icon(
                    Icons.storefront_rounded,
                    color: AppTheme.primary,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _destinations[_selectedIndex].label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                ],
              ),
              actions: [
                if (widget.onSwitchToAdmin != null)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: OutlinedButton.icon(
                      onPressed: widget.onSwitchToAdmin,
                      icon: const Icon(
                        Icons.admin_panel_settings_outlined,
                        size: 18,
                      ),
                      label: const Text('Admin'),
                    ),
                  ),
                IconButton(
                  tooltip: 'Sign Out',
                  icon: const Icon(Icons.logout_rounded),
                  onPressed: () => context.read<AuthProvider>().signOut(),
                ),
                const SizedBox(width: 6),
              ],
            ),
      body: Row(
        children: [
          if (isWide)
            _CashierSidebar(
              destinations: _destinations,
              selectedIndex: _selectedIndex,
              user: user,
              onSelect: (i) => setState(() => _selectedIndex = i),
              onSwitchToAdmin: widget.onSwitchToAdmin,
              onSignOut: () => context.read<AuthProvider>().signOut(),
            ),
          Expanded(
            child: Column(
              children: [
                if (isWide)
                  _CashierTopBar(
                    title: _destinations[_selectedIndex].label,
                    onSwitchToAdmin: widget.onSwitchToAdmin,
                  ),
                Expanded(child: pages[_selectedIndex]),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CashierSidebar extends StatelessWidget {
  final List<({IconData icon, IconData selectedIcon, String label})>
      destinations;
  final int selectedIndex;
  final AppUser? user;
  final ValueChanged<int> onSelect;
  final VoidCallback? onSwitchToAdmin;
  final VoidCallback onSignOut;

  const _CashierSidebar({
    required this.destinations,
    required this.selectedIndex,
    required this.user,
    required this.onSelect,
    required this.onSwitchToAdmin,
    required this.onSignOut,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 248,
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color(0xFF0F172A),
            Color(0xFF172554),
          ],
        ),
        boxShadow: [
          BoxShadow(
            color: Color(0x220F172A),
            blurRadius: 18,
            offset: Offset(4, 0),
          ),
        ],
      ),
      child: Column(
        children: [
          // Brand Header
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 22, 20, 18),
            child: Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Image.asset(
                    'assets/images/app_icon.png',
                    width: 42,
                    height: 42,
                    fit: BoxFit.cover,
                  ),
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Tecno Mobile',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.3,
                        ),
                      ),
                      SizedBox(height: 2),
                      Text(
                        'CASHIER POS',
                        style: TextStyle(
                          color: Color(0xFF2DD4BF),
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1.1,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Divider(
            height: 1,
            color: Colors.white.withValues(alpha: 0.08),
          ),
          const SizedBox(height: 14),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'MENU',
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.45),
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.1,
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          // Navigation Items
          Expanded(
            child: ListView.separated(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              itemCount: destinations.length,
              separatorBuilder: (_, __) => const SizedBox(height: 4),
              itemBuilder: (context, index) {
                final d = destinations[index];
                final isSelected = index == selectedIndex;

                return Material(
                  color: Colors.transparent,
                  child: InkWell(
                    onTap: () => onSelect(index),
                    borderRadius: BorderRadius.circular(12),
                    hoverColor: Colors.white.withValues(alpha: 0.06),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 180),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      decoration: BoxDecoration(
                        gradient: isSelected
                            ? const LinearGradient(
                                colors: [
                                  Color(0xFF2563EB),
                                  Color(0xFF0D9488),
                                ],
                              )
                            : null,
                        borderRadius: BorderRadius.circular(12),
                        boxShadow: isSelected
                            ? [
                                BoxShadow(
                                  color: const Color(0xFF2563EB)
                                      .withValues(alpha: 0.32),
                                  blurRadius: 12,
                                  offset: const Offset(0, 4),
                                ),
                              ]
                            : null,
                      ),
                      child: Row(
                        children: [
                          Icon(
                            isSelected ? d.selectedIcon : d.icon,
                            size: 20,
                            color: isSelected
                                ? Colors.white
                                : Colors.white.withValues(alpha: 0.7),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              d.label,
                              style: TextStyle(
                                color: isSelected
                                    ? Colors.white
                                    : Colors.white.withValues(alpha: 0.8),
                                fontSize: 14,
                                fontWeight: isSelected
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                              ),
                            ),
                          ),
                          if (isSelected)
                            Container(
                              width: 6,
                              height: 6,
                              decoration: const BoxDecoration(
                                color: Colors.white,
                                shape: BoxShape.circle,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          // Admin Quick Switch (only if Admin is viewing Cashier)
          if (onSwitchToAdmin != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
              child: Material(
                color: Colors.white.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(12),
                child: InkWell(
                  onTap: onSwitchToAdmin,
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 11,
                    ),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.14),
                      ),
                    ),
                    child: const Row(
                      children: [
                        Icon(
                          Icons.admin_panel_settings_rounded,
                          color: Color(0xFF2DD4BF),
                          size: 19,
                        ),
                        SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'Open Admin Panel',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        Icon(
                          Icons.open_in_new_rounded,
                          color: Colors.white70,
                          size: 15,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          Divider(
            height: 1,
            color: Colors.white.withValues(alpha: 0.08),
          ),
          // User Profile & Sign Out Footer
          Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 18,
                  backgroundColor: AppTheme.secondary.withValues(alpha: 0.25),
                  child: const Icon(
                    Icons.person_rounded,
                    size: 18,
                    color: Color(0xFF2DD4BF),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        user?.name ?? 'Cashier',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Text(
                        user?.role.label ?? 'Cashier',
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.55),
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Sign Out',
                  onPressed: onSignOut,
                  icon: Icon(
                    Icons.logout_rounded,
                    size: 19,
                    color: Colors.white.withValues(alpha: 0.75),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CashierTopBar extends StatelessWidget {
  final String title;
  final VoidCallback? onSwitchToAdmin;

  const _CashierTopBar({
    required this.title,
    required this.onSwitchToAdmin,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 62,
      padding: const EdgeInsets.symmetric(horizontal: 22),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border(
          bottom: BorderSide(color: Colors.grey.shade200),
        ),
      ),
      child: Row(
        children: [
          Text(
            title,
            style: const TextStyle(
              fontSize: 19,
              fontWeight: FontWeight.bold,
              color: Color(0xFF0F172A),
            ),
          ),
          const SizedBox(width: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
            decoration: BoxDecoration(
              color: AppTheme.primary.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(20),
            ),
            child: const Text(
              'Live',
              style: TextStyle(
                color: AppTheme.primary,
                fontSize: 11,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const Spacer(),
          if (onSwitchToAdmin != null)
            OutlinedButton.icon(
              onPressed: onSwitchToAdmin,
              icon: const Icon(Icons.admin_panel_settings_outlined, size: 17),
              label: const Text('Admin View'),
            ),
        ],
      ),
    );
  }
}
