import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_radius.dart';
import '../../../../app/theme/app_spacing.dart';
import '../../../../app/theme/app_typography.dart';
import '../../../../core/constants/app_constants.dart';
import '../../../../core/utils/responsive.dart';
import '../../../../shared/widgets/glam_card.dart';

/// Screen for Shop Owner / Partner Help, Merchant FAQs, and Support Channels.
///
/// Features:
/// - Verified partner and platform support contact channels with one-tap clipboard copy.
/// - Authoritative merchant operational FAQs (bookings, approval, hours, cancellations, queue).
/// - Partner Terms of Service and Merchant Privacy Policy dialogs.
/// - Does not fabricate ticket tracking numbers or promise unbuilt payout workflows.
class ShopOwnerHelpScreen extends StatelessWidget {
  const ShopOwnerHelpScreen({super.key});

  void _copyToClipboard(BuildContext context, String text, String label) {
    Clipboard.setData(ClipboardData(text: text));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('$label ($text) copied to clipboard.'),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  void _showPolicyDialog(BuildContext context, String title, String content) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: SingleChildScrollView(
          child: Text(
            content,
            style: AppTypography.bodyMedium(AppColors.textSecondary),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: Text(
          'Partner Help & Support',
          style: AppTypography.titleLarge(AppColors.textInverse).copyWith(
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
      body: SafeArea(
        child: ResponsiveContainer(
          maxWidth: 720,
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // 1. Direct Partner Operations Contact Card
                GlamCard(
                  padding: AppSpacing.paddingAllLg,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(10),
                            decoration: const BoxDecoration(
                              color: AppColors.primaryContainer,
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              Icons.support_agent,
                              color: AppColors.primary,
                              size: 26,
                            ),
                          ),
                          AppSpacing.gapHorizontalMd,
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'GlamQ Partner Operations',
                                  style: AppTypography.titleMedium(AppColors.textPrimary).copyWith(
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                AppSpacing.gapVerticalXxs,
                                Text(
                                  'Merchant Support & Onboarding Assistance',
                                  style: AppTypography.caption(AppColors.textSecondary),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      AppSpacing.gapVerticalMd,
                      const Divider(height: 1),
                      AppSpacing.gapVerticalMd,
                      Text(
                        'Direct Partner Support Desk:',
                        style: AppTypography.bodySmall(AppColors.textSecondary),
                      ),
                      AppSpacing.gapVerticalXs,
                      InkWell(
                        onTap: () => _copyToClipboard(
                          context,
                          AppConstants.partnerSupportEmail,
                          'Partner Support Email',
                        ),
                        borderRadius: AppRadius.borderSmall,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                          decoration: BoxDecoration(
                            color: AppColors.surfaceVariant,
                            borderRadius: AppRadius.borderSmall,
                            border: Border.all(color: AppColors.border),
                          ),
                          child: Row(
                            children: [
                              const Icon(Icons.email_outlined, size: 18, color: AppColors.primary),
                              AppSpacing.gapHorizontalSm,
                              Expanded(
                                child: Text(
                                  AppConstants.partnerSupportEmail,
                                  style: AppTypography.titleSmall(AppColors.primary).copyWith(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              const Icon(Icons.copy, size: 16, color: AppColors.textSecondary),
                            ],
                          ),
                        ),
                      ),
                      AppSpacing.gapVerticalSm,
                      Text(
                        'General Customer & Platform Desk:',
                        style: AppTypography.bodySmall(AppColors.textSecondary),
                      ),
                      AppSpacing.gapVerticalXs,
                      InkWell(
                        onTap: () => _copyToClipboard(
                          context,
                          AppConstants.supportEmail,
                          'General Support Email',
                        ),
                        borderRadius: AppRadius.borderSmall,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                          decoration: BoxDecoration(
                            color: AppColors.surfaceVariant,
                            borderRadius: AppRadius.borderSmall,
                            border: Border.all(color: AppColors.border),
                          ),
                          child: Row(
                            children: [
                              const Icon(Icons.headset_mic_outlined, size: 18, color: AppColors.textSecondary),
                              AppSpacing.gapHorizontalSm,
                              Expanded(
                                child: Text(
                                  AppConstants.supportEmail,
                                  style: AppTypography.bodySmall(AppColors.textPrimary).copyWith(
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ),
                              const Icon(Icons.copy, size: 16, color: AppColors.textSecondary),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                AppSpacing.gapVerticalLg,

                // 2. Merchant Operational FAQs
                Text(
                  'Merchant Operational FAQs',
                  style: AppTypography.titleMedium(AppColors.textPrimary).copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                AppSpacing.gapVerticalSm,
                GlamCard(
                  padding: EdgeInsets.zero,
                  child: Column(
                    children: const [
                      ExpansionTile(
                        leading: Icon(Icons.how_to_reg_outlined, color: AppColors.primary),
                        title: Text('How do booking requests and shop confirmation work?'),
                        childrenPadding: EdgeInsets.fromLTRB(16, 0, 16, 16),
                        children: [
                          Text(
                            'All appointment bookings require explicit shop approval. When a customer places a booking request, it appears in your Bookings tab under Pending. Review the customer and service details, then tap Accept Booking. The customer is assigned a live queue token once approved.',
                          ),
                        ],
                      ),
                      Divider(height: 1),
                      ExpansionTile(
                        leading: Icon(Icons.schedule_outlined, color: AppColors.primary),
                        title: Text('How do I update weekly operating hours and block slots?'),
                        childrenPadding: EdgeInsets.fromLTRB(16, 0, 16, 16),
                        children: [
                          Text(
                            'You can set your weekly recurring schedule for each day of the week under Slots > Operating Hours. For temporary closures, staff lunch breaks, or emergencies, open the Slots screen and tap any available time interval to block it from customer appointments.',
                          ),
                        ],
                      ),
                      Divider(height: 1),
                      ExpansionTile(
                        leading: Icon(Icons.people_outline, color: AppColors.primary),
                        title: Text('How does the physical customer queue work?'),
                        childrenPadding: EdgeInsets.fromLTRB(16, 0, 16, 16),
                        children: [
                          Text(
                            'When an approved customer arrives at your salon, verify their booking token and tap "Check In". The customer moves into the Waiting queue. When a chair opens up, tap "Start Service". Once finished, tap "Complete Service" to finalize the booking and record the service.',
                          ),
                        ],
                      ),
                      Divider(height: 1),
                      ExpansionTile(
                        leading: Icon(Icons.cancel_outlined, color: AppColors.primary),
                        title: Text('What is the policy for customer and shop cancellations?'),
                        childrenPadding: EdgeInsets.fromLTRB(16, 0, 16, 16),
                        children: [
                          Text(
                            'Customer cancellations requested before explicit shop approval are free, regardless of time remaining. Once approved, cancellations more than 1 hour before scheduled service are also free. For cancellations requested within 1 hour of scheduled service, ₹2 late-cancellation eligibility applies under current policy; this records eligibility only and is not an automatically charged or collected fee. Once the scheduled service start time has arrived, customer cancellation is closed. Shop-initiated cancellations are always free. All cancelled bookings strictly incur ₹0 platform fee.',
                          ),
                        ],
                      ),
                      Divider(height: 1),
                      ExpansionTile(
                        leading: Icon(Icons.receipt_long_outlined, color: AppColors.primary),
                        title: Text('How are payments and platform fees handled?'),
                        childrenPadding: EdgeInsets.fromLTRB(16, 0, 16, 16),
                        children: [
                          Text(
                            'GlamQ Online payment collection is currently inactive. New customer bookings use the Pay at Counter flow, where payment is arranged directly between the customer and shop at your salon counter (via Cash or UPI). GlamQ does not verify, collect, or process offline payments, nor does the platform process refunds or merchant payouts. Platform-fee references are policy accounting estimates on completed bookings, not money collected by the platform. All cancelled bookings strictly incur ₹0 platform fee.',
                          ),
                        ],
                      ),
                      Divider(height: 1),
                      ExpansionTile(
                        leading: Icon(Icons.security_outlined, color: AppColors.primary),
                        title: Text('How do I protect my shop owner credentials?'),
                        childrenPadding: EdgeInsets.fromLTRB(16, 0, 16, 16),
                        children: [
                          Text(
                            'Keep your partner login credentials confidential. You can update your password at any time from Settings > Account Security. Never share your password with unauthorized personnel.',
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                AppSpacing.gapVerticalLg,

                // 3. Partner Legal & Policies
                Text(
                  'Partner Terms & Policies',
                  style: AppTypography.titleMedium(AppColors.textPrimary).copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                AppSpacing.gapVerticalSm,
                GlamCard(
                  padding: EdgeInsets.zero,
                  child: Column(
                    children: [
                      ListTile(
                        leading: const Icon(Icons.description_outlined, color: AppColors.primary),
                        title: const Text('Partner Terms of Service'),
                        subtitle: const Text('Salon partner obligations, queue integrity, and terms'),
                        trailing: const Icon(Icons.chevron_right, size: 20),
                        onTap: () {
                          _showPolicyDialog(
                            context,
                            'Partner Terms of Service',
                            'By registering as a partner salon on GlamQ, shop owners agree to maintain accurate operating schedules, honor accepted appointments, and provide safe, professional grooming services.\n\nShop owners must adhere to honest pricing and transparent queue updates.\n\nOfficial web documentation: https://glamq.in/partner-terms.',
                          );
                        },
                      ),
                      const Divider(height: 1),
                      ListTile(
                        leading: const Icon(Icons.privacy_tip_outlined, color: AppColors.primary),
                        title: const Text('Merchant Privacy Policy'),
                        subtitle: const Text('How GlamQ protects partner and customer appointment data'),
                        trailing: const Icon(Icons.chevron_right, size: 20),
                        onTap: () {
                          _showPolicyDialog(
                            context,
                            'Merchant Privacy Policy',
                            'GlamQ processes customer and merchant data strictly to facilitate service booking, queue management, and service fulfillment.\n\nCustomer phone numbers and personal data provided for appointments must not be exported or used for unauthorized third-party marketing.\n\nOfficial web documentation: https://glamq.in/merchant-privacy.',
                          );
                        },
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

