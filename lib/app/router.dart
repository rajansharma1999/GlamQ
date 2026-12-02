import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../features/admin/presentation/screens/admin_analytics_screen.dart';
import '../features/admin/presentation/screens/admin_dashboard_screen.dart';
import '../features/admin/presentation/screens/admin_login_screen.dart';
import '../features/admin/presentation/screens/admin_shell_screen.dart';
import '../features/admin/presentation/screens/admin_shops_screen.dart';
import '../features/admin/presentation/screens/admin_users_screen.dart';
import '../features/auth/presentation/controllers/auth_controller.dart';
import '../features/auth/presentation/screens/auth_screen.dart';
import '../features/customer/domain/models/category_group.dart';
import '../features/customer/domain/models/customer_catalog.dart';
import '../features/customer/presentation/screens/customer_bookings_screen.dart';
import '../features/customer/presentation/screens/customer_category_group_screen.dart';
import '../features/customer/presentation/screens/customer_explore_screen.dart';
import '../features/customer/presentation/screens/customer_home_screen.dart';
import '../features/customer/presentation/screens/customer_service_selection_screen.dart';
import '../features/customer/presentation/screens/customer_shop_detail_screen.dart';
import '../features/customer/presentation/screens/customer_profile_screen.dart';
import '../features/customer/presentation/screens/customer_addresses_screen.dart';
import '../features/customer/presentation/screens/customer_edit_profile_screen.dart';
import '../features/customer/presentation/screens/customer_help_screen.dart';
import '../features/customer/presentation/screens/customer_notifications_screen.dart';
import '../features/customer/presentation/screens/customer_saved_shops_screen.dart';
import '../features/customer/presentation/screens/customer_security_screen.dart';
import '../features/customer/presentation/screens/customer_shell_screen.dart';
import '../features/shop_owner/presentation/screens/shop_owner_bookings_screen.dart';
import '../features/shop_owner/presentation/screens/shop_owner_dashboard_screen.dart';
import '../features/shop_owner/presentation/screens/shop_owner_earnings_screen.dart';
import '../features/shop_owner/presentation/screens/shop_owner_edit_profile_screen.dart';
import '../features/shop_owner/presentation/screens/shop_owner_help_screen.dart';
import '../features/shop_owner/presentation/screens/shop_owner_operating_hours_screen.dart';
import '../features/shop_owner/presentation/screens/shop_owner_profile_screen.dart';
import '../features/shop_owner/presentation/screens/shop_owner_security_screen.dart';
import '../features/shop_owner/presentation/screens/shop_owner_settings_screen.dart';
import '../features/shop_owner/presentation/screens/shop_owner_shell_screen.dart';
import '../features/shop_owner/presentation/screens/shop_owner_slots_screen.dart';
import '../features/shop_owner/presentation/screens/shop_partner_register_screen.dart';
import '../features/shop_owner/presentation/screens/shop_application_status_screen.dart';
import '../shared/models/user_role.dart';
import '../shared/widgets/design_system_preview_screen.dart';

/// Centralized route paths and names for GlamQ.
class AppRoutes {
  AppRoutes._();

  // Root & Preview
  static const String root = '/';
  static const String preview = '/preview';

  // Auth
  static const String auth = '/auth';

  // Customer
  static const String customer = '/customer';
  static const String customerHome = '/customer/home';
  static const String customerCategoryGroup = '/customer/category-group';
  static const String customerExplore = '/customer/explore';
  static const String customerShopDetail = '/customer/shop/:shopId';
  static String customerShopDetailPath(String shopId) =>
      '/customer/shop/${Uri.encodeComponent(shopId)}';
  static const String customerBookings = '/customer/bookings';
  static const String customerProfile = '/customer/profile';
  static const String customerEditProfile = '/customer/profile/edit';
  static const String customerSavedShops = '/customer/profile/saved-shops';
  static const String customerAddresses = '/customer/profile/addresses';
  static const String customerNotifications = '/customer/profile/notifications';
  static const String customerHelp = '/customer/profile/help';
  static const String customerSecurity = '/customer/profile/security';

  // Shop Owner & Partner Onboarding
  static const String partnerRegister = '/partner/register';
  static const String partnerApplicationStatus = '/partner/application-status';
  static const String shopOwner = '/shop-owner';
  static const String shopOwnerDashboard = '/shop-owner/dashboard';
  static const String shopOwnerBookings = '/shop-owner/bookings';
  static const String shopOwnerSlots = '/shop-owner/slots';
  static const String shopOwnerEarnings = '/shop-owner/earnings';
  static const String shopOwnerProfile = '/shop-owner/profile';
  static const String shopOwnerEditProfile = '/shop-owner/profile/edit';
  static const String shopOwnerOperatingHours = '/shop-owner/slots/operating-hours';
  static const String shopOwnerSettings = '/shop-owner/settings';
  static const String shopOwnerSecurity = '/shop-owner/settings/security';
  static const String shopOwnerHelp = '/shop-owner/settings/help';

  // Admin
  static const String admin = '/admin';
  static const String adminLogin = '/admin/login';
  static const String adminDashboard = '/admin/dashboard';
  static const String adminShops = '/admin/shops';
  static const String adminUsers = '/admin/users';
  static const String adminAnalytics = '/admin/analytics';
}

/// Central Riverpod provider for [GoRouter].
///
/// Features independent ShellRoutes for Customer, Shop Owner, and Admin portals,
/// allowing deep linking and distinct bottom navigation states.
/// Includes reactive route guards that redirect unauthenticated or unauthorized users.
final routerProvider = Provider<GoRouter>((ref) {
  final authNotifier = ValueNotifier<AuthState>(ref.read(authControllerProvider));
  ref.listen<AuthState>(authControllerProvider, (_, next) {
    authNotifier.value = next;
  });
  ref.onDispose(authNotifier.dispose);

  return GoRouter(
    initialLocation: AppRoutes.customerHome,
    refreshListenable: authNotifier,
    debugLogDiagnostics: false,
    redirect: (context, state) {
      final auth = authNotifier.value;
      final path = state.uri.path;
      final isAuth = auth.isAuthenticated;
      final role = auth.role;

      // 1. Customer protected routes (Bookings, Profile)
      final isCustomerProtectedRoute =
          path.startsWith(AppRoutes.customerBookings) ||
          path.startsWith(AppRoutes.customerProfile);

      if (isCustomerProtectedRoute && !isAuth) {
        return AppRoutes.auth;
      }

      // 2. Partner application status route (requires authenticated session)
      if (path.startsWith(AppRoutes.partnerApplicationStatus) && !isAuth) {
        return '${AppRoutes.auth}?role=shop_owner';
      }

      // 3. Shop Owner portal routes
      if (path.startsWith(AppRoutes.shopOwner)) {
        if (!isAuth) {
          return '${AppRoutes.auth}?role=shop_owner';
        }
        if (role == UserRole.admin) {
          return AppRoutes.adminDashboard;
        }
        if (role != UserRole.shopOwner) {
          return AppRoutes.customerHome;
        }
      }

      // 4. Admin portal routes (except public admin login)
      if (path.startsWith(AppRoutes.admin) && path != AppRoutes.adminLogin) {
        if (!isAuth) {
          return AppRoutes.adminLogin;
        }
        if (role != UserRole.admin) {
          return AppRoutes.customerHome;
        }
      }

      return null;
    },
    routes: [
      // Root redirect to customer home
      GoRoute(
        path: AppRoutes.root,
        redirect: (context, state) => AppRoutes.customerHome,
      ),

      // Development / Demo Authentication & Role Switcher
      GoRoute(
        path: AppRoutes.auth,
        builder: (context, state) => AuthScreen(
          initialRole: state.uri.queryParameters['role'],
        ),
      ),

      // Partner Registration & Onboarding Application
      GoRoute(
        path: AppRoutes.partnerRegister,
        builder: (context, state) => const ShopPartnerRegisterScreen(),
      ),

      // Partner Application Status
      GoRoute(
        path: AppRoutes.partnerApplicationStatus,
        builder: (context, state) => const ShopApplicationStatusScreen(),
      ),

      // Design System Component Preview
      GoRoute(
        path: AppRoutes.preview,
        builder: (context, state) => const DesignSystemPreviewScreen(),
      ),

      // ==========================================
      // CUSTOMER APP SHELL & ROUTES
      // ==========================================
      GoRoute(
        path: AppRoutes.customer,
        redirect: (context, state) => AppRoutes.customerHome,
      ),
      ShellRoute(
        builder: (context, state, child) => CustomerShellScreen(child: child),
        routes: [
          GoRoute(
            path: AppRoutes.customerHome,
            builder: (context, state) => const CustomerHomeScreen(),
          ),
          GoRoute(
            path: AppRoutes.customerExplore,
            builder: (context, state) => CustomerExploreScreen(
              initialCategory: state.uri.queryParameters['category'],
              initialService: state.uri.queryParameters['service'],
              initialShopId: state.uri.queryParameters['shopId'] ??
                  state.uri.queryParameters['shop_id'] ??
                  state.uri.queryParameters['shop'],
            ),
          ),
          GoRoute(
            path: AppRoutes.customerShopDetail,
            builder: (context, state) {
              final shopId = state.pathParameters['shopId'] ?? '';
              final shopExtra = state.extra is ExploreShopItem
                  ? state.extra as ExploreShopItem
                  : null;
              return CustomerShopDetailScreen(
                shopId: shopId,
                initialShop: shopExtra,
              );
            },
          ),
          GoRoute(
            path: '${AppRoutes.customerCategoryGroup}/:groupId',
            builder: (context, state) {
              final groupId = state.pathParameters['groupId'] ?? '';
              final group = CategoryGroupData.findById(groupId) ?? CategoryGroupData.allGroups.first;
              if (group.id == 'spa' && group.categories.isNotEmpty) {
                return CustomerServiceSelectionScreen(
                  categoryGroup: group,
                  category: group.categories.first,
                  headerTitle: 'Choose a SPA Service',
                  headerSubtitle: 'Find nearby spas offering the treatment you need',
                );
              }
              return CustomerCategoryGroupScreen(categoryGroup: group);
            },
          ),
          GoRoute(
            path: '${AppRoutes.customerCategoryGroup}/:groupId/category/:categoryId',
            builder: (context, state) {
              final groupId = state.pathParameters['groupId'] ?? '';
              final categoryId = state.pathParameters['categoryId'] ?? '';
              final group = CategoryGroupData.findById(groupId) ?? CategoryGroupData.allGroups.first;
              final category = group.categories.firstWhere(
                (c) => c.id == categoryId,
                orElse: () => group.categories.first,
              );
              return CustomerServiceSelectionScreen(
                categoryGroup: group,
                category: category,
                headerTitle: group.id == 'spa' ? 'Choose a SPA Service' : null,
                headerSubtitle: group.id == 'spa' ? 'Find nearby spas offering the treatment you need' : null,
              );
            },
          ),
          GoRoute(
            path: AppRoutes.customerBookings,
            builder: (context, state) => const CustomerBookingsScreen(),
          ),
          GoRoute(
            path: AppRoutes.customerProfile,
            builder: (context, state) => const CustomerProfileScreen(),
            routes: [
              GoRoute(
                path: 'edit',
                builder: (context, state) => const CustomerEditProfileScreen(),
              ),
              GoRoute(
                path: 'saved-shops',
                builder: (context, state) => const CustomerSavedShopsScreen(),
              ),
              GoRoute(
                path: 'addresses',
                builder: (context, state) => const CustomerAddressesScreen(),
              ),
              GoRoute(
                path: 'notifications',
                builder: (context, state) => const CustomerNotificationSettingsScreen(),
              ),
              GoRoute(
                path: 'help',
                builder: (context, state) => const CustomerHelpSupportScreen(),
              ),
              GoRoute(
                path: 'security',
                builder: (context, state) => const CustomerSecuritySettingsScreen(),
              ),
            ],
          ),
        ],
      ),

      // ==========================================
      // SHOP OWNER PORTAL SHELL & ROUTES
      // ==========================================
      GoRoute(
        path: AppRoutes.shopOwner,
        redirect: (context, state) => AppRoutes.shopOwnerDashboard,
      ),
      ShellRoute(
        builder: (context, state, child) => ShopOwnerShellScreen(child: child),
        routes: [
          GoRoute(
            path: AppRoutes.shopOwnerDashboard,
            builder: (context, state) => const ShopOwnerDashboardScreen(),
          ),
          GoRoute(
            path: AppRoutes.shopOwnerBookings,
            builder: (context, state) => const ShopOwnerBookingsScreen(),
          ),
          GoRoute(
            path: AppRoutes.shopOwnerSlots,
            builder: (context, state) => const ShopOwnerSlotsScreen(),
          ),
          GoRoute(
            path: AppRoutes.shopOwnerEarnings,
            builder: (context, state) => const ShopOwnerEarningsScreen(),
          ),
          GoRoute(
            path: AppRoutes.shopOwnerProfile,
            builder: (context, state) => const ShopOwnerProfileScreen(),
          ),
          GoRoute(
            path: AppRoutes.shopOwnerEditProfile,
            builder: (context, state) => const ShopOwnerEditProfileScreen(),
          ),
          GoRoute(
            path: AppRoutes.shopOwnerOperatingHours,
            builder: (context, state) => const ShopOwnerOperatingHoursScreen(),
          ),
          GoRoute(
            path: AppRoutes.shopOwnerSettings,
            builder: (context, state) => const ShopOwnerSettingsScreen(),
          ),
          GoRoute(
            path: AppRoutes.shopOwnerSecurity,
            builder: (context, state) => const ShopOwnerSecurityScreen(),
          ),
          GoRoute(
            path: AppRoutes.shopOwnerHelp,
            builder: (context, state) => const ShopOwnerHelpScreen(),
          ),
        ],
      ),

      // ==========================================
      // ADMIN PORTAL SHELL & ROUTES
      // ==========================================
      GoRoute(
        path: AppRoutes.admin,
        redirect: (context, state) => AppRoutes.adminDashboard,
      ),
      GoRoute(
        path: AppRoutes.adminLogin,
        builder: (context, state) => const AdminLoginScreen(),
      ),
      ShellRoute(
        builder: (context, state, child) => AdminShellScreen(child: child),
        routes: [
          GoRoute(
            path: AppRoutes.adminDashboard,
            builder: (context, state) => const AdminDashboardScreen(),
          ),
          GoRoute(
            path: AppRoutes.adminShops,
            builder: (context, state) => const AdminShopsScreen(),
          ),
          GoRoute(
            path: AppRoutes.adminUsers,
            builder: (context, state) => const AdminUsersScreen(),
          ),
          GoRoute(
            path: AppRoutes.adminAnalytics,
            builder: (context, state) => const AdminAnalyticsScreen(),
          ),
        ],
      ),
    ],
    errorBuilder: (context, state) => Scaffold(
      appBar: AppBar(title: const Text('Page Not Found')),
      body: Center(
        child: Text('No route defined for: ${state.uri.path}'),
      ),
    ),
  );
});
