import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_radius.dart';
import '../../../../app/theme/app_spacing.dart';
import '../../../../app/theme/app_typography.dart';
import '../../../../core/utils/responsive.dart';
import '../../../../shared/widgets/glam_button.dart';
import '../../../../shared/widgets/glam_card.dart';
import '../../../../shared/widgets/glam_section_header.dart';
import '../../../../shared/widgets/glam_status_chip.dart';
import '../../domain/models/shop_schedule.dart';
import '../providers/shop_owner_provider.dart';

/// Shop Owner Slots & Availability Management Screen.
///
/// Features:
/// - Explicit operating hours (09:00 AM – 08:30 PM)
/// - Service-specific durations catalog (20m – 60m, avoiding universal 30m assumption)
/// - Staff availability roster with on-duty status & break intervals
/// - Dynamic schedule slots reflecting live bookings, active queue turns, and blocked periods
/// - Interactive block/unblock slot toggle with demo dialog
class ShopOwnerSlotsScreen extends ConsumerWidget {
  const ShopOwnerSlotsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(shopOwnerProvider);
    final notifier = ref.read(shopOwnerProvider.notifier);
    final slots = state.scheduleSlots;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: Text(
          'Slots & Availability',
          style: AppTypography.titleLarge(AppColors.textInverse).copyWith(
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
      body: SafeArea(
        child: ResponsiveContainer(
          maxWidth: 680,
          child: SingleChildScrollView(
            padding: AppSpacing.screenPadding,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // WORKING HOURS CARD
                GlamCard(
                  padding: AppSpacing.paddingAllMd,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'Business Hours',
                            style: AppTypography.titleMedium(AppColors.textPrimary),
                          ),
                          const GlamStatusChip(
                            label: 'Open Today',
                            variant: GlamStatusVariant.success,
                          ),
                        ],
                      ),
                      AppSpacing.gapVerticalSm,
                      Row(
                        children: [
                          const Icon(Icons.access_time, size: 16, color: AppColors.primary),
                          AppSpacing.gapHorizontalXs,
                          Text(
                            '09:00 AM – 08:30 PM (Mon – Sun)',
                            style: AppTypography.bodyMedium(AppColors.textPrimary),
                          ),
                        ],
                      ),
                      AppSpacing.gapVerticalXxs,
                      Text(
                        'Lunch Break: 01:30 PM – 02:30 PM • Walk-in queue open until 08:00 PM',
                        style: AppTypography.caption(AppColors.textSecondary),
                      ),
                    ],
                  ),
                ),
                AppSpacing.gapVerticalLg,

                // SERVICE DURATIONS & INTERVALS
                const GlamSectionHeader(
                  title: 'Service Durations',
                  subtitle: 'Variable duration rules per treatment (no fixed interval)',
                ),
                AppSpacing.gapVerticalSm,
                SizedBox(
                  height: 38,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: state.serviceConfigs.take(5).length,
                    separatorBuilder: (_, _) => AppSpacing.gapHorizontalXs,
                    itemBuilder: (context, index) {
                      final srv = state.serviceConfigs[index];
                      return Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                          color: AppColors.surfaceVariant,
                          borderRadius: AppRadius.borderSmall,
                          border: Border.all(color: AppColors.border),
                        ),
                        child: Text(
                          '${srv.name} (${srv.durationMinutes}m)',
                          style: AppTypography.caption(AppColors.textPrimary).copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      );
                    },
                  ),
                ),
                AppSpacing.gapVerticalLg,

                // ACTIVE STYLISTS & STAFF ROSTER
                const GlamSectionHeader(
                  title: 'Staff Availability Today',
                  subtitle: 'Stylists assigned to today’s queue & stations',
                ),
                AppSpacing.gapVerticalSm,
                Row(
                  children: state.staffMembers.map((staff) {
                    return _buildStaffBadge(staff);
                  }).toList(),
                ),
                AppSpacing.gapVerticalXl,

                // TODAY'S SCHEDULE SLOTS
                const GlamSectionHeader(
                  title: 'Today’s Schedule & Slots',
                  subtitle: 'Tap an available slot to block or unblock',
                ),
                AppSpacing.gapVerticalSm,

                ...slots.map((slot) => _buildSlotCard(context, slot, notifier)),

                AppSpacing.gapVerticalXl,

                // Add Extra Slot Button (Demo UI)
                GlamOutlinedButton(
                  label: 'Add Custom Emergency Slot',
                  icon: const Icon(Icons.add, size: 18),
                  onPressed: () {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text(
                          'Demo notice: Schedule slots are dynamically derived from active bookings and business hours.',
                        ),
                      ),
                    );
                  },
                ),
                AppSpacing.gapVerticalXl,
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildStaffBadge(ShopStaffMember staff) {
    return Expanded(
      child: Container(
        margin: const EdgeInsets.only(right: AppSpacing.xs),
        child: GlamCard(
          padding: const EdgeInsets.symmetric(
            vertical: AppSpacing.sm,
            horizontal: AppSpacing.xs,
          ),
          child: Column(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: staff.isOnDuty ? AppColors.primaryContainer : AppColors.surfaceVariant,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.person,
                  color: staff.isOnDuty ? AppColors.primary : AppColors.textDisabled,
                  size: 20,
                ),
              ),
              AppSpacing.gapVerticalXs,
              Text(
                staff.name,
                style: AppTypography.labelMedium(AppColors.textPrimary),
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              Text(
                staff.isOnDuty ? 'On Duty' : 'Off Today',
                style: AppTypography.caption(
                  staff.isOnDuty ? AppColors.success : AppColors.textDisabled,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSlotCard(
    BuildContext context,
    ShopScheduleSlot slot,
    ShopOwnerNotifier notifier,
  ) {
    GlamStatusVariant statusVariant;
    String statusChipText;
    Color? customBorder;
    Color? customBg;

    switch (slot.status) {
      case SlotAvailabilityStatus.inService:
        statusVariant = GlamStatusVariant.info;
        statusChipText = 'In Service';
        customBorder = AppColors.primary;
        customBg = AppColors.primaryContainer.withValues(alpha: 0.15);
        break;
      case SlotAvailabilityStatus.bookedWaiting:
        statusVariant = GlamStatusVariant.warning;
        statusChipText = 'Arrived / Waiting';
        customBorder = AppColors.secondary;
        customBg = AppColors.secondaryContainer.withValues(alpha: 0.15);
        break;
      case SlotAvailabilityStatus.bookedScheduled:
        statusVariant = GlamStatusVariant.neutral;
        statusChipText = 'Booked';
        break;
      case SlotAvailabilityStatus.blocked:
        statusVariant = GlamStatusVariant.neutral;
        statusChipText = 'Blocked';
        customBg = AppColors.surfaceVariant.withValues(alpha: 0.5);
        break;
      case SlotAvailabilityStatus.available:
        statusVariant = GlamStatusVariant.success;
        statusChipText = 'Available';
        break;
      case SlotAvailabilityStatus.staffBreak:
        statusVariant = GlamStatusVariant.neutral;
        statusChipText = 'Break';
        break;
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.xs),
      child: InkWell(
        borderRadius: AppRadius.borderMedium,
        onTap: () => _handleSlotTap(context, slot, notifier),
        child: GlamCard(
          padding: AppSpacing.paddingAllMd,
          color: customBg,
          borderColor: customBorder,
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: slot.isBooked ? AppColors.primaryContainer : AppColors.surfaceVariant,
                  borderRadius: AppRadius.borderSmall,
                ),
                child: Text(
                  slot.displayTime,
                  style: AppTypography.labelSmall(
                    slot.isBooked ? AppColors.primaryDark : AppColors.textSecondary,
                  ).copyWith(fontWeight: FontWeight.bold),
                ),
              ),
              AppSpacing.gapHorizontalMd,
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      slot.title,
                      style: AppTypography.titleSmall(AppColors.textPrimary),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      slot.subtitle,
                      style: AppTypography.bodySmall(AppColors.textSecondary),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              AppSpacing.gapHorizontalSm,
              GlamStatusChip(label: statusChipText, variant: statusVariant),
            ],
          ),
        ),
      ),
    );
  }

  void _handleSlotTap(
    BuildContext context,
    ShopScheduleSlot slot,
    ShopOwnerNotifier notifier,
  ) {
    if (slot.isAvailable) {
      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text('Block Slot at ${slot.displayTime}?'),
          content: Text(
            'Blocking this slot will prevent online appointments and queue walk-ins for this duration (${slot.durationMinutes} minutes).',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                Navigator.of(ctx).pop();
                notifier.toggleBlockSlot(
                  slot.startTime,
                  slot.durationMinutes,
                  reason: 'Blocked by owner for walk-in surge',
                );
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('Blocked slot at ${slot.displayTime}.')),
                );
              },
              child: const Text('Block Slot'),
            ),
          ],
        ),
      );
    } else if (slot.isBlocked) {
      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text('Unblock Slot at ${slot.displayTime}?'),
          content: const Text(
            'This slot will become available for customer bookings and appointments.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                Navigator.of(ctx).pop();
                notifier.toggleBlockSlot(
                  slot.startTime,
                  slot.durationMinutes,
                );
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('Unblocked slot at ${slot.displayTime}.')),
                );
              },
              child: const Text('Unblock Slot'),
            ),
          ],
        ),
      );
    } else {
      // Booked slot info
      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text('Slot: ${slot.displayTime}'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Customer: ${slot.customerName ?? "Booked"}'),
              if (slot.token != null) Text('Token: ${slot.token}'),
              if (slot.stylistName != null) Text('Assigned Stylist: ${slot.stylistName}'),
              Text('Duration: ${slot.durationMinutes} minutes'),
              AppSpacing.gapVerticalSm,
              Text(
                'Status: ${slot.status.displayName}',
                style: AppTypography.bodySmall(AppColors.primary).copyWith(fontWeight: FontWeight.bold),
              ),
            ],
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
  }
}
