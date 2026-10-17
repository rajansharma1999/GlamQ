import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_radius.dart';
import '../../../../app/theme/app_spacing.dart';
import '../../../../app/theme/app_typography.dart';
import '../../../../shared/widgets/glam_button.dart';
import '../../../../shared/widgets/glam_card.dart';
import '../../../../shared/widgets/glam_status_chip.dart';
import '../../../shop_owner/domain/models/shop_booking.dart';
import '../../domain/models/customer_cart.dart';
import '../providers/customer_cart_provider.dart';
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
        final router = GoRouter.maybeOf(context);
        GoRouter? refRouter;
        try {
          refRouter = ref.read(routerProvider);
        } catch (_) {}

        Navigator.of(context).pop(); // Dismiss modal
        showDialog(
          context: context,
          builder: (dialogCtx) => AlertDialog(
            icon: const Icon(Icons.check_circle, color: AppColors.success, size: 48),
            title: const Text('Booking Confirmed!'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Your multi-service appointment at ${widget.shopName} has been confirmed.'),
                AppSpacing.gapVerticalSm,
                Text(
                  'Token: ${createdBooking.token}',
                  style: AppTypography.titleMedium(AppColors.primary).copyWith(fontWeight: FontWeight.bold),
                ),
                Text(
                  'Services: ${createdBooking.serviceName}',
                  style: AppTypography.bodySmall(AppColors.textPrimary),
                ),
                Text(
                  'Duration: ${createdBooking.totalDurationMinutes} mins',
                  style: AppTypography.caption(AppColors.textSecondary),
                ),
                Text(
                  'Total: ${createdBooking.finalPriceFormatted}',
                  style: AppTypography.bodySmall(AppColors.primary).copyWith(fontWeight: FontWeight.bold),
                ),
                AppSpacing.gapVerticalSm,
                Text(
                  CustomerCart.cancellationPolicyDisclosure,
                  style: AppTypography.caption(AppColors.textDisabled),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogCtx).pop(),
                child: const Text('Dismiss'),
              ),
              FilledButton(
                onPressed: () {
                  final activeRouter = router ?? refRouter ?? GoRouter.maybeOf(dialogCtx);
                  Navigator.of(dialogCtx).pop();
                  activeRouter?.go(AppRoutes.customerBookings);
                },
                child: const Text('Go to My Bookings'),
              ),
            ],
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed to confirm booking: $e'),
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
              InkWell(
                onTap: () => onSelectPayment(PaymentCollectionMethod.glamQCollected),
                borderRadius: AppRadius.borderMedium,
                child: Container(
                  padding: const EdgeInsets.all(AppSpacing.sm),
                  decoration: BoxDecoration(
                    color: selectedPayment == PaymentCollectionMethod.glamQCollected
                        ? AppColors.primaryContainer.withValues(alpha: 0.3)
                        : Colors.transparent,
                    borderRadius: AppRadius.borderMedium,
                    border: Border.all(
                      color: selectedPayment == PaymentCollectionMethod.glamQCollected
                          ? AppColors.primary
                          : AppColors.border,
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        selectedPayment == PaymentCollectionMethod.glamQCollected
                            ? Icons.radio_button_checked
                            : Icons.radio_button_off,
                        color: selectedPayment == PaymentCollectionMethod.glamQCollected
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
                              'GlamQ Online (Prepaid)',
                              style: AppTypography.bodySmall(AppColors.textPrimary)
                                  .copyWith(fontWeight: FontWeight.bold),
                            ),
                            Text(
                              'Pay digitally via UPI / Cards (Instant check-in)',
                              style: AppTypography.caption(AppColors.textSecondary),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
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
