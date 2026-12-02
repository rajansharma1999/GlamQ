-- ==============================================================================
-- Migration: 20261113000000_rescheduling_approval_invalidation_and_past_appointment_guard.sql
-- Description: Point 6 Customer Rescheduling Corrective Implementation:
--   1. Replaces public.reschedule_customer_booking with surgical enhancements.
--   2. Adds Guard 1: Original appointment must not have already started or elapsed
--      (v_booking.scheduled_time <= now() is rejected).
--   3. Preserves Guard 2: New appointment time must be strictly in the future
--      (p_new_scheduled_time <= now() is rejected).
--   4. Atomically invalidates previous shop-owner approval upon rescheduling:
--      sets booking_status = 'pending' and approved_at = NULL.
--   5. Preserves all 11 concurrency locks and schedule integrity checks:
--      - Tier 1: shops FOR UPDATE
--      - Timezone confirmation guard (v_shop.timezone_confirmed)
--      - Operating hours confirmation guard (v_shop.operating_hours_confirmed)
--      - Tier 2: bookings FOR UPDATE
--      - Ownership & authorization guard (customer OR shop owner)
--      - Lifecycle guard (pending/confirmed, queue_status = notCheckedIn)
--      - Date-specific schedule override / full-day closure validation
--      - Standard weekly operating hours window validation
--      - Intraday blocked intervals collision guard (tstzrange &&)
--      - Tier 3: shop_resources FOR UPDATE in ASC order
--      - Tier 4: GiST resource allocation range shift with exclusion constraint
--   6. Enforces single authoritative transaction and return payload with timezone metadata.
-- ==============================================================================

CREATE OR REPLACE FUNCTION public.reschedule_customer_booking(
    p_booking_id TEXT,
    p_new_scheduled_time TIMESTAMPTZ
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
    v_caller_id UUID;
    v_shop_id TEXT;
    v_shop RECORD;
    v_booking RECORD;
    v_updated_booking RECORD;
    v_result JSONB;
    v_alloc RECORD;
    v_new_queue_date DATE;
    v_duration_interval INTERVAL;
    v_new_item_start TIMESTAMPTZ;
    v_new_item_end TIMESTAMPTZ;
    v_blocked_reason TEXT;

    -- Schedule Override and Operating Hours evaluation
    v_new_local_start TIMESTAMP;
    v_new_start_time TIME;
    v_new_local_end TIMESTAMP;
    v_new_end_time TIME;
    v_new_end_date DATE;
    v_override RECORD;
    v_regular_hours RECORD;
    v_day_of_week INT;
BEGIN
    v_caller_id := (SELECT auth.uid());
    IF v_caller_id IS NULL THEN
        RAISE EXCEPTION 'Authentication required.';
    END IF;

    IF p_new_scheduled_time IS NULL THEN
        RAISE EXCEPTION 'New scheduled time is required.';
    END IF;

    -- Guard 2: New appointment must be strictly in the future
    IF p_new_scheduled_time <= now() THEN
        RAISE EXCEPTION 'New appointment time must be strictly in the future.';
    END IF;

    -- Lookup shop_id
    SELECT shop_id INTO v_shop_id FROM public.bookings WHERE id = p_booking_id;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Booking % not found.', p_booking_id;
    END IF;

    -- Tier 1 Lock: Shop
    SELECT * INTO v_shop FROM public.shops WHERE id = v_shop_id FOR UPDATE;

    -- Timezone Confirmation Guard
    IF NOT v_shop.timezone_confirmed THEN
        RAISE EXCEPTION 'Shop timezone has not been confirmed by the owner. Rescheduling is disabled until the shop owner verifies the timezone.';
    END IF;

    -- Operating Hours Confirmation Guard
    IF NOT v_shop.operating_hours_confirmed THEN
        RAISE EXCEPTION 'Business operating hours have not been confirmed by the owner. Rescheduling is disabled until the weekly schedule is verified.';
    END IF;

    -- Tier 2 Lock: Booking
    SELECT * INTO v_booking FROM public.bookings WHERE id = p_booking_id FOR UPDATE;
    IF NOT FOUND OR v_booking.shop_id != v_shop_id THEN
        RAISE EXCEPTION 'Booking % was modified concurrently.', p_booking_id;
    END IF;

    -- Ownership Guard: Customer owns booking OR shop owner owns shop
    IF NOT (
        (v_booking.customer_id IS NOT NULL AND v_booking.customer_id = v_caller_id)
        OR (v_shop.owner_id IS NOT NULL AND v_shop.owner_id = v_caller_id)
    ) THEN
        RAISE EXCEPTION 'Unauthorized: You do not have permission to reschedule this booking.';
    END IF;

    -- Lifecycle Guard: canReschedule is true only when:
    -- pending (awaiting shop acceptance) OR confirmed with queue_status = notCheckedIn
    IF v_booking.booking_status NOT IN ('pending', 'confirmed') OR v_booking.queue_status != 'notCheckedIn' THEN
        RAISE EXCEPTION 'Booking cannot be rescheduled in status % (queue: %).', v_booking.booking_status, v_booking.queue_status;
    END IF;

    -- Guard 1: Original appointment must not have already started or elapsed
    IF v_booking.scheduled_time <= now() THEN
        RAISE EXCEPTION 'Cannot reschedule an appointment that has already started or elapsed.';
    END IF;

    -- Shop-local appointment time resolution for new appointment
    v_new_local_start := (p_new_scheduled_time AT TIME ZONE v_shop.timezone);
    v_new_queue_date := v_new_local_start::date;
    v_new_start_time := v_new_local_start::time;

    v_new_local_end := v_new_local_start + (v_booking.service_duration_minutes || ' minutes')::interval;
    v_new_end_time := v_new_local_end::time;
    v_new_end_date := v_new_local_end::date;

    -- Special Operating Hours & Schedule Override Guard on new appointment date
    SELECT is_closed, opening_time, closing_time, reason
    INTO v_override
    FROM public.shop_schedule_overrides
    WHERE shop_id = v_shop_id
      AND override_date = v_new_queue_date;

    IF FOUND THEN
        IF v_override.is_closed = true THEN
            IF v_override.reason IS NOT NULL AND trim(v_override.reason) != '' THEN
                RAISE EXCEPTION 'The business is closed on this date (%): Please choose another date.', v_override.reason;
            ELSE
                RAISE EXCEPTION 'Business is closed on % (schedule override). Please choose another date.', v_new_queue_date;
            END IF;
        ELSE
            -- Special opening/closing hours check
            IF v_new_start_time < v_override.opening_time THEN
                RAISE EXCEPTION 'The business opens at % on this date (special hours). Please choose a time within operating hours.', to_char(v_override.opening_time, 'HH24:MI');
            END IF;
            IF v_new_end_date > v_new_queue_date OR v_new_end_time > v_override.closing_time THEN
                RAISE EXCEPTION 'Booking duration (% minutes) extends past business closing time (% on this date). Please choose an earlier time.', v_booking.service_duration_minutes, to_char(v_override.closing_time, 'HH24:MI');
            END IF;
        END IF;
    ELSE
        -- Fallback to standard weekly operating hours
        v_day_of_week := EXTRACT(DOW FROM v_new_queue_date)::int;

        SELECT is_closed, opening_time, closing_time
        INTO v_regular_hours
        FROM public.shop_operating_hours
        WHERE shop_id = v_shop_id
          AND day_of_week = v_day_of_week;

        IF NOT FOUND THEN
            RAISE EXCEPTION 'Business operating schedule is incomplete for day %. Bookings are disabled until the full schedule is configured.', v_day_of_week;
        END IF;

        IF v_regular_hours.is_closed = true THEN
            RAISE EXCEPTION 'This business is closed on this day. Please choose another date.';
        END IF;
        IF v_new_start_time < v_regular_hours.opening_time THEN
            RAISE EXCEPTION 'This business opens at % on this day. Please choose a time within operating hours.', to_char(v_regular_hours.opening_time, 'HH24:MI');
        END IF;
        IF v_new_end_date > v_new_queue_date OR v_new_end_time > v_regular_hours.closing_time THEN
            RAISE EXCEPTION 'Booking duration (% minutes) extends past business closing time (%). Please choose an earlier time.', v_booking.service_duration_minutes, to_char(v_regular_hours.closing_time, 'HH24:MI');
        END IF;
    END IF;

    -- Intraday Blocked Interval Guard on new appointment window
    SELECT reason INTO v_blocked_reason
    FROM public.shop_blocked_intervals
    WHERE shop_id = v_shop_id
      AND blocked_range && tstzrange(p_new_scheduled_time, p_new_scheduled_time + (v_booking.service_duration_minutes || ' minutes')::interval, '[)')
    LIMIT 1;

    IF FOUND THEN
        IF v_blocked_reason IS NOT NULL AND trim(v_blocked_reason) != '' THEN
            RAISE EXCEPTION 'Selected slot is blocked by the business: %. Please choose another time.', v_blocked_reason;
        ELSE
            RAISE EXCEPTION 'Selected slot is blocked by the business. Please choose another time.';
        END IF;
    END IF;

    -- Tier 3: Lock parent shop_resources in ASC order to eliminate deadlock
    PERFORM 1
    FROM public.shop_resources sr
    WHERE sr.id IN (
        SELECT DISTINCT bar.resource_id
        FROM public.booking_assigned_resources bar
        WHERE bar.booking_id = p_booking_id AND bar.allocation_status = 'active'
    )
    ORDER BY sr.id ASC
    FOR UPDATE;

    -- Tier 4: Shift Resource Allocations atomically
    UPDATE public.booking_assigned_resources
    SET allocation_status = 'rescheduling'
    WHERE booking_id = p_booking_id AND allocation_status = 'active';

    FOR v_alloc IN
        SELECT * FROM public.booking_assigned_resources
        WHERE booking_id = p_booking_id AND allocation_status = 'rescheduling'
        ORDER BY lower(allocated_range) ASC
    LOOP
        v_duration_interval := upper(v_alloc.allocated_range) - lower(v_alloc.allocated_range);
        v_new_item_start := p_new_scheduled_time + (lower(v_alloc.allocated_range) - v_booking.scheduled_time);
        v_new_item_end := v_new_item_start + v_duration_interval;

        UPDATE public.booking_assigned_resources
        SET
            allocated_range = tstzrange(v_new_item_start, v_new_item_end, '[)'),
            allocation_status = 'active',
            updated_at = now()
        WHERE id = v_alloc.id;
    END LOOP;

    -- Recompute queue_date in shop timezone
    v_new_queue_date := (p_new_scheduled_time AT TIME ZONE v_shop.timezone)::date;

    -- Update booking timestamp and atomically invalidate approval (GlamQ Rule 2 & 3)
    UPDATE public.bookings
    SET
        scheduled_time = p_new_scheduled_time,
        queue_date = v_new_queue_date,
        booking_status = 'pending',
        approved_at = NULL,
        updated_at = now()
    WHERE id = p_booking_id
    RETURNING * INTO v_updated_booking;

    SELECT jsonb_build_object(
        'booking', to_jsonb(v_updated_booking) || jsonb_build_object(
            'timezone', v_shop.timezone,
            'timezone_confirmed', v_shop.timezone_confirmed,
            'shop_name', v_shop.name,
            'shop_address', v_shop.address
        ),
        'items', COALESCE(
            (SELECT jsonb_agg(to_jsonb(bsi))
             FROM public.booking_service_items bsi
             WHERE bsi.booking_id = v_updated_booking.id),
            '[]'::jsonb
        )
    ) INTO v_result;

    RETURN v_result;
END;
$$;

REVOKE ALL ON FUNCTION public.reschedule_customer_booking(TEXT, TIMESTAMPTZ) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.reschedule_customer_booking(TEXT, TIMESTAMPTZ) TO authenticated;

