import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_radius.dart';
import '../../../../app/theme/app_spacing.dart';
import '../../../../app/theme/app_typography.dart';
import '../../../../core/utils/responsive.dart';
import '../../../../core/services/supabase_service.dart';
import '../../../../shared/widgets/glam_card.dart';
import '../../../auth/presentation/controllers/auth_controller.dart';
import '../providers/customer_notification_preferences_provider.dart';

/// Screen for configuring customer notification and turn alert preferences.
class CustomerNotificationSettingsScreen extends ConsumerWidget {
  const CustomerNotificationSettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final prefs = ref.watch(customerNotificationPreferencesProvider);
    final notifier = ref.read(customerNotificationPreferencesProvider.notifier);
    final authState = ref.watch(authControllerProvider);
    final isInitialized = ref.watch(isSupabaseInitializedProvider);
    final isPersisted = isInitialized && authState.isAuthenticated && !authState.isMockSession;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: Text(
          'Notifications & Alerts',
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
                // 1. Pipeline Status Notice
                Container(
                  padding: AppSpacing.paddingAllMd,
                  decoration: BoxDecoration(
                    color: AppColors.surfaceVariant,
                    borderRadius: AppRadius.borderMedium,
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        isPersisted ? Icons.cloud_done_outlined : Icons.info_outline,
                        color: isPersisted ? AppColors.success : AppColors.textSecondary,
                        size: 20,
                      ),
                      AppSpacing.gapHorizontalSm,
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              isPersisted ? 'Account Preferences Synced' : 'Local Demo Preferences Active',
                              style: AppTypography.titleSmall(AppColors.textPrimary).copyWith(
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            AppSpacing.gapVerticalXxs,
                            Text(
                              isPersisted
                                  ? 'Your alert preferences are securely synced across devices with your GlamQ account.'
                                  : 'Preferences are held in memory for this demo session and are not retained after a browser refresh.',
                              style: AppTypography.caption(AppColors.textSecondary),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                AppSpacing.gapVerticalLg,

                // 2. Transactional & Live Turn Alerts
                Text(
                  'Transactional & Booking Updates',
                  style: AppTypography.titleMedium(AppColors.textPrimary).copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                AppSpacing.gapVerticalXs,
                Text(
                  'Critical status alerts regarding your active salon slots and queue position.',
                  style: AppTypography.bodySmall(AppColors.textSecondary),
                ),
                AppSpacing.gapVerticalSm,

                GlamCard(
                  padding: EdgeInsets.zero,
                  child: Column(
                    children: [
                      SwitchListTile(
                        value: prefs.bookingConfirmations,
                        title: Text(
                          'Booking Confirmations',
                          style: AppTypography.titleSmall(AppColors.textPrimary),
                        ),
                        subtitle: Text(
                          'Immediate status update when a salon confirms or schedules your slot',
                          style: AppTypography.caption(AppColors.textSecondary),
                        ),
                        activeThumbColor: AppColors.primary,
                        onChanged: (val) => _onToggle(
                          context,
                          ref,
                          () => notifier.toggleBookingConfirmations(val),
                          'Booking confirmations preference updated.',
                        ),
                      ),
                      const Divider(height: 1),
                      SwitchListTile(
                        value: prefs.turnApproachingAlerts,
                        title: Text(
                          'Live Turn Approaching Alerts',
                          style: AppTypography.titleSmall(AppColors.textPrimary),
                        ),
                        subtitle: Text(
                          'High-priority alert when your position in the physical queue reaches #1 or #2',
                          style: AppTypography.caption(AppColors.textSecondary),
                        ),
                        activeThumbColor: AppColors.primary,
                        onChanged: (val) => _onToggle(
                          context,
                          ref,
                          () => notifier.toggleTurnApproachingAlerts(val),
                          'Turn approaching alerts preference updated.',
                        ),
                      ),
                      const Divider(height: 1),
                      SwitchListTile(
                        value: prefs.appointmentReminders,
                        title: Text(
                          'Appointment Reminders',
                          style: AppTypography.titleSmall(AppColors.textPrimary),
                        ),
                        subtitle: Text(
                          'Helpful reminders 2 hours and 30 minutes before your scheduled service',
                          style: AppTypography.caption(AppColors.textSecondary),
                        ),
                        activeThumbColor: AppColors.primary,
                        onChanged: (val) => _onToggle(
                          context,
                          ref,
                          () => notifier.toggleAppointmentReminders(val),
                          'Appointment reminders preference updated.',
                        ),
                      ),
                      const Divider(height: 1),
                      SwitchListTile(
                        value: prefs.emailReceipts,
                        title: Text(
                          'Email Booking Receipts',
                          style: AppTypography.titleSmall(AppColors.textPrimary),
                        ),
                        subtitle: Text(
                          'Send digital invoice and booking summary to your registered email address',
                          style: AppTypography.caption(AppColors.textSecondary),
                        ),
                        activeThumbColor: AppColors.primary,
                        onChanged: (val) => _onToggle(
                          context,
                          ref,
                          () => notifier.toggleEmailReceipts(val),
                          'Email receipts preference updated.',
                        ),
                      ),
                    ],
                  ),
                ),
                AppSpacing.gapVerticalLg,

                // 3. Promotional Content (Separate & Optional)
                Text(
                  'Promotions & Offers (Optional)',
                  style: AppTypography.titleMedium(AppColors.textPrimary).copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                AppSpacing.gapVerticalXs,
                Text(
                  'Exclusive salon promotions, discount codes, and seasonal grooming tips.',
                  style: AppTypography.bodySmall(AppColors.textSecondary),
                ),
                AppSpacing.gapVerticalSm,

                GlamCard(
                  padding: EdgeInsets.zero,
                  child: SwitchListTile(
                    value: prefs.promotionalUpdates,
                    title: Text(
                      'Promotional Messages & Offers',
                      style: AppTypography.titleSmall(AppColors.textPrimary),
                    ),
                    subtitle: Text(
                      'Receive occasional discounts and offers from favorite shops (default off)',
                      style: AppTypography.caption(AppColors.textSecondary),
                    ),
                    activeThumbColor: AppColors.primary,
                    onChanged: (val) => _onToggle(
                      context,
                      ref,
                      () => notifier.togglePromotionalUpdates(val),
                      val
                          ? 'Opted in to promotional updates.'
                          : 'Opted out of promotional updates.',
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _onToggle(
    BuildContext context,
    WidgetRef ref,
    Future<bool> Function() action,
    String successMsg,
  ) async {
    final success = await action();
    if (!context.mounted) return;
    if (success) {
      _showFeedback(context, successMsg);
    } else {
      final err = ref.read(customerNotificationPreferencesProvider.notifier).errorMessage ??
          'Failed to update preferences.';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(err), backgroundColor: AppColors.error),
      );
    }
  }

  void _showFeedback(BuildContext context, String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        duration: const Duration(seconds: 1),
      ),
    );
  }
}
