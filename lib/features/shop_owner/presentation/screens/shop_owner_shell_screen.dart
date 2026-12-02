import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../../app/theme/app_colors.dart';

/// Shop Owner application shell with 5-tab Material 3 NavigationBar.
class ShopOwnerShellScreen extends StatelessWidget {
  final Widget child;

  const ShopOwnerShellScreen({
    super.key,
    required this.child,
  });

  int _calculateSelectedIndex(BuildContext context) {
    final location = GoRouterState.of(context).uri.path;
    if (location.startsWith('/shop-owner/bookings')) return 1;
    if (location.startsWith('/shop-owner/slots')) return 2;
    if (location.startsWith('/shop-owner/earnings')) return 3;
    if (location.startsWith('/shop-owner/profile') ||
        location.startsWith('/shop-owner/settings')) return 4;
    return 0; // default to Dashboard
  }

  void _onItemTapped(int index, BuildContext context) {
    switch (index) {
      case 0:
        context.go('/shop-owner/dashboard');
        break;
      case 1:
        context.go('/shop-owner/bookings');
        break;
      case 2:
        context.go('/shop-owner/slots');
        break;
      case 3:
        context.go('/shop-owner/earnings');
        break;
      case 4:
        context.go('/shop-owner/profile');
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final selectedIndex = _calculateSelectedIndex(context);

    return Scaffold(
      backgroundColor: AppColors.background,
      body: child,
      bottomNavigationBar: NavigationBar(
        selectedIndex: selectedIndex,
        onDestinationSelected: (index) => _onItemTapped(index, context),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.dashboard_outlined),
            selectedIcon: Icon(Icons.dashboard),
            label: 'Dashboard',
          ),
          NavigationDestination(
            icon: Icon(Icons.calendar_today_outlined),
            selectedIcon: Icon(Icons.calendar_today),
            label: 'Bookings',
          ),
          NavigationDestination(
            icon: Icon(Icons.access_time_outlined),
            selectedIcon: Icon(Icons.access_time),
            label: 'Slots',
          ),
          NavigationDestination(
            icon: Icon(Icons.currency_rupee_outlined),
            selectedIcon: Icon(Icons.currency_rupee),
            label: 'Earnings',
          ),
          NavigationDestination(
            icon: Icon(Icons.storefront_outlined),
            selectedIcon: Icon(Icons.storefront),
            label: 'Shop',
          ),
        ],
      ),
    );
  }
}
