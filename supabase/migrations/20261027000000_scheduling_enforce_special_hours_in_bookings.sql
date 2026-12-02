-- ==============================================================================
-- GlamQ Database Migration: Server-Side Special Operating Hours Enforcement
-- Migration: 20261027000000_scheduling_enforce_special_hours_in_bookings.sql
-- Status: PROSPECTIVE / UNAPPLIED (Prepared for review; DO NOT apply without approval)
--
-- Objective:
-- 1. Updates authoritative booking creation (create_customer_booking) and
--    rescheduling (reschedule_customer_booking) RPCs to enforce:
--    a) Full-day closures in shop_schedule_overrides (is_closed = true).
--    b) Date-specific special operating hours in shop_schedule_overrides (opening_time, closing_time).
--    c) Full service duration fitting within permitted opening hours interval.
--    d) Regular weekly operating hours fallback in shop_operating_hours when no override exists.
--    e) Timezone-aware date and time boundary evaluation in shop's local timezone.
--
-- Preserves:
-- - Tier 1 shop lock hierarchy and Tier 3/4 resource serialization.
-- - Idempotency and canonical request hashing.
-- - Intraday blocked intervals and GiST resource exclusion constraints.
-- ==============================================================================

-- 1. FORWARD-UPDATE: create_customer_booking with Special Hours & Operating Hours Enforcement
CREATE OR REPLACE FUNCTION public.create_customer_booking(
    p_idempotency_key TEXT,
    p_shop_id TEXT,
    p_shop_name TEXT,
    p_shop_address TEXT,
    p_customer_name TEXT,
    p_customer_phone TEXT,
    p_items JSONB, -- Array of objects: [{service_id: '...', stylist_name: '...', resource_id: '...' (optional)}]
    p_scheduled_time TIMESTAMPTZ,
    p_payment_method TEXT DEFAULT 'directToShop',
    p_stylist_name TEXT DEFAULT 'Assigned Stylist'
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
    v_caller_id UUID;
    v_existing_booking RECORD;
    v_booking_id TEXT;
    v_token TEXT;
    v_token_num INT;
    v_queue_date DATE;
    v_item JSONB;
    v_service_id TEXT;
    v_resource_id TEXT;
    v_service RECORD;
    v_total_price BIGINT := 0;
    v_total_duration INT := 0;
    v_combined_service_name TEXT := '';
    v_item_count INT;
    v_created_booking RECORD;
    v_shop RECORD;
    v_result JSONB;
    v_resolved_items JSONB := '[]'::jsonb;
    v_canonical_payload JSONB;
    v_request_hash TEXT;
    v_expected_hash TEXT;
    v_initial_booking_status TEXT;
    v_initial_payment_status TEXT;

    -- Resource assignment tracking
    v_has_any_resource_id BOOLEAN := false;
    v_has_missing_resource_id BOOLEAN := false;
    v_is_v2_request BOOLEAN := false;
    v_item_start_time TIMESTAMPTZ;
    v_item_end_time TIMESTAMPTZ;
    v_running_offset_minutes INT := 0;
    v_inserted_item_id TEXT;
    v_assigned_resource_id TEXT;
    v_blocked_reason TEXT;

    -- Schedule Override and Operating Hours evaluation
    v_shop_local_ts TIMESTAMP;
    v_appointment_start_time TIME;
    v_appointment_end_local TIMESTAMP;
    v_appointment_end_time TIME;
    v_appointment_end_date DATE;
    v_override RECORD;
    v_regular_hours RECORD;
    v_day_of_week INT;
BEGIN
    -- 1. Caller Authentication Guard
    v_caller_id := (SELECT auth.uid());
    IF v_caller_id IS NULL THEN
        RAISE EXCEPTION 'Authentication required: Anonymous callers cannot create bookings.';
    END IF;

    -- 2. Idempotency Key Validation
    IF p_idempotency_key IS NULL OR TRIM(p_idempotency_key) = '' THEN
        RAISE EXCEPTION 'Idempotency key is required.';
    END IF;
    IF LENGTH(p_idempotency_key) > 128 THEN
        RAISE EXCEPTION 'Idempotency key exceeds maximum length of 128 characters.';
    END IF;

    -- 3. Scheduled Time Validation
    IF p_scheduled_time IS NULL THEN
        RAISE EXCEPTION 'scheduled_time is required.';
    END IF;

    IF p_scheduled_time <= now() THEN
        RAISE EXCEPTION 'Appointment time must be strictly in the future.';
    END IF;

    -- 4. Payment Method Validation
    IF p_payment_method IS NULL OR p_payment_method NOT IN ('directToShop', 'glamQCollected') THEN
        RAISE EXCEPTION 'Invalid payment method: %. Supported methods are directToShop and glamQCollected.', p_payment_method;
    END IF;

    -- 5. Items Array Structure Validation
    IF p_items IS NULL OR jsonb_typeof(p_items) != 'array' THEN
        RAISE EXCEPTION 'p_items must be a non-null JSON array.';
    END IF;

    v_item_count := jsonb_array_length(p_items);
    IF v_item_count = 0 THEN
        RAISE EXCEPTION 'Cannot create a booking with an empty service list.';
    END IF;
    IF v_item_count > 20 THEN
        RAISE EXCEPTION 'Exceeded maximum allowable services per booking (maximum 20).';
    END IF;

    -- 6. Resource Assignment Contract Validation
    FOR v_item IN SELECT * FROM jsonb_array_elements(p_items) LOOP
        v_resource_id := NULLIF(TRIM(v_item->>'resource_id'), '');
        IF v_resource_id IS NOT NULL THEN
            v_has_any_resource_id := true;
        ELSE
            v_has_missing_resource_id := true;
        END IF;
    END LOOP;

    -- Mixed request rejection
    IF v_has_any_resource_id AND v_has_missing_resource_id THEN
        RAISE EXCEPTION 'Invalid resource assignment: Mixed requests are not allowed. Either provide a resource_id for every service item, or omit resource_id for auto-allocation across all items.';
    END IF;

    v_is_v2_request := v_has_any_resource_id AND NOT v_has_missing_resource_id;

    -- 7. Versioned Canonical Request Fingerprint
    IF v_is_v2_request THEN
        v_canonical_payload := jsonb_build_object(
            'v', 2,
            'shop_id', TRIM(p_shop_id),
            'customer_name', COALESCE(NULLIF(TRIM(p_customer_name), ''), 'Customer'),
            'customer_phone', regexp_replace(COALESCE(NULLIF(TRIM(p_customer_phone), ''), '+91 00000 00000'), '[\s\-]', '', 'g'),
            'stylist_name', COALESCE(NULLIF(TRIM(p_stylist_name), ''), 'Assigned Stylist'),
            'scheduled_time', to_char(p_scheduled_time AT TIME ZONE 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS"Z"'),
            'payment_method', p_payment_method,
            'items', (
                SELECT jsonb_agg(
                    jsonb_build_object(
                        'service_id', TRIM(i->>'service_id'),
                        'resource_id', TRIM(i->>'resource_id'),
                        'stylist_name', COALESCE(NULLIF(TRIM(i->>'stylist_name'), ''), NULLIF(TRIM(p_stylist_name), ''), 'Assigned Stylist')
                    )
                    ORDER BY TRIM(i->>'service_id'), TRIM(i->>'resource_id'), COALESCE(NULLIF(TRIM(i->>'stylist_name'), ''), '')
                )
                FROM jsonb_array_elements(p_items) i
            )
        );
    ELSE
        v_canonical_payload := jsonb_build_object(
            'v', 1,
            'shop_id', TRIM(p_shop_id),
            'customer_name', COALESCE(NULLIF(TRIM(p_customer_name), ''), 'Customer'),
            'customer_phone', regexp_replace(COALESCE(NULLIF(TRIM(p_customer_phone), ''), '+91 00000 00000'), '[\s\-]', '', 'g'),
            'stylist_name', COALESCE(NULLIF(TRIM(p_stylist_name), ''), 'Assigned Stylist'),
            'scheduled_time', to_char(p_scheduled_time AT TIME ZONE 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS"Z"'),
            'payment_method', p_payment_method,
            'items', (
                SELECT jsonb_agg(
                    jsonb_build_object(
                        'service_id', TRIM(i->>'service_id'),
                        'stylist_name', COALESCE(NULLIF(TRIM(i->>'stylist_name'), ''), NULLIF(TRIM(p_stylist_name), ''), 'Assigned Stylist')
                    )
                    ORDER BY TRIM(i->>'service_id'), COALESCE(NULLIF(TRIM(i->>'stylist_name'), ''), '')
                )
                FROM jsonb_array_elements(p_items) i
            )
        );
    END IF;

    v_request_hash := md5(v_canonical_payload::text);

    -- 8. Idempotency Check: Return existing booking if key already persisted
    SELECT b.* INTO v_existing_booking
    FROM public.bookings b
    WHERE b.idempotency_key = p_idempotency_key;

    IF FOUND THEN
        IF v_existing_booking.customer_id IS NULL OR v_existing_booking.customer_id != v_caller_id THEN
            RAISE EXCEPTION 'Unauthorized: Idempotency key does not belong to the authenticated caller.';
        END IF;

        IF v_existing_booking.shop_id != p_shop_id THEN
            RAISE EXCEPTION 'Idempotency conflict: Existing booking with this key was created for shop %, not %.', v_existing_booking.shop_id, p_shop_id;
        END IF;

        IF v_existing_booking.request_hash IS NOT NULL THEN
            v_expected_hash := v_existing_booking.request_hash;
        ELSE
            SELECT md5(jsonb_build_object(
                'shop_id', TRIM(v_existing_booking.shop_id),
                'customer_name', COALESCE(NULLIF(TRIM(v_existing_booking.customer_name), ''), 'Customer'),
                'customer_phone', regexp_replace(COALESCE(NULLIF(TRIM(v_existing_booking.customer_phone), ''), '+91 00000 00000'), '[\s\-]', '', 'g'),
                'stylist_name', COALESCE(NULLIF(TRIM(v_existing_booking.stylist_name), ''), 'Assigned Stylist'),
                'scheduled_time', to_char(v_existing_booking.scheduled_time AT TIME ZONE 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS"Z"'),
                'payment_method', v_existing_booking.payment_method,
                'items', COALESCE(
                    (
                        SELECT jsonb_agg(
                            jsonb_build_object(
                                'service_id', TRIM(bsi.service_id),
                                'stylist_name', COALESCE(NULLIF(TRIM(bsi.stylist_name), ''), NULLIF(TRIM(v_existing_booking.stylist_name), ''), 'Assigned Stylist')
                            )
                            ORDER BY TRIM(bsi.service_id), COALESCE(NULLIF(TRIM(bsi.stylist_name), ''), '')
                        )
                        FROM public.booking_service_items bsi
                        WHERE bsi.booking_id = v_existing_booking.id
                    ),
                    '[]'::jsonb
                )
            )::text) INTO v_expected_hash;
        END IF;

        IF v_expected_hash != v_request_hash THEN
            RAISE EXCEPTION 'Idempotency conflict: Key was already used with a different booking payload.';
        END IF;

        SELECT jsonb_build_object(
            'booking', to_jsonb(v_existing_booking),
            'items', COALESCE(
                (SELECT jsonb_agg(to_jsonb(bsi))
                 FROM public.booking_service_items bsi
                 WHERE bsi.booking_id = v_existing_booking.id),
                '[]'::jsonb
            )
        ) INTO v_result;

        RETURN v_result;
    END IF;

    -- 9. Initial Lifecycle Status
    IF p_payment_method = 'glamQCollected' THEN
        v_initial_booking_status := 'pending';
        v_initial_payment_status := 'pending';
    ELSE
        v_initial_booking_status := 'confirmed';
        v_initial_payment_status := 'pending';
    END IF;

    -- 10. Universal Lock Hierarchy Tier 1: Lock Shop Record First
    SELECT * INTO v_shop FROM public.shops WHERE id = p_shop_id FOR UPDATE;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Invalid shop: Shop % does not exist in the catalog.', p_shop_id;
    END IF;

    -- Timezone Confirmation Guard
    IF NOT v_shop.timezone_confirmed THEN
        RAISE EXCEPTION 'Shop timezone has not been confirmed by the owner. Scheduling is disabled until the shop owner verifies the timezone.';
    END IF;

    -- Shop-local appointment time resolution
    v_shop_local_ts := (p_scheduled_time AT TIME ZONE v_shop.timezone);
    v_queue_date := v_shop_local_ts::date;
    v_appointment_start_time := v_shop_local_ts::time;

    -- 11. Validate Services Against Authoritative Catalog & Compute Totals
    FOR v_item IN SELECT * FROM jsonb_array_elements(p_items) LOOP
        v_service_id := v_item->>'service_id';
        IF v_service_id IS NULL OR TRIM(v_service_id) = '' THEN
            RAISE EXCEPTION 'Malformed item: service_id is required.';
        END IF;

        SELECT id, name, price_paise, duration_minutes, category
        INTO v_service
        FROM public.services
        WHERE id = v_service_id AND shop_id = p_shop_id AND is_active = true
        FOR SHARE;

        IF NOT FOUND THEN
            RAISE EXCEPTION 'Service % does not exist, is inactive, or does not belong to shop %.', v_service_id, p_shop_id;
        END IF;

        -- If v2 explicit resource, validate that the resource exists, is active, belongs to shop, and is qualified
        IF v_is_v2_request THEN
            v_resource_id := TRIM(v_item->>'resource_id');
            IF NOT EXISTS (
                SELECT 1 FROM public.shop_resources r
                JOIN public.shop_resource_services srs ON srs.resource_id = r.id AND srs.service_id = v_service.id
                WHERE r.id = v_resource_id AND r.shop_id = p_shop_id AND r.is_active = true
            ) THEN
                RAISE EXCEPTION 'Resource % does not exist, is inactive, or is not qualified for service % in shop %.', v_resource_id, v_service.id, p_shop_id;
            END IF;
        END IF;

        v_total_price := v_total_price + v_service.price_paise;
        v_total_duration := v_total_duration + v_service.duration_minutes;

        IF v_combined_service_name = '' THEN
            v_combined_service_name := v_service.name;
        ELSE
            v_combined_service_name := v_combined_service_name || ' + ' || v_service.name;
        END IF;

        v_resolved_items := v_resolved_items || jsonb_build_object(
            'service_id', v_service.id,
            'service_name', v_service.name,
            'price_paise', v_service.price_paise,
            'duration_minutes', v_service.duration_minutes,
            'category', v_service.category,
            'stylist_name', COALESCE(NULLIF(TRIM(v_item->>'stylist_name'), ''), NULLIF(TRIM(p_stylist_name), ''), 'Assigned Stylist'),
            'resource_id', CASE WHEN v_is_v2_request THEN TRIM(v_item->>'resource_id') ELSE NULL END
        );
    END LOOP;

    -- Calculate appointment end boundaries
    v_appointment_end_local := v_shop_local_ts + (v_total_duration || ' minutes')::interval;
    v_appointment_end_time := v_appointment_end_local::time;
    v_appointment_end_date := v_appointment_end_local::date;

    -- 11.1 Special Operating Hours & Schedule Override Enforcement
    SELECT is_closed, opening_time, closing_time, reason
    INTO v_override
    FROM public.shop_schedule_overrides
    WHERE shop_id = p_shop_id
      AND override_date = v_queue_date;

    IF FOUND THEN
        IF v_override.is_closed = true THEN
            IF v_override.reason IS NOT NULL AND trim(v_override.reason) != '' THEN
                RAISE EXCEPTION 'The salon is closed on this date (%): Please choose another date.', v_override.reason;
            ELSE
                RAISE EXCEPTION 'Salon is closed on % (schedule override). Please choose another date.', v_queue_date;
            END IF;
        ELSE
            -- Special opening/closing hours check
            IF v_appointment_start_time < v_override.opening_time THEN
                RAISE EXCEPTION 'The salon opens at % on this date (special hours). Please choose a time within operating hours.', to_char(v_override.opening_time, 'HH24:MI');
            END IF;
            IF v_appointment_end_date > v_queue_date OR v_appointment_end_time > v_override.closing_time THEN
                RAISE EXCEPTION 'Appointment duration (% minutes) extends past salon closing time (% on this date). Please choose an earlier time.', v_total_duration, to_char(v_override.closing_time, 'HH24:MI');
            END IF;
        END IF;
    ELSE
        -- 11.2 Standard Weekly Operating Hours Fallback
        v_day_of_week := EXTRACT(DOW FROM v_queue_date)::int;

        SELECT is_closed, opening_time, closing_time
        INTO v_regular_hours
        FROM public.shop_operating_hours
        WHERE shop_id = p_shop_id
          AND day_of_week = v_day_of_week;

        IF FOUND THEN
            IF v_regular_hours.is_closed = true THEN
                RAISE EXCEPTION 'The salon is closed on this day. Please choose another date.';
            END IF;
            IF v_appointment_start_time < v_regular_hours.opening_time THEN
                RAISE EXCEPTION 'The salon opens at % on this day. Please choose a time within operating hours.', to_char(v_regular_hours.opening_time, 'HH24:MI');
            END IF;
            IF v_appointment_end_date > v_queue_date OR v_appointment_end_time > v_regular_hours.closing_time THEN
                RAISE EXCEPTION 'Appointment duration (% minutes) extends past salon closing time (%). Please choose an earlier time.', v_total_duration, to_char(v_regular_hours.closing_time, 'HH24:MI');
            END IF;
        END IF;
    END IF;

    -- 11.3 Intraday Blocked Interval Guard
    SELECT reason INTO v_blocked_reason
    FROM public.shop_blocked_intervals
    WHERE shop_id = p_shop_id
      AND blocked_range && tstzrange(p_scheduled_time, p_scheduled_time + (v_total_duration || ' minutes')::interval, '[)')
    LIMIT 1;

    IF FOUND THEN
        IF v_blocked_reason IS NOT NULL AND trim(v_blocked_reason) != '' THEN
            RAISE EXCEPTION 'Selected slot is blocked by the salon: %. Please choose another time.', v_blocked_reason;
        ELSE
            RAISE EXCEPTION 'Selected slot is blocked by the salon. Please choose another time.';
        END IF;
    END IF;

    -- 12. Queue-Token Generation in Authoritative Shop Timezone
    SELECT COALESCE(COUNT(*), 0) + 1
    INTO v_token_num
    FROM public.bookings
    WHERE shop_id = p_shop_id AND queue_date = v_queue_date;

    v_token := 'Q-' || LPAD(v_token_num::text, 3, '0');
    v_booking_id := 'bk-' || extract(epoch from now())::bigint || '-' || substr(md5(random()::text), 1, 6);

    -- 13. Universal Lock Hierarchy Tier 2: Insert Booking Record
    INSERT INTO public.bookings (
        id,
        idempotency_key,
        request_hash,
        shop_id,
        shop_name,
        shop_address,
        customer_id,
        customer_name,
        customer_phone,
        token,
        queue_date,
        service_name,
        service_duration_minutes,
        stylist_name,
        scheduled_time,
        booking_type,
        booking_status,
        queue_status,
        original_price_paise,
        discount_paise,
        discount_funding,
        tax_basis_paise,
        applicable_tax_paise,
        final_price_paise,
        payment_method,
        payment_status,
        collected_paise,
        refund_paise,
        cancellation_fee_paise,
        cancellation_fee_eligible,
        platform_fee_paise,
        is_mock_data
    ) VALUES (
        v_booking_id,
        p_idempotency_key,
        v_request_hash,
        p_shop_id,
        v_shop.name,
        COALESCE(p_shop_address, v_shop.address),
        v_caller_id,
        COALESCE(NULLIF(TRIM(p_customer_name), ''), 'Customer'),
        p_customer_phone,
        v_token,
        v_queue_date,
        v_combined_service_name,
        v_total_duration,
        COALESCE(NULLIF(TRIM(p_stylist_name), ''), 'Assigned Stylist'),
        p_scheduled_time,
        'appointment',
        v_initial_booking_status,
        'notCheckedIn',
        v_total_price,
        0,
        'none',
        v_total_price,
        0,
        v_total_price,
        p_payment_method,
        v_initial_payment_status,
        0,
        0,
        0,
        false,
        0,
        false
    )
    RETURNING * INTO v_created_booking;

    -- 14. Universal Lock Hierarchy Tier 3 & 4: Line Items & Resource Allocations
    IF v_is_v2_request THEN
        PERFORM 1
        FROM public.shop_resources sr
        WHERE sr.id IN (
            SELECT DISTINCT (item->>'resource_id')
            FROM jsonb_array_elements(p_items) item
        )
        ORDER BY sr.id ASC
        FOR UPDATE;
    END IF;

    FOR v_item IN SELECT * FROM jsonb_array_elements(v_resolved_items) LOOP
        v_item_start_time := p_scheduled_time + (v_running_offset_minutes || ' minutes')::interval;
        v_item_end_time := v_item_start_time + ((v_item->>'duration_minutes')::int || ' minutes')::interval;
        v_assigned_resource_id := v_item->>'resource_id';

        INSERT INTO public.booking_service_items (
            booking_id,
            service_id,
            service_name,
            price_paise,
            duration_minutes,
            category,
            stylist_name,
            resource_id
        ) VALUES (
            v_booking_id,
            v_item->>'service_id',
            v_item->>'service_name',
            (v_item->>'price_paise')::bigint,
            (v_item->>'duration_minutes')::int,
            v_item->>'category',
            v_item->>'stylist_name',
            v_assigned_resource_id
        )
        RETURNING id INTO v_inserted_item_id;

        IF v_is_v2_request AND v_assigned_resource_id IS NOT NULL THEN
            INSERT INTO public.booking_assigned_resources (
                booking_id,
                booking_item_id,
                resource_id,
                allocated_range,
                allocation_status
            ) VALUES (
                v_booking_id,
                v_inserted_item_id,
                v_assigned_resource_id,
                tstzrange(v_item_start_time, v_item_end_time, '[)'),
                'active'
            );
        END IF;

        v_running_offset_minutes := v_running_offset_minutes + (v_item->>'duration_minutes')::int;
    END LOOP;

    SELECT jsonb_build_object(
        'booking', to_jsonb(v_created_booking),
        'items', v_resolved_items
    ) INTO v_result;

    RETURN v_result;
END;
$$;

REVOKE ALL ON FUNCTION public.create_customer_booking(TEXT, TEXT, TEXT, TEXT, TEXT, TEXT, JSONB, TIMESTAMPTZ, TEXT, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.create_customer_booking(TEXT, TEXT, TEXT, TEXT, TEXT, TEXT, JSONB, TIMESTAMPTZ, TEXT, TEXT) TO authenticated;


-- 2. FORWARD-UPDATE: reschedule_customer_booking with Special Hours & Operating Hours Enforcement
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
                RAISE EXCEPTION 'The salon is closed on this date (%): Please choose another date.', v_override.reason;
            ELSE
                RAISE EXCEPTION 'Salon is closed on % (schedule override). Please choose another date.', v_new_queue_date;
            END IF;
        ELSE
            -- Special opening/closing hours check
            IF v_new_start_time < v_override.opening_time THEN
                RAISE EXCEPTION 'The salon opens at % on this date (special hours). Please choose a time within operating hours.', to_char(v_override.opening_time, 'HH24:MI');
            END IF;
            IF v_new_end_date > v_new_queue_date OR v_new_end_time > v_override.closing_time THEN
                RAISE EXCEPTION 'Appointment duration (% minutes) extends past salon closing time (% on this date). Please choose an earlier time.', v_booking.service_duration_minutes, to_char(v_override.closing_time, 'HH24:MI');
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

        IF FOUND THEN
            IF v_regular_hours.is_closed = true THEN
                RAISE EXCEPTION 'The salon is closed on this day. Please choose another date.';
            END IF;
            IF v_new_start_time < v_regular_hours.opening_time THEN
                RAISE EXCEPTION 'The salon opens at % on this day. Please choose a time within operating hours.', to_char(v_regular_hours.opening_time, 'HH24:MI');
            END IF;
            IF v_new_end_date > v_new_queue_date OR v_new_end_time > v_regular_hours.closing_time THEN
                RAISE EXCEPTION 'Appointment duration (% minutes) extends past salon closing time (%). Please choose an earlier time.', v_booking.service_duration_minutes, to_char(v_regular_hours.closing_time, 'HH24:MI');
            END IF;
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
            RAISE EXCEPTION 'Selected slot is blocked by the salon: %. Please choose another time.', v_blocked_reason;
        ELSE
            RAISE EXCEPTION 'Selected slot is blocked by the salon. Please choose another time.';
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

    -- Update booking timestamp
    UPDATE public.bookings
    SET
        scheduled_time = p_new_scheduled_time,
        queue_date = v_new_queue_date,
        updated_at = now()
    WHERE id = p_booking_id
    RETURNING * INTO v_updated_booking;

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

REVOKE ALL ON FUNCTION public.reschedule_customer_booking(TEXT, TIMESTAMPTZ) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.reschedule_customer_booking(TEXT, TIMESTAMPTZ) TO authenticated;
