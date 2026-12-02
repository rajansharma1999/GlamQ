import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_radius.dart';
import '../../../../app/theme/app_spacing.dart';
import '../../../../app/theme/app_typography.dart';
import '../../../../core/utils/responsive.dart';
import '../../../../core/utils/scheduling_timezone_utils.dart';
import '../../../../shared/widgets/glam_button.dart';
import '../../../../shared/widgets/glam_card.dart';
import '../../../../shared/widgets/glam_empty_state.dart';
import '../../../../shared/widgets/glam_error_state.dart';
import '../../../../shared/widgets/glam_loading_indicator.dart';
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
/// - Interactive block/unblock slot toggle and custom emergency slot blocking
/// - Timezone confirmation warning banner and location timezone management
class ShopOwnerSlotsScreen extends ConsumerWidget {
  const ShopOwnerSlotsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(shopOwnerProvider);
    final notifier = ref.read(shopOwnerProvider.notifier);
    final slots = state.scheduleSlots;

    if (state.isLoading && slots.isEmpty) {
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
        body: const Center(
          child: GlamLoadingIndicator(message: 'Loading schedule & slots...'),
        ),
      );
    }

    if (state.errorMessage != null && slots.isEmpty) {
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
        body: Center(
          child: GlamErrorState(
            title: 'Schedule Unavailable',
            message: state.errorMessage!,
            onRetry: () => notifier.refresh(),
          ),
        ),
      );
    }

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
                // 0. TIMEZONE CONFIRMATION BANNER (If unconfirmed)
                if (!state.timezoneConfirmed) ...[
                  _buildTimezoneWarningBanner(context, ref, state),
                  AppSpacing.gapVerticalMd,
                ],

                // 1. WORKING HOURS CARD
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
                      Wrap(
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: AppSpacing.xs,
                        runSpacing: 4,
                        children: [
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.public, size: 16, color: AppColors.secondary),
                              AppSpacing.gapHorizontalXs,
                              Text(
                                'Salon Timezone: ${state.timezone}',
                                style: AppTypography.caption(AppColors.textSecondary).copyWith(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                          GlamStatusChip(
                            label: state.timezoneConfirmed ? 'Confirmed' : 'Unconfirmed',
                            variant: state.timezoneConfirmed ? GlamStatusVariant.success : GlamStatusVariant.warning,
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
                AppSpacing.gapVerticalXxs,

                // 1.1 SCHEDULE OVERRIDES & CLOSURES
                _buildScheduleOverridesSection(context, ref, state, notifier),
                AppSpacing.gapVerticalXxs,

                // 2. SERVICE DURATIONS & INTERVALS
                const GlamSectionHeader(
                  title: 'Service Durations',
                  subtitle: 'Variable duration rules per treatment (no fixed interval)',
                ),
                if (state.serviceConfigs.isNotEmpty) ...[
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
                ],
                AppSpacing.gapVerticalXxs,

                // 3. ACTIVE STYLISTS & STAFF ROSTER
                const GlamSectionHeader(
                  title: 'Staff Availability Today',
                  subtitle: 'Stylists assigned to today’s queue & stations',
                ),
                if (state.staffMembers.isNotEmpty) ...[
                  AppSpacing.gapVerticalSm,
                  Row(
                    children: state.staffMembers.map((staff) {
                      return _buildStaffBadge(staff);
                    }).toList(),
                  ),
                ],
                AppSpacing.gapVerticalSm,

                // 4. TODAY'S SCHEDULE SLOTS
                const GlamSectionHeader(
                  title: 'Today’s Schedule & Slots',
                  subtitle: 'Tap an available slot to block or unblock',
                ),
                AppSpacing.gapVerticalSm,

                if (slots.isEmpty)
                  const GlamEmptyState(
                    icon: Icons.calendar_today_outlined,
                    title: 'No Slots Available',
                    description: 'No schedule slots are currently configured for today.',
                  )
                else
                  ...slots.map((slot) => _buildSlotCard(context, ref, slot, notifier)),

                AppSpacing.gapVerticalXl,

                // Add Emergency Blocked Slot Button
                GlamOutlinedButton(
                  key: const Key('btn_add_emergency_slot'),
                  label: 'Add Custom Emergency Slot',
                  icon: const Icon(Icons.add, size: 18),
                  onPressed: () => _showAddCustomSlotDialog(context, ref, notifier),
                ),
                AppSpacing.gapVerticalXl,
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTimezoneWarningBanner(
    BuildContext context,
    WidgetRef ref,
    ShopOwnerState state,
  ) {
    return Container(
      padding: AppSpacing.paddingAllMd,
      decoration: BoxDecoration(
        color: AppColors.warningContainer.withValues(alpha: 0.25),
        borderRadius: AppRadius.borderMedium,
        border: Border.all(color: AppColors.warning.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.warning_amber_rounded, color: AppColors.warning, size: 20),
              AppSpacing.gapHorizontalXs,
              Expanded(
                child: Text(
                  'Action Required: Confirm Salon Timezone',
                  style: AppTypography.titleSmall(AppColors.textPrimary).copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          AppSpacing.gapVerticalXs,
          Text(
            'Current default: ${state.timezone}. Customer appointment scheduling is paused until you confirm this matches your physical salon location.',
            style: AppTypography.bodySmall(AppColors.textSecondary),
          ),
          AppSpacing.gapVerticalSm,
          Align(
            alignment: Alignment.centerRight,
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.warning,
                foregroundColor: AppColors.textInverse,
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                shape: RoundedRectangleBorder(borderRadius: AppRadius.borderSmall),
              ),
              icon: const Icon(Icons.check_circle_outline, size: 18),
              label: const Text('Confirm Timezone'),
              onPressed: () => _showTimezoneConfirmationDialog(context, ref, state),
            ),
          ),
        ],
      ),
    );
  }

  void _showTimezoneConfirmationDialog(
    BuildContext context,
    WidgetRef ref,
    ShopOwnerState state,
  ) {
    String selectedTimezone = state.timezone;
    final supportedTimezones = [
      'Asia/Kolkata',
      'Asia/Dubai',
      'Asia/Singapore',
      'Europe/London',
      'America/New_York',
      'Australia/Sydney',
      'UTC',
    ];

    showDialog(
      context: context,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (ctx, setState) {
          final localPreview = SchedulingTimezoneUtils.toShopLocalTime(DateTime.now().toUtc(), selectedTimezone);
          final formattedTime = '${localPreview.hour.toString().padLeft(2, '0')}:${localPreview.minute.toString().padLeft(2, '0')}';

          return AlertDialog(
            title: const Text('Confirm Salon Timezone'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Select your salon\'s physical location timezone. Customer appointment slots and daily queue tokens are calculated based on this setting.',
                  style: TextStyle(fontSize: 13, color: AppColors.textSecondary),
                ),
                const SizedBox(height: 16),
                DropdownButtonFormField<String>(
                  initialValue: supportedTimezones.contains(selectedTimezone) ? selectedTimezone : 'Asia/Kolkata',
                  decoration: const InputDecoration(
                    labelText: 'IANA Timezone',
                    border: OutlineInputBorder(),
                  ),
                  items: supportedTimezones.map((tz) {
                    return DropdownMenuItem(
                      value: tz,
                      child: Text(tz),
                    );
                  }).toList(),
                  onChanged: (val) {
                    if (val != null) {
                      setState(() => selectedTimezone = val);
                    }
                  },
                ),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.access_time, size: 20, color: AppColors.primary),
                      const SizedBox(width: 8),
                      Text('Current salon time: $formattedTime ($selectedTimezone)'),
                    ],
                  ),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogCtx),
                child: const Text('Cancel'),
              ),
              ElevatedButton(
                onPressed: () async {
                  await ref.read(shopOwnerProvider.notifier).confirmShopTimezone(selectedTimezone);
                  if (dialogCtx.mounted) {
                    Navigator.pop(dialogCtx);
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('Timezone confirmed as $selectedTimezone. Scheduling active.')),
                    );
                  }
                },
                child: const Text('Confirm & Activate'),
              ),
            ],
          );
        },
      ),
    );
  }

  void _showAddCustomSlotDialog(BuildContext context, WidgetRef ref, ShopOwnerNotifier notifier) {
    String selectedReason = 'Walk-in Surge';
    int selectedDuration = 30;
    final reasons = ['Walk-in Surge', 'Equipment Maintenance', 'Staff Meeting', 'Cleaning & Sanitation'];

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (dialogContext, setState) => AlertDialog(
          title: const Text('Block Emergency Slot'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Temporarily block a time slot to prevent online bookings:'),
              AppSpacing.gapVerticalSm,
              DropdownButtonFormField<String>(
                initialValue: selectedReason,
                decoration: const InputDecoration(
                  labelText: 'Reason for Block',
                  border: OutlineInputBorder(),
                ),
                items: reasons.map((r) => DropdownMenuItem(value: r, child: Text(r))).toList(),
                onChanged: (val) {
                  if (val != null) setState(() => selectedReason = val);
                },
              ),
              AppSpacing.gapVerticalSm,
              DropdownButtonFormField<int>(
                initialValue: selectedDuration,
                decoration: const InputDecoration(
                  labelText: 'Duration (Minutes)',
                  border: OutlineInputBorder(),
                ),
                items: const [
                  DropdownMenuItem(value: 15, child: Text('15 Minutes')),
                  DropdownMenuItem(value: 30, child: Text('30 Minutes')),
                  DropdownMenuItem(value: 45, child: Text('45 Minutes')),
                  DropdownMenuItem(value: 60, child: Text('60 Minutes')),
                ],
                onChanged: (val) {
                  if (val != null) setState(() => selectedDuration = val);
                },
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () async {
                Navigator.of(ctx).pop();
                final now = DateTime.now();
                final startTime = DateTime(now.year, now.month, now.day, now.hour + 1, 0);
                final success = await notifier.toggleBlockSlot(startTime, selectedDuration, reason: selectedReason);
                if (!context.mounted) return;
                if (success) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('Blocked emergency $selectedDuration min slot: $selectedReason.')),
                  );
                } else {
                  final error = ref.read(shopOwnerProvider).errorMessage ?? 'Failed to block slot.';
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(error),
                      backgroundColor: Theme.of(context).colorScheme.error,
                    ),
                  );
                }
              },
              child: const Text('Block Slot'),
            ),
          ],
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
    WidgetRef ref,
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
        onTap: () => _handleSlotTap(context, ref, slot, notifier),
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
    WidgetRef ref,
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
              onPressed: () async {
                Navigator.of(ctx).pop();
                final success = await notifier.toggleBlockSlot(
                  slot.startTime,
                  slot.durationMinutes,
                  reason: 'Blocked by owner for walk-in surge',
                );
                if (!context.mounted) return;
                if (success) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('Blocked slot at ${slot.displayTime}.')),
                  );
                } else {
                  final error = ref.read(shopOwnerProvider).errorMessage ?? 'Failed to block slot.';
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(error),
                      backgroundColor: Theme.of(context).colorScheme.error,
                    ),
                  );
                }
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
              onPressed: () async {
                Navigator.of(ctx).pop();
                final success = await notifier.toggleBlockSlot(
                  slot.startTime,
                  slot.durationMinutes,
                );
                if (!context.mounted) return;
                if (success) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('Unblocked slot at ${slot.displayTime}.')),
                  );
                } else {
                  final error = ref.read(shopOwnerProvider).errorMessage ?? 'Failed to unblock slot.';
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(error),
                      backgroundColor: Theme.of(context).colorScheme.error,
                    ),
                  );
                }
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

  Widget _buildScheduleOverridesSection(
    BuildContext context,
    WidgetRef ref,
    ShopOwnerState state,
    ShopOwnerNotifier notifier,
  ) {
    final overrides = state.upcomingScheduleOverrides;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Text(
                'Schedule Overrides & Closures',
                style: AppTypography.titleSmall(AppColors.textPrimary).copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            TextButton.icon(
              key: const Key('btn_add_schedule_override'),
              style: TextButton.styleFrom(
                visualDensity: const VisualDensity(horizontal: -4, vertical: -4),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 0),
              ),
              icon: const Icon(Icons.add_circle_outline, size: 16),
              label: const Text('Add Override'),
              onPressed: () => _showAddOverrideDialog(context, ref, notifier),
            ),
          ],
        ),
        if (overrides.isEmpty)
          Text(
            'No upcoming schedule overrides. Your salon follows standard operating hours.',
            style: AppTypography.caption(AppColors.textSecondary),
          )
        else
          ...overrides.map((override) => _buildOverrideCard(context, ref, notifier, override)),
      ],
    );
  }

  Widget _buildOverrideCard(
    BuildContext context,
    WidgetRef ref,
    ShopOwnerNotifier notifier,
    ShopScheduleOverride override,
  ) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.xs),
      child: GlamCard(
        key: Key('override_card_${override.formattedDateStr}'),
        padding: AppSpacing.paddingAllMd,
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: override.isClosed
                    ? AppColors.warningContainer.withValues(alpha: 0.3)
                    : AppColors.primaryContainer.withValues(alpha: 0.3),
                borderRadius: AppRadius.borderSmall,
              ),
              child: Column(
                children: [
                  Text(
                    '${override.overrideDate.day}',
                    style: AppTypography.titleMedium(
                      override.isClosed ? AppColors.warning : AppColors.primary,
                    ).copyWith(fontWeight: FontWeight.bold),
                  ),
                  Text(
                    ShopScheduleOverride.months[override.overrideDate.month - 1],
                    style: AppTypography.caption(AppColors.textSecondary).copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
            AppSpacing.gapHorizontalMd,
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: AppSpacing.xs,
                    runSpacing: 4,
                    children: [
                      Text(
                        override.displayDate,
                        style: AppTypography.titleSmall(AppColors.textPrimary).copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      GlamStatusChip(
                        label: override.isClosed ? 'Full-Day Closed' : 'Special Hours',
                        variant: override.isClosed ? GlamStatusVariant.warning : GlamStatusVariant.info,
                      ),
                    ],
                  ),
                  AppSpacing.gapVerticalXxs,
                  Text(
                    override.isClosed
                        ? (override.reason != null && override.reason!.isNotEmpty
                            ? override.reason!
                            : 'Salon is closed on this date')
                        : '${override.displayHours}${override.reason != null && override.reason!.isNotEmpty ? " • ${override.reason}" : ""}',
                    style: AppTypography.bodySmall(AppColors.textSecondary),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            IconButton(
              key: Key('btn_delete_override_${override.formattedDateStr}'),
              icon: const Icon(Icons.delete_outline, size: 20, color: AppColors.textSecondary),
              tooltip: 'Delete Override',
              onPressed: () => _showDeleteOverrideConfirmDialog(context, ref, notifier, override),
            ),
          ],
        ),
      ),
    );
  }

  void _showDeleteOverrideConfirmDialog(
    BuildContext context,
    WidgetRef ref,
    ShopOwnerNotifier notifier,
    ShopScheduleOverride override,
  ) {
    showDialog(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: const Text('Delete Schedule Override?'),
        content: Text(
          'Remove the override for ${override.displayDate}? The salon will revert to regular operating hours on this date.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
            ),
            onPressed: () async {
              Navigator.pop(dialogCtx);
              final success = await notifier.deleteScheduleOverride(
                overrideDate: override.overrideDate,
              );
              if (!context.mounted) return;
              if (success) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('Deleted schedule override for ${override.displayDate}.')),
                );
              } else {
                final err = ref.read(shopOwnerProvider).errorMessage ?? 'Failed to delete schedule override.';
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(err),
                    backgroundColor: Theme.of(context).colorScheme.error,
                  ),
                );
              }
            },
            child: const Text('Delete'),
          ),
        ],
      ),
    );
  }

  void _showAddOverrideDialog(
    BuildContext context,
    WidgetRef ref,
    ShopOwnerNotifier notifier,
  ) {
    DateTime selectedDate = DateTime.now().add(const Duration(days: 1));
    bool isClosed = true;
    TimeOfDay openTime = const TimeOfDay(hour: 10, minute: 0);
    TimeOfDay closeTime = const TimeOfDay(hour: 17, minute: 0);
    final reasonController = TextEditingController();
    String? validationError;

    showDialog(
      context: context,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (ctx, setState) {
          final dateStr =
              '${selectedDate.year.toString().padLeft(4, '0')}-${selectedDate.month.toString().padLeft(2, '0')}-${selectedDate.day.toString().padLeft(2, '0')}';
          final openTimeStr =
              '${openTime.hour.toString().padLeft(2, '0')}:${openTime.minute.toString().padLeft(2, '0')}';
          final closeTimeStr =
              '${closeTime.hour.toString().padLeft(2, '0')}:${closeTime.minute.toString().padLeft(2, '0')}';

          return AlertDialog(
            title: const Text('Add Schedule Override'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Override standard operating hours for a specific date (e.g. holiday closure or adjusted festive hours).',
                    style: TextStyle(fontSize: 13, color: AppColors.textSecondary),
                  ),
                  const SizedBox(height: 16),

                  // 1. Date selection
                  Text('Override Date', style: AppTypography.labelMedium(AppColors.textPrimary)),
                  const SizedBox(height: 6),
                  OutlinedButton.icon(
                    key: const Key('btn_pick_override_date'),
                    icon: const Icon(Icons.calendar_month, size: 18),
                    label: Text(
                      '${selectedDate.day} ${ShopScheduleOverride.months[selectedDate.month - 1]} ${selectedDate.year} ($dateStr)',
                    ),
                    onPressed: () async {
                      final now = DateTime.now();
                      final picked = await showDatePicker(
                        context: dialogCtx,
                        initialDate: selectedDate.isBefore(now) ? now : selectedDate,
                        firstDate: now,
                        lastDate: now.add(const Duration(days: 365)),
                      );
                      if (picked != null) {
                        setState(() {
                          selectedDate = DateTime(picked.year, picked.month, picked.day);
                        });
                      }
                    },
                  ),
                  const SizedBox(height: 16),

                  // 2. Type: Full-Day Closed vs Special Hours
                  Text('Override Type', style: AppTypography.labelMedium(AppColors.textPrimary)),
                  RadioGroup<bool>(
                    groupValue: isClosed,
                    onChanged: (val) {
                      if (val != null) {
                        setState(() {
                          isClosed = val;
                          validationError = null;
                        });
                      }
                    },
                    child: const Column(
                      children: [
                        RadioListTile<bool>(
                          title: Text('Full-Day Closure'),
                          subtitle: Text('Salon will be closed all day; bookings blocked'),
                          value: true,
                          contentPadding: EdgeInsets.zero,
                        ),
                        RadioListTile<bool>(
                          title: Text('Special Operating Hours'),
                          subtitle: Text('Custom opening and closing hours for this date'),
                          value: false,
                          contentPadding: EdgeInsets.zero,
                        ),
                      ],
                    ),
                  ),

                  // 3. Conditional Special Hours selection
                  if (!isClosed) ...[
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('Opening Time', style: AppTypography.caption(AppColors.textSecondary)),
                              const SizedBox(height: 4),
                              OutlinedButton(
                                key: const Key('btn_pick_open_time'),
                                child: Text(openTimeStr),
                                onPressed: () async {
                                  final picked = await showTimePicker(
                                    context: dialogCtx,
                                    initialTime: openTime,
                                  );
                                  if (picked != null) {
                                    setState(() {
                                      openTime = picked;
                                      validationError = null;
                                    });
                                  }
                                },
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('Closing Time', style: AppTypography.caption(AppColors.textSecondary)),
                              const SizedBox(height: 4),
                              OutlinedButton(
                                key: const Key('btn_pick_close_time'),
                                child: Text(closeTimeStr),
                                onPressed: () async {
                                  final picked = await showTimePicker(
                                    context: dialogCtx,
                                    initialTime: closeTime,
                                  );
                                  if (picked != null) {
                                    setState(() {
                                      closeTime = picked;
                                      validationError = null;
                                    });
                                  }
                                },
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],

                  const SizedBox(height: 16),

                  // 4. Reason input
                  TextField(
                    key: const Key('input_override_reason'),
                    controller: reasonController,
                    decoration: const InputDecoration(
                      labelText: 'Reason (Optional)',
                      hintText: 'e.g. Diwali Holiday, Renovation, Staff Meeting',
                      border: OutlineInputBorder(),
                    ),
                  ),

                  if (validationError != null) ...[
                    const SizedBox(height: 12),
                    Text(
                      validationError!,
                      style: TextStyle(color: Theme.of(context).colorScheme.error, fontSize: 13),
                    ),
                  ],
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogCtx),
                child: const Text('Cancel'),
              ),
              FilledButton(
                key: const Key('btn_save_override'),
                onPressed: () async {
                  if (!isClosed) {
                    final openMinutes = openTime.hour * 60 + openTime.minute;
                    final closeMinutes = closeTime.hour * 60 + closeTime.minute;
                    if (openMinutes >= closeMinutes) {
                      setState(() {
                        validationError = 'Opening time must be strictly before closing time.';
                      });
                      return;
                    }
                  }

                  Navigator.pop(dialogCtx);

                  final reason = reasonController.text.trim();
                  final success = await notifier.setScheduleOverride(
                    overrideDate: selectedDate,
                    isClosed: isClosed,
                    openTime: isClosed ? null : openTimeStr,
                    closeTime: isClosed ? null : closeTimeStr,
                    reason: reason.isNotEmpty ? reason : null,
                  );

                  if (!context.mounted) return;
                  if (success) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('Saved schedule override for $dateStr.')),
                    );
                  } else {
                    final err = ref.read(shopOwnerProvider).errorMessage ?? 'Failed to save schedule override.';
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(err),
                        backgroundColor: Theme.of(context).colorScheme.error,
                      ),
                    );
                  }
                },
                child: const Text('Save Override'),
              ),
            ],
          );
        },
      ),
    );
  }
}
