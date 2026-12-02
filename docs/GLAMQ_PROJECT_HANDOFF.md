# GlamQ Project Handoff & State Assessment

**Date**: 2026-10-23  
**Current Branch**: `main`  
**Workspace**: `C:\Users\Rajan Sharma\Projects\Flutter App\GlamQ`  
**Quality Status**: `flutter analyze` reports 0 issues; `flutter test` reports all 245 tests passed (including 7 dedicated Feature 5 regression tests in `test/feature_5_appointment_selection_test.dart`).  
**Working Tree State**: **Not clean** (25 modified tracked files and 24 untracked files preserved).

---

## 1. Git & Working Tree Status

### Modified Files (Tracked — 25 files)
- `docs/ARCHITECTURE.md`
- `lib/app/router.dart`
- `lib/core/services/supabase_service.dart`
- `lib/features/auth/presentation/controllers/auth_controller.dart`
- `lib/features/auth/presentation/screens/auth_screen.dart`
- `lib/features/customer/data/repositories/supabase_customer_catalog_repository.dart`
- `lib/features/customer/domain/models/customer_cart.dart`
- `lib/features/customer/presentation/providers/customer_cart_provider.dart`
- `lib/features/customer/presentation/screens/customer_bookings_screen.dart`
- `lib/features/customer/presentation/screens/customer_explore_screen.dart`
- `lib/features/customer/presentation/screens/customer_home_screen.dart`
- `lib/features/customer/presentation/screens/customer_profile_screen.dart`
- `lib/features/customer/presentation/widgets/shop_services_modal.dart`
- `lib/features/shop_owner/domain/models/shop_booking.dart`
- `lib/features/shop_owner/domain/models/shop_earnings.dart`
- `lib/features/shop_owner/presentation/providers/shop_owner_provider.dart`
- `lib/features/shop_owner/presentation/screens/shop_owner_bookings_screen.dart`
- `lib/features/shop_owner/presentation/screens/shop_owner_dashboard_screen.dart`
- `lib/features/shop_owner/presentation/screens/shop_owner_earnings_screen.dart`
- `lib/shared/widgets/glam_brand_header.dart`
- `test/auth_test.dart`
- `test/customer_booking_persistence_test.dart`
- `test/customer_cart_multi_service_test.dart`
- `test/customer_catalog_test.dart`
- `test/shop_owner_test.dart`

### Untracked Files (24 files)
- **Documentation**:
  - `docs/GLAMQ_PROJECT_HANDOFF.md`
  - `docs/GLAMQ_REWARDS_AND_CANCELLATION_DESIGN.md`
- **Customer persistence & account feature files (17 files)**:
  - `lib/features/customer/domain/models/customer_address.dart`
  - `lib/features/customer/domain/models/customer_notification_preferences.dart`
  - `lib/features/customer/domain/repositories/customer_address_repository.dart`
  - `lib/features/customer/domain/repositories/customer_notification_preferences_repository.dart`
  - `lib/features/customer/domain/repositories/customer_saved_shops_repository.dart`
  - `lib/features/customer/data/repositories/supabase_customer_address_repository.dart`
  - `lib/features/customer/data/repositories/supabase_customer_notification_preferences_repository.dart`
  - `lib/features/customer/data/repositories/supabase_customer_saved_shops_repository.dart`
  - `lib/features/customer/presentation/providers/customer_address_provider.dart`
  - `lib/features/customer/presentation/providers/customer_notification_preferences_provider.dart`
  - `lib/features/customer/presentation/providers/customer_saved_shops_provider.dart`
  - `lib/features/customer/presentation/screens/customer_addresses_screen.dart`
  - `lib/features/customer/presentation/screens/customer_edit_profile_screen.dart`
  - `lib/features/customer/presentation/screens/customer_help_screen.dart`
  - `lib/features/customer/presentation/screens/customer_notifications_screen.dart`
  - `lib/features/customer/presentation/screens/customer_saved_shops_screen.dart`
  - `lib/features/customer/presentation/screens/customer_security_screen.dart`
- **Database Migrations & Tests (3 files)**:
  - `supabase/migrations/20261019000000_customer_account_persistence.sql`
  - `supabase/migrations/20261019000001_customer_persistence_privileges_and_concurrency.sql`
  - `supabase/tests/database/customer_persistence_test.sql`
- **Unit/Widget Tests (2 files)**:
  - `test/customer_profile_test.dart`
  - `test/feature_5_appointment_selection_test.dart`

---

## 2. Cancellation Implementation Audit

### Implemented
1. **Domain Model & Types**:
   - `lib/features/shop_owner/domain/models/shop_booking.dart`:
     - Enums: `BookingLifecycleStatus` (`pending`, `confirmed`, `completed`, `cancelled`), `BookingCancellationParty` (`none`, `customer`, `shopOwner`).
     - Fields: `cancellationReason`, `cancelledBy`, `cancellationFeePaise`, `cancellationFeeEligible`, `platformFeePaise`.
     - Method `canCancel`: returns `true` if not `completed` and not `cancelled`.
2. **Constants**:
   - `lib/core/constants/app_constants.dart`: `initialCancellationFee = 2.0` (₹2 fallback).
3. **Domain Contract**:
   - `lib/features/booking/domain/repositories/booking_repository.dart`: `cancelBooking({required String bookingId, required BookingCancellationParty cancelledBy, String? reason})`.
4. **Backend Database RPCs & Security**:
   - `supabase/migrations/20261011000001_booking_security_hardening.sql`:
     - Function `public.cancel_customer_booking(p_booking_id TEXT, p_reason TEXT)`:
       - Uses `SELECT ... FOR UPDATE` row lock.
       - Validates ownership (`auth.uid() = customer_id`).
       - Enforces status in `('pending', 'confirmed')` and rejects cancellation if `inService` or `completed`.
       - Current code sets: ₹2 (`cancellation_fee_paise = 200`, `cancellation_fee_eligible = true`) if booking was `confirmed`; ₹0 if `pending`.
       - Sets `platform_fee_paise = 0`.
       - *Note on Revised Design (Version 5.1.0)*: Fee eligibility is strictly separated from fee amount recording. Under the revised policy preference, **recording the cancellation fee amount (`cancellation_fee_paise`) is deferred** until an approved collection mechanism exists. Meeting eligibility conditions does not create customer debt, negative balances, or carry-forward.
     - Function `public.cancel_shop_booking(p_booking_id TEXT, p_reason TEXT)`:
       - Validates shop ownership (`owner_id = auth.uid()`).
       - Charges ₹0 customer cancellation fee and ₹0 platform fee.
5. **Data Layer**:
   - `lib/features/booking/data/datasources/booking_remote_data_source.dart`: `updateBookingStatus` maps to `cancel_customer_booking` or `cancel_shop_booking`.
   - `lib/features/booking/data/repositories/supabase_booking_repository.dart`: implements `cancelBooking`.
   - `lib/features/booking/data/repositories/mock_booking_repository.dart`: in-memory implementation.
6. **Presentation Layer**:
   - `lib/features/customer/presentation/screens/customer_bookings_screen.dart`: `_showCancelDialog` displays fee disclosure (₹2 if confirmed, ₹0 if pending) and executes cancellation.
   - `lib/features/shop_owner/presentation/screens/shop_owner_bookings_screen.dart`: Cancelled tab, shop decline/cancel dialog with reason entry.
   - `lib/features/shop_owner/presentation/screens/shop_owner_earnings_screen.dart`: Displays retained platform cancellation fees vs net shop earnings.

### Missing / Partially Implemented in Cancellation
- **Time-based cancellation policy**: There is no time cut-off window in active SQL or Dart code. Fee is strictly based on `confirmed` vs `pending`. Dynamic window formula $W = \min(60, 5 \times \lfloor L / 10 \rfloor)$ is purely a candidate for review and is strictly inactive.
- **Prepaid refund integration**: `PaymentSettlementStatus.refunded` exists as an enum, but online payment gateway refund triggers (Razorpay Route) are not yet integrated into the cancellation RPCs.

---

## 3. Referral & Glampoints Audit

### Status: Not Implemented (Missing)
- **Zero references in repository**: Grep for `glampoint`, `referral`, and loyalty points returns 0 results across `lib/` and `supabase/`.
- **Missing components**:
  - No database tables or migrations for referral codes, referral tracking, or Glampoints balance/ledger.
  - No domain models (`GlampointBalance`, `ReferralCode`, `PointsTransaction`).
  - No repositories, providers, or UI screens (e.g., "Refer & Earn", points balance card, points redemption during checkout).

---

## 4. Smallest Safe Next Steps

1. **Cancellation-Policy Review Step**:
   - Review business rules for cancellation: Confirm whether the current policy (₹2 for confirmed customer cancellations, ₹0 for pending or shop-initiated cancellations) meets product expectations, or whether time-window rules (Formula 2 candidate) should be formally approved.
   - Keep current database migrations intact; do not edit database or code yet.
2. **Glampoints / Referral Step**:
   - Finalize the design specification (in `docs/`) for the Glampoints & Referral system before writing any Dart or SQL code.
   - Define:
     - Referral code format and attribution rules (prevent self-referrals).
     - Point earning events (e.g., upon completing first booking).
     - Point redemption conversion (10 GP = ₹1) and voluntary opt-in UI.

---

## 5. Design Review Progress (Current Milestone)
- **Detailed Design Document Revised**: [`docs/GLAMQ_REWARDS_AND_CANCELLATION_DESIGN.md`](file:///c:/Users/Rajan%20Sharma/Projects/Flutter%20App/GlamQ/docs/GLAMQ_REWARDS_AND_CANCELLATION_DESIGN.md) (Updated to Version 5.2.0: Final Unapproved-Assumptions Cleanup & Policy Consistency).
- **Current Milestone Status**: Requirements and Architecture Review Complete (**DRAFT FOR REVIEW — NOT APPROVED FOR IMPLEMENTATION**).
- **Key Elements Evaluated & Clarified in Latest Revision**:
  1. **Critical Consistency Correction (Fee Eligibility $\ne$ Fee Recording)**: Strictly separated cancellation eligibility from fee amount recording and fee collection. Fee amount recording (`cancellation_fee_paise`) is **deferred** until an approved collection mechanism exists; meeting eligibility conditions does not create a customer debt, negative balance, or automatic carry-forward to future bookings.
  2. **Pay-at-Shop Lifecycle & Failure Handling**: Compared 4 models (Option A digital payment, Option B 80 GP, Option C later digital, Option D shop collection). Fully documented payment failure (immediate slot release, zero debt), retries, and voluntary GP opt-in (explicit consent required every time; no auto-apply). Labeled the 5–10 minute temporary slot hold as an **illustrative technical option** requiring product-owner confirmation. Clarified that delayed-payment refunds depend on the selected provider's supported capabilities, verified integration behavior, and terms.
  3. **Glampoints Financial Cost Caveat**: Clarified that while GP redemption avoids third-party gateway fees, it carries a potential promotional, reward, or reimbursement cost to GlamQ; it does not have zero financial cost to the platform.
  4. **Cancellation Formula 2 Candidate**: Evaluated $W = \min(60, 5 \times \lfloor L / 10 \rfloor)$ across 13 lead-time points; strictly inactive pending product-owner approval.
  5. **Refund Proposals Pending Approval**: Evaluated the proposal to refund the ₹8 convenience fee on late customer cancellations while retaining only ₹2 cancellation fee. Labeled proposed 100% refunds for shop cancellations and declined shop-initiated changes as **proposals pending product-owner approval**. Separated customer refunds from payment provider processing costs; confirmed that no generic processing fee percentage is verified for GlamQ without provider-specific evidence.
  6. **Glampoints Redemption Scope & Net Subtotal**: Compared 20%, 30%, and 50% service redemption caps on base service price (excluding fees/taxes). Clarified that shop-funded discounts apply first and the cap applies strictly to the net service subtotal. Explicitly documented that platform funding models and financial exposure are unverified.
  7. **Rescheduling Fairness & Safeguards**: Evaluated safeguards against fee-window evasion; addressed shop-initiated changes, salon delays, customer exceptions, and fairness; no safeguard activated.
  8. **No-Show Policy & Non-Proof Rule**: Evaluated 15-minute arrival grace period; documented arrival verification, salon delay protection, and owner authorization; explicitly clarified that blocked self-service cancellation at start time does not prove a no-show. Labeled the proposed 24-hour dispute channel as **unapproved**, with dispute procedures and support coverage unresolved.
- **Application Code & Database Status**: Untouched regarding financial/cancellation rules. Zero migrations applied; zero backend financial logic modified.

---

## 6. Safe UI-Only Enhancement: Booking Confirmation Dialog (2026-10-23)
- **Goal**: Resolve the faded/dim confirmation dialog after customer checkout so users clearly understand that their booking succeeded, see all relevant appointment details with high contrast, and navigate smoothly to their bookings.
- **Root Cause of Faded Appearance**: The cancellation policy disclosure was styled with `AppColors.textDisabled` (insufficient contrast ~1.9:1), the dialog lacked a dedicated details container, and standard text buttons lacked hierarchy.
- **Implemented Changes (`lib/features/customer/presentation/widgets/shop_services_modal.dart`)**:
  - Extracted `GlamBookingConfirmationDialog` as a dedicated, testable widget.
  - Clear heading: `'Booking Confirmed!'` accompanied by a 52px success check icon in `AppColors.successContainer`.
  - High-Contrast Booking Details Card (`AppColors.surfaceVariant` with `AppColors.border`):
    - Token highlighted in a primary container (`#Q-...`) alongside a green `Confirmed` status chip (`GlamStatusVariant.success`).
    - Service name with `Icons.content_cut_outlined`.
    - Scheduled date/time formatted (`DD/MM/YYYY • H:MM AM/PM`) with `Icons.calendar_today_outlined`.
    - Service duration in minutes with `Icons.timer_outlined`.
    - Total price (`finalPriceFormatted`) with bold typography.
    - Assigned stylist name displayed only when available.
  - Cancellation Policy Disclosure Banner: Replaced faded disabled text with an informative callout box with `Icons.info_outline`, bold header, and readable secondary text.
  - Prominent Action Buttons:
    - Primary CTA: `GlamPrimaryButton` ('Go to My Bookings' with forward arrow) navigating to `/customer/bookings`.
    - Secondary CTA: `GlamOutlinedButton` ('Dismiss').
  - Responsive & Overflow Safe: Constrained width (max 440px), internal `SingleChildScrollView`, and text truncation ellipsis ensure zero layout overflows on compact 360x640 mobile viewports through large desktop screens.
- **Verification**:
  - Added 2 new focused widget tests in `test/customer_cart_multi_service_test.dart` verifying high-contrast elements, real values, button callbacks, and 360x640 mobile screen responsive layout.
  - All 25 multi-service tests in `test/customer_cart_multi_service_test.dart` passed.
  - `flutter analyze` reported 0 issues.
  - Full test suite (`flutter test`) verified: all 238 tests passed.

---

## 7. Feature 5 Implementation: Customer Appointment Date & Time Selection (2026-10-23)
- **Goal**: Enable customers to choose an explicit appointment date and time before booking confirmation, validate that past times are blocked and an explicit choice is required, persist the exact selection across the entire booking creation flow without defaulting, and display the saved selection identically to both the customer and the shop owner.
- **Key Changes Implemented**:
  1. **Domain Model & Formatting Consistency**:
     - `ShopBooking.scheduledDateTimeFormatted` (`lib/features/shop_owner/domain/models/shop_booking.dart`): Added a unified getter formatting `DD/MM/YYYY • H:MM AM/PM` (e.g., `25/11/2026 • 2:30 PM`) using local 12-hour AM/PM with padded zeroes, guaranteeing identical string rendering across all customer and owner views.
     - `CustomerCart.scheduledDateTimeFormatted` (`lib/features/customer/domain/models/customer_cart.dart`): Added matching formatted string getter and added `bool clearScheduledTime = false` in `copyWith` so `setScheduledTime(null)` resets cleanly without being swallowed.
  2. **Cart Notifier & Validation Enforcement (`lib/features/customer/presentation/providers/customer_cart_provider.dart`)**:
     - Removed the silent `now + 1 hour` default fallback from both `checkoutAsync()` and `checkout()`.
     - Added strict validation: throws `ServerFailure('Please select an appointment date and time before confirming your booking.')` if unselected.
     - Added past-date validation: throws `ServerFailure('Selected appointment time is in the past. Please select an upcoming time.')` if in the past.
  3. **Customer Booking UI (`lib/features/customer/presentation/widgets/shop_services_modal.dart`)**:
     - Added `_AppointmentDateTimeCard` in the Cart Summary view between Selected Services and Price Breakdown.
     - When unselected: Prompts customer with a clear message and a prominent `Select Date & Time` button (`btn_select_appointment_datetime`).
     - Integrated Flutter's native `showDatePicker` (today up to +90 days) and `showTimePicker`.
     - Validates selection: rejects past times with immediate SnackBar error message.
     - When selected: High-contrast card with `Confirmed` chip, calendar icon, and formatted date/time (`text_selected_appointment_datetime`), with `Change`, `Change Date`, and `Change Time` actions.
     - Tapping `Confirm Booking` validates that `cart.scheduledTime != null` and displays a SnackBar if unselected.
  4. **Shop Owner Presentation (`lib/features/shop_owner/presentation/screens/shop_owner_bookings_screen.dart`)**:
     - Replaced partial hour:minute rendering with `booking.scheduledDateTimeFormatted` and `Icons.calendar_today_outlined` on booking cards across all 5 status tabs.
     - Wrapped the date/time and stylist text in `Expanded`/`Flexible` with `TextOverflow.ellipsis` to ensure zero horizontal RenderFlex overflows on narrow/mobile viewports.
  5. **Customer Bookings Presentation (`lib/features/customer/presentation/screens/customer_bookings_screen.dart`)**:
     - Replaced hardcoded `'Today • '` with `booking.scheduledDateTimeFormatted`.
- **Automated Regression Testing**:
  - Created dedicated test suite: `test/feature_5_appointment_selection_test.dart` (7 tests covering state update, validation, rejection of past times, repository persistence, multi-service calculations, UI prompt & blocking, and shop owner view).
  - Updated `test/customer_booking_persistence_test.dart` (all 29 tests passing).
  - Updated `test/customer_cart_multi_service_test.dart` (all 25 tests passing).
  - Verified `test/shop_owner_test.dart` (all 21 tests passing).
  - Executed full project test suite `flutter test`: **all 245 tests passed**.
  - Executed `flutter analyze`: **0 issues found**.

---

## 8. Feature 6 Implementation: Customer Booking Rescheduling (2026-10-24)
- **Goal**: Allow customers to request a different appointment date and time for an existing eligible booking, and ensure the updated appointment is consistently displayed to both the customer and shop owner without duplicating bookings, altering pricing or services, or modifying cancellation policies.
- **Key Changes Implemented**:
  1. **Lifecycle Eligibility Model (`lib/features/shop_owner/domain/models/shop_booking.dart`)**:
     - Added `bool get canReschedule`:
       - Eligible: `pending` (awaiting shop acceptance) or `confirmed` with `queueStatus == notCheckedIn`.
       - Ineligible: `waiting` (checked into salon queue), `inService` (in styling chair), `completed`, or `cancelled`.
  2. **Repository Contract & Architecture**:
     - `BookingRepository.rescheduleBooking({required String bookingId, required DateTime newScheduledTime})` added to `lib/features/booking/domain/repositories/booking_repository.dart`.
     - `MockBookingRepository.rescheduleBooking` (`lib/features/booking/data/repositories/mock_booking_repository.dart`):
       - Validates that `booking.canReschedule` is true and `newScheduledTime` is strictly in the future.
       - Updates existing booking in-place (`_storage[index]`) using `copyWith(scheduledTime: newScheduledTime)`.
       - Updates idempotency cache.
       - Preserves original booking ID (`id`), queue token (`token`), customer details, shop details, services list (`items`), duration, and prices (`originalPricePaise`, `finalPricePaise`).
       - Zero duplicate bookings created.
     - `SupabaseBookingRemoteDataSource.rescheduleBooking` (`lib/features/booking/data/datasources/booking_remote_data_source.dart`):
       - Prepares RPC call `_client.rpc('reschedule_customer_booking', params: {'p_booking_id': bookingId, 'p_new_scheduled_time': newScheduledTime.toIso8601String()})`.
       - Maps failures to `ServerException`.
     - `SupabaseBookingRepository.rescheduleBooking` (`lib/features/booking/data/repositories/supabase_booking_repository.dart`):
       - Maps `ServerException` to `ServerFailure` cleanly without falling back to mock behavior.
  3. **Backend Database Limitation & Blocker**:
     - Under `supabase/migrations/20261011000001_booking_security_hardening.sql`, direct table `UPDATE` is revoked on `public.bookings` for authenticated users. All state mutations require `SECURITY DEFINER` stored procedures.
     - No `reschedule_customer_booking` database RPC currently exists in the migrations.
     - In accordance with safety rules, no SQL migrations were written or executed. When called against real Supabase, the repository raises a clear `ServerFailure` informing the user of the missing database RPC rather than silently faking success.
  4. **Strict Financial and Cancellation Boundaries**:
     - Zero changes to cancellation rules, formulas, or fees (no Formula 2, no fee recording, no fee collection).
     - Zero points deducted or awarded.
     - Rescheduling is strictly an appointment timestamp update on the existing booking entity; it does NOT cancel and recreate a replacement booking.
  5. **Presentation Layer & UI**:
     - `GlamRescheduleDialog` (`lib/features/customer/presentation/widgets/glam_reschedule_dialog.dart`):
       - Side-by-side comparison of current appointment vs proposed new appointment.
       - Integrated date & time pickers (today up to +90 days).
       - Client-side validation: blocks past times, blocks identical times, and blocks empty submissions.
       - Prominent Data Preservation Guarantee banner explicitly informing customer that Booking ID, token, selected services, and pricing remain unchanged.
       - Duplicate submission prevention: disables actions and shows loading indicator while submitting.
       - Error state banner displaying backend or validation messages without closing the dialog or corrupting the booking.
     - `CustomerBookingsScreen` (`lib/features/customer/presentation/screens/customer_bookings_screen.dart`):
       - Added **Reschedule** button (`Key('btn_reschedule_${booking.id}')`) next to **Cancel Booking** when `booking.canReschedule` is true.
       - Restructured action row layout into a full-width Live Queue Status button and a secondary 2-button row (`Reschedule` + `Cancel Booking`), preventing horizontal overflow on 360px mobile viewports.
       - Updated in-memory cache via `customerBookingsProvider.notifier.updateBooking(updated)` upon confirmation.
     - `ShopOwnerNotifier.rescheduleBooking` (`lib/features/shop_owner/presentation/providers/shop_owner_provider.dart`):
       - Synchronizes the shop owner operational state so shop owner screens immediately reflect the updated appointment.
- **Automated Regression Testing**:
  - Created dedicated test suite: `test/feature_6_reschedule_test.dart` (20 tests covering lifecycle eligibility, persistence, data preservation, past-time rejection, backend error mapping, button visibility, dialog validation, duplicate prevention, and customer/owner synchronization).
  - Verified `test/customer_booking_persistence_test.dart` (all 29 tests passing).
  - Verified `test/customer_cart_multi_service_test.dart` (all 25 tests passing).
  - Verified `test/feature_5_appointment_selection_test.dart` (all 7 tests passing).
  - Verified `test/shop_owner_test.dart` and `test/shop_owner_persistence_test.dart` (all 46 tests passing).
  - Executed `flutter analyze`: **0 issues found**.

---

## 9. Original Ten-Feature Checklist Status

| # | Feature Description | Implementation Status | Notes |
|---|---|---|---|
| 1 | Home Active-Turn Bar & Token Synchronization | **Implemented & Verified** | Dynamic `#Q-...` token, real customer isolation, hides honestly when empty. |
| 2 | Bookings Screen Active-Turn Token & State | **Implemented & Verified** | Dynamic `#Q-...` token, persistent cross-reload, pull-to-refresh. |
| 3 | Location Display & Address Management | **Implemented & Verified** | Real shop address, customer address repository, graceful fallbacks. |
| 4 | Brand Header & Partner Shop Name Display | **Implemented & Verified** | `GlamBrandHeader`, shop catalog mapping, Laxmi Beauty Parlour persistence. |
| 5 | Customer Appointment Date & Time Selection | **Implemented & Verified** | Required future picker in cart, persisted through booking flow, displayed on shop owner screens. |
| 6 | Customer Booking Rescheduling | **Implemented (Client & Mock); Backend Blocker Documented** | Eligibility enforced, dialog comparison & validation, synchronization across customer and owner screens. Production database RPC pending approval. |
| 7 | Shop-Owner Slot Management / Blocking | **Partially Implemented (Mock Only)** | Mock slot blocking toggles in domain model; Supabase slot RPC pending approval. |
| 8 | Earnings & Financial Reconciliation | **Implemented & Verified** | Net shop earnings, platform fee isolation, calendar-day boundary filtering, historical paise preservation. |
| 9 | Booking Confirmation UI / Contrast Improvement | **Implemented & Verified** | `GlamBookingConfirmationDialog` high-contrast card, appointment details, direct navigation. |
| 10 | Customer Rewards / Cancellation Policies / Glampoints | **Design Specification Complete (V5.2.0); Implementation Deferred** | Strict safety boundary preserved: zero unapproved financial changes, zero migrations executed. |

---

## 10. Gate 3 — Scheduling Integrity & Five Blocker Resolution

**Date**: 2026-10-25  
**Quality Status**: `flutter analyze` reports 0 issues; `flutter test` reports all 290 tests passed across the entire project.  
**PostgreSQL Integration Validation**: 100% verified against isolated disposable PostgreSQL container (`glamq_isolated_test_postgres`) on port 54399. 11/11 SQL tests passed. Real local database (`supabase_db_glamq`) and hosted Supabase remained untouched.

### The Five Scheduling Blockers Resolved:
1. **Blocker 1 (PostgreSQL Integration Validation)**:
   - Validated migrations `20261025000000`, `20261025000001`, and `20261025000002` on clean PostgreSQL with `btree_gist`.
   - Verified GiST exclusion constraint physically prevents overlapping active intervals, half-open intervals `[start, end)` allow adjacent bookings, empty/reversed intervals rejected, invalid IANA identifiers rejected, and direct table writes revoked.
2. **Blocker 2 (Secure Shop-Owner Scheduling Configuration)**:
   - Authored follow-up migration `20261025000002_shop_owner_scheduling_configuration_rpcs.sql` providing SECURITY DEFINER RPCs: `configure_shop_resource`, `set_shop_resource_services`, `set_shop_operating_hours`, `set_shop_resource_shifts`, `set_shop_schedule_override`, and `delete_shop_schedule_override`.
   - Server-side ownership verification (`verify_shop_owner_access`), safe search_path, hierarchical locking, and deactivation guards preventing deactivation of resources/qualifications with active future bookings.
3. **Blocker 3 (Reliable IANA Timezone & DST Handling)**:
   - Added official `timezone: ^0.10.0` library with IANA tzdb initialization.
   - Handled UTC round-trips, midnight crossings, spring-forward/fall-back DST, European DST, Southern-hemisphere DST (Sydney), and non-hour offsets (Kolkata +05:30, Kathmandu +05:45, Adelaide +09:30).
   - 11 comprehensive tests in `test/scheduling_timezone_test.dart` passing.
4. **Blocker 4 (Shop Timezone Confirmation Workflow)**:
   - `public.shops` defaults to `Asia/Kolkata` with `timezone_confirmed = false`.
   - RPC `confirm_shop_timezone` enforces owner authentication and IANA validation.
   - `create_customer_booking` and `reschedule_customer_booking` block bookings for unconfirmed shops with actionable message.
   - Flutter Shop Owner Dashboard renders prominent `Action Required: Confirm Salon Timezone` banner and confirmation dialog.
5. **Blocker 5 (Safe Backfill Preview, Idempotency Parity, Concurrency)**:
   - Genuinely read-only `preview_scheduling_legacy_backfill()` aggregates eligibility and quarantine classifications with zero mutations and zero persistent locking.
   - Strict lock hierarchy `Shop ASC -> Booking ASC -> Resource ASC -> Child Records` prevents deadlocks.
   - Complete idempotency parity with legacy hash and v2 resource-aware requests.




