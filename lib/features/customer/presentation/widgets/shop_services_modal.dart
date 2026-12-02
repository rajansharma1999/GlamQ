import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_radius.dart';
import '../../../../app/theme/app_spacing.dart';
import '../../../../app/theme/app_typography.dart';
import '../../../../core/errors/failure.dart';
import '../../../../shared/widgets/glam_button.dart';
import '../../../../shared/widgets/glam_card.dart';
import '../../../../shared/widgets/glam_status_chip.dart';
import '../../../booking/presentation/providers/booking_repository_provider.dart';
import '../../../shop_owner/domain/models/shop_booking.dart';
import '../../../shop_owner/domain/models/shop_schedule.dart';
import '../../domain/models/customer_cart.dart';
import '../../domain/models/shop_storefront_details.dart';
import '../providers/customer_cart_provider.dart';
import '../providers/customer_shop_storefront_provider.dart';
import '../../../../core/utils/scheduling_timezone_utils.dart';
import '../../../../app/router.dart';

/// Modal sheet for multi-service selection and cart booking summary for a specific shop.
class ShopServicesModal extends ConsumerStatefulWidget {
  final String shopId;
  final String shopName;
  final String shopAddress;
  final String shopRating;
  final List<CustomerCartItem> availableServices;
  final String? preselectedServiceId;

  const ShopServicesModal({
    super.key,
    required this.shopId,
    required this.shopName,
    required this.shopAddress,
    required this.shopRating,
    required this.availableServices,
    this.preselectedServiceId,
  });

  /// Static helper to show this sheet
  static Future<void> show(
    BuildContext context, {
    required String shopId,
    required String shopName,
    required String shopAddress,
    required String shopRating,
    required List<CustomerCartItem> availableServices,
    String? preselectedServiceId,
  }) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => ShopServicesModal(
        shopId: shopId,
        shopName: shopName,
        shopAddress: shopAddress,
        shopRating: shopRating,
        availableServices: availableServices,
        preselectedServiceId: preselectedServiceId,
      ),
    );
  }

  @override
  ConsumerState<ShopServicesModal> createState() => _ShopServicesModalState();
}

class _ShopServicesModalState extends ConsumerState<ShopServicesModal> {
  bool _isViewingCart = false;
  bool _isSubmitting = false;
  PaymentCollectionMethod _selectedPayment = PaymentCollectionMethod.directToShop;

  @override
  void initState() {
    super.initState();
    // Auto-add preselected service if passed and cart is empty or belongs to this shop
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (widget.preselectedServiceId != null) {
        final currentCart = ref.read(customerCartProvider);
        if (currentCart.isEmpty || currentCart.shopName == widget.shopName) {
          final preItem = widget.availableServices.firstWhere(
            (s) => s.serviceId == widget.preselectedServiceId,
            orElse: () => widget.availableServices.first,
          );
          final notifier = ref.read(customerCartProvider.notifier);
          notifier.addService(
            shopId: widget.shopId,
            shopName: widget.shopName,
            shopAddress: widget.shopAddress,
            item: preItem,
          );
        }
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    // Note: The modal root does NOT watch customerCartProvider.
    // Child widgets subscribe with narrowly-scoped selectors so tapping 'Add'
    // rebuilds only the affected service row and the bottom bar, eliminating full-sheet churn.
    return SizedBox(
      width: double.infinity,
      height: MediaQuery.of(context).size.height * 0.85,
      child: Container(
        decoration: BoxDecoration(
          color: AppColors.background,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: SafeArea(
          top: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Modal Handle Bar
              _buildHandleBar(),

              // Top Header: Shop identity
              _buildHeader(context),
              const Divider(height: 1),

              // Main Body: Service Selection or Cart Summary
              Expanded(
                child: _isViewingCart
                    ? _CartSummaryView(
                        shopName: widget.shopName,
                        selectedPayment: _selectedPayment,
                        onSelectPayment: (method) {
                          setState(() => _selectedPayment = method);
                          ref.read(customerCartProvider.notifier).setPaymentMethod(method);
                        },
                        onBackToServices: () => setState(() => _isViewingCart = false),
                      )
                    : _ServiceSelectionView(
                        shopId: widget.shopId,
                        shopName: widget.shopName,
                        shopAddress: widget.shopAddress,
                        availableServices: widget.availableServices,
                      ),
              ),

              // Bottom Sticky Bar (watches only cart count and payable sum)
              _ShopCartBottomBar(
                shopName: widget.shopName,
                isViewingCart: _isViewingCart,
                isSubmitting: _isSubmitting,
                onViewCart: () => setState(() => _isViewingCart = true),
                onConfirm: _confirmBooking,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHandleBar() {
    return Center(
      child: Container(
        margin: const EdgeInsets.only(top: 12, bottom: 8),
        width: 44,
        height: 4,
        decoration: BoxDecoration(
          color: AppColors.divider,
          borderRadius: BorderRadius.circular(999),
        ),
      ),
    );
  }

  Widget _buildHeader(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: 8),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        widget.shopName,
                        style: AppTypography.titleLarge(AppColors.textPrimary).copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (widget.shopRating.trim().isNotEmpty) ...[
                      AppSpacing.gapHorizontalXs,
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: AppColors.secondaryContainer,
                          borderRadius: AppRadius.borderSmall,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.star, size: 13, color: AppColors.secondaryDark),
                            const SizedBox(width: 2),
                            Text(
                              widget.shopRating,
                              style: AppTypography.caption(AppColors.secondaryDark).copyWith(
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
                AppSpacing.gapVerticalXxs,
                Text(
                  widget.shopAddress,
                  style: AppTypography.caption(AppColors.textSecondary),
                ),
              ],
            ),
          ),
          IconButton(
            icon: const Icon(Icons.close, color: AppColors.textSecondary),
            onPressed: () => Navigator.of(context).pop(),
          ),
        ],
      ),
    );
  }

  Future<void> _confirmBooking() async {
    if (_isSubmitting) return;

    final cart = ref.read(customerCartProvider);
    if (cart.isEmpty) return;

    if (cart.scheduledTime == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please select an appointment date and time before confirming.'),
          backgroundColor: AppColors.error,
        ),
      );
      return;
    }

    if (cart.scheduledTime!.isBefore(DateTime.now())) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Appointment time cannot be in the past. Please select a future time.'),
          backgroundColor: AppColors.error,
        ),
      );
      return;
    }

    final storefront = ref.read(customerShopStorefrontProvider(widget.shopId)).asData?.value;
    if (storefront != null) {
      final overrides = ref.read(shopScheduleOverridesProvider(widget.shopId)).asData?.value ?? [];
      final scheduleErr = _validateAppointmentWindow(
        scheduledTime: cart.scheduledTime!,
        durationMinutes: cart.combinedDurationMinutes,
        overrides: overrides,
        weeklySchedule: storefront.weeklySchedule,
        operatingHoursConfirmed: storefront.operatingHoursConfirmed,
      );
      if (scheduleErr != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(scheduleErr),
            backgroundColor: AppColors.error,
          ),
        );
        return;
      }
    }

    final notifier = ref.read(customerCartProvider.notifier);

    setState(() => _isSubmitting = true);

    try {
      final token = notifier.ensureCheckoutToken();
      final createdBooking = await notifier.checkoutAsync(
        customerName: 'You (Customer)',
        customerPhone: '+91 98765 00001',
        idempotencyKey: token,
      );

      if (!mounted) return;

      if (createdBooking != null) {
        final rootNavigator = Navigator.of(context, rootNavigator: true);
        final rootContext = rootNavigator.context;
        final router = GoRouter.maybeOf(context);
        GoRouter? refRouter;
        try {
          refRouter = ref.read(routerProvider);
        } catch (_) {}

        Navigator.of(context).pop(); // Dismiss modal bottom sheet

        if (rootContext.mounted) {
          showDialog(
            context: rootContext,
            useRootNavigator: true,
            builder: (dialogCtx) => GlamBookingConfirmationDialog(
              booking: createdBooking,
              shopName: widget.shopName,
              shopAddress: widget.shopAddress,
              onDismiss: () => Navigator.of(dialogCtx).pop(),
              onGoToBookings: () {
                final activeRouter = router ?? refRouter ?? GoRouter.maybeOf(dialogCtx);
                Navigator.of(dialogCtx).pop();
                activeRouter?.go(AppRoutes.customerBookings);
              },
            ),
          );
        }
      }
    } catch (e) {
      if (!mounted) return;
      final msg = e is Failure ? e.message : 'Failed to confirm booking: $e';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(msg),
          backgroundColor: AppColors.error,
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }
}

/// 1. SERVICE SELECTION VIEW (Virtualized CustomScrollView with isolated rows)
class _ServiceSelectionView extends StatelessWidget {
  final String shopId;
  final String shopName;
  final String shopAddress;
  final List<CustomerCartItem> availableServices;

  const _ServiceSelectionView({
    required this.shopId,
    required this.shopName,
    required this.shopAddress,
    required this.availableServices,
  });

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Intro Notice
          Container(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm, vertical: AppSpacing.xs),
            decoration: BoxDecoration(
              color: AppColors.primaryContainer.withValues(alpha: 0.35),
              borderRadius: AppRadius.borderMedium,
              border: Border.all(color: AppColors.primary.withValues(alpha: 0.2)),
            ),
            child: Row(
              children: [
                const Icon(Icons.layers_outlined, size: 16, color: AppColors.primary),
                AppSpacing.gapHorizontalXs,
                Expanded(
                  child: Text(
                    'Select multiple services for your visit. One booking covers your entire session.',
                    style: AppTypography.caption(AppColors.primaryDark).copyWith(fontWeight: FontWeight.w500),
                  ),
                ),
              ],
            ),
          ),

          // Cross-shop alert banner (rebuilds only when cross-shop state changes)
          _CrossShopBanner(shopName: shopName),
          AppSpacing.gapVerticalMd,

          // Service items (isolated rows that subscribe independently)
          ...availableServices.map(
            (item) => Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.sm),
              child: _ShopServiceRow(
                key: ValueKey('row_${item.serviceId}'),
                shopId: shopId,
                shopName: shopName,
                shopAddress: shopAddress,
                item: item,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Cross-shop notice widget with narrowly-scoped subscription
class _CrossShopBanner extends ConsumerWidget {
  final String shopName;

  const _CrossShopBanner({required this.shopName});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hasMismatch = ref.watch(
      customerCartProvider.select((c) => c.isNotEmpty && c.shopName != shopName),
    );
    if (!hasMismatch) return const SizedBox.shrink();

    final otherShop = ref.watch(customerCartProvider.select((c) => c.shopName ?? ''));
    final itemCount = ref.watch(customerCartProvider.select((c) => c.itemCount));

    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.sm),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm, vertical: AppSpacing.xs),
        decoration: BoxDecoration(
          color: AppColors.warningContainer.withValues(alpha: 0.35),
          borderRadius: AppRadius.borderMedium,
          border: Border.all(color: AppColors.warning.withValues(alpha: 0.4)),
        ),
        child: Row(
          children: [
            const Icon(Icons.swap_horiz_outlined, size: 16, color: AppColors.warning),
            AppSpacing.gapHorizontalXs,
            Expanded(
              child: Text(
                'Cart contains $itemCount service(s) from "$otherShop". Tapping Add will offer to switch shops.',
                style: AppTypography.caption(AppColors.textPrimary).copyWith(fontWeight: FontWeight.w500),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Isolated Service Row Widget.
///
/// Uses [customerCartProvider.select] to subscribe ONLY to its own selection status.
/// Tapping Add/Remove rebuilds ONLY this tile and the bottom bar.
class _ShopServiceRow extends ConsumerWidget {
  final String shopId;
  final String shopName;
  final String shopAddress;
  final CustomerCartItem item;

  const _ShopServiceRow({
    super.key,
    required this.shopId,
    required this.shopName,
    required this.shopAddress,
    required this.item,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isSelected = ref.watch(
      customerCartProvider.select(
        (c) => c.shopName == shopName && c.containsService(item.serviceId),
      ),
    );

    return GlamCard(
      padding: const EdgeInsets.all(AppSpacing.md),
      borderColor: isSelected ? AppColors.primary : AppColors.border,
      color: isSelected
          ? AppColors.primaryContainer.withValues(alpha: 0.20)
          : AppColors.surface,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        item.serviceName,
                        style: AppTypography.titleSmall(AppColors.textPrimary).copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (isSelected) ...[
                      AppSpacing.gapHorizontalXs,
                      const GlamStatusChip(
                        label: 'Selected',
                        variant: GlamStatusVariant.info,
                      ),
                    ],
                  ],
                ),
                AppSpacing.gapVerticalXxs,
                Row(
                  children: [
                    const Icon(Icons.timer_outlined, size: 13, color: AppColors.textSecondary),
                    const SizedBox(width: 3),
                    Text(
                      '${item.durationMinutes} mins',
                      style: AppTypography.caption(AppColors.textSecondary).copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(width: 8),
                    const Text('•', style: TextStyle(color: AppColors.textSecondary)),
                    const SizedBox(width: 8),
                    Text(
                      item.priceFormatted,
                      style: AppTypography.titleSmall(AppColors.primary).copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
                if (item.description != null) ...[
                  AppSpacing.gapVerticalXxs,
                  Text(
                    item.description!,
                    style: AppTypography.caption(AppColors.textSecondary),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ],
            ),
          ),
          AppSpacing.gapHorizontalSm,

          // Stable Add / Remove Control with constant geometry and consistent key
          SizedBox(
            key: ValueKey('btn_${item.serviceId}'),
            width: 96,
            height: 36,
            child: isSelected
                ? FilledButton.icon(
                    icon: const Icon(Icons.check, size: 16),
                    label: const Text(
                      'Added',
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                    ),
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      foregroundColor: AppColors.textInverse,
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      shape: RoundedRectangleBorder(borderRadius: AppRadius.borderSmall),
                    ),
                    onPressed: () {
                      ref.read(customerCartProvider.notifier).removeService(item.serviceId);
                    },
                  )
                : OutlinedButton.icon(
                    icon: const Icon(Icons.add, size: 16),
                    label: const Text(
                      'Add',
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                    ),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.primary,
                      side: const BorderSide(color: AppColors.primary, width: 1.5),
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      shape: RoundedRectangleBorder(borderRadius: AppRadius.borderSmall),
                    ),
                    onPressed: () {
                      final notifier = ref.read(customerCartProvider.notifier);
                      final result = notifier.addService(
                        shopId: shopId,
                        shopName: shopName,
                        shopAddress: shopAddress,
                        item: item,
                      );

                      if (result == CartAddResult.shopMismatch) {
                        _showShopMismatchDialog(
                          context,
                          ref.read(customerCartProvider),
                          notifier,
                          item,
                          shopId,
                          shopName,
                          shopAddress,
                        );
                      }
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

/// 2. CART SUMMARY VIEW (Mounted only when customer taps View Cart & Book)
class _CartSummaryView extends ConsumerWidget {
  final String shopName;
  final PaymentCollectionMethod selectedPayment;
  final ValueChanged<PaymentCollectionMethod> onSelectPayment;
  final VoidCallback onBackToServices;

  const _CartSummaryView({
    required this.shopName,
    required this.selectedPayment,
    required this.onSelectPayment,
    required this.onBackToServices,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cart = ref.watch(customerCartProvider);
    final notifier = ref.read(customerCartProvider.notifier);

    return ListView(
      padding: const EdgeInsets.all(AppSpacing.md),
      children: [
        // Back to service selection header
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            TextButton.icon(
              onPressed: onBackToServices,
              icon: const Icon(Icons.arrow_back, size: 18),
              label: const Text('Add More Services'),
            ),
            Text(
              '${cart.itemCount} items',
              style: AppTypography.bodySmall(AppColors.textSecondary).copyWith(fontWeight: FontWeight.bold),
            ),
          ],
        ),
        AppSpacing.gapVerticalXs,

        // Selected Services Card
        GlamCard(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Selected Services',
                style: AppTypography.titleSmall(AppColors.textPrimary).copyWith(fontWeight: FontWeight.bold),
              ),
              const Divider(height: AppSpacing.md),
              ...cart.items.map(
                (item) => Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              item.serviceName,
                              style: AppTypography.bodySmall(AppColors.textPrimary).copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            Text(
                              '${item.durationMinutes} mins',
                              style: AppTypography.caption(AppColors.textSecondary),
                            ),
                          ],
                        ),
                      ),
                      Text(
                        item.priceFormatted,
                        style: AppTypography.bodySmall(AppColors.textPrimary).copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.delete_outline, size: 18, color: AppColors.error),
                        tooltip: 'Remove',
                        onPressed: () {
                          notifier.removeService(item.serviceId);
                          if (cart.items.length <= 1) {
                            onBackToServices();
                          }
                        },
                      ),
                    ],
                  ),
                ),
              ),
              const Divider(height: AppSpacing.md),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.access_time_outlined, size: 16, color: AppColors.secondaryDark),
                      AppSpacing.gapHorizontalXxs,
                      Text(
                        'Combined Duration:',
                        style: AppTypography.bodySmall(AppColors.textSecondary),
                      ),
                    ],
                  ),
                  Text(
                    cart.combinedDurationFormatted,
                    style: AppTypography.bodySmall(AppColors.secondaryDark).copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        AppSpacing.gapVerticalMd,

        // 2. Appointment Date & Time Selection Card
        _AppointmentDateTimeCard(
          shopId: cart.shopId,
          durationMinutes: cart.combinedDurationMinutes,
          scheduledTime: cart.scheduledTime,
          onDateTimeSelected: (newDateTime) {
            notifier.setScheduledTime(newDateTime);
          },
        ),
        AppSpacing.gapVerticalMd,

        // Financial Breakdown Card
        GlamCard(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Price Breakdown',
                style: AppTypography.titleSmall(AppColors.textPrimary).copyWith(fontWeight: FontWeight.bold),
              ),
              const Divider(height: AppSpacing.md),
              _buildPriceRow('Gross Service Value', cart.grossServiceValueFormatted),
              _buildPriceRow('Discounts', cart.discountPaise > 0 ? '-${cart.discountFormatted}' : '₹0'),
              _buildPriceRow('Applicable Taxes', '₹0 (Included)'),
              const Divider(height: AppSpacing.md),
              _buildPriceRow(
                'Total Payable',
                cart.totalPayableFormatted,
                isTotal: true,
              ),
            ],
          ),
        ),
        AppSpacing.gapVerticalMd,

        // Payment Method Selection
        GlamCard(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Payment Method',
                style: AppTypography.titleSmall(AppColors.textPrimary).copyWith(fontWeight: FontWeight.bold),
              ),
              AppSpacing.gapVerticalXs,
              InkWell(
                onTap: () => onSelectPayment(PaymentCollectionMethod.directToShop),
                borderRadius: AppRadius.borderMedium,
                child: Container(
                  padding: const EdgeInsets.all(AppSpacing.sm),
                  decoration: BoxDecoration(
                    color: selectedPayment == PaymentCollectionMethod.directToShop
                        ? AppColors.primaryContainer.withValues(alpha: 0.3)
                        : Colors.transparent,
                    borderRadius: AppRadius.borderMedium,
                    border: Border.all(
                      color: selectedPayment == PaymentCollectionMethod.directToShop
                          ? AppColors.primary
                          : AppColors.border,
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        selectedPayment == PaymentCollectionMethod.directToShop
                            ? Icons.radio_button_checked
                            : Icons.radio_button_off,
                        color: selectedPayment == PaymentCollectionMethod.directToShop
                            ? AppColors.primary
                            : AppColors.textDisabled,
                        size: 20,
                      ),
                      AppSpacing.gapHorizontalSm,
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Direct-to-Shop',
                              style: AppTypography.bodySmall(AppColors.textPrimary)
                                  .copyWith(fontWeight: FontWeight.bold),
                            ),
                            Text(
                              'Pay Cash / UPI directly at the counter upon service',
                              style: AppTypography.caption(AppColors.textSecondary),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              AppSpacing.gapVerticalXs,
              Container(
                padding: const EdgeInsets.all(AppSpacing.sm),
                decoration: BoxDecoration(
                  color: AppColors.surfaceVariant.withValues(alpha: 0.3),
                  borderRadius: AppRadius.borderMedium,
                  border: Border.all(
                    color: AppColors.border,
                  ),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.radio_button_off,
                      color: AppColors.textDisabled,
                      size: 20,
                    ),
                    AppSpacing.gapHorizontalSm,
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Text(
                                'Online Payment',
                                style: AppTypography.bodySmall(AppColors.textSecondary)
                                    .copyWith(fontWeight: FontWeight.bold),
                              ),
                              AppSpacing.gapHorizontalXs,
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                decoration: BoxDecoration(
                                  color: AppColors.surfaceVariant,
                                  borderRadius: AppRadius.borderSmall,
                                  border: Border.all(color: AppColors.border),
                                ),
                                child: Text(
                                  'Coming Soon',
                                  style: AppTypography.caption(AppColors.textSecondary).copyWith(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          Text(
                            'Digital payment via UPI / Cards is currently unavailable. Please use Direct-to-Shop.',
                            style: AppTypography.caption(AppColors.textDisabled),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        AppSpacing.gapVerticalMd,

        // Disclosed Cancellation Policy Alert Box
        Container(
          padding: const EdgeInsets.all(AppSpacing.md),
          decoration: BoxDecoration(
            color: AppColors.surfaceVariant,
            borderRadius: AppRadius.borderMedium,
            border: Border.all(color: AppColors.border),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(Icons.policy_outlined, size: 20, color: AppColors.primary),
              AppSpacing.gapHorizontalSm,
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Cancellation Policy Disclosure',
                      style: AppTypography.bodySmall(AppColors.textPrimary).copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    AppSpacing.gapVerticalXxs,
                    Text(
                      CustomerCart.cancellationPolicyDisclosure,
                      style: AppTypography.caption(AppColors.textSecondary),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        AppSpacing.gapVerticalLg,
      ],
    );
  }

  Widget _buildPriceRow(String label, String value, {bool isTotal = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: isTotal
                ? AppTypography.titleSmall(AppColors.textPrimary).copyWith(fontWeight: FontWeight.bold)
                : AppTypography.bodySmall(AppColors.textSecondary),
          ),
          Text(
            value,
            style: isTotal
                ? AppTypography.titleMedium(AppColors.primary).copyWith(fontWeight: FontWeight.bold)
                : AppTypography.bodySmall(AppColors.textPrimary),
          ),
        ],
      ),
    );
  }
}

ShopScheduleOverride? _findOverrideForDate(List<ShopScheduleOverride> overrides, DateTime date) {
  for (final o in overrides) {
    if (o.overrideDate.year == date.year &&
        o.overrideDate.month == date.month &&
        o.overrideDate.day == date.day) {
      return o;
    }
  }
  return null;
}

ShopOperatingHour? _findStandardHoursForDate(List<ShopOperatingHour> schedule, DateTime date) {
  final dow = date.weekday % 7; // 0 = Sunday, 1 = Monday, ..., 6 = Saturday
  for (final h in schedule) {
    if (h.dayOfWeek == dow) return h;
  }
  return null;
}

String? _validateAppointmentWindow({
  required DateTime scheduledTime,
  required int durationMinutes,
  required List<ShopScheduleOverride> overrides,
  required List<ShopOperatingHour> weeklySchedule,
  required bool operatingHoursConfirmed,
}) {
  final override = _findOverrideForDate(overrides, scheduledTime);
  if (override != null) {
    return override.validateAppointmentWindow(
      scheduledTime: scheduledTime,
      durationMinutes: durationMinutes,
    );
  }
  if (operatingHoursConfirmed && weeklySchedule.isNotEmpty) {
    final standard = _findStandardHoursForDate(weeklySchedule, scheduledTime);
    if (standard == null) {
      return 'Business operating schedule is incomplete for this day. Please choose another date.';
    }
    return ShopScheduleOverride.validateBookingTime(
      scheduledTime: scheduledTime,
      durationMinutes: durationMinutes,
      override: null,
      standardOpeningTime: ShopScheduleOverride.normalizeTime(standard.openingTime),
      standardClosingTime: ShopScheduleOverride.normalizeTime(standard.closingTime),
      isStandardDayClosed: standard.isClosed,
    );
  }
  return null;
}

/// Appointment Date & Time Selection Card.
///
/// Features:
/// - Prominent display of selected appointment date & time.
/// - Integrated with Flutter's standard showDatePicker and showTimePicker.
/// - Rejects past dates and times with customer-friendly feedback.
/// - Clear, action-oriented initial state requiring customer selection.
class _AppointmentDateTimeCard extends ConsumerWidget {
  final String? shopId;
  final int durationMinutes;
  final DateTime? scheduledTime;
  final ValueChanged<DateTime> onDateTimeSelected;

  const _AppointmentDateTimeCard({
    this.shopId,
    this.durationMinutes = 30,
    required this.scheduledTime,
    required this.onDateTimeSelected,
  });

  Future<void> _pickDateTime(BuildContext context, WidgetRef ref) async {
    final overrides = (shopId != null && shopId!.isNotEmpty)
        ? (ref.read(shopScheduleOverridesProvider(shopId!)).asData?.value ?? [])
        : <ShopScheduleOverride>[];

    final storefront = (shopId != null && shopId!.isNotEmpty)
        ? ref.read(customerShopStorefrontProvider(shopId!)).asData?.value
        : null;
    final weeklySchedule = storefront?.weeklySchedule ?? <ShopOperatingHour>[];
    final operatingHoursConfirmed = storefront?.operatingHoursConfirmed ?? false;

    final now = DateTime.now();
    final firstDate = DateTime(now.year, now.month, now.day);
    final lastDate = now.add(const Duration(days: 90));

    bool isSelectable(DateTime day) {
      final override = _findOverrideForDate(overrides, day);
      if (override != null) return !override.isClosed;
      if (operatingHoursConfirmed && weeklySchedule.isNotEmpty) {
        final standard = _findStandardHoursForDate(weeklySchedule, day);
        if (standard != null && standard.isClosed) return false;
        if (standard == null) return false;
      }
      return true;
    }

    var initialDate = (scheduledTime != null && !scheduledTime!.isBefore(firstDate))
        ? scheduledTime!
        : firstDate;
    if (!isSelectable(initialDate)) {
      var candidate = initialDate;
      for (int i = 0; i < 90; i++) {
        if (isSelectable(candidate)) {
          initialDate = candidate;
          break;
        }
        candidate = candidate.add(const Duration(days: 1));
      }
    }

    final pickedDate = await showDatePicker(
      context: context,
      initialDate: initialDate.isAfter(lastDate) ? lastDate : initialDate,
      firstDate: firstDate,
      lastDate: lastDate,
      selectableDayPredicate: isSelectable,
      helpText: 'Select Appointment Date',
      confirmText: 'Next',
    );

    if (pickedDate == null || !context.mounted) return;

    final initialTime = TimeOfDay.fromDateTime(
      scheduledTime ?? now.add(const Duration(hours: 1)),
    );

    final pickedTime = await showTimePicker(
      context: context,
      initialTime: initialTime,
      helpText: 'Select Appointment Time',
      confirmText: 'Set Time',
    );

    if (pickedTime == null || !context.mounted) return;

    final combined = DateTime(
      pickedDate.year,
      pickedDate.month,
      pickedDate.day,
      pickedTime.hour,
      pickedTime.minute,
    );

    if (combined.isBefore(DateTime.now())) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Appointment time cannot be in the past. Please select a future time.'),
          backgroundColor: AppColors.error,
        ),
      );
      return;
    }

    final validationErr = _validateAppointmentWindow(
      scheduledTime: combined,
      durationMinutes: durationMinutes,
      overrides: overrides,
      weeklySchedule: weeklySchedule,
      operatingHoursConfirmed: operatingHoursConfirmed,
    );
    if (validationErr != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(validationErr),
          backgroundColor: AppColors.error,
        ),
      );
    }

    onDateTimeSelected(combined);
  }

  Future<void> _pickDateOnly(BuildContext context, WidgetRef ref) async {
    final overrides = (shopId != null && shopId!.isNotEmpty)
        ? (ref.read(shopScheduleOverridesProvider(shopId!)).asData?.value ?? [])
        : <ShopScheduleOverride>[];

    final storefront = (shopId != null && shopId!.isNotEmpty)
        ? ref.read(customerShopStorefrontProvider(shopId!)).asData?.value
        : null;
    final weeklySchedule = storefront?.weeklySchedule ?? <ShopOperatingHour>[];
    final operatingHoursConfirmed = storefront?.operatingHoursConfirmed ?? false;

    final now = DateTime.now();
    final firstDate = DateTime(now.year, now.month, now.day);
    final lastDate = now.add(const Duration(days: 90));

    bool isSelectable(DateTime day) {
      final override = _findOverrideForDate(overrides, day);
      if (override != null) return !override.isClosed;
      if (operatingHoursConfirmed && weeklySchedule.isNotEmpty) {
        final standard = _findStandardHoursForDate(weeklySchedule, day);
        if (standard != null && standard.isClosed) return false;
        if (standard == null) return false;
      }
      return true;
    }

    var initialDate = (scheduledTime != null && !scheduledTime!.isBefore(firstDate))
        ? scheduledTime!
        : firstDate;
    if (!isSelectable(initialDate)) {
      var candidate = initialDate;
      for (int i = 0; i < 90; i++) {
        if (isSelectable(candidate)) {
          initialDate = candidate;
          break;
        }
        candidate = candidate.add(const Duration(days: 1));
      }
    }

    final pickedDate = await showDatePicker(
      context: context,
      initialDate: initialDate.isAfter(lastDate) ? lastDate : initialDate,
      firstDate: firstDate,
      lastDate: lastDate,
      selectableDayPredicate: isSelectable,
      helpText: 'Select Appointment Date',
    );

    if (pickedDate == null || !context.mounted) return;

    final currentHour = scheduledTime?.hour ?? (now.hour + 1);
    final currentMinute = scheduledTime?.minute ?? 0;

    final combined = DateTime(
      pickedDate.year,
      pickedDate.month,
      pickedDate.day,
      currentHour,
      currentMinute,
    );

    if (combined.isBefore(DateTime.now())) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Appointment time cannot be in the past. Please select a future time.'),
          backgroundColor: AppColors.error,
        ),
      );
      return;
    }

    final validationErr = _validateAppointmentWindow(
      scheduledTime: combined,
      durationMinutes: durationMinutes,
      overrides: overrides,
      weeklySchedule: weeklySchedule,
      operatingHoursConfirmed: operatingHoursConfirmed,
    );
    if (validationErr != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(validationErr),
          backgroundColor: AppColors.error,
        ),
      );
    }

    onDateTimeSelected(combined);
  }

  Future<void> _pickTimeOnly(BuildContext context, WidgetRef ref) async {
    final overrides = (shopId != null && shopId!.isNotEmpty)
        ? (ref.read(shopScheduleOverridesProvider(shopId!)).asData?.value ?? [])
        : <ShopScheduleOverride>[];

    final storefront = (shopId != null && shopId!.isNotEmpty)
        ? ref.read(customerShopStorefrontProvider(shopId!)).asData?.value
        : null;
    final weeklySchedule = storefront?.weeklySchedule ?? <ShopOperatingHour>[];
    final operatingHoursConfirmed = storefront?.operatingHoursConfirmed ?? false;

    final now = DateTime.now();
    final baseDate = scheduledTime ?? now;

    final initialTime = TimeOfDay.fromDateTime(
      scheduledTime ?? now.add(const Duration(hours: 1)),
    );

    final pickedTime = await showTimePicker(
      context: context,
      initialTime: initialTime,
      helpText: 'Select Appointment Time',
    );

    if (pickedTime == null || !context.mounted) return;

    final combined = DateTime(
      baseDate.year,
      baseDate.month,
      baseDate.day,
      pickedTime.hour,
      pickedTime.minute,
    );

    if (combined.isBefore(DateTime.now())) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Appointment time cannot be in the past. Please select a future time.'),
          backgroundColor: AppColors.error,
        ),
      );
      return;
    }

    final validationErr = _validateAppointmentWindow(
      scheduledTime: combined,
      durationMinutes: durationMinutes,
      overrides: overrides,
      weeklySchedule: weeklySchedule,
      operatingHoursConfirmed: operatingHoursConfirmed,
    );
    if (validationErr != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(validationErr),
          backgroundColor: AppColors.error,
        ),
      );
    }

    onDateTimeSelected(combined);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final overridesAsync = (shopId != null && shopId!.isNotEmpty)
        ? ref.watch(shopScheduleOverridesProvider(shopId!))
        : const AsyncValue<List<ShopScheduleOverride>>.data([]);
    final overrides = overridesAsync.asData?.value ?? [];

    final storefront = (shopId != null && shopId!.isNotEmpty)
        ? ref.watch(customerShopStorefrontProvider(shopId!)).asData?.value
        : null;
    final weeklySchedule = storefront?.weeklySchedule ?? <ShopOperatingHour>[];
    final operatingHoursConfirmed = storefront?.operatingHoursConfirmed ?? false;

    final isSelected = scheduledTime != null;
    final isPast = isSelected && scheduledTime!.isBefore(DateTime.now());

    ShopScheduleOverride? selectedOverride;
    ShopOperatingHour? selectedStandard;
    String? scheduleValidationErr;
    if (isSelected) {
      selectedOverride = _findOverrideForDate(overrides, scheduledTime!);
      selectedStandard = (operatingHoursConfirmed && weeklySchedule.isNotEmpty)
          ? _findStandardHoursForDate(weeklySchedule, scheduledTime!)
          : null;

      scheduleValidationErr = _validateAppointmentWindow(
        scheduledTime: scheduledTime!,
        durationMinutes: durationMinutes,
        overrides: overrides,
        weeklySchedule: weeklySchedule,
        operatingHoursConfirmed: operatingHoursConfirmed,
      );
    }

    final isInvalid = isPast || (scheduleValidationErr != null);

    String formattedDate = '';
    String formattedTime = '';
    if (isSelected) {
      final d = scheduledTime!.day.toString().padLeft(2, '0');
      final mo = scheduledTime!.month.toString().padLeft(2, '0');
      formattedDate = '$d/$mo/${scheduledTime!.year}';
      final h = scheduledTime!.hour > 12
          ? scheduledTime!.hour - 12
          : (scheduledTime!.hour == 0 ? 12 : scheduledTime!.hour);
      final m = scheduledTime!.minute.toString().padLeft(2, '0');
      final amPm = scheduledTime!.hour >= 12 ? 'PM' : 'AM';
      formattedTime = '$h:$m $amPm';
    }

    final isClosedDay = (selectedOverride != null && selectedOverride.isClosed) ||
        (selectedOverride == null && selectedStandard != null && selectedStandard.isClosed);

    String statusLabel = 'Selected';
    GlamStatusVariant statusVariant = GlamStatusVariant.success;
    IconData statusIcon = Icons.check;

    if (isPast) {
      statusLabel = 'In the Past';
      statusVariant = GlamStatusVariant.error;
      statusIcon = Icons.warning_amber_rounded;
    } else if (isClosedDay) {
      statusLabel = 'Closed';
      statusVariant = GlamStatusVariant.error;
      statusIcon = Icons.block;
    } else if (scheduleValidationErr != null) {
      statusLabel = 'Outside Hours';
      statusVariant = GlamStatusVariant.warning;
      statusIcon = Icons.schedule;
    } else if (selectedOverride != null) {
      statusLabel = 'Special Hours';
      statusVariant = GlamStatusVariant.info;
      statusIcon = Icons.access_time_filled;
    }

    String headerText = 'Scheduled Appointment';
    if (isPast) {
      headerText = 'Invalid Appointment Time (In the past)';
    } else if (selectedOverride != null) {
      headerText = selectedOverride.isClosed
          ? 'Salon Closed on Selected Date'
          : 'Special Operating Hours';
    } else if (selectedStandard != null && selectedStandard.isClosed) {
      headerText = 'Salon Closed on ${selectedStandard.dayName}';
    } else if (scheduleValidationErr != null) {
      headerText = 'Appointment Outside Operating Hours';
    }

    return GlamCard(
      padding: const EdgeInsets.all(AppSpacing.md),
      borderColor: isInvalid ? AppColors.error : (isSelected ? AppColors.primary : AppColors.border),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  const Icon(Icons.calendar_month_outlined, size: 18, color: AppColors.primary),
                  AppSpacing.gapHorizontalXs,
                  Text(
                    'Appointment Date & Time',
                    style: AppTypography.titleSmall(AppColors.textPrimary).copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
              if (isSelected)
                TextButton.icon(
                  key: const Key('btn_change_appointment_datetime'),
                  onPressed: () => _pickDateTime(context, ref),
                  icon: const Icon(Icons.edit_calendar_outlined, size: 16),
                  label: const Text('Change'),
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    visualDensity: VisualDensity.compact,
                  ),
                ),
            ],
          ),
          const Divider(height: AppSpacing.md),

          if (!isSelected) ...[
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(AppSpacing.md),
              decoration: BoxDecoration(
                color: AppColors.surfaceVariant,
                borderRadius: AppRadius.borderMedium,
                border: Border.all(color: AppColors.border),
              ),
              child: Column(
                children: [
                  const Icon(Icons.schedule_outlined, size: 32, color: AppColors.textSecondary),
                  AppSpacing.gapVerticalXs,
                  Text(
                    'No appointment time selected',
                    style: AppTypography.bodySmall(AppColors.textPrimary).copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  AppSpacing.gapVerticalXxs,
                  Text(
                    'Please choose your preferred appointment date and time before confirming.',
                    style: AppTypography.caption(AppColors.textSecondary),
                    textAlign: TextAlign.center,
                  ),
                  AppSpacing.gapVerticalSm,
                  GlamPrimaryButton(
                    key: const Key('btn_select_appointment_datetime'),
                    label: 'Select Date & Time',
                    isFullWidth: false,
                    icon: const Icon(Icons.calendar_today_outlined, size: 16),
                    onPressed: () => _pickDateTime(context, ref),
                  ),
                ],
              ),
            ),
          ] else ...[
            Container(
              padding: const EdgeInsets.all(AppSpacing.sm),
              decoration: BoxDecoration(
                color: isInvalid
                    ? AppColors.errorContainer.withValues(alpha: 0.3)
                    : AppColors.primaryContainer.withValues(alpha: 0.25),
                borderRadius: AppRadius.borderMedium,
                border: Border.all(
                  color: isInvalid ? AppColors.error : AppColors.primary.withValues(alpha: 0.3),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        isInvalid ? Icons.warning_amber_rounded : Icons.event_available_rounded,
                        color: isInvalid ? AppColors.error : AppColors.primary,
                        size: 24,
                      ),
                      AppSpacing.gapHorizontalSm,
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              headerText,
                              style: AppTypography.caption(
                                isInvalid ? AppColors.error : AppColors.primaryDark,
                              ).copyWith(fontWeight: FontWeight.bold),
                            ),
                            AppSpacing.gapVerticalXxs,
                            Text(
                              '$formattedDate • $formattedTime',
                              key: const Key('text_selected_appointment_datetime'),
                              style: AppTypography.titleSmall(AppColors.textPrimary).copyWith(
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ],
                        ),
                      ),
                      GlamStatusChip(
                        label: statusLabel,
                        variant: statusVariant,
                        icon: statusIcon,
                      ),
                    ],
                  ),

                  // Special Hours / Closure Notice
                  if (selectedOverride != null) ...[
                    AppSpacing.gapVerticalXs,
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm, vertical: AppSpacing.xs),
                      decoration: BoxDecoration(
                        color: selectedOverride.isClosed
                            ? AppColors.errorContainer.withValues(alpha: 0.4)
                            : AppColors.surface,
                        borderRadius: AppRadius.borderSmall,
                        border: Border.all(
                          color: selectedOverride.isClosed
                              ? AppColors.error
                              : AppColors.primary.withValues(alpha: 0.3),
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            selectedOverride.isClosed ? Icons.event_busy : Icons.access_time_filled,
                            size: 14,
                            color: selectedOverride.isClosed ? AppColors.error : AppColors.primary,
                          ),
                          AppSpacing.gapHorizontalXs,
                          Expanded(
                            child: Text(
                              selectedOverride.isClosed
                                  ? (selectedOverride.reason != null && selectedOverride.reason!.isNotEmpty
                                      ? 'Salon Closed: ${selectedOverride.reason}'
                                      : 'Salon is closed on this date.')
                                  : 'Special Hours: ${selectedOverride.displayHours}${selectedOverride.reason != null && selectedOverride.reason!.isNotEmpty ? ' (${selectedOverride.reason})' : ''}',
                              style: AppTypography.caption(
                                selectedOverride.isClosed ? AppColors.error : AppColors.textPrimary,
                              ).copyWith(fontWeight: FontWeight.w600),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ] else if (selectedStandard != null) ...[
                    AppSpacing.gapVerticalXs,
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm, vertical: AppSpacing.xs),
                      decoration: BoxDecoration(
                        color: selectedStandard.isClosed
                            ? AppColors.errorContainer.withValues(alpha: 0.4)
                            : AppColors.surface,
                        borderRadius: AppRadius.borderSmall,
                        border: Border.all(
                          color: selectedStandard.isClosed
                              ? AppColors.error
                              : AppColors.primary.withValues(alpha: 0.2),
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            selectedStandard.isClosed ? Icons.event_busy : Icons.schedule,
                            size: 14,
                            color: selectedStandard.isClosed ? AppColors.error : AppColors.textSecondary,
                          ),
                          AppSpacing.gapHorizontalXs,
                          Expanded(
                            child: Text(
                              selectedStandard.isClosed
                                  ? 'Salon is regularly closed on ${selectedStandard.dayName}s.'
                                  : 'Operating Hours (${selectedStandard.dayName}): ${selectedStandard.formattedHours}',
                              style: AppTypography.caption(
                                selectedStandard.isClosed ? AppColors.error : AppColors.textSecondary,
                              ).copyWith(fontWeight: FontWeight.w500),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],

                  // Inline Validation Error if appointment window violates regular or special hours
                  if (scheduleValidationErr != null) ...[
                    AppSpacing.gapVerticalXs,
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm, vertical: AppSpacing.xs),
                      decoration: BoxDecoration(
                        color: AppColors.errorContainer.withValues(alpha: 0.3),
                        borderRadius: AppRadius.borderSmall,
                        border: Border.all(color: AppColors.error),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.error_outline, size: 14, color: AppColors.error),
                          AppSpacing.gapHorizontalXs,
                          Expanded(
                            child: Text(
                              scheduleValidationErr,
                              style: AppTypography.caption(AppColors.error).copyWith(fontWeight: FontWeight.bold),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
            AppSpacing.gapVerticalSm,

            // Quick separate Date and Time adjustment buttons
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    key: const Key('btn_pick_date'),
                    onPressed: () => _pickDateOnly(context, ref),
                    icon: const Icon(Icons.calendar_today_outlined, size: 15),
                    label: Text(
                      formattedDate,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.textPrimary,
                      side: const BorderSide(color: AppColors.border),
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
                      shape: AppRadius.shapeMedium,
                    ),
                  ),
                ),
                AppSpacing.gapHorizontalSm,
                Expanded(
                  child: OutlinedButton.icon(
                    key: const Key('btn_pick_time'),
                    onPressed: () => _pickTimeOnly(context, ref),
                    icon: const Icon(Icons.access_time_outlined, size: 15),
                    label: Text(
                      formattedTime,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.textPrimary,
                      side: const BorderSide(color: AppColors.border),
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
                      shape: AppRadius.shapeMedium,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}


/// 3. BOTTOM STICKY ACTION BAR
///
/// Subscribes only to relevant cart totals via selectors to avoid unnecessary rebuilds.
class _ShopCartBottomBar extends ConsumerWidget {
  final String shopName;
  final bool isViewingCart;
  final bool isSubmitting;
  final VoidCallback onViewCart;
  final VoidCallback onConfirm;

  const _ShopCartBottomBar({
    required this.shopName,
    required this.isViewingCart,
    required this.isSubmitting,
    required this.onViewCart,
    required this.onConfirm,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hasActiveCart = ref.watch(
      customerCartProvider.select((c) => c.shopName == shopName && c.isNotEmpty),
    );

    final countText = ref.watch(
      customerCartProvider.select((c) {
        if (c.shopName != shopName || c.isEmpty) {
          return '0 services selected • 0 mins';
        }
        final unit = c.itemCount == 1 ? 'service' : 'services';
        return '${c.itemCount} $unit • ${c.combinedDurationFormatted}';
      }),
    );

    final priceText = ref.watch(
      customerCartProvider.select((c) {
        if (c.shopName != shopName || c.isEmpty) return '₹0';
        return c.totalPayableFormatted;
      }),
    );

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: 12),
      decoration: BoxDecoration(
        color: AppColors.surface,
        border: const Border(top: BorderSide(color: AppColors.border)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            offset: const Offset(0, -2),
            blurRadius: 8,
          ),
        ],
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  countText,
                  style: AppTypography.caption(AppColors.textSecondary).copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  priceText,
                  style: AppTypography.titleLarge(
                    hasActiveCart ? AppColors.primary : AppColors.textDisabled,
                  ).copyWith(
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ],
            ),
          ),
          AppSpacing.gapHorizontalMd,
          if (!isViewingCart)
            GlamPrimaryButton(
              label: 'View Cart & Book',
              isFullWidth: false,
              icon: const Icon(Icons.shopping_bag_outlined, size: 18),
              onPressed: hasActiveCart ? onViewCart : null,
            )
          else
            GlamPrimaryButton(
              label: isSubmitting ? 'Confirming...' : 'Confirm Booking',
              isFullWidth: false,
              icon: isSubmitting
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.textInverse),
                    )
                  : const Icon(Icons.check_circle_outline, size: 18),
              onPressed: (hasActiveCart && !isSubmitting) ? onConfirm : null,
            ),
        ],
      ),
    );
  }
}

/// Helper dialog to handle cross-shop cart addition attempts cleanly
void _showShopMismatchDialog(
  BuildContext context,
  CustomerCart cart,
  CustomerCartNotifier notifier,
  CustomerCartItem item,
  String shopId,
  String shopName,
  String shopAddress,
) {
  showDialog(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Different Shop in Cart'),
      content: Text(
        'Your current cart contains services from "${cart.shopName}".\n\n'
        'To book services at "$shopName", please finish or clear your existing booking cart.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(),
          child: const Text('Keep Current Cart'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: AppColors.error),
          onPressed: () {
            Navigator.of(ctx).pop();
            notifier.clearAndAddService(
              shopId: shopId,
              shopName: shopName,
              shopAddress: shopAddress,
              item: item,
            );
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text('Cart reset. Added ${item.serviceName} from $shopName.')),
            );
          },
          child: const Text('Clear & Switch Shop'),
        ),
      ],
    ),
  );
}

/// Polished, high-contrast booking confirmation dialog for GlamQ.
///
/// Features:
/// - Clear, authoritative "Booking Confirmed!" or "Booking Requested" header with solid status badge
/// - High-contrast booking details card (token, services, scheduled date/time, duration, address, payment, total price, stylist)
/// - Contrast-safe cancellation policy disclosure banner
/// - Responsive primary CTA ("Go to My Bookings") and secondary CTA ("Dismiss")
/// - Responsive layout: balanced full-width vertical stack on mobile/scaled text, horizontal on wide displays
class GlamBookingConfirmationDialog extends StatelessWidget {
  final ShopBooking booking;
  final String shopName;
  final String? shopAddress;
  final VoidCallback onDismiss;
  final VoidCallback onGoToBookings;

  const GlamBookingConfirmationDialog({
    super.key,
    required this.booking,
    required this.shopName,
    this.shopAddress,
    required this.onDismiss,
    required this.onGoToBookings,
  });

  @override
  Widget build(BuildContext context) {
    final formattedDate = booking.scheduledDateTimeFormatted;
    // D1: Explicit approval integrity requires both confirmed status AND explicit approval timestamp
    final isConfirmed = booking.bookingStatus == BookingLifecycleStatus.confirmed &&
        booking.approvedAt != null;

    // Address resolution: prefer booking.shopAddress, fallback to passed shopAddress
    final effectiveAddress = (booking.shopAddress != null && booking.shopAddress!.trim().isNotEmpty)
        ? booking.shopAddress!.trim()
        : (shopAddress != null && shopAddress!.trim().isNotEmpty ? shopAddress!.trim() : null);

    // Exhaustive switch expression over PaymentCollectionMethod returning typed record
    final (String paymentMethodLabel, IconData paymentIcon) = switch (booking.paymentMethod) {
      PaymentCollectionMethod.directToShop => ('Pay at Counter', Icons.storefront_outlined),
      PaymentCollectionMethod.glamQCollected => ('Pay Online', Icons.credit_card_outlined),
    };
    final String paymentStatusLabel = switch (booking.paymentStatus) {
      PaymentSettlementStatus.collected => 'Payment recorded as collected',
      PaymentSettlementStatus.settled => 'Payment recorded as settled',
      PaymentSettlementStatus.refunded => 'Payment recorded as refunded',
      PaymentSettlementStatus.partiallyRefunded => 'Partially Refunded',
      PaymentSettlementStatus.pending => 'Payment pending',
    };

    return AlertDialog(
      backgroundColor: AppColors.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: AppRadius.borderLarge,
        side: const BorderSide(color: AppColors.border),
      ),
      insetPadding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.lg,
      ),
      contentPadding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.md,
        AppSpacing.lg,
        AppSpacing.sm,
      ),
      actionsPadding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.xs,
        AppSpacing.lg,
        AppSpacing.md,
      ),
      icon: Container(
        width: 56,
        height: 56,
        decoration: BoxDecoration(
          color: isConfirmed ? AppColors.successContainer : AppColors.warningContainer,
          shape: BoxShape.circle,
          border: Border.all(
            color: isConfirmed ? AppColors.success : AppColors.warning,
            width: 1.5,
          ),
        ),
        child: Icon(
          isConfirmed ? Icons.check_circle_rounded : Icons.schedule_rounded,
          color: isConfirmed ? AppColors.success : AppColors.warning,
          size: 34,
        ),
      ),
      title: Text(
        isConfirmed ? 'Booking Confirmed!' : 'Booking Requested',
        style: AppTypography.titleLarge(AppColors.textPrimary).copyWith(
          fontWeight: FontWeight.w800,
          letterSpacing: -0.3,
        ),
        textAlign: TextAlign.center,
      ),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                isConfirmed
                    ? 'Your multi-service appointment at $shopName has been confirmed.'
                    : 'Your appointment request for $shopName has been submitted.',
                style: AppTypography.bodySmall(AppColors.textSecondary),
                textAlign: TextAlign.center,
              ),
              AppSpacing.gapVerticalMd,

              // Expectation / Next Steps Card (Solid, high-contrast)
              Container(
                padding: AppSpacing.paddingAllSm,
                decoration: BoxDecoration(
                  color: isConfirmed ? AppColors.surfaceVariant : AppColors.warningContainer,
                  borderRadius: AppRadius.borderMedium,
                  border: Border.all(
                    color: isConfirmed ? AppColors.border : AppColors.warning,
                    width: 1.0,
                  ),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      isConfirmed ? Icons.info_outline : Icons.hourglass_top_rounded,
                      size: 18,
                      color: isConfirmed ? AppColors.primary : AppColors.warning,
                    ),
                    AppSpacing.gapHorizontalXs,
                    Expanded(
                      child: Text(
                        isConfirmed
                            ? 'Confirmed Appointment • Arrive 10 mins before your slot. Show token ${booking.token} at the counter upon arrival.'
                            : 'Awaiting Salon Approval • The salon will review and confirm your slot within 15 minutes. We will notify you once accepted.',
                        style: AppTypography.caption(AppColors.textPrimary).copyWith(
                          fontWeight: FontWeight.w500,
                          height: 1.3,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              AppSpacing.gapVerticalSm,

              // Booking Details Card
              Container(
                padding: AppSpacing.paddingAllMd,
                decoration: BoxDecoration(
                  color: AppColors.surfaceVariant,
                  borderRadius: AppRadius.borderMedium,
                  border: Border.all(color: AppColors.border),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Token row with Confirmed or Pending status chip
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.sm,
                        vertical: AppSpacing.xs,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.primaryContainer,
                        borderRadius: AppRadius.borderSmall,
                        border: Border.all(
                          color: AppColors.primary,
                          width: 1.0,
                        ),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              'Token: ${booking.token}',
                              style: AppTypography.titleMedium(AppColors.primary).copyWith(
                                fontWeight: FontWeight.w900,
                                letterSpacing: 0.5,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          AppSpacing.gapHorizontalXs,
                          GlamStatusChip(
                            label: isConfirmed ? 'Confirmed' : 'Pending Approval',
                            variant: isConfirmed ? GlamStatusVariant.success : GlamStatusVariant.warning,
                            icon: isConfirmed ? Icons.check : Icons.hourglass_top_rounded,
                          ),
                        ],
                      ),
                    ),
                    AppSpacing.gapVerticalSm,

                    // Services row
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(Icons.content_cut_outlined, size: 16, color: AppColors.primary),
                        AppSpacing.gapHorizontalXs,
                        Expanded(
                          child: Text(
                            'Services: ${booking.serviceName}',
                            style: AppTypography.bodySmall(AppColors.textPrimary).copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                    AppSpacing.gapVerticalXs,

                    // Scheduled date/time row
                    Row(
                      children: [
                        const Icon(Icons.calendar_today_outlined, size: 16, color: AppColors.secondary),
                        AppSpacing.gapHorizontalXs,
                        Expanded(
                          child: Text(
                            'Scheduled: $formattedDate',
                            style: AppTypography.caption(AppColors.textPrimary).copyWith(
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      ],
                    ),
                    AppSpacing.gapVerticalXs,

                    // Duration row
                    Row(
                      children: [
                        const Icon(Icons.timer_outlined, size: 16, color: AppColors.textSecondary),
                        AppSpacing.gapHorizontalXs,
                        Expanded(
                          child: Text(
                            'Duration: ${booking.totalDurationMinutes} mins',
                            style: AppTypography.caption(AppColors.textPrimary),
                          ),
                        ),
                      ],
                    ),

                    // Shop Address row (if available)
                    if (effectiveAddress != null) ...[
                      AppSpacing.gapVerticalXs,
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Icon(Icons.location_on_outlined, size: 16, color: AppColors.textSecondary),
                          AppSpacing.gapHorizontalXs,
                          Expanded(
                            child: Text(
                              'Address: $effectiveAddress',
                              style: AppTypography.caption(AppColors.textPrimary).copyWith(
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],

                    // Payment Method row
                    AppSpacing.gapVerticalXs,
                    Row(
                      children: [
                        Icon(paymentIcon, size: 16, color: AppColors.textSecondary),
                        AppSpacing.gapHorizontalXs,
                        Expanded(
                          child: Text(
                            'Payment: $paymentMethodLabel',
                            style: AppTypography.caption(AppColors.textPrimary).copyWith(
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: booking.paymentStatus == PaymentSettlementStatus.collected ||
                                    booking.paymentStatus == PaymentSettlementStatus.settled
                                ? AppColors.surfaceVariant
                                : AppColors.warningContainer.withValues(alpha: 0.3),
                            borderRadius: AppRadius.borderSmall,
                            border: Border.all(
                              color: booking.paymentStatus == PaymentSettlementStatus.collected ||
                                      booking.paymentStatus == PaymentSettlementStatus.settled
                                  ? AppColors.border
                                  : AppColors.warning.withValues(alpha: 0.5),
                              width: 1.0,
                            ),
                          ),
                          child: Text(
                            paymentStatusLabel,
                            style: AppTypography.caption(
                              booking.paymentStatus == PaymentSettlementStatus.collected ||
                                      booking.paymentStatus == PaymentSettlementStatus.settled
                                  ? AppColors.textSecondary
                                  : AppColors.warning,
                            ).copyWith(
                              fontWeight: FontWeight.bold,
                              fontSize: 10,
                            ),
                          ),
                        ),
                      ],
                    ),

                    const Divider(height: AppSpacing.md),

                    // Total price & stylist
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Total: ${booking.finalPriceFormatted}',
                          style: AppTypography.titleSmall(AppColors.primary).copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        if (booking.stylistName.isNotEmpty &&
                            booking.stylistName != 'Assigned Stylist')
                          Flexible(
                            child: Text(
                              'Stylist: ${booking.stylistName}',
                              style: AppTypography.caption(AppColors.textSecondary),
                              overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.end,
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              AppSpacing.gapVerticalSm,

              // High-contrast cancellation policy disclosure banner
              Container(
                padding: AppSpacing.paddingAllSm,
                decoration: BoxDecoration(
                  color: AppColors.surfaceVariant,
                  borderRadius: AppRadius.borderMedium,
                  border: Border.all(color: AppColors.border),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(Icons.info_outline, size: 16, color: AppColors.primary),
                    AppSpacing.gapHorizontalXs,
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Cancellation Policy Disclosure',
                            style: AppTypography.caption(AppColors.textPrimary).copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          AppSpacing.gapVerticalXxs,
                          Text(
                            CustomerCart.cancellationPolicyDisclosure,
                            style: AppTypography.caption(AppColors.textSecondary).copyWith(
                              height: 1.3,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        Builder(
          builder: (actCtx) {
            final mediaQuery = MediaQuery.of(actCtx);
            final isNarrow = mediaQuery.size.width < 400 || mediaQuery.textScaler.scale(14) > 16;
            if (isNarrow) {
              return Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  GlamPrimaryButton(
                    label: 'Go to My Bookings',
                    isFullWidth: true,
                    icon: const Icon(Icons.arrow_forward, size: 16),
                    onPressed: onGoToBookings,
                  ),
                  AppSpacing.gapVerticalSm,
                  GlamOutlinedButton(
                    label: 'Dismiss',
                    isFullWidth: true,
                    onPressed: onDismiss,
                  ),
                ],
              );
            }
            return Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                GlamOutlinedButton(
                  label: 'Dismiss',
                  isFullWidth: false,
                  onPressed: onDismiss,
                ),
                AppSpacing.gapHorizontalSm,
                GlamPrimaryButton(
                  label: 'Go to My Bookings',
                  isFullWidth: false,
                  icon: const Icon(Icons.arrow_forward, size: 16),
                  onPressed: onGoToBookings,
                ),
              ],
            );
          },
        ),
      ],
    );
  }
}
