import 'package:flutter/material.dart';
import '../../app/theme/app_colors.dart';
import '../../app/theme/app_radius.dart';
import '../../app/theme/app_spacing.dart';
import '../../app/theme/app_typography.dart';
import '../../core/utils/responsive.dart';
import 'glam_brand_header.dart';
import 'glam_button.dart';
import 'glam_card.dart';
import 'glam_empty_state.dart';
import 'glam_error_state.dart';
import 'glam_loading_indicator.dart';
import 'glam_section_header.dart';
import 'glam_status_chip.dart';
import 'glam_text_field.dart';
import '../../features/customer/presentation/widgets/shop_services_modal.dart';
import '../../features/shop_owner/domain/models/shop_booking.dart';

/// Design System Preview Screen for GlamQ.
///
/// NOTE: This screen is for visual validation of the UI/UX foundation during development.
/// It demonstrates the 15 required foundational components and patterns under the
/// finalized brand identity: "GlamQ — Your Time. Your Turn."
class DesignSystemPreviewScreen extends StatefulWidget {
  const DesignSystemPreviewScreen({super.key});

  @override
  State<DesignSystemPreviewScreen> createState() => _DesignSystemPreviewScreenState();
}

class _DesignSystemPreviewScreenState extends State<DesignSystemPreviewScreen> {
  // Demo customer name is 'Jerry' for UI presentation purposes only
  final TextEditingController _textController = TextEditingController(text: 'Jerry');
  bool _isLoadingButton = false;

  @override
  void dispose() {
    _textController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const GlamBrandHeader(isCompact: true, isDarkBackground: true),
        actions: [
          Container(
            margin: const EdgeInsets.only(right: AppSpacing.md),
            child: const GlamStatusChip(
              label: 'DEV PREVIEW',
              variant: GlamStatusVariant.info,
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: ResponsiveContainer(
          maxWidth: 680,
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.md,
              vertical: AppSpacing.lg,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Banner Notice
                Container(
                  padding: AppSpacing.paddingAllMd,
                  decoration: BoxDecoration(
                    color: AppColors.primaryContainer.withValues(alpha: 0.5),
                    borderRadius: AppRadius.borderMedium,
                    border: Border.all(color: AppColors.primary.withValues(alpha: 0.2)),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.palette_outlined, color: AppColors.primary, size: 24),
                      AppSpacing.gapHorizontalSm,
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'GlamQ UI/UX Design System Preview',
                              style: AppTypography.titleMedium(AppColors.primaryDark),
                            ),
                            Text(
                              'Your Time. Your Turn. — Design tokens and reusable components.',
                              style: AppTypography.bodySmall(AppColors.textSecondary),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                AppSpacing.gapVerticalXl,

                // 01. BRAND TREATMENT
                _buildPreviewSection(
                  number: '01',
                  title: 'Brand Treatment',
                  child: const GlamCard(
                    padding: AppSpacing.paddingAllLg,
                    child: Center(
                      child: GlamBrandHeader(showTagline: true),
                    ),
                  ),
                ),

                // 02. TYPOGRAPHY SYSTEM
                _buildPreviewSection(
                  number: '02',
                  title: 'Typography System',
                  child: GlamCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Display Large (32px Bold)', style: AppTypography.displayLarge(AppColors.textPrimary)),
                        AppSpacing.gapVerticalXs,
                        Text('Headline Medium (20px SemiBold)', style: AppTypography.headlineMedium(AppColors.textPrimary)),
                        AppSpacing.gapVerticalXs,
                        Text('Title Large (16px SemiBold)', style: AppTypography.titleLarge(AppColors.textPrimary)),
                        AppSpacing.gapVerticalXs,
                        Text('Body Medium (14px Regular) — Clean readability across all service categories.', style: AppTypography.bodyMedium(AppColors.textSecondary)),
                        AppSpacing.gapVerticalXs,
                        Text('Label Large / Button (14px SemiBold)', style: AppTypography.labelLarge(AppColors.primary)),
                        AppSpacing.gapVerticalXs,
                        Text('Caption / Metadata (12px Regular)', style: AppTypography.caption(AppColors.textDisabled)),
                      ],
                    ),
                  ),
                ),

                // 03. MULTI-CATEGORY SEMANTIC COLOR SYSTEM
                _buildPreviewSection(
                  number: '03',
                  title: 'Multi-Category Semantic Color System',
                  child: GlamCard(
                    child: Column(
                      children: [
                        Row(
                          children: [
                            _buildColorBox('Primary\n(Navy)', AppColors.primary, AppColors.textInverse),
                            AppSpacing.gapHorizontalSm,
                            _buildColorBox('Secondary\n(Queue Gold)', AppColors.secondary, AppColors.textInverse),
                            AppSpacing.gapHorizontalSm,
                            _buildColorBox('Primary\nContainer', AppColors.primaryContainer, AppColors.primaryDark),
                            AppSpacing.gapHorizontalSm,
                            _buildColorBox('Surface\nVariant', AppColors.surfaceVariant, AppColors.textPrimary),
                          ],
                        ),
                        AppSpacing.gapVerticalSm,
                        Row(
                          children: [
                            _buildColorBox('Success', AppColors.success, AppColors.textInverse),
                            AppSpacing.gapHorizontalSm,
                            _buildColorBox('Warning', AppColors.warning, AppColors.textInverse),
                            AppSpacing.gapHorizontalSm,
                            _buildColorBox('Error', AppColors.error, AppColors.textInverse),
                            AppSpacing.gapHorizontalSm,
                            _buildColorBox('Info', AppColors.info, AppColors.textInverse),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),

                // 04. BUTTON SYSTEM
                _buildPreviewSection(
                  number: '04',
                  title: 'Button System',
                  child: GlamCard(
                    child: Column(
                      children: [
                        GlamPrimaryButton(
                          label: _isLoadingButton ? 'Processing...' : 'Book a Service (Tap to test loading)',
                          icon: const Icon(Icons.calendar_today_outlined, size: 18),
                          isLoading: _isLoadingButton,
                          onPressed: () {
                            setState(() => _isLoadingButton = true);
                            Future.delayed(const Duration(seconds: 2), () {
                              if (mounted) setState(() => _isLoadingButton = false);
                            });
                          },
                        ),
                        AppSpacing.gapVerticalSm,
                        GlamSecondaryButton(
                          label: 'View Details',
                          icon: const Icon(Icons.info_outline, size: 18),
                          onPressed: () {},
                        ),
                        AppSpacing.gapVerticalSm,
                        GlamOutlinedButton(
                          label: 'Cancel Booking',
                          onPressed: () {},
                        ),
                        AppSpacing.gapVerticalSm,
                        const GlamPrimaryButton(
                          label: 'Disabled Button State',
                          onPressed: null,
                        ),
                      ],
                    ),
                  ),
                ),

                // 05. TEXT INPUT FIELDS
                _buildPreviewSection(
                  number: '05',
                  title: 'Text Input Fields',
                  child: GlamCard(
                    child: Column(
                      children: [
                        GlamTextField(
                          controller: _textController,
                          label: 'Customer Name',
                          hintText: 'Enter your name',
                          prefixIcon: const Icon(Icons.person_outline, size: 20),
                        ),
                        AppSpacing.gapVerticalMd,
                        const GlamTextField(
                          label: 'Find Services or Shops',
                          hintText: 'Search salons, barbers, services...',
                          prefixIcon: Icon(Icons.search, size: 20),
                        ),
                        AppSpacing.gapVerticalMd,
                        const GlamTextField(
                          label: 'Phone Number (Error state demo)',
                          hintText: '10-digit mobile number',
                          prefixIcon: Icon(Icons.phone_outlined, size: 20),
                          errorText: 'Please enter a valid 10-digit phone number',
                        ),
                      ],
                    ),
                  ),
                ),

                // 06. CARD CONTAINERS
                _buildPreviewSection(
                  number: '06',
                  title: 'Card Containers',
                  child: Column(
                    children: [
                      const GlamCard(
                        child: Text(
                          'Standard GlamCard with default padding and 16px radius.',
                          style: TextStyle(color: AppColors.textPrimary),
                        ),
                      ),
                      AppSpacing.gapVerticalSm,
                      GlamCard(
                        onTap: () {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('Card tapped!')),
                          );
                        },
                        child: Row(
                          children: [
                            const Icon(Icons.touch_app_outlined, color: AppColors.primary),
                            AppSpacing.gapHorizontalSm,
                            Expanded(
                              child: Text(
                                'Interactive Clickable Card (Tap me for ripple)',
                                style: AppTypography.titleMedium(AppColors.textPrimary),
                              ),
                            ),
                            const Icon(Icons.chevron_right, color: AppColors.textDisabled),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),

                // 07. STATUS CHIPS
                _buildPreviewSection(
                  number: '07',
                  title: 'Status Chips',
                  child: const GlamCard(
                    child: Wrap(
                      spacing: AppSpacing.xs,
                      runSpacing: AppSpacing.xs,
                      children: [
                        GlamStatusChip(label: 'Confirmed', variant: GlamStatusVariant.success, icon: Icons.check_circle_outline),
                        GlamStatusChip(label: 'In Queue', variant: GlamStatusVariant.warning, icon: Icons.hourglass_top),
                        GlamStatusChip(label: 'Serving Now', variant: GlamStatusVariant.info, icon: Icons.play_arrow_outlined),
                        GlamStatusChip(label: 'Cancelled', variant: GlamStatusVariant.error, icon: Icons.cancel_outlined),
                        GlamStatusChip(label: 'Scheduled', variant: GlamStatusVariant.neutral, icon: Icons.schedule),
                      ],
                    ),
                  ),
                ),

                // 08. SECTION HEADERS
                _buildPreviewSection(
                  number: '08',
                  title: 'Section Headers',
                  child: GlamCard(
                    child: Column(
                      children: [
                        const GlamSectionHeader(
                          title: 'Book a Service',
                          subtitle: 'Find nearby slots and know your turn',
                        ),
                        const Divider(),
                        GlamSectionHeader(
                          title: 'Find Nearby Shops',
                          subtitle: 'Top rated local services',
                          actionLabel: 'See All',
                          onActionPressed: () {},
                        ),
                      ],
                    ),
                  ),
                ),

                // 09. LOADING STATE
                _buildPreviewSection(
                  number: '09',
                  title: 'Loading State',
                  child: const GlamCard(
                    child: GlamLoadingIndicator(
                      message: 'Checking available slots...',
                    ),
                  ),
                ),

                // 10. EMPTY STATE
                _buildPreviewSection(
                  number: '10',
                  title: 'Empty State',
                  child: GlamCard(
                    child: GlamEmptyState(
                      icon: Icons.calendar_month_outlined,
                      title: 'No Upcoming Bookings',
                      description: 'Book ahead to save time and track your turn from home.',
                      actionLabel: 'Find Nearby',
                      onActionPressed: () {},
                    ),
                  ),
                ),

                // 11. ERROR STATE
                _buildPreviewSection(
                  number: '11',
                  title: 'Error State',
                  child: GlamCard(
                    child: GlamErrorState(
                      title: 'Unable to check your turn',
                      message: 'We could not reach the server. Please check your connection and retry.',
                      retryLabel: 'Try Again',
                      onRetry: () {},
                    ),
                  ),
                ),

                // 12. EXAMPLE SERVICE CARD
                _buildPreviewSection(
                  number: '12',
                  title: 'Example Service Card',
                  child: GlamCard(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Service Icon Thumbnail
                        Container(
                          width: 60,
                          height: 60,
                          decoration: BoxDecoration(
                            color: AppColors.surfaceVariant,
                            borderRadius: AppRadius.borderMedium,
                          ),
                          child: const Icon(Icons.content_cut, color: AppColors.primary, size: 28),
                        ),
                        AppSpacing.gapHorizontalMd,
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('Haircut & Beard Sculpting', style: AppTypography.titleMedium(AppColors.textPrimary)),
                              AppSpacing.gapVerticalXxs,
                              Text('Includes hot towel wash, consultation & styling.', style: AppTypography.bodySmall(AppColors.textSecondary)),
                              AppSpacing.gapVerticalSm,
                              Row(
                                children: [
                                  Text('₹350', style: AppTypography.titleLarge(AppColors.primary).copyWith(fontWeight: FontWeight.bold)),
                                  AppSpacing.gapHorizontalSm,
                                  const Icon(Icons.access_time, size: 14, color: AppColors.textSecondary),
                                  AppSpacing.gapHorizontalXxs,
                                  Text('45 mins', style: AppTypography.bodySmall(AppColors.textSecondary)),
                                ],
                              ),
                            ],
                          ),
                        ),
                        GlamPrimaryButton(
                          label: 'Book Now',
                          isFullWidth: false,
                          onPressed: () {},
                        ),
                      ],
                    ),
                  ),
                ),

                // 13. EXAMPLE SHOP CARD
                _buildPreviewSection(
                  number: '13',
                  title: 'Example Shop Card',
                  child: GlamCard(
                    padding: AppSpacing.paddingZero,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Image Placeholder Header
                        Container(
                          height: 120,
                          width: double.infinity,
                          decoration: BoxDecoration(
                            color: AppColors.primaryContainer.withValues(alpha: 0.4),
                            borderRadius: const BorderRadius.vertical(
                              top: Radius.circular(AppRadius.large - 1),
                            ),
                          ),
                          child: Center(
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.storefront_outlined, color: AppColors.primary, size: 32),
                                AppSpacing.gapHorizontalSm,
                                Text(
                                  'Shop Photo Placeholder',
                                  style: AppTypography.labelLarge(AppColors.primaryDark),
                                ),
                              ],
                            ),
                          ),
                        ),
                        Padding(
                          padding: AppSpacing.paddingAllMd,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      'Urban Groomers Salon & Barber',
                                      style: AppTypography.titleLarge(AppColors.textPrimary),
                                    ),
                                  ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                    decoration: BoxDecoration(
                                      color: AppColors.secondaryContainer,
                                      borderRadius: AppRadius.borderSmall,
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        const Icon(Icons.star, size: 14, color: AppColors.secondaryDark),
                                        AppSpacing.gapHorizontalXxs,
                                        Text('4.8', style: AppTypography.labelSmall(AppColors.secondaryDark).copyWith(fontWeight: FontWeight.bold)),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                              AppSpacing.gapVerticalXs,
                              Text(
                                'Salon & Barber • 1.2 km away • MG Road',
                                style: AppTypography.bodySmall(AppColors.textSecondary),
                              ),
                              AppSpacing.gapVerticalSm,
                              const Row(
                                children: [
                                  GlamStatusChip(label: 'Appointment + Queue', variant: GlamStatusVariant.info),
                                  AppSpacing.gapHorizontalSm,
                                  GlamStatusChip(label: 'Queue: 3 waiting', variant: GlamStatusVariant.warning),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

                // 14. EXAMPLE BOOKING STATUS CARD
                _buildPreviewSection(
                  number: '14',
                  title: 'Example Booking Status Card',
                  child: GlamCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text('Booking #GQ-8421', style: AppTypography.labelLarge(AppColors.textPrimary)),
                            const GlamStatusChip(label: 'Confirmed', variant: GlamStatusVariant.success),
                          ],
                        ),
                        const Divider(height: AppSpacing.lg),
                        Row(
                          children: [
                            const Icon(Icons.event_outlined, size: 18, color: AppColors.primary),
                            AppSpacing.gapHorizontalXs,
                            Text('Today at 4:30 PM', style: AppTypography.bodyMedium(AppColors.textPrimary)),
                            const Spacer(),
                            const Icon(Icons.person_outline, size: 18, color: AppColors.textSecondary),
                            AppSpacing.gapHorizontalXs,
                            Text('Stylist: Rahul S.', style: AppTypography.bodyMedium(AppColors.textSecondary)),
                          ],
                        ),
                        AppSpacing.gapVerticalSm,
                        Container(
                          padding: AppSpacing.paddingAllSm,
                          decoration: BoxDecoration(
                            color: AppColors.surfaceVariant,
                            borderRadius: AppRadius.borderMedium,
                          ),
                          child: Row(
                            children: [
                              const Icon(Icons.info_outline, size: 16, color: AppColors.primary),
                              AppSpacing.gapHorizontalXs,
                              Expanded(
                                child: Text(
                                  'Arrival notice: Check-in via app on arrival to receive your turn.',
                                  style: AppTypography.bodySmall(AppColors.textSecondary),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

                // 15. EXAMPLE QUEUE STATUS TRACKER
                _buildPreviewSection(
                  number: '15',
                  title: 'Example Queue Status Tracker',
                  child: GlamCard(
                    borderColor: AppColors.secondary.withValues(alpha: 0.3),
                    color: AppColors.secondaryContainer.withValues(alpha: 0.15),
                    child: Column(
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('YOUR TURN', style: AppTypography.labelSmall(AppColors.secondaryDark).copyWith(letterSpacing: 1.0)),
                                Text('#Q-14', style: AppTypography.displayMedium(AppColors.primary).copyWith(fontWeight: FontWeight.w900)),
                              ],
                            ),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Text('SERVING NOW', style: AppTypography.labelSmall(AppColors.textSecondary).copyWith(letterSpacing: 1.0)),
                                Text('#Q-11', style: AppTypography.headlineLarge(AppColors.secondaryDark).copyWith(fontWeight: FontWeight.w800)),
                              ],
                            ),
                          ],
                        ),
                        const Divider(height: AppSpacing.lg),
                        Row(
                          children: [
                            const Icon(Icons.people_outline, color: AppColors.primary, size: 18),
                            AppSpacing.gapHorizontalXs,
                            Text('3 customers ahead of you', style: AppTypography.bodyMedium(AppColors.textPrimary)),
                            const Spacer(),
                            const Icon(Icons.timer_outlined, color: AppColors.secondary, size: 18),
                            AppSpacing.gapHorizontalXs,
                            Text('~15 mins wait', style: AppTypography.labelLarge(AppColors.secondaryDark)),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),

                // 16. BOOKING CONFIRMATION DIALOG PREVIEW (POINT 4)
                _buildPreviewSection(
                  number: '16',
                  title: 'Booking Confirmation Dialogs',
                  child: GlamCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Interactive visual previews for GlamBookingConfirmationDialog in both Confirmed and Pending Approval states. Uses pure UI sample entities without mutating production state.',
                          style: AppTypography.bodySmall(AppColors.textSecondary),
                        ),
                        AppSpacing.gapVerticalMd,
                        Row(
                          children: [
                            Expanded(
                              child: GlamPrimaryButton(
                                label: 'Preview Confirmed',
                                isFullWidth: true,
                                icon: const Icon(Icons.check_circle_outline, size: 16),
                                onPressed: () => _showPreviewConfirmationDialog(context, isConfirmed: true),
                              ),
                            ),
                            AppSpacing.gapHorizontalSm,
                            Expanded(
                              child: GlamSecondaryButton(
                                label: 'Preview Pending',
                                isFullWidth: true,
                                icon: const Icon(Icons.hourglass_top_rounded, size: 16),
                                onPressed: () => _showPreviewConfirmationDialog(context, isConfirmed: false),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),

                AppSpacing.gapVerticalXl,
                Text(
                  'GlamQ • Your Time. Your Turn.',
                  textAlign: TextAlign.center,
                  style: AppTypography.caption(AppColors.textDisabled),
                ),
                AppSpacing.gapVerticalMd,
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPreviewSection({
    required String number,
    required String title,
    required Widget child,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: AppColors.primary,
                borderRadius: AppRadius.borderSmall,
              ),
              child: Text(
                number,
                style: AppTypography.labelSmall(AppColors.textInverse).copyWith(fontWeight: FontWeight.bold),
              ),
            ),
            AppSpacing.gapHorizontalXs,
            Expanded(
              child: Text(
                title,
                style: AppTypography.titleMedium(AppColors.textPrimary).copyWith(fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
        AppSpacing.gapVerticalSm,
        child,
        AppSpacing.gapVerticalXl,
      ],
    );
  }

  Widget _buildColorBox(String name, Color color, Color textColor) {
    return Expanded(
      child: Container(
        height: 64,
        padding: const EdgeInsets.all(AppSpacing.xxs),
        decoration: BoxDecoration(
          color: color,
          borderRadius: AppRadius.borderMedium,
          border: Border.all(color: AppColors.border, width: 0.5),
        ),
        child: Center(
          child: Text(
            name,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w600,
              color: textColor,
              height: 1.2,
            ),
          ),
        ),
      ),
    );
  }

  void _showPreviewConfirmationDialog(BuildContext context, {required bool isConfirmed}) {
    final now = DateTime.now();
    final sampleBooking = isConfirmed
        ? ShopBooking(
            id: 'sample-conf-01',
            token: '#Q-14',
            shopId: 'urban_gents_barber',
            shopName: 'Urban Gents Barber',
            shopAddress: '124, 100ft Road, Indiranagar, Bengaluru, KA 560038',
            customerName: 'Jerry',
            customerPhone: '+91 98765 00001',
            serviceName: 'Haircut + Beard Sculpting',
            serviceDurationMinutes: 45,
            stylistName: 'Rahul S.',
            scheduledTime: now.add(const Duration(hours: 2)),
            bookingStatus: BookingLifecycleStatus.confirmed,
            queueStatus: QueueLifecycleStatus.waiting,
            originalPricePaise: 65000,
            finalPricePaise: 65000,
            paymentMethod: PaymentCollectionMethod.glamQCollected,
            paymentStatus: PaymentSettlementStatus.collected,
            approvedAt: now.subtract(const Duration(hours: 1)),
            isMockData: true,
          )
        : ShopBooking(
            id: 'sample-pend-01',
            token: '#Q-22',
            shopId: 'urban_gents_barber',
            shopName: 'Urban Gents Barber',
            shopAddress: '124, 100ft Road, Indiranagar, Bengaluru, KA 560038',
            customerName: 'Jerry',
            customerPhone: '+91 98765 00001',
            serviceName: 'Haircut & Head Massage',
            serviceDurationMinutes: 45,
            stylistName: 'Assigned Stylist',
            scheduledTime: now.add(const Duration(hours: 3)),
            bookingStatus: BookingLifecycleStatus.pending,
            queueStatus: QueueLifecycleStatus.notCheckedIn,
            originalPricePaise: 75000,
            finalPricePaise: 75000,
            paymentMethod: PaymentCollectionMethod.directToShop,
            paymentStatus: PaymentSettlementStatus.pending,
            approvedAt: null,
            isMockData: true,
          );

    showDialog(
      context: context,
      useRootNavigator: true,
      builder: (dialogCtx) => GlamBookingConfirmationDialog(
        booking: sampleBooking,
        shopName: sampleBooking.shopName,
        shopAddress: sampleBooking.shopAddress,
        onDismiss: () => Navigator.of(dialogCtx).pop(),
        onGoToBookings: () {
          Navigator.of(dialogCtx).pop();
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Preview CTA clicked: Navigates to /customer/bookings in live flow.'),
            ),
          );
        },
      ),
    );
  }
}
