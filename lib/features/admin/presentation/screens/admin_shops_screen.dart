import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_radius.dart';
import '../../../../app/theme/app_spacing.dart';
import '../../../../app/theme/app_typography.dart';
import '../../../../core/utils/responsive.dart';
import '../../../../shared/widgets/glam_button.dart';
import '../../../../shared/widgets/glam_card.dart';
import '../../../../shared/widgets/glam_empty_state.dart';
import '../../../../shared/widgets/glam_error_state.dart';
import '../../../../shared/widgets/glam_loading_indicator.dart';
import '../../../../shared/widgets/glam_section_header.dart';
import '../../../../shared/widgets/glam_status_chip.dart';
import '../../../../shared/widgets/glam_text_field.dart';
import '../../../shop_owner/domain/models/shop_application.dart';
import '../providers/admin_applications_provider.dart';

/// Admin Shop Approvals Management Screen.
///
/// Enables authorized platform administrators to inspect shop onboarding
/// applications, proposed services, and verification credentials, and securely
/// approve or reject them using server-authoritative RPCs.
class AdminShopsScreen extends ConsumerStatefulWidget {
  const AdminShopsScreen({super.key});

  @override
  ConsumerState<AdminShopsScreen> createState() => _AdminShopsScreenState();
}

class _AdminShopsScreenState extends ConsumerState<AdminShopsScreen> {
  static const List<Map<String, String>> _filterOptions = [
    {'key': 'pending', 'label': 'Pending'},
    {'key': 'approved', 'label': 'Approved'},
    {'key': 'rejected', 'label': 'Rejected'},
    {'key': 'all', 'label': 'All'},
  ];

  void _showApplicationDetailsDialog(ShopApplication app) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: Row(
          children: [
            const Icon(Icons.storefront, color: AppColors.primary, size: 24),
            AppSpacing.gapHorizontalSm,
            Expanded(
              child: Text(
                app.shopName,
                style: AppTypography.titleMedium(AppColors.textPrimary)
                    .copyWith(fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
        content: SizedBox(
          width: 500,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                _buildDetailSection('Applicant Information', [
                  'Name: ${app.applicantName}',
                  'Email: ${app.applicantEmail}',
                  'Phone: ${app.applicantPhone}',
                  'Owner UID: ${app.ownerId}',
                ]),
                AppSpacing.gapVerticalMd,
                _buildDetailSection('Storefront Details', [
                  'Category: ${app.category}',
                  'Address: ${app.businessAddress}',
                  'Hours: ${app.openingHours}',
                ]),
                AppSpacing.gapVerticalMd,
                _buildDetailSection('Verification Credentials', [
                  'Document Type: ${app.verificationDetails['doc_type'] ?? 'N/A'}',
                  'Document Number: ${app.verificationDetails['doc_number'] ?? 'N/A'}',
                ]),
                AppSpacing.gapVerticalMd,
                Text(
                  'Proposed Services (${app.services.length})',
                  style: AppTypography.titleSmall(AppColors.textPrimary)
                      .copyWith(fontWeight: FontWeight.bold),
                ),
                AppSpacing.gapVerticalXs,
                if (app.services.isEmpty)
                  Text(
                    'No services submitted with this application.',
                    style: AppTypography.caption(AppColors.textSecondary),
                  )
                else
                  ...app.services.map((s) => Container(
                        margin: const EdgeInsets.only(bottom: 6),
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: AppColors.surfaceVariant.withValues(alpha: 0.35),
                          borderRadius: AppRadius.borderSmall,
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(s.name,
                                      style: AppTypography.bodySmall(AppColors.textPrimary)
                                          .copyWith(fontWeight: FontWeight.w600)),
                                  Text(
                                    '${s.category} • ${s.durationMinutes} mins',
                                    style: AppTypography.caption(AppColors.textSecondary),
                                  ),
                                ],
                              ),
                            ),
                            Text(
                              '₹${s.priceRupees.toStringAsFixed(0)}',
                              style: AppTypography.bodyMedium(AppColors.primary)
                                  .copyWith(fontWeight: FontWeight.bold),
                            ),
                          ],
                        ),
                      )),
                if (app.isRejected && app.rejectionReason != null) ...[
                  AppSpacing.gapVerticalMd,
                  Container(
                    padding: AppSpacing.paddingAllSm,
                    decoration: BoxDecoration(
                      color: AppColors.error.withValues(alpha: 0.1),
                      borderRadius: AppRadius.borderSmall,
                      border: Border.all(color: AppColors.error.withValues(alpha: 0.3)),
                    ),
                    child: Text(
                      'Rejection Reason: ${app.rejectionReason}',
                      style: AppTypography.caption(AppColors.error),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text('Close', style: AppTypography.button(AppColors.textSecondary)),
          ),
        ],
      ),
    );
  }

  Widget _buildDetailSection(String title, List<String> lines) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: AppTypography.titleSmall(AppColors.textPrimary)
              .copyWith(fontWeight: FontWeight.bold),
        ),
        AppSpacing.gapVerticalXxs,
        ...lines.map((line) => Text(
              line,
              style: AppTypography.bodySmall(AppColors.textSecondary),
            )),
      ],
    );
  }

  void _showApproveConfirmation(ShopApplication app) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: Text(
          'Approve Application',
          style: AppTypography.titleMedium(AppColors.textPrimary)
              .copyWith(fontWeight: FontWeight.bold),
        ),
        content: Text(
          'Are you sure you want to approve "${app.shopName}"?\n\n'
          'This will provision the storefront in public.shops and activate the proposed services.',
          style: AppTypography.bodyMedium(AppColors.textSecondary),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text('Cancel', style: AppTypography.button(AppColors.textSecondary)),
          ),
          GlamPrimaryButton(
            label: 'Confirm Approval',
            isFullWidth: false,
            onPressed: () async {
              Navigator.of(ctx).pop();
              final success = await ref
                  .read(adminApplicationsProvider.notifier)
                  .approveApplication(app.id);

              if (mounted) {
                final state = ref.read(adminApplicationsProvider);
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      success
                          ? 'Shop "${app.shopName}" approved and activated!'
                          : (state.errorMessage ?? 'Approval failed.'),
                    ),
                    backgroundColor: success ? AppColors.success : AppColors.error,
                  ),
                );
              }
            },
          ),
        ],
      ),
    );
  }

  void _showRejectDialog(ShopApplication app) {
    final reasonController = TextEditingController();
    String? localError;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (dialogCtx, setDialogState) => AlertDialog(
          backgroundColor: AppColors.surface,
          title: Text(
            'Reject Application',
            style: AppTypography.titleMedium(AppColors.error)
                .copyWith(fontWeight: FontWeight.bold),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Please provide a specific reason for rejecting "${app.shopName}". The applicant will receive this reason to correct their submission.',
                style: AppTypography.bodySmall(AppColors.textSecondary),
              ),
              AppSpacing.gapVerticalSm,
              GlamTextField(
                controller: reasonController,
                label: 'Rejection Reason',
                hintText: 'e.g. Document image is blurry or expired.',
                maxLines: 3,
              ),
              if (localError != null) ...[
                AppSpacing.gapVerticalXs,
                Text(
                  localError!,
                  style: AppTypography.caption(AppColors.error),
                ),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: Text('Cancel', style: AppTypography.button(AppColors.textSecondary)),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.error,
                foregroundColor: AppColors.textInverse,
              ),
              onPressed: () async {
                final reason = reasonController.text.trim();
                if (reason.isEmpty) {
                  setDialogState(() => localError = 'Rejection reason is required.');
                  return;
                }

                Navigator.of(ctx).pop();
                final success = await ref
                    .read(adminApplicationsProvider.notifier)
                    .rejectApplication(app.id, reason);

                if (mounted) {
                  final state = ref.read(adminApplicationsProvider);
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        success
                            ? 'Application for "${app.shopName}" rejected.'
                            : (state.errorMessage ?? 'Rejection failed.'),
                      ),
                      backgroundColor: success ? AppColors.warning : AppColors.error,
                    ),
                  );
                }
              },
              child: const Text('Reject Application'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(adminApplicationsProvider);

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: Text(
          'Shop Approvals',
          style: AppTypography.titleLarge(AppColors.textInverse)
              .copyWith(fontWeight: FontWeight.bold),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh, color: AppColors.textInverse),
            tooltip: 'Refresh Queue',
            onPressed: () =>
                ref.read(adminApplicationsProvider.notifier).loadApplications(),
          ),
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
          child: RefreshIndicator(
            onRefresh: () =>
                ref.read(adminApplicationsProvider.notifier).loadApplications(),
            child: ListView(
              padding: AppSpacing.screenPadding,
              children: [
                const GlamSectionHeader(
                  title: 'Onboarding Review Queue',
                  subtitle: 'Verify trade license, address, and proposed service compliance',
                ),
                AppSpacing.gapVerticalSm,

                // Filter Chips
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: _filterOptions.map((opt) {
                      final isSelected = state.selectedFilter == opt['key'];
                      return Padding(
                        padding: const EdgeInsets.only(right: AppSpacing.xs),
                        child: ChoiceChip(
                          label: Text(opt['label']!),
                          selected: isSelected,
                          onSelected: (_) => ref
                              .read(adminApplicationsProvider.notifier)
                              .setFilter(opt['key']!),
                          labelStyle: TextStyle(
                            color: isSelected ? AppColors.textInverse : AppColors.textPrimary,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                          selectedColor: AppColors.primary,
                          backgroundColor: AppColors.surface,
                        ),
                      );
                    }).toList(),
                  ),
                ),
                AppSpacing.gapVerticalMd,

                // State handling
                if (state.isLoading && state.applications.isEmpty) ...[
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 48),
                    child: Center(child: GlamLoadingIndicator()),
                  ),
                ] else if (state.errorMessage != null && state.applications.isEmpty) ...[
                  GlamErrorState(
                    title: 'Queue Unavailable',
                    message: state.errorMessage!,
                    onRetry: () =>
                        ref.read(adminApplicationsProvider.notifier).loadApplications(),
                  ),
                ] else if (state.applications.isEmpty) ...[
                  const GlamEmptyState(
                    title: 'No Applications Found',
                    description: 'There are currently no shop applications in this queue.',
                    icon: Icons.assignment_turned_in_outlined,
                  ),
                ] else ...[
                  ...state.applications.map((app) => _buildApplicationCard(app, state)),
                  AppSpacing.gapVerticalLg,
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildApplicationCard(ShopApplication app, AdminApplicationsState state) {
    GlamStatusVariant variant;
    String statusLabel;

    switch (app.status) {
      case ShopApplicationStatus.approved:
        variant = GlamStatusVariant.success;
        statusLabel = 'Approved';
        break;
      case ShopApplicationStatus.rejected:
        variant = GlamStatusVariant.error;
        statusLabel = 'Rejected';
        break;
      case ShopApplicationStatus.underReview:
        variant = GlamStatusVariant.warning;
        statusLabel = 'Under Review';
        break;
      case ShopApplicationStatus.submitted:
      default:
        variant = GlamStatusVariant.warning;
        statusLabel = 'Pending Review';
        break;
    }

    final docType = app.verificationDetails['doc_type']?.toString() ?? 'KYC';
    final docNumber = app.verificationDetails['doc_number']?.toString() ?? 'Pending';

    return Container(
      margin: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: GlamCard(
        padding: AppSpacing.paddingAllMd,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    app.shopName,
                    style: AppTypography.titleMedium(AppColors.textPrimary)
                        .copyWith(fontWeight: FontWeight.bold),
                  ),
                ),
                GlamStatusChip(label: statusLabel, variant: variant),
              ],
            ),
            AppSpacing.gapVerticalXs,
            Text(
              'Applicant: ${app.applicantName} • ${app.category}',
              style: AppTypography.bodySmall(AppColors.textSecondary),
            ),
            Text(
              app.businessAddress,
              style: AppTypography.caption(AppColors.textDisabled),
            ),
            AppSpacing.gapVerticalXs,
            Row(
              children: [
                const Icon(Icons.badge_outlined, size: 14, color: AppColors.textDisabled),
                AppSpacing.gapHorizontalXxs,
                Text(
                  '$docType: $docNumber',
                  style: AppTypography.caption(AppColors.textSecondary),
                ),
                AppSpacing.gapHorizontalSm,
                const Icon(Icons.design_services_outlined, size: 14, color: AppColors.textDisabled),
                AppSpacing.gapHorizontalXxs,
                Text(
                  '${app.services.length} services proposed',
                  style: AppTypography.caption(AppColors.textSecondary),
                ),
              ],
            ),
            if (app.isRejected && app.rejectionReason != null) ...[
              AppSpacing.gapVerticalSm,
              Container(
                padding: AppSpacing.paddingAllSm,
                decoration: BoxDecoration(
                  color: AppColors.error.withValues(alpha: 0.08),
                  borderRadius: AppRadius.borderSmall,
                  border: Border.all(color: AppColors.error.withValues(alpha: 0.25)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.info_outline, color: AppColors.error, size: 16),
                    AppSpacing.gapHorizontalXs,
                    Expanded(
                      child: Text(
                        'Reason: ${app.rejectionReason}',
                        style: AppTypography.caption(AppColors.error),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            AppSpacing.gapVerticalMd,
            Row(
              children: [
                Expanded(
                  child: GlamSecondaryButton(
                    label: 'Review Details',
                    icon: const Icon(Icons.description_outlined, size: 16),
                    onPressed: () => _showApplicationDetailsDialog(app),
                  ),
                ),
                if (app.isPending) ...[
                  AppSpacing.gapHorizontalSm,
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.error,
                        side: BorderSide(color: AppColors.error.withValues(alpha: 0.5)),
                      ),
                      icon: const Icon(Icons.close, size: 16),
                      label: const Text('Reject'),
                      onPressed: state.isReviewing ? null : () => _showRejectDialog(app),
                    ),
                  ),
                  AppSpacing.gapHorizontalSm,
                  Expanded(
                    child: GlamPrimaryButton(
                      label: 'Approve',
                      icon: const Icon(Icons.check, size: 16),
                      onPressed:
                          state.isReviewing ? null : () => _showApproveConfirmation(app),
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}
