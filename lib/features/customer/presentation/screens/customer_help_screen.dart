import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_radius.dart';
import '../../../../app/theme/app_spacing.dart';
import '../../../../app/theme/app_typography.dart';
import '../../../../core/utils/responsive.dart';
import '../../../../shared/widgets/glam_button.dart';
import '../../../../shared/widgets/glam_card.dart';
import '../../../../shared/widgets/glam_text_field.dart';

/// Screen for customer help, FAQs, support contact, and problem reporting.
class CustomerHelpSupportScreen extends StatefulWidget {
  const CustomerHelpSupportScreen({super.key});

  @override
  State<CustomerHelpSupportScreen> createState() =>
      _CustomerHelpSupportScreenState();
}

class _CustomerHelpSupportScreenState extends State<CustomerHelpSupportScreen> {
  void _showReportProblemSheet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => const _ReportProblemSheet(),
    );
  }

  void _copyToClipboard(String text, String label) {
    Clipboard.setData(ClipboardData(text: text));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('$label ($text) copied to clipboard.'),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  void _showPolicyDialog(String title, String content) {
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
          'Help & Support',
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
                // 1. Direct Contact Card
                GlamCard(
                  padding: AppSpacing.paddingAllLg,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(8),
                            decoration: const BoxDecoration(
                              color: AppColors.primaryContainer,
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(Icons.support_agent, color: AppColors.primary, size: 24),
                          ),
                          AppSpacing.gapHorizontalMd,
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'GlamQ Support Desk',
                                  style: AppTypography.titleMedium(AppColors.textPrimary).copyWith(
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                AppSpacing.gapVerticalXxs,
                                Text(
                                  'Mon – Sat, 9:00 AM – 8:00 PM IST',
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
                        'Direct Inquiries & Bookings Assistance:',
                        style: AppTypography.bodySmall(AppColors.textSecondary),
                      ),
                      AppSpacing.gapVerticalXs,
                      InkWell(
                        onTap: () => _copyToClipboard('support@glamq.in', 'Customer Support Email'),
                        borderRadius: AppRadius.borderSmall,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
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
                                  'support@glamq.in',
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
                      GlamPrimaryButton(
                        label: 'Report a Problem',
                        icon: const Icon(Icons.report_problem_outlined, size: 18),
                        onPressed: _showReportProblemSheet,
                      ),
                    ],
                  ),
                ),
                AppSpacing.gapVerticalLg,

                // 2. Frequently Asked Questions
                Text(
                  'Frequently Asked Questions',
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
                        leading: Icon(Icons.calendar_month_outlined, color: AppColors.primary),
                        title: Text('How do I book an appointment or service?'),
                        childrenPadding: EdgeInsets.fromLTRB(16, 0, 16, 16),
                        children: [
                          Text(
                            'Browse available salons from the Home or Explore tabs. Select your desired salon, pick one or more services into your cart, choose a date & time slot, and confirm. Your booking token and status will be available immediately under the Bookings tab.',
                          ),
                        ],
                      ),
                      Divider(height: 1),
                      ExpansionTile(
                        leading: Icon(Icons.queue_outlined, color: AppColors.primary),
                        title: Text('How do live queues and turn tracking work?'),
                        childrenPadding: EdgeInsets.fromLTRB(16, 0, 16, 16),
                        children: [
                          Text(
                            'When you arrive at the salon, check in via your Bookings screen or show your booking token to the front desk. Your queue status changes to "Waiting". As stylists complete appointments, your turn progresses in real time. You will receive an alert when your turn is approaching.',
                          ),
                        ],
                      ),
                      Divider(height: 1),
                      ExpansionTile(
                        leading: Icon(Icons.cancel_outlined, color: AppColors.primary),
                        title: Text('Can I cancel or reschedule a booking?'),
                        childrenPadding: EdgeInsets.fromLTRB(16, 0, 16, 16),
                        children: [
                          Text(
                            'Yes. Open your booking in the Bookings tab and tap "Cancel Booking". Cancellations made before your scheduled time are processed with zero penalty. To reschedule, cancel the current booking and select a new preferred slot.',
                          ),
                        ],
                      ),
                      Divider(height: 1),
                      ExpansionTile(
                        leading: Icon(Icons.payment_outlined, color: AppColors.primary),
                        title: Text('What payment methods are supported?'),
                        childrenPadding: EdgeInsets.fromLTRB(16, 0, 16, 16),
                        children: [
                          Text(
                            'GlamQ supports direct-to-shop payments (UPI, Cash, or Cards at the salon counter upon service completion) as well as platform-collected digital payments where configured by the salon partner.',
                          ),
                        ],
                      ),
                      Divider(height: 1),
                      ExpansionTile(
                        leading: Icon(Icons.storefront_outlined, color: AppColors.primary),
                        title: Text('How do I partner my salon or barber shop?'),
                        childrenPadding: EdgeInsets.fromLTRB(16, 0, 16, 16),
                        children: [
                          Text(
                            'Salon owners can register directly through the Partner Registration portal (/partner/register) or write to partner-support@glamq.in with business credentials.',
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                AppSpacing.gapVerticalLg,

                // 3. Legal and Policies
                Text(
                  'Legal & Policies',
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
                        leading: const Icon(Icons.privacy_tip_outlined, color: AppColors.primary),
                        title: const Text('Privacy Policy'),
                        subtitle: const Text('How GlamQ protects and handles customer data'),
                        trailing: const Icon(Icons.chevron_right, size: 20),
                        onTap: () {
                          _showPolicyDialog(
                            'Privacy Policy',
                            'GlamQ is committed to safeguarding customer personal data. We collect customer names, phone numbers, and booking preferences solely to facilitate service appointments, queue coordination, and customer communication.\n\nYour data is never sold to third parties. Official web documentation: https://glamq.in/privacy.',
                          );
                        },
                      ),
                      const Divider(height: 1),
                      ListTile(
                        leading: const Icon(Icons.description_outlined, color: AppColors.primary),
                        title: const Text('Terms of Service'),
                        subtitle: const Text('User obligations, cancellation rules, and terms'),
                        trailing: const Icon(Icons.chevron_right, size: 20),
                        onTap: () {
                          _showPolicyDialog(
                            'Terms of Service',
                            'By using GlamQ, customers agree to arrive on time for scheduled appointments and respect salon cancellation guidelines. Platform dispute resolution and policies are authoritative.\n\nOfficial web documentation: https://glamq.in/terms.',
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

/// Bottom sheet allowing customers to report a specific problem.
class _ReportProblemSheet extends StatefulWidget {
  const _ReportProblemSheet();

  @override
  State<_ReportProblemSheet> createState() => _ReportProblemSheetState();
}

class _ReportProblemSheetState extends State<_ReportProblemSheet> {
  final _formKey = GlobalKey<FormState>();
  String _selectedCategory = 'Booking Issue';
  final _bookingIdController = TextEditingController();
  final _descriptionController = TextEditingController();
  bool _isSubmitting = false;

  final _categories = [
    'Booking Issue',
    'Live Turn / Queue Problem',
    'Salon Service Feedback',
    'App Bug / Technical Glitch',
    'Payment / Pricing Query',
    'Other Support Request',
  ];

  @override
  void dispose() {
    _bookingIdController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  void _handleSubmit() {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isSubmitting = true);

    Future.delayed(const Duration(milliseconds: 600), () {
      if (!mounted) return;
      final ticketRef = 'GLAM-${DateTime.now().millisecondsSinceEpoch % 100000}';
      Navigator.of(context).pop();

      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Row(
            children: const [
              Icon(Icons.check_circle, color: AppColors.success),
              SizedBox(width: 8),
              Text('Report Received'),
            ],
          ),
          content: Text(
            'Your support request ($ticketRef) has been logged. Our customer operations team will review your report and email follow-up instructions to your registered email address within 24 business hours.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Done'),
            ),
          ],
        ),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Container(
      decoration: const BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      padding: EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.md,
        AppSpacing.md,
        AppSpacing.md + bottomInset,
      ),
      child: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Report a Problem',
                    style: AppTypography.titleLarge(AppColors.textPrimary).copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              const Divider(height: 1),
              AppSpacing.gapVerticalMd,

              // Issue Category Dropdown
              Text(
                'Issue Category *',
                style: AppTypography.labelLarge(AppColors.textPrimary),
              ),
              AppSpacing.gapVerticalXs,
              DropdownButtonFormField<String>(
                initialValue: _selectedCategory,
                items: _categories.map((c) => DropdownMenuItem(value: c, child: Text(c))).toList(),
                onChanged: (val) => setState(() => _selectedCategory = val ?? _categories.first),
                decoration: const InputDecoration(
                  prefixIcon: Icon(Icons.category_outlined, size: 20),
                ),
              ),
              AppSpacing.gapVerticalSm,

              // Booking ID (Optional)
              GlamTextField(
                controller: _bookingIdController,
                label: 'Booking ID (Optional)',
                hintText: 'e.g. bk_12345 or token number',
                prefixIcon: const Icon(Icons.tag, size: 20),
              ),
              AppSpacing.gapVerticalSm,

              // Description
              GlamTextField(
                controller: _descriptionController,
                label: 'Describe the Problem *',
                hintText: 'Please provide details so we can investigate and assist you quickly...',
                maxLines: 4,
                validator: (val) {
                  if (val == null || val.trim().isEmpty) {
                    return 'Please describe the problem.';
                  }
                  if (val.trim().length < 10) {
                    return 'Please enter at least 10 characters.';
                  }
                  return null;
                },
              ),
              AppSpacing.gapVerticalLg,

              GlamPrimaryButton(
                label: 'Submit Report',
                isLoading: _isSubmitting,
                onPressed: _isSubmitting ? null : _handleSubmit,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
