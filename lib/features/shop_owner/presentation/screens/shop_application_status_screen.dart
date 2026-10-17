import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../../app/router.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_radius.dart';
import '../../../../app/theme/app_spacing.dart';
import '../../../../app/theme/app_typography.dart';
import '../../../../core/utils/responsive.dart';
import '../../../../shared/widgets/glam_button.dart';
import '../../../../shared/widgets/glam_card.dart';
import '../../../../shared/widgets/glam_empty_state.dart';
import '../../../../shared/widgets/glam_loading_indicator.dart';
import '../../../../shared/widgets/glam_section_header.dart';
import '../../../../shared/widgets/glam_status_chip.dart';
import '../../../../shared/widgets/glam_text_field.dart';
import '../../../auth/presentation/controllers/auth_controller.dart';
import '../../domain/models/shop_application.dart';
import '../providers/shop_application_provider.dart';

/// Screen displaying real-time partner onboarding application status and review feedback.
class ShopApplicationStatusScreen extends ConsumerStatefulWidget {
  const ShopApplicationStatusScreen({super.key});

  @override
  ConsumerState<ShopApplicationStatusScreen> createState() =>
      _ShopApplicationStatusScreenState();
}

class _ShopApplicationStatusScreenState
    extends ConsumerState<ShopApplicationStatusScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(shopApplicationProvider.notifier).loadApplication();
    });
  }

  void _showResubmitDialog(ShopApplication app) {
    final shopNameCtrl = TextEditingController(text: app.shopName);
    final addressCtrl = TextEditingController(text: app.businessAddress);
    final hoursCtrl = TextEditingController(text: app.openingHours);
    final docNumberCtrl = TextEditingController(
      text: app.verificationDetails['doc_number']?.toString() ?? '',
    );
    String selectedCategory = app.category;
    String docType = app.verificationDetails['doc_type']?.toString() ?? 'GSTIN';

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: Text(
          'Update & Resubmit Application',
          style: AppTypography.titleMedium(AppColors.textPrimary).copyWith(fontWeight: FontWeight.bold),
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Correct any inaccurate information flagged during review and submit for re-evaluation.',
                style: AppTypography.caption(AppColors.textSecondary),
              ),
              AppSpacing.gapVerticalSm,
              GlamTextField(
                controller: shopNameCtrl,
                label: 'Shop Name',
              ),
              AppSpacing.gapVerticalSm,
              GlamTextField(
                controller: addressCtrl,
                label: 'Business Address',
                maxLines: 2,
              ),
              AppSpacing.gapVerticalSm,
              GlamTextField(
                controller: hoursCtrl,
                label: 'Opening Hours',
              ),
              AppSpacing.gapVerticalSm,
              GlamTextField(
                controller: docNumberCtrl,
                label: '$docType Number',
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text('Cancel', style: AppTypography.button(AppColors.textSecondary)),
          ),
          GlamPrimaryButton(
            label: 'Resubmit',
            isFullWidth: false,
            onPressed: () async {
              final newName = shopNameCtrl.text.trim();
              final newAddress = addressCtrl.text.trim();
              final newHours = hoursCtrl.text.trim();
              final newDoc = docNumberCtrl.text.trim();

              if (newName.isNotEmpty && newAddress.isNotEmpty && newHours.isNotEmpty) {
                Navigator.of(ctx).pop();
                final success = await ref
                    .read(shopApplicationProvider.notifier)
                    .resubmitApplication(
                      applicationId: app.id,
                      shopName: newName,
                      category: selectedCategory,
                      businessAddress: newAddress,
                      openingHours: newHours,
                      services: app.services,
                      verificationDetails: {
                        'doc_type': docType,
                        'doc_number': newDoc,
                      },
                    );
                if (mounted && success) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Application resubmitted successfully! Our team will re-review.'),
                      backgroundColor: AppColors.success,
                    ),
                  );
                }
              }
            },
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final appState = ref.watch(shopApplicationProvider);
    final authState = ref.watch(authControllerProvider);

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: Text(
          'Application Status',
          style: AppTypography.titleLarge(AppColors.textInverse).copyWith(fontWeight: FontWeight.bold),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh, color: AppColors.textInverse),
            tooltip: 'Refresh Status',
            onPressed: () =>
                ref.read(shopApplicationProvider.notifier).loadApplication(),
          ),
          IconButton(
            icon: const Icon(Icons.logout, color: AppColors.textInverse),
            tooltip: 'Sign Out',
            onPressed: () async {
              await ref.read(authControllerProvider.notifier).logout();
              if (context.mounted) {
                context.go('${AppRoutes.auth}?role=shop_owner');
              }
            },
          ),
        ],
      ),
      body: SafeArea(
        child: ResponsiveContainer(
          maxWidth: 680,
          padding: AppSpacing.screenPadding,
          child: _buildBody(appState, authState),
        ),
      ),
    );
  }

  Widget _buildBody(ShopApplicationState appState, AuthState authState) {
    if (appState.isLoading && !appState.hasLoaded) {
      return const Center(
        child: GlamLoadingIndicator(message: 'Checking application status...'),
      );
    }

    final app = appState.application;
    if (app == null) {
      return Center(
        child: GlamEmptyState(
          title: 'No Application Found',
          description:
              'No shop onboarding application was found for your account. Register your salon or spa to get started with GlamQ.',
          icon: Icons.storefront_outlined,
          actionLabel: 'Register Your Shop',
          onActionPressed: () => context.go(AppRoutes.partnerRegister),
        ),
      );
    }

    return ListView(
      children: [
        // 1. Reference & Status Header Card
        GlamCard(
          padding: AppSpacing.paddingAllLg,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          app.shopName,
                          style: AppTypography.headlineSmall(AppColors.textPrimary).copyWith(fontWeight: FontWeight.bold),
                        ),
                        Text(
                          'Ref: ${app.id}',
                          style: AppTypography.caption(AppColors.textSecondary),
                        ),
                      ],
                    ),
                  ),
                  _buildStatusChip(app.status),
                ],
              ),
              AppSpacing.gapVerticalMd,

              // 2. Lifecycle Timeline
              _buildTimeline(app),
            ],
          ),
        ),
        AppSpacing.gapVerticalMd,

        // 3. Conditional State Banner (Rejected / Approved / Under Review)
        if (app.isRejected) _buildRejectedBanner(app),
        if (app.isApproved) _buildApprovedBanner(app, authState),
        if (app.isPending) _buildPendingBanner(app),
        AppSpacing.gapVerticalMd,

        // 4. Submitted Shop Details Card
        GlamCard(
          padding: AppSpacing.paddingAllLg,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const GlamSectionHeader(
                title: 'Submitted Shop Details',
                subtitle: 'Information under evaluation by GlamQ Operations',
              ),
              AppSpacing.gapVerticalMd,

              _buildDetailRow('Shop Category', app.category, Icons.category_outlined),
              _buildDetailRow('Business Address', app.businessAddress, Icons.location_on_outlined),
              _buildDetailRow('Opening Hours', app.openingHours, Icons.access_time_outlined),
              _buildDetailRow(
                'Verification Document',
                '${app.verificationDetails['doc_type'] ?? "GSTIN"}: ${app.verificationDetails['doc_number'] ?? "Verified"}',
                Icons.verified_user_outlined,
              ),
              _buildDetailRow(
                'Configured Services',
                '${app.services.length} services offered',
                Icons.spa_outlined,
              ),
              _buildDetailRow(
                'Submitted On',
                app.createdAt.toLocal().toString().split('.')[0],
                Icons.calendar_today_outlined,
              ),
            ],
          ),
        ),
        AppSpacing.gapVerticalLg,
      ],
    );
  }

  Widget _buildStatusChip(ShopApplicationStatus status) {
    final (label, variant, icon) = switch (status) {
      ShopApplicationStatus.draft => ('Draft', GlamStatusVariant.neutral, Icons.edit_note),
      ShopApplicationStatus.submitted => ('Submitted', GlamStatusVariant.info, Icons.send),
      ShopApplicationStatus.underReview => ('Under Review', GlamStatusVariant.warning, Icons.hourglass_top),
      ShopApplicationStatus.approved => ('Approved', GlamStatusVariant.success, Icons.check_circle),
      ShopApplicationStatus.rejected => ('Rejected', GlamStatusVariant.error, Icons.cancel),
    };

    return GlamStatusChip(
      label: label,
      variant: variant,
      icon: icon,
    );
  }

  Widget _buildTimeline(ShopApplication app) {
    final step1Done = true; // submitted
    final step2Done = app.isApproved || app.isRejected;
    final step3Done = app.isApproved;

    return Row(
      children: [
        _buildTimelineStep('Submitted', step1Done, isCurrent: app.status == ShopApplicationStatus.submitted),
        _buildTimelineDivider(step1Done),
        _buildTimelineStep(
          'Verification',
          step2Done,
          isCurrent: app.status == ShopApplicationStatus.underReview,
          isError: app.isRejected,
        ),
        _buildTimelineDivider(step2Done && !app.isRejected),
        _buildTimelineStep('Storefront Live', step3Done, isCurrent: app.isApproved),
      ],
    );
  }

  Widget _buildTimelineStep(String label, bool isDone, {bool isCurrent = false, bool isError = false}) {
    final color = isError
        ? AppColors.error
        : isDone
            ? AppColors.success
            : isCurrent
                ? AppColors.primary
                : AppColors.surfaceVariant;

    return Expanded(
      child: Column(
        children: [
          CircleAvatar(
            radius: 12,
            backgroundColor: color,
            child: Icon(
              isError
                  ? Icons.close
                  : isDone
                      ? Icons.check
                      : Icons.circle,
              size: 14,
              color: AppColors.textInverse,
            ),
          ),
          AppSpacing.gapVerticalXxs,
          Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 10,
              fontWeight: isCurrent ? FontWeight.bold : FontWeight.normal,
              color: isError ? AppColors.error : AppColors.textPrimary,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTimelineDivider(bool isDone) {
    return Container(
      width: 24,
      height: 2,
      color: isDone ? AppColors.success : AppColors.surfaceVariant,
      margin: const EdgeInsets.symmetric(horizontal: 4),
    );
  }

  Widget _buildRejectedBanner(ShopApplication app) {
    return Container(
      padding: AppSpacing.paddingAllMd,
      decoration: BoxDecoration(
        color: AppColors.error.withValues(alpha: 0.1),
        borderRadius: AppRadius.borderMedium,
        border: Border.all(color: AppColors.error.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.error_outline, color: AppColors.error, size: 24),
              AppSpacing.gapHorizontalSm,
              Expanded(
                child: Text(
                  'Application Needs Revision',
                  style: AppTypography.titleMedium(AppColors.error).copyWith(fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
          AppSpacing.gapVerticalXs,
          Text(
            app.rejectionReason ??
                'Some information provided could not be validated. Please update and resubmit.',
            style: AppTypography.bodySmall(AppColors.textPrimary),
          ),
          AppSpacing.gapVerticalSm,
          GlamPrimaryButton(
            label: 'Update & Resubmit Application',
            icon: const Icon(Icons.edit_outlined, size: 16),
            onPressed: () => _showResubmitDialog(app),
          ),
        ],
      ),
    );
  }

  Widget _buildApprovedBanner(ShopApplication app, AuthState authState) {
    return Container(
      padding: AppSpacing.paddingAllMd,
      decoration: BoxDecoration(
        color: AppColors.success.withValues(alpha: 0.1),
        borderRadius: AppRadius.borderMedium,
        border: Border.all(color: AppColors.success.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.check_circle_outline, color: AppColors.success, size: 24),
              AppSpacing.gapHorizontalSm,
              Expanded(
                child: Text(
                  'Storefront Approved & Activated!',
                  style: AppTypography.titleMedium(AppColors.success).copyWith(fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
          AppSpacing.gapVerticalXs,
          Text(
            'Your shop "${app.shopName}" has been successfully approved. You now have full access to the Shop Owner portal.',
            style: AppTypography.bodySmall(AppColors.textPrimary),
          ),
          AppSpacing.gapVerticalSm,
          GlamPrimaryButton(
            label: 'Enter Shop Owner Dashboard',
            icon: const Icon(Icons.arrow_forward, size: 16),
            onPressed: () => context.go(AppRoutes.shopOwnerDashboard),
          ),
        ],
      ),
    );
  }

  Widget _buildPendingBanner(ShopApplication app) {
    return Container(
      padding: AppSpacing.paddingAllMd,
      decoration: BoxDecoration(
        color: AppColors.primaryContainer.withValues(alpha: 0.4),
        borderRadius: AppRadius.borderMedium,
        border: Border.all(color: AppColors.primary.withValues(alpha: 0.2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.info_outline, color: AppColors.primary, size: 20),
              AppSpacing.gapHorizontalSm,
              Expanded(
                child: Text(
                  'Under Review by GlamQ Operations',
                  style: AppTypography.titleSmall(AppColors.primary).copyWith(fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
          AppSpacing.gapVerticalXs,
          Text(
            'Our partner compliance team reviews business registrations, category compliance, and operating schedules within 24-48 business hours.',
            style: AppTypography.bodySmall(AppColors.textSecondary),
          ),
          AppSpacing.gapVerticalXs,
          Text(
            'Questions? Contact onboarding support at partner-support@glamq.in.',
            style: AppTypography.caption(AppColors.textSecondary),
          ),
        ],
      ),
    );
  }

  Widget _buildDetailRow(String label, String value, IconData icon) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: AppColors.textSecondary),
          AppSpacing.gapHorizontalSm,
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: AppTypography.caption(AppColors.textSecondary)),
                Text(
                  value,
                  style: AppTypography.bodySmall(AppColors.textPrimary).copyWith(fontWeight: FontWeight.w600),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
