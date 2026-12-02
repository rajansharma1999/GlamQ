import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../../app/router.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_radius.dart';
import '../../../../app/theme/app_spacing.dart';
import '../../../../app/theme/app_typography.dart';
import '../../../../core/utils/responsive.dart';
import '../../../../shared/widgets/glam_button.dart';
import '../../../../shared/widgets/glam_card.dart';
import '../../../../shared/widgets/glam_section_header.dart';
import '../../../../shared/widgets/glam_status_chip.dart';
import '../../../auth/presentation/controllers/auth_controller.dart';
import '../providers/shop_owner_provider.dart';

/// Shop Owner Profile & Storefront Configuration Screen.
///
/// Features:
/// - Storefront Identity & Status header (Mock/Live indication)
/// - About Salon & Verified Amenities overview
/// - Location, Map Directions, Landmark, and Copy Address action
/// - Customer Reviews, Rating Breakdown, and Testimonials modal
/// - Interactive detail viewers for Services & Prices, Staff Roster, Hours, and Photos
/// - Role-switcher shortcut to test customer, owner, and admin views
class ShopOwnerProfileScreen extends ConsumerWidget {
  final Future<bool> Function(Uri uri)? launchUrlHandler;

  const ShopOwnerProfileScreen({super.key, this.launchUrlHandler});

  void _confirmSignOut(BuildContext context, WidgetRef ref) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Sign Out of Shop Portal?'),
        content: const Text(
          'Are you sure you want to sign out of your GlamQ partner account?\n\n'
          'Your active storefront, bookings, and queue progress will remain preserved on the server.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () async {
              Navigator.of(ctx).pop();
              await ref.read(authControllerProvider.notifier).logout();
              if (context.mounted) {
                context.go('${AppRoutes.auth}?role=shop_owner');
              }
            },
            style: TextButton.styleFrom(foregroundColor: AppColors.error),
            child: const Text('Sign Out'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(shopOwnerProvider);
    final authState = ref.watch(authControllerProvider);

    final isMock = state.isMockData;
    final hasShop = state.activeShopName != null && state.activeShopName!.isNotEmpty;
    final hasAddress = state.activeShopAddress != null && state.activeShopAddress!.trim().isNotEmpty;
    final effectiveAddress = hasAddress
        ? state.activeShopAddress!.trim()
        : (isMock ? '124, 100ft Road, Indiranagar, Bengaluru, KA 560038' : '');
    final shopTitle = isMock
        ? 'Urban Gents Barber'
        : (hasShop ? state.activeShopName! : 'No Shop Associated');
    final shopSubtitle = isMock
        ? 'Salon & Barber • Managed by Ramesh'
        : (hasShop
            ? 'Verified Partner Salon • Managed by ${authState.userName}'
            : 'No registered storefront linked to this account');
    final statusChipLabel = isMock
        ? 'Demo Storefront (Mock)'
        : (hasShop ? 'Live Storefront' : 'Unlinked Account');
    final statusChipVariant = isMock
        ? GlamStatusVariant.info
        : (hasShop ? GlamStatusVariant.success : GlamStatusVariant.warning);

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: Text(
          'Shop Profile',
          style: AppTypography.titleLarge(AppColors.textInverse).copyWith(
            fontWeight: FontWeight.bold,
          ),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.settings_outlined),
            tooltip: 'Shop Settings',
            onPressed: () => context.push(AppRoutes.shopOwnerSettings),
          ),
        ],
      ),
      body: SafeArea(
        child: ResponsiveContainer(
          maxWidth: 680,
          child: SingleChildScrollView(
            padding: AppSpacing.screenPadding,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (state.errorMessage != null &&
                    !state.isMockData &&
                    state.errorMessage !=
                        'No registered shop associated with this owner account.') ...[
                  Container(
                    padding: AppSpacing.paddingAllMd,
                    decoration: BoxDecoration(
                      color: AppColors.error.withValues(alpha: 0.1),
                      borderRadius: AppRadius.borderMedium,
                      border: Border.all(
                        color: AppColors.error.withValues(alpha: 0.4),
                      ),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.error_outline,
                          color: AppColors.error,
                          size: 20,
                        ),
                        AppSpacing.gapHorizontalSm,
                        Expanded(
                          child: Text(
                            state.errorMessage!,
                            style: AppTypography.bodySmall(AppColors.error),
                          ),
                        ),
                        TextButton(
                          onPressed: () =>
                              ref.read(shopOwnerProvider.notifier).refresh(),
                          child: const Text('Retry'),
                        ),
                      ],
                    ),
                  ),
                  AppSpacing.gapVerticalMd,
                ],

                // 1. SHOP HEADER CARD
                GlamCard(
                  padding: AppSpacing.paddingAllLg,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            width: 60,
                            height: 60,
                            decoration: BoxDecoration(
                              color: AppColors.primaryContainer,
                              borderRadius: AppRadius.borderMedium,
                            ),
                            child: const Icon(
                              Icons.storefront,
                              color: AppColors.primary,
                              size: 32,
                            ),
                          ),
                          AppSpacing.gapHorizontalMd,
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  shopTitle,
                                  style: AppTypography.titleLarge(AppColors.textPrimary),
                                ),
                                AppSpacing.gapVerticalXxs,
                                Text(
                                  shopSubtitle,
                                  style: AppTypography.bodySmall(AppColors.textSecondary),
                                ),
                                AppSpacing.gapVerticalXs,
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 4,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    GlamStatusChip(
                                      label: statusChipLabel,
                                      variant: statusChipVariant,
                                    ),
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                      decoration: BoxDecoration(
                                        color: AppColors.secondary.withValues(alpha: 0.12),
                                        borderRadius: AppRadius.borderSmall,
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          const Icon(Icons.star, color: AppColors.secondary, size: 14),
                                          const SizedBox(width: 4),
                                          Text(
                                            isMock
                                                ? '${state.activeShopRating} (142 Demo)'
                                                : (hasShop ? state.activeShopRating : '—'),
                                            style: AppTypography.labelSmall(AppColors.textPrimary).copyWith(
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const Divider(height: AppSpacing.lg),
                      if (isMock) ...[
                        _buildDetailRow(
                          Icons.location_on_outlined,
                          effectiveAddress,
                        ),
                        _buildDetailRow(Icons.phone_outlined, '+91 98765 00123'),
                        _buildDetailRow(
                          Icons.access_time_outlined,
                          '09:00 AM – 08:30 PM (Mon – Sun)',
                        ),
                        _buildDetailRow(
                          Icons.badge_outlined,
                          'GSTIN / Trade: 29AABCU9603R1ZM (Sample Demo)',
                        ),
                      ] else if (hasShop) ...[
                        _buildDetailRow(
                          Icons.store_outlined,
                          'Primary Storefront: ${state.activeShopName}',
                        ),
                        if (hasAddress || isMock)
                          _buildDetailRow(
                            Icons.location_on_outlined,
                            effectiveAddress,
                          )
                        else
                          _buildDetailRow(
                            Icons.location_off_outlined,
                            'Physical address not configured',
                          ),
                        _buildDetailRow(
                          Icons.person_outline,
                          'Owner Account: ${authState.userName} (${authState.email ?? authState.phone ?? "Owner"})',
                        ),
                        _buildDetailRow(
                          Icons.verified_outlined,
                          'Server-verified shop ownership',
                        ),
                        const Divider(height: AppSpacing.lg),
                        Row(
                          children: [
                            Expanded(
                              child: GlamOutlinedButton(
                                label: 'Edit Storefront',
                                icon: const Icon(Icons.edit_outlined, size: 16),
                                onPressed: () => context.push(AppRoutes.shopOwnerEditProfile),
                              ),
                            ),
                            AppSpacing.gapHorizontalSm,
                            Expanded(
                              child: GlamOutlinedButton(
                                label: 'Weekly Hours',
                                icon: const Icon(Icons.access_time_outlined, size: 16),
                                onPressed: () => context.push(AppRoutes.shopOwnerOperatingHours),
                              ),
                            ),
                          ],
                        ),
                      ] else ...[
                        _buildDetailRow(
                          Icons.info_outline,
                          'This account does not currently have an approved shop linked.',
                        ),
                        _buildDetailRow(
                          Icons.contact_support_outlined,
                          'Contact partner-support@glamq.in to register or link your salon.',
                        ),
                      ],
                    ],
                  ),
                ),
                AppSpacing.gapVerticalLg,

                // 2. ABOUT SALON & AMENITIES CARD
                GlamSectionHeader(
                  title: isMock ? 'About the Salon & Amenities (Demo Preview)' : 'About the Salon & Facilities',
                  subtitle: isMock
                      ? 'Storefront narrative, customer environment, and comfort features (Demo Preview)'
                      : 'Storefront narrative, partner environment, and facilities',
                ),
                AppSpacing.gapVerticalSm,
                GlamCard(
                  padding: AppSpacing.paddingAllMd,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (isMock) ...[
                        Text(
                          'Urban Gents Barber is Indiranagar\'s premier grooming lounge, specializing in bespoke haircuts, precision beard sculpts, and therapeutic facial treatments. Designed for modern professionals with seamless digital queueing and appointments.',
                          style: AppTypography.bodyMedium(AppColors.textPrimary),
                        ),
                      ] else if (state.activeShopDescription != null && state.activeShopDescription!.trim().isNotEmpty) ...[
                        Text(
                          state.activeShopDescription!,
                          style: AppTypography.bodyMedium(AppColors.textPrimary),
                        ),
                      ] else ...[
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: AppSpacing.xxs),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Icon(
                                Icons.info_outline,
                                color: AppColors.textDisabled,
                                size: 18,
                              ),
                              AppSpacing.gapHorizontalXs,
                              Expanded(
                                child: Text(
                                  hasShop
                                      ? 'No description added yet. Tap "Edit Storefront" to tell customers about your business, specialties, and experience.'
                                      : 'Storefront details will appear once an approved shop is connected.',
                                  style: AppTypography.bodySmall(AppColors.textSecondary),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                      const Divider(height: AppSpacing.lg),
                      Text(
                        isMock ? 'Representative Amenities (Demo Preview)' : 'Verified Storefront Amenities',
                        style: AppTypography.titleSmall(AppColors.textPrimary),
                      ),
                      if (!isMock && state.activeShopAmenities.isEmpty) ...[
                        AppSpacing.gapVerticalXxs,
                        Text(
                          'No custom amenities configured yet. Tap "Edit Storefront" to add features.',
                          style: AppTypography.caption(AppColors.textSecondary),
                        ),
                      ],
                      AppSpacing.gapVerticalSm,
                      if (state.activeShopAmenities.isNotEmpty) ...[
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: state.activeShopAmenities
                              .map((a) => _buildAmenityChip(Icons.check_circle_outline, a))
                              .toList(),
                        ),
                      ] else if (isMock) ...[
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            _buildAmenityChip(Icons.ac_unit, 'Air Conditioned'),
                            _buildAmenityChip(Icons.wifi, 'High-Speed WiFi'),
                            _buildAmenityChip(Icons.credit_card, 'Card & UPI Accepted'),
                            _buildAmenityChip(Icons.cleaning_services, 'Sanitized Stations'),
                            _buildAmenityChip(Icons.local_cafe_outlined, 'Complimentary Coffee'),
                            _buildAmenityChip(Icons.bolt, 'Instant Online Queue'),
                          ],
                        ),
                      ] else ...[
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Text(
                            'No amenities currently listed for this shop.',
                            style: AppTypography.bodySmall(AppColors.textSecondary),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                AppSpacing.gapVerticalLg,

                // 3. LOCATION & DIRECTIONS CARD
                GlamSectionHeader(
                  title: isMock ? 'Location & Map Directions (Demo Preview)' : 'Location & Map Directions',
                  subtitle: isMock
                      ? 'Physical storefront address, sample landmark, and navigation assistance (Demo Preview)'
                      : 'Physical storefront address and navigation assistance',
                ),
                AppSpacing.gapVerticalSm,
                GlamCard(
                  padding: AppSpacing.paddingAllMd,
                  child: hasAddress || isMock
                      ? Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(8),
                                  decoration: BoxDecoration(
                                    color: AppColors.primaryContainer,
                                    borderRadius: AppRadius.borderSmall,
                                  ),
                                  child: const Icon(Icons.location_on, color: AppColors.primary, size: 20),
                                ),
                                AppSpacing.gapHorizontalSm,
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        effectiveAddress,
                                        style: AppTypography.bodyMedium(AppColors.textPrimary).copyWith(
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                      AppSpacing.gapVerticalXxs,
                                      if (isMock) ...[
                                        Text(
                                          'Landmark: Near Metro Pillar 84, Opposite Coffee House, 100ft Road (Demo Preview)',
                                          style: AppTypography.bodySmall(AppColors.textSecondary),
                                        ),
                                        AppSpacing.gapVerticalXxs,
                                        Text(
                                          'Zone: Bengaluru Central/East • Representative Coordinates (Demo Preview)',
                                          style: AppTypography.caption(AppColors.textDisabled),
                                        ),
                                      ] else ...[
                                        Text(
                                          'Verified database-backed address for this salon.',
                                          style: AppTypography.bodySmall(AppColors.textSecondary),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            const Divider(height: AppSpacing.lg),
                            Row(
                              children: [
                                Expanded(
                                  child: GlamOutlinedButton(
                                    label: 'Copy Address',
                                    icon: const Icon(Icons.copy, size: 16),
                                    onPressed: () {
                                      Clipboard.setData(ClipboardData(text: effectiveAddress));
                                      ScaffoldMessenger.of(context).showSnackBar(
                                        const SnackBar(
                                          content: Text('Address copied to clipboard!'),
                                          duration: Duration(seconds: 2),
                                        ),
                                      );
                                    },
                                  ),
                                ),
                                AppSpacing.gapHorizontalSm,
                                Expanded(
                                  child: GlamPrimaryButton(
                                    label: isMock ? 'View Directions' : 'Open in Maps',
                                    icon: Icon(isMock ? Icons.directions : Icons.map_outlined, size: 16),
                                    onPressed: isMock
                                        ? () => _showDirectionsModal(context, effectiveAddress, isMock: isMock)
                                        : () => _openMapLocation(context, effectiveAddress),
                                  ),
                                ),
                              ],
                            ),
                            if (isMock) ...[
                              AppSpacing.gapVerticalSm,
                              SizedBox(
                                width: double.infinity,
                                child: GlamOutlinedButton(
                                  label: 'Open in Maps',
                                  icon: const Icon(Icons.map_outlined, size: 16),
                                  onPressed: () => _openMapLocation(context, effectiveAddress),
                                ),
                              ),
                            ],
                          ],
                        )
                      : Padding(
                          padding: AppSpacing.paddingAllSm,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  const Icon(
                                    Icons.location_off_outlined,
                                    color: AppColors.textDisabled,
                                    size: 20,
                                  ),
                                  AppSpacing.gapHorizontalSm,
                                  Expanded(
                                    child: Text(
                                      'No physical address currently provided for this shop.',
                                      style: AppTypography.bodySmall(AppColors.textSecondary),
                                    ),
                                  ),
                                ],
                              ),
                              AppSpacing.gapVerticalMd,
                              GlamPrimaryButton(
                                label: 'Add Business Address',
                                icon: const Icon(Icons.add_location_alt_outlined, size: 16),
                                onPressed: () => context.push(AppRoutes.shopOwnerEditProfile),
                              ),
                            ],
                          ),
                        ),
                ),
                AppSpacing.gapVerticalLg,

                // 4. REVIEWS & RATINGS CARD
                GlamSectionHeader(
                  title: isMock ? 'Ratings & Customer Reviews (Demo Preview)' : 'Customer Reviews & Ratings',
                  subtitle: isMock
                      ? 'Representative appointment feedback and rating breakdown (Demo Preview)'
                      : 'Customer reviews and ratings status',
                ),
                AppSpacing.gapVerticalSm,
                GlamCard(
                  padding: AppSpacing.paddingAllMd,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                            decoration: BoxDecoration(
                              color: AppColors.surfaceVariant,
                              borderRadius: AppRadius.borderMedium,
                              border: Border.all(color: AppColors.border),
                            ),
                            child: Column(
                              children: [
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(Icons.star, color: AppColors.secondary, size: 24),
                                    const SizedBox(width: 4),
                                    Text(
                                      state.activeShopRating,
                                      style: AppTypography.headlineSmall(AppColors.textPrimary).copyWith(
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ],
                                ),
                                AppSpacing.gapVerticalXxs,
                                Text(
                                  isMock ? '142 Reviews (Demo)' : 'Storefront Rating',
                                  style: AppTypography.caption(AppColors.textSecondary),
                                ),
                              ],
                            ),
                          ),
                          AppSpacing.gapHorizontalMd,
                          Expanded(
                            child: isMock
                                ? Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      _buildRatingBar('Cleanliness & Hygiene', 0.98, '4.9'),
                                      _buildRatingBar('Stylist Skill', 0.96, '4.8'),
                                      _buildRatingBar('Punctuality & Queue', 0.94, '4.7'),
                                      _buildRatingBar('Value for Money', 0.96, '4.8'),
                                    ],
                                  )
                                : Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        "Customer reviews aren't available yet",
                                        style: AppTypography.titleSmall(AppColors.textPrimary),
                                      ),
                                      AppSpacing.gapVerticalXxs,
                                      Text(
                                        'Customer review collection and rating breakdowns are not currently supported on the platform.',
                                        style: AppTypography.bodySmall(AppColors.textSecondary),
                                      ),
                                    ],
                                  ),
                          ),
                        ],
                      ),
                      const Divider(height: AppSpacing.lg),
                      SizedBox(
                        width: double.infinity,
                        child: GlamOutlinedButton(
                          label: isMock ? 'Read Customer Reviews (142 Demo)' : 'Customer Reviews',
                          icon: const Icon(Icons.rate_review_outlined, size: 16),
                          onPressed: () => _showReviewsModal(context, isMock: isMock),
                        ),
                      ),
                    ],
                  ),
                ),
                AppSpacing.gapVerticalLg,

                // 5. STOREFRONT CATALOG & ROSTER MANAGEMENT SECTIONS
                const GlamSectionHeader(
                  title: 'Shop Configuration & Catalog',
                  subtitle: 'Manage services, pricing, stylists, and working schedule',
                ),
                AppSpacing.gapVerticalSm,
                GlamCard(
                  padding: EdgeInsets.zero,
                  child: Column(
                    children: [
                      ListTile(
                        leading: const Icon(Icons.content_cut, color: AppColors.primary),
                        title: Text(
                          'Services & Prices (${state.serviceConfigs.length})',
                          style: AppTypography.titleMedium(AppColors.textPrimary),
                        ),
                        subtitle: Text(
                          'Haircut, Beard Sculpting, Facial, Spa...',
                          style: AppTypography.bodySmall(AppColors.textSecondary),
                        ),
                        trailing: const Icon(Icons.chevron_right, color: AppColors.textDisabled),
                        onTap: () => _showServicesModal(context, state),
                      ),
                      const Divider(height: 1),
                      ListTile(
                        leading: const Icon(Icons.people_outline, color: AppColors.primary),
                        title: Text(
                          'Staff & Stylists (${state.staffMembers.length})',
                          style: AppTypography.titleMedium(AppColors.textPrimary),
                        ),
                        subtitle: Text(
                          'Rahul S. (On Duty), Amit K. (On Duty), Vikram P. (Off)',
                          style: AppTypography.bodySmall(AppColors.textSecondary),
                        ),
                        trailing: const Icon(Icons.chevron_right, color: AppColors.textDisabled),
                        onTap: () => _showStaffModal(context, state),
                      ),
                      const Divider(height: 1),
                      ListTile(
                        leading: const Icon(Icons.access_time_filled, color: AppColors.primary),
                        title: Text(
                          'Working Hours & Breaks',
                          style: AppTypography.titleMedium(AppColors.textPrimary),
                        ),
                        subtitle: Text(
                          '09:00 AM – 08:30 PM • Lunch: 01:30 PM – 02:30 PM',
                          style: AppTypography.bodySmall(AppColors.textSecondary),
                        ),
                        trailing: const Icon(Icons.chevron_right, color: AppColors.textDisabled),
                        onTap: () => _showHoursModal(context),
                      ),
                      const Divider(height: 1),
                      ListTile(
                        leading: const Icon(Icons.photo_library_outlined, color: AppColors.primary),
                        title: Text(
                          'Shop Photos (4)',
                          style: AppTypography.titleMedium(AppColors.textPrimary),
                        ),
                        subtitle: Text(
                          'Storefront, styling stations, and waiting area images',
                          style: AppTypography.bodySmall(AppColors.textSecondary),
                        ),
                        trailing: const Icon(Icons.chevron_right, color: AppColors.textDisabled),
                        onTap: () => _showPhotosModal(context),
                      ),
                    ],
                  ),
                ),
                AppSpacing.gapVerticalLg,

                // 6. SHOP SETTINGS & PREFERENCES
                const GlamSectionHeader(
                  title: 'Shop & Account Settings',
                  subtitle: 'Security, shared theme preferences, and partner help desk',
                ),
                AppSpacing.gapVerticalSm,
                GlamCard(
                  padding: EdgeInsets.zero,
                  child: ListTile(
                    leading: const Icon(Icons.settings_outlined, color: AppColors.primary),
                    title: Text(
                      'Settings & Preferences',
                      style: AppTypography.titleMedium(AppColors.textPrimary).copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    subtitle: Text(
                      'Account security, theme preference, partner help desk',
                      style: AppTypography.bodySmall(AppColors.textSecondary),
                    ),
                    trailing: const Icon(Icons.chevron_right, color: AppColors.textDisabled),
                    onTap: () => context.push(AppRoutes.shopOwnerSettings),
                  ),
                ),
                AppSpacing.gapVerticalXl,

                // 7. ROLE SWITCHER & SIGN OUT
                Row(
                  children: [
                    Expanded(
                      child: GlamOutlinedButton(
                        label: 'Switch Portal',
                        icon: const Icon(Icons.swap_horiz, size: 18),
                        onPressed: () => context.go('${AppRoutes.auth}?role=shop_owner'),
                      ),
                    ),
                    AppSpacing.gapHorizontalSm,
                    Expanded(
                      child: GlamOutlinedButton(
                        label: 'Sign Out',
                        icon: const Icon(Icons.logout, size: 18),
                        onPressed: () => _confirmSignOut(context, ref),
                      ),
                    ),
                  ],
                ),
                AppSpacing.gapVerticalXl,
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildDetailRow(IconData icon, String text) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xxs),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 16, color: AppColors.textSecondary),
          AppSpacing.gapHorizontalXs,
          Expanded(
            child: Text(text, style: AppTypography.bodySmall(AppColors.textPrimary)),
          ),
        ],
      ),
    );
  }

  Widget _buildAmenityChip(IconData icon, String label) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: AppColors.surfaceVariant,
        borderRadius: AppRadius.borderSmall,
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: AppColors.primary),
          const SizedBox(width: 6),
          Text(
            label,
            style: AppTypography.labelSmall(AppColors.textPrimary),
          ),
        ],
      ),
    );
  }

  Widget _buildRatingBar(String label, double ratio, String score) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Expanded(
            flex: 3,
            child: Text(label, style: AppTypography.caption(AppColors.textSecondary)),
          ),
          Expanded(
            flex: 3,
            child: ClipRRect(
              borderRadius: AppRadius.borderSmall,
              child: LinearProgressIndicator(
                value: ratio,
                backgroundColor: AppColors.surfaceVariant,
                valueColor: const AlwaysStoppedAnimation<Color>(AppColors.secondary),
                minHeight: 6,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Text(score, style: AppTypography.caption(AppColors.textPrimary).copyWith(fontWeight: FontWeight.bold)),
        ],
      ),
    );
  }

  void _showDirectionsModal(BuildContext context, String address, {required bool isMock}) {
    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.large)),
      ),
      builder: (ctx) => Padding(
        padding: AppSpacing.screenPadding,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              isMock ? 'Storefront Location & Directions (Demo Preview)' : 'Storefront Location & Directions',
              style: AppTypography.titleLarge(AppColors.textPrimary),
            ),
            AppSpacing.gapVerticalXxs,
            Text(address, style: AppTypography.bodySmall(AppColors.textSecondary)),
            const Divider(height: AppSpacing.lg),
            if (isMock) ...[
              _buildDirectionStep(Icons.directions_walk, 'Metro Access (Demo Preview)', '3 mins walk (250m) from Indiranagar Metro Station (Exit B)'),
              _buildDirectionStep(Icons.directions_car, 'Landmark Navigation (Demo Preview)', 'Located on 100ft Road, between 12th Main and Coffee House'),
              _buildDirectionStep(Icons.local_parking, 'Parking Facility (Demo Preview)', 'Dedicated valet parking available for 2-wheelers and 4-wheelers'),
            ] else ...[
              _buildDirectionStep(Icons.navigation_outlined, 'Navigation Guidance', 'Copy the salon address above to navigate with Google Maps, Apple Maps, or your preferred navigation app.'),
              _buildDirectionStep(Icons.local_parking_outlined, 'Parking & Entry Guidance', 'Contact the salon reception upon arrival for parking arrangements or specific landmark assistance.'),
            ],
            AppSpacing.gapVerticalMd,
            if (address.trim().isNotEmpty) ...[
              SizedBox(
                width: double.infinity,
                child: GlamPrimaryButton(
                  label: 'Open in Maps',
                  icon: const Icon(Icons.map_outlined, size: 16),
                  onPressed: () => _openMapLocation(context, address),
                ),
              ),
              AppSpacing.gapVerticalSm,
            ],
            SizedBox(
              width: double.infinity,
              child: GlamOutlinedButton(
                label: 'Close Directions',
                onPressed: () => Navigator.of(ctx).pop(),
              ),
            ),
            AppSpacing.gapVerticalSm,
          ],
        ),
      ),
    );
  }

  Future<void> _openMapLocation(BuildContext context, String address) async {
    final trimmed = address.trim();
    if (trimmed.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No address available to open in maps.'),
          duration: Duration(seconds: 2),
        ),
      );
      return;
    }

    final encodedQuery = Uri.encodeComponent(trimmed);
    final mapUri = Uri.parse(
      'https://www.google.com/maps/search/?api=1&query=$encodedQuery',
    );

    try {
      bool launched = false;
      if (launchUrlHandler != null) {
        launched = await launchUrlHandler!(mapUri);
      } else {
        launched = await launchUrl(mapUri, mode: LaunchMode.externalApplication);
      }

      if (!launched && context.mounted) {
        await Clipboard.setData(ClipboardData(text: trimmed));
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Could not open map application. Address copied to clipboard instead.',
            ),
            duration: Duration(seconds: 3),
          ),
        );
      }
    } catch (_) {
      if (context.mounted) {
        await Clipboard.setData(ClipboardData(text: trimmed));
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Could not open map application. Address copied to clipboard instead.',
            ),
            duration: Duration(seconds: 3),
          ),
        );
      }
    }
  }

  Widget _buildDirectionStep(IconData icon, String title, String subtitle) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: AppColors.primary, size: 20),
          AppSpacing.gapHorizontalSm,
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: AppTypography.titleSmall(AppColors.textPrimary)),
                Text(subtitle, style: AppTypography.bodySmall(AppColors.textSecondary)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  void _showReviewsModal(BuildContext context, {required bool isMock}) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.large)),
      ),
      builder: (ctx) => DraggableScrollableSheet(
        initialChildSize: 0.65,
        maxChildSize: 0.9,
        minChildSize: 0.4,
        expand: false,
        builder: (ctx, scrollController) => Padding(
          padding: AppSpacing.screenPadding,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      isMock ? 'Customer Reviews (142 Demo Preview)' : 'Customer Reviews',
                      style: AppTypography.titleLarge(AppColors.textPrimary),
                    ),
                  ),
                  if (isMock) ...[
                    AppSpacing.gapHorizontalXs,
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: AppColors.secondary.withValues(alpha: 0.12),
                        borderRadius: AppRadius.borderSmall,
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.star, color: AppColors.secondary, size: 16),
                          const SizedBox(width: 4),
                          Text('4.8 / 5.0 (Demo)', style: AppTypography.labelMedium(AppColors.textPrimary).copyWith(fontWeight: FontWeight.bold)),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
              AppSpacing.gapVerticalXxs,
              Text(
                isMock
                    ? 'Representative feedback for demonstration purposes only • Not verified reviews'
                    : 'Customer reviews and ratings status',
                style: AppTypography.bodySmall(AppColors.textSecondary),
              ),
              const Divider(height: AppSpacing.lg),
              Expanded(
                child: isMock
                    ? ListView(
                        controller: scrollController,
                        children: [
                          _buildReviewItem(
                            'Priya Sharma [Demo]',
                            'Haircut & Styling',
                            5.0,
                            '2 days ago',
                            'Ramesh and Rahul are true artists! The online queue meant zero wait time. Will definitely return.',
                          ),
                          const Divider(height: AppSpacing.md),
                          _buildReviewItem(
                            'Arjun Das [Demo]',
                            'Beard Sculpting',
                            5.0,
                            '5 days ago',
                            'Extremely clean stations, prompt service, and smooth cashless payment via GlamQ collected.',
                          ),
                          const Divider(height: AppSpacing.md),
                          _buildReviewItem(
                            'Vikram Mehta [Demo]',
                            'Executive Grooming Package',
                            4.5,
                            '1 week ago',
                            'Great ambiance, polite staff, and top notch hygiene standards. Seamless scheduling.',
                          ),
                          const Divider(height: AppSpacing.md),
                          _buildReviewItem(
                            'Sneha Reddy [Demo]',
                            'Facial & Glow Therapy',
                            5.0,
                            '2 weeks ago',
                            'Loved the thorough skin consultation and personalized care. Truly a 5-star salon experience.',
                          ),
                        ],
                      )
                    : Center(
                        child: Padding(
                          padding: AppSpacing.paddingAllLg,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.rate_review_outlined, size: 48, color: AppColors.textDisabled),
                              AppSpacing.gapVerticalMd,
                              Text(
                                "Customer reviews aren't available yet",
                                style: AppTypography.titleMedium(AppColors.textPrimary),
                              ),
                              AppSpacing.gapVerticalXs,
                              Text(
                                'Customer reviews and rating submissions are not currently supported in the app.',
                                textAlign: TextAlign.center,
                                style: AppTypography.bodySmall(AppColors.textSecondary),
                              ),
                            ],
                          ),
                        ),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildReviewItem(String author, String service, double rating, String timeAgo, String comment) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(author, style: AppTypography.titleSmall(AppColors.textPrimary).copyWith(fontWeight: FontWeight.bold)),
            Text(timeAgo, style: AppTypography.caption(AppColors.textDisabled)),
          ],
        ),
        AppSpacing.gapVerticalXxs,
        Row(
          children: [
            ...List.generate(5, (index) {
              return Icon(
                index < rating.floor() ? Icons.star : Icons.star_half,
                color: AppColors.secondary,
                size: 14,
              );
            }),
            const SizedBox(width: 8),
            Text(service, style: AppTypography.caption(AppColors.primary).copyWith(fontWeight: FontWeight.w600)),
          ],
        ),
        AppSpacing.gapVerticalXs,
        Text(comment, style: AppTypography.bodySmall(AppColors.textSecondary)),
      ],
    );
  }

  void _showServicesModal(BuildContext context, dynamic state) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.large)),
      ),
      builder: (ctx) => DraggableScrollableSheet(
        initialChildSize: 0.6,
        maxChildSize: 0.9,
        minChildSize: 0.4,
        expand: false,
        builder: (ctx, scrollController) => Padding(
          padding: AppSpacing.screenPadding,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Services Catalog & Pricing',
                style: AppTypography.titleLarge(AppColors.textPrimary),
              ),
              AppSpacing.gapVerticalXxs,
              Text(
                'Durations and prices configured for online booking and queue estimations',
                style: AppTypography.bodySmall(AppColors.textSecondary),
              ),
              const Divider(height: AppSpacing.lg),
              Expanded(
                child: ListView.separated(
                  controller: scrollController,
                  itemCount: state.serviceConfigs.length,
                  separatorBuilder: (_, _) => const Divider(height: 1),
                  itemBuilder: (ctx, index) {
                    final s = state.serviceConfigs[index];
                    return ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: CircleAvatar(
                        backgroundColor: AppColors.primaryContainer,
                        child: Text('${index + 1}', style: AppTypography.labelMedium(AppColors.primaryDark)),
                      ),
                      title: Text(s.name, style: AppTypography.titleSmall(AppColors.textPrimary)),
                      subtitle: Text('${s.durationMinutes} minutes • Category: ${s.category}'),
                      trailing: Text(
                        s.priceFormatted,
                        style: AppTypography.titleSmall(AppColors.primary).copyWith(fontWeight: FontWeight.bold),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showStaffModal(BuildContext context, dynamic state) {
    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.large)),
      ),
      builder: (ctx) => Padding(
        padding: AppSpacing.screenPadding,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Staff & Stylists Roster', style: AppTypography.titleLarge(AppColors.textPrimary)),
            AppSpacing.gapVerticalXxs,
            Text(
              'Assigned duty status, shifts, and station coverage',
              style: AppTypography.bodySmall(AppColors.textSecondary),
            ),
            const Divider(height: AppSpacing.lg),
            ...state.staffMembers.map((staff) {
              return ListTile(
                contentPadding: EdgeInsets.zero,
                leading: CircleAvatar(
                  backgroundColor: staff.isOnDuty ? AppColors.primaryContainer : AppColors.surfaceVariant,
                  child: Icon(
                    Icons.person,
                    color: staff.isOnDuty ? AppColors.primary : AppColors.textDisabled,
                  ),
                ),
                title: Text(staff.name, style: AppTypography.titleSmall(AppColors.textPrimary)),
                subtitle: Text('${staff.role} • Shift: 09:00 AM – 08:30 PM'),
                trailing: GlamStatusChip(
                  label: staff.isOnDuty ? 'On Duty' : 'Off Today',
                  variant: staff.isOnDuty ? GlamStatusVariant.success : GlamStatusVariant.neutral,
                ),
              );
            }),
            AppSpacing.gapVerticalMd,
          ],
        ),
      ),
    );
  }

  void _showHoursModal(BuildContext context) {
    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.large)),
      ),
      builder: (ctx) => Padding(
        padding: AppSpacing.screenPadding,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Operating Schedule', style: AppTypography.titleLarge(AppColors.textPrimary)),
            AppSpacing.gapVerticalXxs,
            Text(
              'Weekly operating schedule and scheduled break times',
              style: AppTypography.bodySmall(AppColors.textSecondary),
            ),
            const Divider(height: AppSpacing.lg),
            _buildScheduleRow('Monday – Friday', '09:00 AM – 08:30 PM', 'Open'),
            _buildScheduleRow('Saturday – Sunday', '08:30 AM – 09:00 PM', 'Open (Weekend rush)'),
            _buildScheduleRow('Daily Break', '01:30 PM – 02:30 PM', 'Shift handover & lunch'),
            AppSpacing.gapVerticalMd,
          ],
        ),
      ),
    );
  }

  void _showPhotosModal(BuildContext context) {
    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.large)),
      ),
      builder: (ctx) => Padding(
        padding: AppSpacing.screenPadding,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Storefront & Interior Photos', style: AppTypography.titleLarge(AppColors.textPrimary)),
            AppSpacing.gapVerticalXxs,
            Text('Gallery visible to customers on GlamQ discovery screens', style: AppTypography.bodySmall(AppColors.textSecondary)),
            const Divider(height: AppSpacing.lg),
            Row(
              children: [
                _buildPhotoPlaceholder('Store Front'),
                AppSpacing.gapHorizontalSm,
                _buildPhotoPlaceholder('Styling Stations'),
                AppSpacing.gapHorizontalSm,
                _buildPhotoPlaceholder('Waiting Area'),
              ],
            ),
            AppSpacing.gapVerticalLg,
          ],
        ),
      ),
    );
  }

  Widget _buildScheduleRow(String day, String time, String note) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(day, style: AppTypography.titleSmall(AppColors.textPrimary)),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(time, style: AppTypography.bodySmall(AppColors.primary).copyWith(fontWeight: FontWeight.w600)),
              Text(note, style: AppTypography.caption(AppColors.textSecondary)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildPhotoPlaceholder(String label) {
    return Expanded(
      child: Container(
        height: 80,
        decoration: BoxDecoration(
          color: AppColors.surfaceVariant,
          borderRadius: AppRadius.borderMedium,
          border: Border.all(color: AppColors.border),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.image_outlined, color: AppColors.textSecondary, size: 24),
            AppSpacing.gapVerticalXxs,
            Text(
              label,
              style: AppTypography.caption(AppColors.textSecondary),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}
