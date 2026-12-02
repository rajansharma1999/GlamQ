import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_radius.dart';
import '../../../../app/theme/app_spacing.dart';
import '../../../../app/theme/app_typography.dart';
import '../../../../core/errors/failure.dart';
import '../../../../core/utils/scheduling_timezone_utils.dart';
import '../../../../shared/widgets/glam_button.dart';
import '../../../../shared/widgets/glam_status_chip.dart';
import '../../../booking/presentation/providers/booking_repository_provider.dart';
import '../../../shop_owner/domain/models/shop_booking.dart';
import '../../../shop_owner/domain/models/shop_schedule.dart';
import '../../../shop_owner/presentation/providers/shop_owner_provider.dart';

/// Modal dialog for customer appointment rescheduling.
///
/// Features:
/// - Side-by-side comparison of Current Appointment vs Proposed New Appointment
/// - Native date & time picker selection with future-date constraints
/// - Strict client and domain validation against past appointment times
/// - Explicit display of preserved details (Booking ID, token, services, price)
/// - Duplicate submission prevention with loading indicator
/// - Synchronized updates to both customer cache and live shop owner workspace
class GlamRescheduleDialog extends ConsumerStatefulWidget {
  final ShopBooking booking;
  final String shopName;
  final DateTime? initialProposedDateTime;
  final VoidCallback? onDismiss;
  final ValueChanged<ShopBooking>? onRescheduled;

  const GlamRescheduleDialog({
    super.key,
    required this.booking,
    required this.shopName,
    this.initialProposedDateTime,
    this.onDismiss,
    this.onRescheduled,
  });

  @override
  ConsumerState<GlamRescheduleDialog> createState() => _GlamRescheduleDialogState();
}

class _GlamRescheduleDialogState extends ConsumerState<GlamRescheduleDialog> {
  DateTime? _proposedDateTime;
  bool _isSubmitting = false;
  String? _errorMessage;

  String? get _confirmedShopTimezone {
    final tz = widget.booking.timezone;
    if (tz != null &&
        widget.booking.timezoneConfirmed &&
        SchedulingTimezoneUtils.isValidIanaTimezone(tz)) {
      return tz.trim();
    }
    return null;
  }

  DateTime _getCurrentShopLocal() {
    final shopTz = _confirmedShopTimezone;
    if (shopTz != null) {
      return SchedulingTimezoneUtils.toShopLocalTime(widget.booking.scheduledTime, shopTz);
    }
    return widget.booking.scheduledTime.toLocal();
  }

  DateTime _getShopLocalNow() {
    final shopTz = _confirmedShopTimezone;
    if (shopTz != null) {
      return SchedulingTimezoneUtils.toShopLocalTime(DateTime.now(), shopTz);
    }
    return DateTime.now();
  }

  @override
  void initState() {
    super.initState();
    final shopTz = _confirmedShopTimezone;
    if (shopTz == null) {
      _errorMessage = 'This shop has not confirmed a valid timezone. Rescheduling is temporarily unavailable.';
    }
    _proposedDateTime = widget.initialProposedDateTime;
  }

  String _formatDateTime(DateTime dt) {
    final d = dt.day.toString().padLeft(2, '0');
    final mo = dt.month.toString().padLeft(2, '0');
    final y = dt.year;
    final h = dt.hour > 12 ? dt.hour - 12 : (dt.hour == 0 ? 12 : dt.hour);
    final m = dt.minute.toString().padLeft(2, '0');
    final amPm = dt.hour >= 12 ? 'PM' : 'AM';
    return '$d/$mo/$y • $h:$m $amPm';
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

  Future<void> _pickDateTime() async {
    final shopTz = _confirmedShopTimezone;
    if (shopTz == null) {
      setState(() {
        _errorMessage = 'This shop has not confirmed a valid timezone. Rescheduling is temporarily unavailable.';
      });
      return;
    }

    final overrides = (ref.read(shopScheduleOverridesProvider(widget.booking.shopId)).asData?.value ?? []);

    final nowShopLocal = _getShopLocalNow();
    final firstDate = DateTime(nowShopLocal.year, nowShopLocal.month, nowShopLocal.day);
    final lastDate = nowShopLocal.add(const Duration(days: 90));

    bool isSelectable(DateTime day) {
      final override = _findOverrideForDate(overrides, day);
      if (override != null && override.isClosed) return false;
      return true;
    }

    final currentShopLocal = _getCurrentShopLocal();
    var initialDate = (_proposedDateTime != null && !_proposedDateTime!.isBefore(firstDate))
        ? _proposedDateTime!
        : (currentShopLocal.isAfter(firstDate)
            ? currentShopLocal
            : firstDate);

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
      helpText: 'Select New Appointment Date',
      confirmText: 'Next',
    );

    if (pickedDate == null || !mounted) return;

    final baseTime = _proposedDateTime ?? currentShopLocal;
    final initialTime = TimeOfDay(hour: baseTime.hour, minute: baseTime.minute);

    final pickedTime = await showTimePicker(
      context: context,
      initialTime: initialTime,
      helpText: 'Select New Appointment Time',
      confirmText: 'Set Time',
    );

    if (pickedTime == null || !mounted) return;

    final combinedWallClock = DateTime(
      pickedDate.year,
      pickedDate.month,
      pickedDate.day,
      pickedTime.hour,
      pickedTime.minute,
    );

    final newUtcInstant = SchedulingTimezoneUtils.toUtcInstant(combinedWallClock, shopTz);

    if (!newUtcInstant.isAfter(DateTime.now().toUtc())) {
      setState(() {
        _errorMessage = 'The selected appointment time is in the past. Please choose an upcoming time.';
      });
      return;
    }

    if (newUtcInstant.isAtSameMomentAs(widget.booking.scheduledTime.toUtc())) {
      setState(() {
        _errorMessage = 'The proposed time is the same as your current appointment. Please choose a different time.';
      });
      return;
    }

    final override = _findOverrideForDate(overrides, combinedWallClock);
    String? validationErr;
    if (override != null) {
      validationErr = override.validateAppointmentWindow(
        scheduledTime: combinedWallClock,
        durationMinutes: widget.booking.totalDurationMinutes,
      );
    }

    setState(() {
      _proposedDateTime = combinedWallClock;
      _errorMessage = validationErr;
    });
  }

  Future<void> _pickDateOnly() async {
    final shopTz = _confirmedShopTimezone;
    if (shopTz == null) return;

    final overrides = (ref.read(shopScheduleOverridesProvider(widget.booking.shopId)).asData?.value ?? []);

    final nowShopLocal = _getShopLocalNow();
    final firstDate = DateTime(nowShopLocal.year, nowShopLocal.month, nowShopLocal.day);
    final lastDate = nowShopLocal.add(const Duration(days: 90));

    bool isSelectable(DateTime day) {
      final override = _findOverrideForDate(overrides, day);
      if (override != null && override.isClosed) return false;
      return true;
    }

    final currentShopLocal = _getCurrentShopLocal();
    final base = _proposedDateTime ?? currentShopLocal;
    var initialDate = base.isBefore(firstDate) ? firstDate : base;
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
      helpText: 'Select New Appointment Date',
    );

    if (pickedDate == null || !mounted) return;

    final currentHour = base.hour;
    final currentMinute = base.minute;

    final combinedWallClock = DateTime(
      pickedDate.year,
      pickedDate.month,
      pickedDate.day,
      currentHour,
      currentMinute,
    );

    final newUtcInstant = SchedulingTimezoneUtils.toUtcInstant(combinedWallClock, shopTz);

    if (!newUtcInstant.isAfter(DateTime.now().toUtc())) {
      setState(() {
        _errorMessage = 'The selected appointment time is in the past. Please choose an upcoming time.';
      });
      return;
    }

    final override = _findOverrideForDate(overrides, combinedWallClock);
    String? validationErr;
    if (override != null) {
      validationErr = override.validateAppointmentWindow(
        scheduledTime: combinedWallClock,
        durationMinutes: widget.booking.totalDurationMinutes,
      );
    }

    setState(() {
      _proposedDateTime = combinedWallClock;
      _errorMessage = validationErr;
    });
  }

  Future<void> _pickTimeOnly() async {
    final shopTz = _confirmedShopTimezone;
    if (shopTz == null) return;

    final overrides = (ref.read(shopScheduleOverridesProvider(widget.booking.shopId)).asData?.value ?? []);

    final currentShopLocal = _getCurrentShopLocal();
    final baseDate = _proposedDateTime ?? currentShopLocal;

    final initialTime = TimeOfDay(hour: baseDate.hour, minute: baseDate.minute);

    final pickedTime = await showTimePicker(
      context: context,
      initialTime: initialTime,
      helpText: 'Select New Appointment Time',
    );

    if (pickedTime == null || !mounted) return;

    final combinedWallClock = DateTime(
      baseDate.year,
      baseDate.month,
      baseDate.day,
      pickedTime.hour,
      pickedTime.minute,
    );

    final newUtcInstant = SchedulingTimezoneUtils.toUtcInstant(combinedWallClock, shopTz);

    if (!newUtcInstant.isAfter(DateTime.now().toUtc())) {
      setState(() {
        _errorMessage = 'The selected appointment time is in the past. Please choose an upcoming time.';
      });
      return;
    }

    final override = _findOverrideForDate(overrides, combinedWallClock);
    String? validationErr;
    if (override != null) {
      validationErr = override.validateAppointmentWindow(
        scheduledTime: combinedWallClock,
        durationMinutes: widget.booking.totalDurationMinutes,
      );
    }

    setState(() {
      _proposedDateTime = combinedWallClock;
      _errorMessage = validationErr;
    });
  }

  Future<void> _submitReschedule() async {
    if (_isSubmitting) return;

    final shopTz = _confirmedShopTimezone;
    if (shopTz == null) {
      setState(() {
        _errorMessage = 'This shop has not confirmed a valid timezone. Rescheduling is temporarily unavailable.';
      });
      return;
    }

    if (_proposedDateTime == null) {
      setState(() {
        _errorMessage = 'Please select an upcoming appointment date and time.';
      });
      return;
    }

    // Convert shop-local wall-clock time to UTC instant exactly once
    final newUtcInstant = SchedulingTimezoneUtils.toUtcInstant(_proposedDateTime!, shopTz);

    if (!newUtcInstant.isAfter(DateTime.now().toUtc())) {
      setState(() {
        _errorMessage = 'The selected appointment time is in the past. Please choose an upcoming time.';
      });
      return;
    }

    if (newUtcInstant.isAtSameMomentAs(widget.booking.scheduledTime.toUtc())) {
      setState(() {
        _errorMessage = 'The proposed time is the same as your current appointment. Please choose a different time.';
      });
      return;
    }

    // Pre-validate against schedule overrides (special hours and closures)
    try {
      final overrides = ref.read(shopScheduleOverridesProvider(widget.booking.shopId)).asData?.value ?? [];
      final override = _findOverrideForDate(overrides, _proposedDateTime!);
      if (override != null) {
        final validationErr = override.validateAppointmentWindow(
          scheduledTime: _proposedDateTime!,
          durationMinutes: widget.booking.totalDurationMinutes,
        );
        if (validationErr != null) {
          setState(() {
            _errorMessage = validationErr;
          });
          return;
        }
      }
    } catch (_) {}

    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
    });

    try {
      final repository = ref.read(bookingRepositoryProvider);
      final updatedBooking = await repository.rescheduleBooking(
        bookingId: widget.booking.id,
        newScheduledTime: newUtcInstant,
      );

      // Synchronize customer bookings cache
      ref.read(customerBookingsProvider.notifier).updateBooking(updatedBooking);

      // Synchronize shop owner live workspace (single authoritative mutation, no second RPC call)
      ref.read(shopOwnerProvider.notifier).updateBooking(updatedBooking);

      if (!mounted) return;

      widget.onRescheduled?.call(updatedBooking);
      Navigator.of(context).pop(updatedBooking);

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Appointment successfully rescheduled to ${updatedBooking.scheduledDateTimeFormatted}.',
          ),
          backgroundColor: AppColors.success,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _errorMessage = e is Failure ? e.message : 'Failed to reschedule appointment: $e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      key: const Key('dialog_reschedule'),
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
        AppSpacing.xs,
      ),
      actionsPadding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.xs,
        AppSpacing.lg,
        AppSpacing.md,
      ),
      icon: Container(
        width: 52,
        height: 52,
        decoration: BoxDecoration(
          color: AppColors.primaryContainer.withValues(alpha: 0.35),
          shape: BoxShape.circle,
        ),
        child: const Icon(
          Icons.edit_calendar_outlined,
          color: AppColors.primary,
          size: 32,
        ),
      ),
      title: Text(
        'Reschedule Appointment',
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
                'Select a new date and time for your appointment at ${widget.shopName}.',
                style: AppTypography.bodySmall(AppColors.textSecondary),
                textAlign: TextAlign.center,
              ),
              AppSpacing.gapVerticalMd,

              // Booking Overview Card
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.sm,
                  vertical: AppSpacing.xs,
                ),
                decoration: BoxDecoration(
                  color: AppColors.surfaceVariant,
                  borderRadius: AppRadius.borderSmall,
                  border: Border.all(color: AppColors.border),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Token: ${widget.booking.token}',
                        style: AppTypography.caption(AppColors.primary).copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    GlamStatusChip(
                      label: widget.booking.bookingStatus == BookingLifecycleStatus.confirmed
                          ? 'Confirmed'
                          : 'Pending',
                      variant: widget.booking.bookingStatus == BookingLifecycleStatus.confirmed
                          ? GlamStatusVariant.success
                          : GlamStatusVariant.warning,
                      icon: widget.booking.bookingStatus == BookingLifecycleStatus.confirmed
                          ? Icons.check
                          : Icons.hourglass_empty,
                    ),
                  ],
                ),
              ),
              AppSpacing.gapVerticalSm,

              // Current Appointment Container
              Container(
                padding: AppSpacing.paddingAllSm,
                decoration: BoxDecoration(
                  color: AppColors.surfaceVariant,
                  borderRadius: AppRadius.borderMedium,
                  border: Border.all(color: AppColors.border),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Current Appointment',
                      style: AppTypography.caption(AppColors.textSecondary).copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    AppSpacing.gapVerticalXxs,
                    Row(
                      children: [
                        const Icon(Icons.calendar_today_outlined, size: 16, color: AppColors.textSecondary),
                        AppSpacing.gapHorizontalXs,
                        Expanded(
                          child: Text(
                            widget.booking.scheduledDateTimeFormatted,
                            key: const Key('text_current_datetime'),
                            style: AppTypography.bodySmall(AppColors.textPrimary).copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              AppSpacing.gapVerticalSm,

              // Arrow downward indicator
              Center(
                child: Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: AppColors.primaryContainer.withValues(alpha: 0.3),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.arrow_downward_rounded,
                    size: 16,
                    color: AppColors.primary,
                  ),
                ),
              ),
              AppSpacing.gapVerticalSm,

              // Proposed New Appointment Container
              Container(
                padding: AppSpacing.paddingAllSm,
                decoration: BoxDecoration(
                  color: _proposedDateTime != null
                      ? AppColors.primaryContainer.withValues(alpha: 0.25)
                      : AppColors.surfaceVariant,
                  borderRadius: AppRadius.borderMedium,
                  border: Border.all(
                    color: _proposedDateTime != null
                        ? AppColors.primary
                        : AppColors.border,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Proposed New Appointment',
                          style: AppTypography.caption(
                            _proposedDateTime != null ? AppColors.primaryDark : AppColors.textSecondary,
                          ).copyWith(fontWeight: FontWeight.bold),
                        ),
                        if (_proposedDateTime != null) ...[
                          Builder(
                            builder: (context) {
                              final overrides = ref.watch(shopScheduleOverridesProvider(widget.booking.shopId)).asData?.value ?? [];
                              final override = _findOverrideForDate(overrides, _proposedDateTime!);
                              if (override != null && override.isClosed) {
                                return const GlamStatusChip(
                                  label: 'Closed',
                                  variant: GlamStatusVariant.error,
                                  icon: Icons.block,
                                );
                              }
                              if (override != null) {
                                return const GlamStatusChip(
                                  label: 'Special Hours',
                                  variant: GlamStatusVariant.info,
                                  icon: Icons.schedule,
                                );
                              }
                              return const GlamStatusChip(
                                label: 'Selected',
                                variant: GlamStatusVariant.info,
                                icon: Icons.done,
                              );
                            },
                          ),
                        ],
                      ],
                    ),
                    AppSpacing.gapVerticalXs,

                    if (_proposedDateTime == null) ...[
                      Text(
                        'No new appointment time selected yet.',
                        style: AppTypography.caption(AppColors.textSecondary),
                      ),
                      AppSpacing.gapVerticalSm,
                      Center(
                        child: GlamPrimaryButton(
                          key: const Key('btn_pick_reschedule_datetime'),
                          label: 'Choose New Date & Time',
                          icon: const Icon(Icons.calendar_month_outlined, size: 16),
                          isFullWidth: false,
                          onPressed: _confirmedShopTimezone == null ? null : _pickDateTime,
                        ),
                      ),
                    ] else ...[
                      Row(
                        children: [
                          const Icon(Icons.event_available_rounded, size: 18, color: AppColors.primary),
                          AppSpacing.gapHorizontalXs,
                          Expanded(
                            child: Text(
                              _formatDateTime(_proposedDateTime!),
                              key: const Key('text_proposed_datetime'),
                              style: AppTypography.bodySmall(AppColors.textPrimary).copyWith(
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ],
                      ),
                      AppSpacing.gapVerticalXs,
                      Row(
                        children: [
                          TextButton.icon(
                            key: const Key('btn_change_reschedule_date'),
                            onPressed: _confirmedShopTimezone == null ? null : _pickDateOnly,
                            icon: const Icon(Icons.calendar_today_outlined, size: 14),
                            label: const Text('Change Date'),
                            style: TextButton.styleFrom(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                              visualDensity: VisualDensity.compact,
                            ),
                          ),
                          AppSpacing.gapHorizontalXs,
                          TextButton.icon(
                            key: const Key('btn_change_reschedule_time'),
                            onPressed: _confirmedShopTimezone == null ? null : _pickTimeOnly,
                            icon: const Icon(Icons.access_time_outlined, size: 14),
                            label: const Text('Change Time'),
                            style: TextButton.styleFrom(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                              visualDensity: VisualDensity.compact,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),

              // Error display banner
              if (_errorMessage != null) ...[
                AppSpacing.gapVerticalSm,
                Container(
                  padding: AppSpacing.paddingAllSm,
                  decoration: BoxDecoration(
                    color: AppColors.errorContainer.withValues(alpha: 0.35),
                    borderRadius: AppRadius.borderMedium,
                    border: Border.all(color: AppColors.error),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.error_outline, size: 16, color: AppColors.error),
                      AppSpacing.gapHorizontalXs,
                      Expanded(
                        child: Text(
                          _errorMessage!,
                          style: AppTypography.caption(AppColors.error).copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],

              AppSpacing.gapVerticalSm,

              // Preservation Guarantee Banner
              Container(
                key: const Key('banner_reschedule_preservation'),
                padding: AppSpacing.paddingAllSm,
                decoration: BoxDecoration(
                  color: AppColors.surfaceVariant,
                  borderRadius: AppRadius.borderMedium,
                  border: Border.all(color: AppColors.border),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(Icons.verified_outlined, size: 16, color: AppColors.secondary),
                    AppSpacing.gapHorizontalXs,
                    Expanded(
                      child: Text(
                        'Your booking ID (${widget.booking.id}), token (${widget.booking.token}), services (${widget.booking.serviceName}), and price (${widget.booking.finalPriceFormatted}) will be preserved without change.',
                        style: AppTypography.caption(AppColors.textSecondary).copyWith(height: 1.3),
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
        GlamOutlinedButton(
          label: 'Keep Current Slot',
          isFullWidth: false,
          onPressed: _isSubmitting ? null : () => Navigator.of(context).pop(),
        ),
        GlamPrimaryButton(
          key: const Key('btn_confirm_reschedule'),
          label: _isSubmitting ? 'Rescheduling...' : 'Confirm Reschedule',
          isFullWidth: false,
          icon: _isSubmitting
              ? null
              : const Icon(Icons.check, size: 16),
          onPressed: (_isSubmitting || _confirmedShopTimezone == null) ? null : _submitReschedule,
        ),
      ],
    );
  }
}
