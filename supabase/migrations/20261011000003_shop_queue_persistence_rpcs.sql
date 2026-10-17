-- ==============================================================================
-- GlamQ Database Migration: Shop-Owner Queue Persistence & Lifecycle RPCs
-- Migration: 20261011000003_shop_queue_persistence_rpcs.sql
-- Framework: Supabase (PostgreSQL 15+)
--
-- Security Controls & Design:
-- 1. Implements atomic, server-authoritative RPC functions for shop-owner queue operations:
--    - public.check_in_queue_booking: confirmed & notCheckedIn -> waiting
--    - public.start_queue_service: confirmed & waiting -> inService
--    - public.complete_queue_service: confirmed & inService -> completed
--    - public.accept_shop_booking: pending -> confirmed
-- 2. Every RPC verifies authenticated caller identity via auth.uid().
-- 3. Row locks target booking using FOR UPDATE to prevent concurrency races.
-- 4. Verifies caller ownership of the shop (shops.owner_id = auth.uid()).
-- 5. Strict lifecycle transition guards prevent invalid mutations or cross-status jumping.
-- 6. Safe idempotency guarantees: repeated calls return current state without timestamp resetting.
-- 7. Payment rule preservation: directToShop collects upon service completion;
--    prepaid glamQCollected bookings are never overwritten as collected at the venue.
-- 8. Existing public.cancel_shop_booking RPC is reused for shop-owner cancellations.
-- 9. Explicit search_path = '' and fully qualified database objects protect against search_path hijacking.
-- 10. Execution is REVOKED from PUBLIC and anon, granted exclusively to authenticated.
-- ==============================================================================

-- 1. CHECK IN QUEUE BOOKING (notCheckedIn -> waiting)
CREATE OR REPLACE FUNCTION public.check_in_queue_booking(
    p_booking_id TEXT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
    v_caller_id UUID;
    v_booking RECORD;
    v_shop RECORD;
    v_updated_booking RECORD;
    v_result JSONB;
BEGIN
    v_caller_id := (SELECT auth.uid());
    IF v_caller_id IS NULL THEN
        RAISE EXCEPTION 'Authentication required.';
    END IF;

    -- Concurrency row lock: Prevent race conditions with concurrent status updates
    SELECT * INTO v_booking
    FROM public.bookings
    WHERE id = p_booking_id
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Booking % not found.', p_booking_id;
    END IF;

    -- Ownership Guard: Caller must own the shop for this booking
    SELECT * INTO v_shop FROM public.shops
    WHERE id = v_booking.shop_id AND owner_id IS NOT NULL AND owner_id = v_caller_id;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Unauthorized: You do not own the shop for this booking.';
    END IF;

    -- Idempotent check: If already in waiting status under confirmed booking, return current state
    IF v_booking.booking_status = 'confirmed' AND v_booking.queue_status = 'waiting' THEN
        SELECT jsonb_build_object(
            'booking', to_jsonb(v_booking),
            'items', COALESCE(
                (SELECT jsonb_agg(to_jsonb(bsi))
                 FROM public.booking_service_items bsi
                 WHERE bsi.booking_id = v_booking.id),
                '[]'::jsonb
            )
        ) INTO v_result;
        RETURN v_result;
    END IF;

    -- Lifecycle guards
    IF v_booking.booking_status != 'confirmed' THEN
        RAISE EXCEPTION 'Booking in status % cannot be checked in.', v_booking.booking_status;
    END IF;

    IF v_booking.queue_status != 'notCheckedIn' THEN
        RAISE EXCEPTION 'Booking with queue status % cannot be checked in.', v_booking.queue_status;
    END IF;

    -- Atomic transition: notCheckedIn -> waiting
    UPDATE public.bookings
    SET
        queue_status = 'waiting',
        check_in_time = COALESCE(check_in_time, now()),
        updated_at = now()
    WHERE id = p_booking_id
      AND booking_status = 'confirmed'
      AND queue_status = 'notCheckedIn'
    RETURNING * INTO v_updated_booking;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Booking % cannot be checked in because its status has changed.', p_booking_id;
    END IF;

    SELECT jsonb_build_object(
        'booking', to_jsonb(v_updated_booking),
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

-- 2. START QUEUE SERVICE (waiting -> inService)
CREATE OR REPLACE FUNCTION public.start_queue_service(
    p_booking_id TEXT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
    v_caller_id UUID;
    v_booking RECORD;
    v_shop RECORD;
    v_updated_booking RECORD;
    v_result JSONB;
BEGIN
    v_caller_id := (SELECT auth.uid());
    IF v_caller_id IS NULL THEN
        RAISE EXCEPTION 'Authentication required.';
    END IF;

    -- Concurrency row lock: Prevent race conditions
    SELECT * INTO v_booking
    FROM public.bookings
    WHERE id = p_booking_id
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Booking % not found.', p_booking_id;
    END IF;

    -- Ownership Guard: Caller must own the shop for this booking
    SELECT * INTO v_shop FROM public.shops
    WHERE id = v_booking.shop_id AND owner_id IS NOT NULL AND owner_id = v_caller_id;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Unauthorized: You do not own the shop for this booking.';
    END IF;

    -- Idempotent check: If already inService under confirmed booking, return current state
    IF v_booking.booking_status = 'confirmed' AND v_booking.queue_status = 'inService' THEN
        SELECT jsonb_build_object(
            'booking', to_jsonb(v_booking),
            'items', COALESCE(
                (SELECT jsonb_agg(to_jsonb(bsi))
                 FROM public.booking_service_items bsi
                 WHERE bsi.booking_id = v_booking.id),
                '[]'::jsonb
            )
        ) INTO v_result;
        RETURN v_result;
    END IF;

    -- Lifecycle guards
    IF v_booking.booking_status != 'confirmed' THEN
        RAISE EXCEPTION 'Booking in status % cannot start service.', v_booking.booking_status;
    END IF;

    IF v_booking.queue_status != 'waiting' THEN
        RAISE EXCEPTION 'Booking with queue status % cannot start service (customer must be in waiting queue).', v_booking.queue_status;
    END IF;

    -- Atomic transition: waiting -> inService
    UPDATE public.bookings
    SET
        queue_status = 'inService',
        service_start_time = COALESCE(service_start_time, now()),
        updated_at = now()
    WHERE id = p_booking_id
      AND booking_status = 'confirmed'
      AND queue_status = 'waiting'
    RETURNING * INTO v_updated_booking;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Booking % cannot start service because its status has changed.', p_booking_id;
    END IF;

    SELECT jsonb_build_object(
        'booking', to_jsonb(v_updated_booking),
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

-- 3. COMPLETE QUEUE SERVICE (inService -> completed)
CREATE OR REPLACE FUNCTION public.complete_queue_service(
    p_booking_id TEXT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
    v_caller_id UUID;
    v_booking RECORD;
    v_shop RECORD;
    v_updated_booking RECORD;
    v_result JSONB;
    v_new_payment_status TEXT;
    v_new_collected_paise BIGINT;
BEGIN
    v_caller_id := (SELECT auth.uid());
    IF v_caller_id IS NULL THEN
        RAISE EXCEPTION 'Authentication required.';
    END IF;

    -- Concurrency row lock: Prevent race conditions
    SELECT * INTO v_booking
    FROM public.bookings
    WHERE id = p_booking_id
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Booking % not found.', p_booking_id;
    END IF;

    -- Ownership Guard: Caller must own the shop for this booking
    SELECT * INTO v_shop FROM public.shops
    WHERE id = v_booking.shop_id AND owner_id IS NOT NULL AND owner_id = v_caller_id;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Unauthorized: You do not own the shop for this booking.';
    END IF;

    -- Idempotent check: If already completed, return existing state without duplicate mutation
    IF v_booking.booking_status = 'completed' AND v_booking.queue_status = 'completed' THEN
        SELECT jsonb_build_object(
            'booking', to_jsonb(v_booking),
            'items', COALESCE(
                (SELECT jsonb_agg(to_jsonb(bsi))
                 FROM public.booking_service_items bsi
                 WHERE bsi.booking_id = v_booking.id),
                '[]'::jsonb
            )
        ) INTO v_result;
        RETURN v_result;
    END IF;

    -- Lifecycle guards
    IF v_booking.booking_status != 'confirmed' THEN
        RAISE EXCEPTION 'Booking in status % cannot be completed.', v_booking.booking_status;
    END IF;

    IF v_booking.queue_status != 'inService' THEN
        RAISE EXCEPTION 'Booking with queue status % cannot be completed (service must be in progress).', v_booking.queue_status;
    END IF;

    -- Payment Rule:
    -- If directToShop was pending, mark collected upon service completion.
    -- If prepaid glamQCollected, preserve existing payment_status without overwriting.
    IF v_booking.payment_method = 'directToShop' AND v_booking.payment_status = 'pending' THEN
        v_new_payment_status := 'collected';
        v_new_collected_paise := v_booking.final_price_paise;
    ELSE
        v_new_payment_status := v_booking.payment_status;
        v_new_collected_paise := v_booking.collected_paise;
    END IF;

    -- Atomic transition: inService -> completed
    UPDATE public.bookings
    SET
        booking_status = 'completed',
        queue_status = 'completed',
        service_end_time = COALESCE(service_end_time, now()),
        payment_status = v_new_payment_status,
        collected_paise = v_new_collected_paise,
        updated_at = now()
    WHERE id = p_booking_id
      AND booking_status = 'confirmed'
      AND queue_status = 'inService'
    RETURNING * INTO v_updated_booking;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Booking % cannot be completed because its status has changed.', p_booking_id;
    END IF;

    SELECT jsonb_build_object(
        'booking', to_jsonb(v_updated_booking),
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

-- 4. ACCEPT SHOP BOOKING (pending -> confirmed)
CREATE OR REPLACE FUNCTION public.accept_shop_booking(
    p_booking_id TEXT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
    v_caller_id UUID;
    v_booking RECORD;
    v_shop RECORD;
    v_updated_booking RECORD;
    v_result JSONB;
BEGIN
    v_caller_id := (SELECT auth.uid());
    IF v_caller_id IS NULL THEN
        RAISE EXCEPTION 'Authentication required.';
    END IF;

    -- Concurrency row lock: Prevent race conditions
    SELECT * INTO v_booking
    FROM public.bookings
    WHERE id = p_booking_id
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Booking % not found.', p_booking_id;
    END IF;

    -- Ownership Guard: Caller must own the shop for this booking
    SELECT * INTO v_shop FROM public.shops
    WHERE id = v_booking.shop_id AND owner_id IS NOT NULL AND owner_id = v_caller_id;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Unauthorized: You do not own the shop for this booking.';
    END IF;

    -- Idempotent check: If already confirmed, return current state
    IF v_booking.booking_status = 'confirmed' THEN
        SELECT jsonb_build_object(
            'booking', to_jsonb(v_booking),
            'items', COALESCE(
                (SELECT jsonb_agg(to_jsonb(bsi))
                 FROM public.booking_service_items bsi
                 WHERE bsi.booking_id = v_booking.id),
                '[]'::jsonb
            )
        ) INTO v_result;
        RETURN v_result;
    END IF;

    -- Lifecycle guard
    IF v_booking.booking_status != 'pending' THEN
        RAISE EXCEPTION 'Booking in status % cannot be accepted.', v_booking.booking_status;
    END IF;

    -- Atomic transition: pending -> confirmed
    UPDATE public.bookings
    SET
        booking_status = 'confirmed',
        updated_at = now()
    WHERE id = p_booking_id
      AND booking_status = 'pending'
    RETURNING * INTO v_updated_booking;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Booking % cannot be accepted because its status has changed.', p_booking_id;
    END IF;

    SELECT jsonb_build_object(
        'booking', to_jsonb(v_updated_booking),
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

-- 5. FUNCTION PERMISSION GRANTS & REVOCATIONS
REVOKE ALL ON FUNCTION public.check_in_queue_booking(TEXT) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.start_queue_service(TEXT) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.complete_queue_service(TEXT) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.accept_shop_booking(TEXT) FROM PUBLIC, anon;

GRANT EXECUTE ON FUNCTION public.check_in_queue_booking(TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.start_queue_service(TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.complete_queue_service(TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.accept_shop_booking(TEXT) TO authenticated;
