import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_radius.dart';
import '../../../../app/theme/app_spacing.dart';
import '../../../../app/theme/app_typography.dart';
import '../../../../core/utils/responsive.dart';
import '../../../../shared/widgets/glam_button.dart';
import '../../../../shared/widgets/glam_card.dart';
import '../../../../shared/widgets/glam_status_chip.dart';
import '../../../customer/domain/models/shop_storefront_details.dart';
import '../providers/shop_owner_provider.dart';

class _DayScheduleState {
  final int dayOfWeek;
  final String dayName;
  bool? isOpen; // null = unselected/blank, true = open, false = closed
  TimeOfDay? openTime;
  TimeOfDay? closeTime;

  _DayScheduleState({
    required this.dayOfWeek,
    required this.dayName,
    this.isOpen,
    this.openTime,
    this.closeTime,
  });

  bool get isComplete {
    if (isOpen == null) return false;
    if (isOpen == false) return true;
    if (openTime == null || closeTime == null) return false;
    final startMinutes = openTime!.hour * 60 + openTime!.minute;
    final endMinutes = closeTime!.hour * 60 + closeTime!.minute;
    return startMinutes < endMinutes;
  }

  String? get validationError {
    if (isOpen == null) return 'Selection required (Open or Closed).';
    if (isOpen == true) {
      if (openTime == null || closeTime == null) {
        return 'Both opening and closing times are required.';
      }
      final startMinutes = openTime!.hour * 60 + openTime!.minute;
      final endMinutes = closeTime!.hour * 60 + closeTime!.minute;
      if (startMinutes >= endMinutes) {
        return 'Opening time must be strictly before closing time.';
      }
    }
    return null;
  }
}

/// Screen allowing shop owners to configure and confirm their 7-day recurring schedule.
class ShopOwnerOperatingHoursScreen extends ConsumerStatefulWidget {
  const ShopOwnerOperatingHoursScreen({super.key});

  @override
  ConsumerState<ShopOwnerOperatingHoursScreen> createState() =>
      _ShopOwnerOperatingHoursScreenState();
}

class _ShopOwnerOperatingHoursScreenState
    extends ConsumerState<ShopOwnerOperatingHoursScreen> {
  late final List<_DayScheduleState> _days;
  bool _isSaving = false;
  String? _errorMessage;

  static const List<String> _dayNames = [
    'Sunday',
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
  ];

  @override
  void initState() {
    super.initState();
    final state = ref.read(shopOwnerProvider);
    _days = List.generate(7, (i) {
      return _DayScheduleState(
        dayOfWeek: i,
        dayName: _dayNames[i],
      );
    });

    _initializeScheduleFromState(state);
  }

  void _initializeScheduleFromState(ShopOwnerState state) {
    if (state.weeklyOperatingHours.isEmpty) {
      // Case A: 0 rows in DB -> All 7 days remain blank/unselected (zero default hours)
      return;
    }

    // Populate stored hours from state (Case B or Case C)
    for (final hour in state.weeklyOperatingHours) {
      if (hour.dayOfWeek >= 0 && hour.dayOfWeek < 7) {
        final day = _days[hour.dayOfWeek];
        day.isOpen = !hour.isClosed;
        if (!hour.isClosed) {
          day.openTime = _parseTimeOfDay(hour.openingTime);
          day.closeTime = _parseTimeOfDay(hour.closingTime);
        }
      }
    }
  }

  TimeOfDay? _parseTimeOfDay(String? timeStr) {
    if (timeStr == null || timeStr.trim().isEmpty) return null;
    final parts = timeStr.trim().split(':');
    if (parts.length >= 2) {
      final hour = int.tryParse(parts[0]);
      final min = int.tryParse(parts[1]);
      if (hour != null && min != null) {
        return TimeOfDay(hour: hour, minute: min);
      }
    }
    return null;
  }

  String _formatTimeOfDay(TimeOfDay? time) {
    if (time == null) return 'Select time';
    final hour = time.hourOfPeriod == 0 ? 12 : time.hourOfPeriod;
    final minuteStr = time.minute.toString().padLeft(2, '0');
    final period = time.period == DayPeriod.am ? 'AM' : 'PM';
    return '$hour:$minuteStr $period';
  }

  String _timeOfDayToSql(TimeOfDay time) {
    final h = time.hour.toString().padLeft(2, '0');
    final m = time.minute.toString().padLeft(2, '0');
    return '$h:$m:00';
  }

  Future<void> _selectTime(
    BuildContext context,
    _DayScheduleState day,
    bool isOpening,
  ) async {
    final initial = isOpening
        ? (day.openTime ?? const TimeOfDay(hour: 9, minute: 0))
        : (day.closeTime ?? const TimeOfDay(hour: 20, minute: 0));

    final picked = await showTimePicker(
      context: context,
      initialTime: initial,
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: const ColorScheme.light(
              primary: AppColors.primary,
            ),
          ),
          child: child!,
        );
      },
    );

    if (picked != null) {
      setState(() {
        if (isOpening) {
          day.openTime = picked;
        } else {
          day.closeTime = picked;
        }
      });
    }
  }

  bool get _isAllDaysComplete {
    return _days.every((d) => d.isComplete);
  }

  Future<void> _handleConfirm() async {
    if (!_isAllDaysComplete) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('Confirm Weekly Schedule'),
          content: const Text(
            'This will publish your 7-day recurring schedule and enable customer appointment bookings. Please confirm all 7 weekdays are accurate.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Review Again'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: AppColors.textInverse,
              ),
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Confirm & Publish'),
            ),
          ],
        );
      },
    );

    if (confirmed != true) return;

    setState(() {
      _isSaving = true;
      _errorMessage = null;
    });

    try {
      final payload = _days.map((d) {
        final isClosed = d.isOpen == false;
        return {
          'day_of_week': d.dayOfWeek,
          'is_closed': isClosed,
          'opening_time': isClosed ? '00:00:00' : _timeOfDayToSql(d.openTime!),
          'closing_time': isClosed ? '00:00:00' : _timeOfDayToSql(d.closeTime!),
        };
      }).toList();

      await ref.read(shopOwnerProvider.notifier).setOperatingHours(payload);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Weekly operating hours confirmed and published!'),
            backgroundColor: AppColors.success,
          ),
        );
        context.pop();
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage =
              'Failed to save operating hours. Please verify all intervals and retry.';
          _isSaving = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(shopOwnerProvider);
    final isConfirmed = state.operatingHoursConfirmed;
    final hasExistingRows = state.weeklyOperatingHours.isNotEmpty;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: Text(
          'Weekly Operating Hours',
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
                // 1. STATUS BANNER (Case A, B, or C)
                if (isConfirmed) ...[
                  Container(
                    padding: AppSpacing.paddingAllMd,
                    decoration: BoxDecoration(
                      color: AppColors.success.withValues(alpha: 0.1),
                      borderRadius: AppRadius.borderMedium,
                      border: Border.all(
                        color: AppColors.success.withValues(alpha: 0.4),
                      ),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.check_circle_outline,
                            color: AppColors.success, size: 22),
                        AppSpacing.gapHorizontalSm,
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Active Confirmed Schedule',
                                style: AppTypography.titleSmall(
                                        AppColors.textPrimary)
                                    .copyWith(fontWeight: FontWeight.bold),
                              ),
                              AppSpacing.gapVerticalXxs,
                              Text(
                                'Your weekly hours are published and customer bookings are enabled.',
                                style: AppTypography.bodySmall(
                                    AppColors.textSecondary),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ] else if (hasExistingRows) ...[
                  // Case B: Existing rows but unconfirmed
                  Container(
                    padding: AppSpacing.paddingAllMd,
                    decoration: BoxDecoration(
                      color: AppColors.warning.withValues(alpha: 0.1),
                      borderRadius: AppRadius.borderMedium,
                      border: Border.all(
                        color: AppColors.warning.withValues(alpha: 0.5),
                      ),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.warning_amber_rounded,
                            color: AppColors.warning, size: 24),
                        AppSpacing.gapHorizontalSm,
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Unconfirmed Schedule — Review Required',
                                style: AppTypography.titleSmall(
                                        AppColors.textPrimary)
                                    .copyWith(fontWeight: FontWeight.bold),
                              ),
                              AppSpacing.gapVerticalXxs,
                              Text(
                                'Stored hours must be reviewed and explicitly confirmed for all 7 days before bookings are enabled.',
                                style: AppTypography.bodySmall(
                                    AppColors.textSecondary),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ] else ...[
                  // Case A: No existing rows & unconfirmed
                  Container(
                    padding: AppSpacing.paddingAllMd,
                    decoration: BoxDecoration(
                      color: AppColors.warning.withValues(alpha: 0.1),
                      borderRadius: AppRadius.borderMedium,
                      border: Border.all(
                        color: AppColors.warning.withValues(alpha: 0.5),
                      ),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.access_time_outlined,
                            color: AppColors.warning, size: 24),
                        AppSpacing.gapHorizontalSm,
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Operating Hours Not Confirmed',
                                style: AppTypography.titleSmall(
                                        AppColors.textPrimary)
                                    .copyWith(fontWeight: FontWeight.bold),
                              ),
                              AppSpacing.gapVerticalXxs,
                              Text(
                                'Customer bookings are paused. Please set and confirm your 7-day schedule to begin accepting appointments.',
                                style: AppTypography.bodySmall(
                                    AppColors.textSecondary),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                AppSpacing.gapVerticalMd,

                if (_errorMessage != null) ...[
                  Container(
                    padding: AppSpacing.paddingAllMd,
                    decoration: BoxDecoration(
                      color: AppColors.error.withValues(alpha: 0.1),
                      borderRadius: AppRadius.borderMedium,
                      border: Border.all(
                        color: AppColors.error.withValues(alpha: 0.4),
                      ),
                    ),
                    child: Text(
                      _errorMessage!,
                      style: AppTypography.bodySmall(AppColors.error),
                    ),
                  ),
                  AppSpacing.gapVerticalMd,
                ],

                // 2. 7 WEEKDAY CARDS
                ..._days.map((day) => _buildDayCard(day)),

                AppSpacing.gapVerticalLg,

                // 3. CONFIRM ACTION BUTTON
                GlamPrimaryButton(
                  label: _isSaving
                      ? 'Publishing Schedule...'
                      : (isConfirmed
                          ? 'Update & Confirm 7-Day Schedule'
                          : 'Confirm & Publish 7-Day Schedule'),
                  icon: _isSaving
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: AppColors.textInverse,
                          ),
                        )
                      : const Icon(Icons.check_circle_outline, size: 18),
                  onPressed:
                      (_isSaving || !_isAllDaysComplete) ? null : _handleConfirm,
                ),
                if (!_isAllDaysComplete) ...[
                  AppSpacing.gapVerticalXs,
                  Text(
                    'Complete all 7 weekdays with valid times to enable confirmation.',
                    textAlign: TextAlign.center,
                    style: AppTypography.caption(AppColors.textDisabled),
                  ),
                ],
                AppSpacing.gapVerticalLg,
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildDayCard(_DayScheduleState day) {
    final isUnset = day.isOpen == null;
    final isOpen = day.isOpen == true;
    final isClosed = day.isOpen == false;
    final error = day.validationError;

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: GlamCard(
        padding: AppSpacing.paddingAllMd,
        borderColor: error != null && !isUnset
            ? AppColors.error.withValues(alpha: 0.5)
            : null,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  day.dayName,
                  style: AppTypography.titleSmall(AppColors.textPrimary)
                      .copyWith(fontWeight: FontWeight.bold),
                ),
                // Open / Closed Segmented Buttons
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ChoiceChip(
                      label: const Text('Open'),
                      selected: isOpen,
                      onSelected: (selected) {
                        setState(() {
                          day.isOpen = selected ? true : null;
                        });
                      },
                      selectedColor:
                          AppColors.primary.withValues(alpha: 0.15),
                      labelStyle: AppTypography.caption(
                        isOpen ? AppColors.primary : AppColors.textPrimary,
                      ).copyWith(
                        fontWeight:
                            isOpen ? FontWeight.bold : FontWeight.normal,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: AppRadius.borderSmall,
                      ),
                    ),
                    AppSpacing.gapHorizontalXs,
                    ChoiceChip(
                      label: const Text('Closed'),
                      selected: isClosed,
                      onSelected: (selected) {
                        setState(() {
                          day.isOpen = selected ? false : null;
                        });
                      },
                      selectedColor:
                          AppColors.error.withValues(alpha: 0.15),
                      labelStyle: AppTypography.caption(
                        isClosed ? AppColors.error : AppColors.textPrimary,
                      ).copyWith(
                        fontWeight:
                            isClosed ? FontWeight.bold : FontWeight.normal,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: AppRadius.borderSmall,
                      ),
                    ),
                  ],
                ),
              ],
            ),
            if (isUnset) ...[
              AppSpacing.gapVerticalSm,
              Text(
                'Please select Open or Closed for this day.',
                style: AppTypography.caption(AppColors.textSecondary),
              ),
            ] else if (isOpen) ...[
              AppSpacing.gapVerticalSm,
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 10),
                        shape: RoundedRectangleBorder(
                          borderRadius: AppRadius.borderSmall,
                        ),
                      ),
                      icon: const Icon(Icons.access_time, size: 16),
                      label: Text(
                        'Opens: ${_formatTimeOfDay(day.openTime)}',
                        style: AppTypography.bodySmall(AppColors.textPrimary),
                      ),
                      onPressed: () => _selectTime(context, day, true),
                    ),
                  ),
                  AppSpacing.gapHorizontalSm,
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 10),
                        shape: RoundedRectangleBorder(
                          borderRadius: AppRadius.borderSmall,
                        ),
                      ),
                      icon: const Icon(Icons.access_time_filled, size: 16),
                      label: Text(
                        'Closes: ${_formatTimeOfDay(day.closeTime)}',
                        style: AppTypography.bodySmall(AppColors.textPrimary),
                      ),
                      onPressed: () => _selectTime(context, day, false),
                    ),
                  ),
                ],
              ),
              if (error != null) ...[
                AppSpacing.gapVerticalXs,
                Text(
                  error,
                  style: AppTypography.caption(AppColors.error),
                ),
              ],
            ] else ...[
              AppSpacing.gapVerticalXs,
              Text(
                'Marked closed for the entire day.',
                style: AppTypography.caption(AppColors.textSecondary),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

