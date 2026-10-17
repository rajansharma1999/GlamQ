import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_radius.dart';
import '../../../../app/theme/app_spacing.dart';
import '../../../../app/theme/app_typography.dart';
import '../../../../core/utils/responsive.dart';
import '../../../../shared/widgets/glam_card.dart';
import '../../../../shared/widgets/glam_section_header.dart';
import '../../../../shared/widgets/glam_status_chip.dart';
import '../../../../shared/widgets/glam_text_field.dart';

/// Admin User Management Placeholder Screen.
///
/// Enables administrators to view and manage registered customers,
/// shop owners, and staff members across the platform.
class AdminUsersScreen extends StatefulWidget {
  const AdminUsersScreen({super.key});

  @override
  State<AdminUsersScreen> createState() => _AdminUsersScreenState();
}

class _AdminUsersScreenState extends State<AdminUsersScreen> {
  int _selectedRoleTab = 0; // 0 = Customers, 1 = Shop Owners

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: Text(
          'User Management',
          style: AppTypography.titleLarge(AppColors.textInverse).copyWith(fontWeight: FontWeight.bold),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.swap_horiz_outlined, color: AppColors.textInverse),
            tooltip: 'Switch Role',
            onPressed: () => context.go('/auth'),
          ),
        ],
      ),
      body: SafeArea(
        child: ResponsiveContainer(
          maxWidth: 680,
          child: ListView(
            padding: AppSpacing.screenPadding,
            children: [
              const GlamSectionHeader(
                title: 'Platform Accounts',
                subtitle: 'Monitor user profiles, verification, and activity',
              ),
              AppSpacing.gapVerticalSm,

              // Search field
              const GlamTextField(
                hintText: 'Search by name, phone or role...',
                prefixIcon: Icon(Icons.search, size: 20),
              ),
              AppSpacing.gapVerticalMd,

              // Role toggle tabs
              Row(
                children: [
                  Expanded(
                    child: _buildRoleTabButton(
                      label: 'Customers (1,240)',
                      index: 0,
                    ),
                  ),
                  AppSpacing.gapHorizontalSm,
                  Expanded(
                    child: _buildRoleTabButton(
                      label: 'Shop Owners (48)',
                      index: 1,
                    ),
                  ),
                ],
              ),
              AppSpacing.gapVerticalMd,

              if (_selectedRoleTab == 0) ...[
                // Demo Customer: Jerry
                _buildUserCard(
                  name: 'Jerry',
                  phone: '+91 98765 43210',
                  roleTag: 'Customer',
                  status: 'Active',
                  detail: '1 active turn • 14 completed bookings',
                  icon: Icons.person_outline,
                  statusVariant: GlamStatusVariant.success,
                ),
                AppSpacing.gapVerticalSm,
                _buildUserCard(
                  name: 'Arjun Mehta',
                  phone: '+91 98451 12345',
                  roleTag: 'Customer',
                  status: 'Active',
                  detail: '0 active • 6 completed bookings',
                  icon: Icons.person_outline,
                  statusVariant: GlamStatusVariant.neutral,
                ),
                AppSpacing.gapVerticalSm,
                _buildUserCard(
                  name: 'Sneha Patel',
                  phone: '+91 99123 45678',
                  roleTag: 'Customer',
                  status: 'Active',
                  detail: '0 active • 9 completed bookings',
                  icon: Icons.person_outline,
                  statusVariant: GlamStatusVariant.neutral,
                ),
              ] else ...[
                // Shop Owners
                _buildUserCard(
                  name: 'Ramesh Kumar',
                  phone: '+91 98111 22334',
                  roleTag: 'Barber Owner',
                  status: 'Verified',
                  detail: 'Urban Gents Barber • 3 Staff Members',
                  icon: Icons.storefront_outlined,
                  statusVariant: GlamStatusVariant.success,
                ),
                AppSpacing.gapVerticalSm,
                _buildUserCard(
                  name: 'Sunita Rao',
                  phone: '+91 98222 33445',
                  roleTag: 'Salon Owner',
                  status: 'Pending KYC',
                  detail: 'Glow & Go Salon • Verification in progress',
                  icon: Icons.storefront_outlined,
                  statusVariant: GlamStatusVariant.warning,
                ),
                AppSpacing.gapVerticalSm,
                _buildUserCard(
                  name: 'Priya Verma',
                  phone: '+91 98333 44556',
                  roleTag: 'Parlour Owner',
                  status: 'Pending KYC',
                  detail: 'Radiance Beauty Parlour • Documents uploaded',
                  icon: Icons.storefront_outlined,
                  statusVariant: GlamStatusVariant.warning,
                ),
              ],
              AppSpacing.gapVerticalLg,
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildRoleTabButton({required String label, required int index}) {
    final isSelected = _selectedRoleTab == index;
    return GestureDetector(
      onTap: () => setState(() => _selectedRoleTab = index),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
        decoration: BoxDecoration(
          color: isSelected ? AppColors.primary : AppColors.surface,
          borderRadius: AppRadius.borderMedium,
          border: Border.all(
            color: isSelected ? AppColors.primary : AppColors.border,
          ),
        ),
        alignment: Alignment.center,
        child: Text(
          label,
          style: TextStyle(
            color: isSelected ? AppColors.textInverse : AppColors.textPrimary,
            fontSize: 13,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }

  Widget _buildUserCard({
    required String name,
    required String phone,
    required String roleTag,
    required String status,
    required String detail,
    required IconData icon,
    required GlamStatusVariant statusVariant,
  }) {
    return GlamCard(
      padding: AppSpacing.paddingAllMd,
      child: Row(
        children: [
          CircleAvatar(
            backgroundColor: AppColors.primaryContainer,
            foregroundColor: AppColors.primary,
            child: Icon(icon, size: 20),
          ),
          AppSpacing.gapHorizontalMd,
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      name,
                      style: AppTypography.titleMedium(AppColors.textPrimary),
                    ),
                    GlamStatusChip(label: status, variant: statusVariant),
                  ],
                ),
                AppSpacing.gapVerticalXxs,
                Text(
                  '$phone • $roleTag',
                  style: AppTypography.bodySmall(AppColors.textSecondary),
                ),
                AppSpacing.gapVerticalXxs,
                Text(
                  detail,
                  style: AppTypography.caption(AppColors.textDisabled),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
