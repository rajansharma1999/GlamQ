-- ==============================================================================
-- GlamQ Database Migration: Scheduling Lock Protocol & Harmonized RPCs
-- Migration: 20261025000001_scheduling_lock_protocol_and_rpcs.sql
-- Workstream: Gate 3 Unified Scheduling Integrity (Fix 3, Fix 4, Fix 5)
-- Target: PostgreSQL 15+ / Supabase
--
-- Mandatory Boundaries:
-- - Strict authoring only. Created for deployment review; must NOT be executed
--   on live databases without separate authorization.
-- - No financial rules, fee activations, or payment mutations.
-- ==============================================================================

-- ==============================================================================
-- 1. HARDENED AUTHORITATIVE BOOKING CREATION RPC (Fix 3, Fix 5)
-- ==============================================================================
-- Implements:
-- - Exact legacy canonicalizer (Fix 3, Rule 1) preserved 100% byte-for-byte.
-- - Versioned v2 canonicalizer for explicit-resource requests with deterministic sorting.
-- - Rejection of mixed/malformed resource requests.
-- - Shop-first universal lock protocol (Fix 5: Shop -> Booking -> Resource -> Child).
-- - Queue date calculated in authoritative shop timezone (Fix 2).
-- - Physical allocation in booking_assigned_resources with exclusion constraint protection.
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

    -- Resource assignment tracking (Fix 3 & Fix 1)
    v_has_any_resource_id BOOLEAN := false;
    v_has_missing_resource_id BOOLEAN := false;
    v_is_v2_request BOOLEAN := false;
    v_item_start_time TIMESTAMPTZ;
    v_item_end_time TIMESTAMPTZ;
    v_running_offset_minutes INT := 0;
    v_inserted_item_id TEXT;
    v_assigned_resource_id TEXT;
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

    -- 6. Resource Assignment Contract Validation (Fix 3, Rules 4, 6, 7)
    FOR v_item IN SELECT * FROM jsonb_array_elements(p_items) LOOP
        v_resource_id := NULLIF(TRIM(v_item->>'resource_id'), '');
        IF v_resource_id IS NOT NULL THEN
            v_has_any_resource_id := true;
        ELSE
            v_has_missing_resource_id := true;
        END IF;
    END LOOP;

    -- Mixed request rejection (Fix 3, Rule 7)
    IF v_has_any_resource_id AND v_has_missing_resource_id THEN
        RAISE EXCEPTION 'Invalid resource assignment: Mixed requests are not allowed. Either provide a resource_id for every service item, or omit resource_id for auto-allocation across all items.';
    END IF;

    v_is_v2_request := v_has_any_resource_id AND NOT v_has_missing_resource_id;

    -- 7. Versioned Canonical Request Fingerprint (Fix 3, Rules 1, 2, 3, 5, 6)
    IF v_is_v2_request THEN
        -- V2 Canonicalizer: Resource-aware with deterministic tie-breaking on (service_id, resource_id, stylist_name)
        v_canonical_payload := jsonb_build_object(
            'v', 2,
            'shop_id', TRIM(p_shop_id),
            'customer_name', COALESCE(NULLIF(TRIM(p_customer_name), ''), 'Customer'),
            'customer_phone', regexp_replace(COALESCE(NULLIF(TRIM(p_customer_phone), ''), '+91 00000 00000'), '[\s\-]', '', 'g'),
            'scheduled_time', to_char(p_scheduled_time AT TIME ZONE 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS"Z"'),
            'payment_method', p_payment_method,
            'items', (
                SELECT jsonb_agg(
                    jsonb_build_object(
                        'service_id', TRIM(elem->>'service_id'),
                        'resource_id', TRIM(elem->>'resource_id'),
                        'stylist_name', COALESCE(NULLIF(TRIM(elem->>'stylist_name'), ''), NULLIF(TRIM(p_stylist_name), ''), 'Assigned Stylist')
                    )
                    ORDER BY TRIM(elem->>'service_id'), TRIM(elem->>'resource_id'), COALESCE(NULLIF(TRIM(elem->>'stylist_name'), ''), '')
                )
                FROM jsonb_array_elements(p_items) elem
            )
        );
    ELSE
        -- Exact Legacy Canonicalizer (Migration 20261011000001, Lines 251-269 preserved 100% exactly)
        v_canonical_payload := jsonb_build_object(
            'shop_id', TRIM(p_shop_id),
            'customer_name', COALESCE(NULLIF(TRIM(p_customer_name), ''), 'Customer'),
            'customer_phone', regexp_replace(COALESCE(NULLIF(TRIM(p_customer_phone), ''), '+91 00000 00000'), '[\s\-]', '', 'g'),
            'stylist_name', COALESCE(NULLIF(TRIM(p_stylist_name), ''), 'Assigned Stylist'),
            'scheduled_time', to_char(p_scheduled_time AT TIME ZONE 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS"Z"'),
            'payment_method', p_payment_method,
            'items', (
                SELECT jsonb_agg(
                    jsonb_build_object(
                        'service_id', TRIM(elem->>'service_id'),
                        'stylist_name', COALESCE(NULLIF(TRIM(elem->>'stylist_name'), ''), NULLIF(TRIM(p_stylist_name), ''), 'Assigned Stylist')
                    )
                    ORDER BY TRIM(elem->>'service_id'), COALESCE(NULLIF(TRIM(elem->>'stylist_name'), ''), '')
                )
                FROM jsonb_array_elements(p_items) elem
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
            -- Reconstruct the canonical fingerprint strictly from the persisted database record and its line items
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
            RAISE EXCEPTION 'Idempotency conflict: Idempotency key % was already used with different request parameters.', p_idempotency_key;
        END IF;

        IF v_existing_booking.request_hash IS NULL THEN
            UPDATE public.bookings SET request_hash = v_expected_hash WHERE id = v_existing_booking.id;
        END IF;

        SELECT jsonb_build_object(
            'booking', to_jsonb(v_existing_booking),
            'items', COALESCE(
                (SELECT jsonb_agg(to_jsonb(bsi))
                 FROM public.booking_service_items bsi
                 WHERE bsi.booking_id = v_existing_booking.id),
                '[]'::jsonb
            ),
            'is_existing', true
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

    -- 10. Universal Lock Hierarchy Tier 1: Lock Shop Record First (Fix 5)
    SELECT * INTO v_shop FROM public.shops WHERE id = p_shop_id FOR UPDATE;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Invalid shop: Shop % does not exist in the catalog.', p_shop_id;
    END IF;

    -- Timezone Confirmation Guard (Fix 2, Blocker 4)
    IF NOT v_shop.timezone_confirmed THEN
        RAISE EXCEPTION 'Shop timezone has not been confirmed by the owner. Scheduling is disabled until the shop owner verifies the timezone.';
    END IF;

    -- 11. Validate Services Against Authoritative Catalog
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

    -- 12. Queue-Token Generation in Authoritative Shop Timezone (Fix 2)
    -- Converts scheduled instant to the shop's local timezone rather than a hardcoded default
    v_queue_date := (p_scheduled_time AT TIME ZONE v_shop.timezone)::date;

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

    -- 14. Universal Lock Hierarchy Tier 3 & 4: Line Items & Resource Allocations (Fix 5)
    -- Tier 3 Resource Pre-Lock: Lock all distinct resources involved in this booking in deterministic ASC order.
    -- Pre-locking resources sorted by ID ASC strictly eliminates AB-BA deadlock between concurrent multi-resource bookings.
    IF v_is_v2_request THEN
        PERFORM 1
        FROM public.shop_resources sr
        WHERE sr.id IN (
            SELECT DISTINCT TRIM(elem->>'resource_id')
            FROM jsonb_array_elements(p_items) elem
        ) AND sr.shop_id = p_shop_id
        ORDER BY sr.id ASC
        FOR UPDATE;
    END IF;

    FOR v_item IN SELECT * FROM jsonb_array_elements(v_resolved_items) LOOP
        v_inserted_item_id := 'bsi-' || substr(md5(random()::text || clock_timestamp()::text), 1, 12);

        INSERT INTO public.booking_service_items (
            id,
            booking_id,
            service_id,
            service_name,
            price_paise,
            duration_minutes,
            category,
            stylist_name
        ) VALUES (
            v_inserted_item_id,
            v_booking_id,
            v_item->>'service_id',
            v_item->>'service_name',
            (v_item->>'price_paise')::bigint,
            (v_item->>'duration_minutes')::int,
            v_item->>'category',
            v_item->>'stylist_name'
        );

        -- If v2 request, insert allocation into booking_assigned_resources
        IF v_is_v2_request THEN
            v_assigned_resource_id := v_item->>'resource_id';
            v_item_start_time := p_scheduled_time + (v_running_offset_minutes || ' minutes')::interval;
            v_item_end_time := v_item_start_time + ((v_item->>'duration_minutes')::int || ' minutes')::interval;
            v_running_offset_minutes := v_running_offset_minutes + (v_item->>'duration_minutes')::int;

            -- Tier 4 Allocation Insert. The GiST exclusion constraint physically prevents overlapping active slots.
            INSERT INTO public.booking_assigned_resources (
                booking_id,
                shop_id,
                resource_id,
                service_item_id,
                service_id,
                allocated_range,
                allocation_status
            ) VALUES (
                v_booking_id,
                p_shop_id,
                v_assigned_resource_id,
                v_inserted_item_id,
                v_item->>'service_id',
                tstzrange(v_item_start_time, v_item_end_time, '[)'),
                'active'
            );
        END IF;
    END LOOP;

    -- 15. Return Final State
    SELECT jsonb_build_object(
        'booking', to_jsonb(v_created_booking),
        'items', COALESCE(
            (SELECT jsonb_agg(to_jsonb(bsi))
             FROM public.booking_service_items bsi
             WHERE bsi.booking_id = v_created_booking.id),
            '[]'::jsonb
        ),
        'is_existing', false
    ) INTO v_result;

    RETURN v_result;
END;
$$;

-- ==============================================================================
-- 2. HARMONIZED CANCELLATION & QUEUE MUTATION RPCS (Fix 5)
-- ==============================================================================
-- All conflicting writers adhere to one consistent lock order:
--   Shop [ASC] -> Booking [ASC] -> Resource [ASC] -> Child Records

-- 2.1 Customer Booking Cancellation
CREATE OR REPLACE FUNCTION public.cancel_customer_booking(
    p_booking_id TEXT,
    p_reason TEXT DEFAULT 'Customer requested cancellation'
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
BEGIN
    v_caller_id := (SELECT auth.uid());
    IF v_caller_id IS NULL THEN
        RAISE EXCEPTION 'Authentication required to cancel a booking.';
    END IF;

    -- Unlocked lookup of shop_id for the target booking
    SELECT shop_id INTO v_shop_id FROM public.bookings WHERE id = p_booking_id;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Booking % not found.', p_booking_id;
    END IF;

    -- Tier 1 Lock: Shop
    SELECT * INTO v_shop FROM public.shops WHERE id = v_shop_id FOR UPDATE;

    -- Tier 2 Lock: Booking
    SELECT * INTO v_booking FROM public.bookings WHERE id = p_booking_id FOR UPDATE;
    IF NOT FOUND OR v_booking.shop_id != v_shop_id THEN
        RAISE EXCEPTION 'Booking % was modified concurrently.', p_booking_id;
    END IF;

    -- Authorization Guard
    IF v_booking.customer_id IS NULL OR v_booking.customer_id != v_caller_id THEN
        RAISE EXCEPTION 'Unauthorized: You can only cancel your own bookings.';
    END IF;

    -- Idempotent fast-path
    IF v_booking.booking_status = 'cancelled' THEN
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

    -- Lifecycle guard: Cannot cancel inService or completed bookings
    IF v_booking.queue_status IN ('inService', 'completed') THEN
        RAISE EXCEPTION 'Cannot cancel booking in % queue status.', v_booking.queue_status;
    END IF;

    -- Tier 3/4: Deactivate resource allocations
    UPDATE public.booking_assigned_resources
    SET allocation_status = 'cancelled', updated_at = now()
    WHERE booking_id = p_booking_id AND allocation_status = 'active';

    -- Tier 2 Update: Mutate booking
    UPDATE public.bookings
    SET
        booking_status = 'cancelled',
        queue_status = 'cancelled',
        cancellation_reason = p_reason,
        cancelled_by = 'customer',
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

-- 2.2 Shop Owner Booking Cancellation
CREATE OR REPLACE FUNCTION public.cancel_shop_booking(
    p_booking_id TEXT,
    p_reason TEXT DEFAULT 'Shop owner cancelled slot'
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
BEGIN
    v_caller_id := (SELECT auth.uid());
    IF v_caller_id IS NULL THEN
        RAISE EXCEPTION 'Authentication required.';
    END IF;

    -- Unlocked lookup of shop_id
    SELECT shop_id INTO v_shop_id FROM public.bookings WHERE id = p_booking_id;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Booking % not found.', p_booking_id;
    END IF;

    -- Tier 1 Lock: Shop
    SELECT * INTO v_shop FROM public.shops WHERE id = v_shop_id FOR UPDATE;

    -- Ownership Guard: Caller must own the shop
    IF v_shop.owner_id IS NULL OR v_shop.owner_id != v_caller_id THEN
        RAISE EXCEPTION 'Unauthorized: You do not own the shop for this booking.';
    END IF;

    -- Tier 2 Lock: Booking
    SELECT * INTO v_booking FROM public.bookings WHERE id = p_booking_id FOR UPDATE;
    IF NOT FOUND OR v_booking.shop_id != v_shop_id THEN
        RAISE EXCEPTION 'Booking % was modified concurrently.', p_booking_id;
    END IF;

    -- Idempotent fast-path
    IF v_booking.booking_status = 'cancelled' THEN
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

    -- Deactivate resource allocations
    UPDATE public.booking_assigned_resources
    SET allocation_status = 'cancelled', updated_at = now()
    WHERE booking_id = p_booking_id AND allocation_status = 'active';

    -- Update booking
    UPDATE public.bookings
    SET
        booking_status = 'cancelled',
        queue_status = 'cancelled',
        cancellation_reason = p_reason,
        cancelled_by = 'shopOwner',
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

-- 2.3 Check In Queue Booking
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
    v_shop_id TEXT;
    v_shop RECORD;
    v_booking RECORD;
    v_updated_booking RECORD;
    v_result JSONB;
BEGIN
    v_caller_id := (SELECT auth.uid());
    IF v_caller_id IS NULL THEN
        RAISE EXCEPTION 'Authentication required.';
    END IF;

    SELECT shop_id INTO v_shop_id FROM public.bookings WHERE id = p_booking_id;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Booking % not found.', p_booking_id;
    END IF;

    -- Tier 1: Shop Lock
    SELECT * INTO v_shop FROM public.shops WHERE id = v_shop_id FOR UPDATE;

    IF v_shop.owner_id IS NULL OR v_shop.owner_id != v_caller_id THEN
        RAISE EXCEPTION 'Unauthorized: You do not own the shop for this booking.';
    END IF;

    -- Tier 2: Booking Lock
    SELECT * INTO v_booking FROM public.bookings WHERE id = p_booking_id FOR UPDATE;
    IF NOT FOUND OR v_booking.shop_id != v_shop_id THEN
        RAISE EXCEPTION 'Booking % was modified concurrently.', p_booking_id;
    END IF;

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

    IF v_booking.booking_status != 'confirmed' THEN
        RAISE EXCEPTION 'Booking in status % cannot be checked in.', v_booking.booking_status;
    END IF;

    IF v_booking.queue_status != 'notCheckedIn' THEN
        RAISE EXCEPTION 'Booking with queue status % cannot be checked in.', v_booking.queue_status;
    END IF;

    UPDATE public.bookings
    SET
        queue_status = 'waiting',
        check_in_time = COALESCE(check_in_time, now()),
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

-- 2.4 Start Queue Service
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
    v_shop_id TEXT;
    v_shop RECORD;
    v_booking RECORD;
    v_updated_booking RECORD;
    v_result JSONB;
BEGIN
    v_caller_id := (SELECT auth.uid());
    IF v_caller_id IS NULL THEN
        RAISE EXCEPTION 'Authentication required.';
    END IF;

    SELECT shop_id INTO v_shop_id FROM public.bookings WHERE id = p_booking_id;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Booking % not found.', p_booking_id;
    END IF;

    -- Tier 1: Shop Lock
    SELECT * INTO v_shop FROM public.shops WHERE id = v_shop_id FOR UPDATE;

    IF v_shop.owner_id IS NULL OR v_shop.owner_id != v_caller_id THEN
        RAISE EXCEPTION 'Unauthorized: You do not own the shop for this booking.';
    END IF;

    -- Tier 2: Booking Lock
    SELECT * INTO v_booking FROM public.bookings WHERE id = p_booking_id FOR UPDATE;
    IF NOT FOUND OR v_booking.shop_id != v_shop_id THEN
        RAISE EXCEPTION 'Booking % was modified concurrently.', p_booking_id;
    END IF;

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

    IF v_booking.booking_status != 'confirmed' THEN
        RAISE EXCEPTION 'Booking in status % cannot be started.', v_booking.booking_status;
    END IF;

    IF v_booking.queue_status != 'waiting' THEN
        RAISE EXCEPTION 'Booking with queue status % must be in waiting status before starting service.', v_booking.queue_status;
    END IF;

    UPDATE public.bookings
    SET
        queue_status = 'inService',
        service_start_time = COALESCE(service_start_time, now()),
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

-- 2.5 Complete Queue Service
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
    v_shop_id TEXT;
    v_shop RECORD;
    v_booking RECORD;
    v_updated_booking RECORD;
    v_result JSONB;
BEGIN
    v_caller_id := (SELECT auth.uid());
    IF v_caller_id IS NULL THEN
        RAISE EXCEPTION 'Authentication required.';
    END IF;

    SELECT shop_id INTO v_shop_id FROM public.bookings WHERE id = p_booking_id;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Booking % not found.', p_booking_id;
    END IF;

    -- Tier 1: Shop Lock
    SELECT * INTO v_shop FROM public.shops WHERE id = v_shop_id FOR UPDATE;

    IF v_shop.owner_id IS NULL OR v_shop.owner_id != v_caller_id THEN
        RAISE EXCEPTION 'Unauthorized: You do not own the shop for this booking.';
    END IF;

    -- Tier 2: Booking Lock
    SELECT * INTO v_booking FROM public.bookings WHERE id = p_booking_id FOR UPDATE;
    IF NOT FOUND OR v_booking.shop_id != v_shop_id THEN
        RAISE EXCEPTION 'Booking % was modified concurrently.', p_booking_id;
    END IF;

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

    IF v_booking.booking_status != 'confirmed' THEN
        RAISE EXCEPTION 'Booking in status % cannot be completed.', v_booking.booking_status;
    END IF;

    IF v_booking.queue_status != 'inService' THEN
        RAISE EXCEPTION 'Booking with queue status % must be inService before completion.', v_booking.queue_status;
    END IF;

    -- Mark allocations completed
    UPDATE public.booking_assigned_resources
    SET allocation_status = 'completed', updated_at = now()
    WHERE booking_id = p_booking_id AND allocation_status = 'active';

    UPDATE public.bookings
    SET
        booking_status = 'completed',
        queue_status = 'completed',
        service_end_time = COALESCE(service_end_time, now()),
        payment_status = CASE
            WHEN payment_method = 'directToShop' THEN 'settled'
            ELSE payment_status
        END,
        collected_paise = CASE
            WHEN payment_method = 'directToShop' THEN final_price_paise
            ELSE collected_paise
        END,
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

-- 2.6 Accept Shop Booking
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
    v_shop_id TEXT;
    v_shop RECORD;
    v_booking RECORD;
    v_updated_booking RECORD;
    v_result JSONB;
BEGIN
    v_caller_id := (SELECT auth.uid());
    IF v_caller_id IS NULL THEN
        RAISE EXCEPTION 'Authentication required.';
    END IF;

    SELECT shop_id INTO v_shop_id FROM public.bookings WHERE id = p_booking_id;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Booking % not found.', p_booking_id;
    END IF;

    -- Tier 1: Shop Lock
    SELECT * INTO v_shop FROM public.shops WHERE id = v_shop_id FOR UPDATE;

    IF v_shop.owner_id IS NULL OR v_shop.owner_id != v_caller_id THEN
        RAISE EXCEPTION 'Unauthorized: You do not own the shop for this booking.';
    END IF;

    -- Tier 2: Booking Lock
    SELECT * INTO v_booking FROM public.bookings WHERE id = p_booking_id FOR UPDATE;
    IF NOT FOUND OR v_booking.shop_id != v_shop_id THEN
        RAISE EXCEPTION 'Booking % was modified concurrently.', p_booking_id;
    END IF;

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

    IF v_booking.booking_status != 'pending' THEN
        RAISE EXCEPTION 'Booking in status % cannot be accepted.', v_booking.booking_status;
    END IF;

    UPDATE public.bookings
    SET
        booking_status = 'confirmed',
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

-- 2.7 Reschedule Customer Booking (Feature 6 Backend Implementation with Lock Protocol)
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

    -- Timezone Confirmation Guard (Fix 2, Blocker 4)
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
    -- Transition active allocations for this booking to 'rescheduling' so intra-booking shifts do not self-collide
    UPDATE public.booking_assigned_resources
    SET allocation_status = 'rescheduling'
    WHERE booking_id = p_booking_id AND allocation_status = 'active';

    FOR v_alloc IN
        SELECT * FROM public.booking_assigned_resources
        WHERE booking_id = p_booking_id AND allocation_status = 'rescheduling'
        ORDER BY lower(allocated_range) ASC
    LOOP
        v_duration_interval := upper(v_alloc.allocated_range) - lower(v_alloc.allocated_range);
        -- Recompute relative offset from original booking scheduled_time
        v_new_item_start := p_new_scheduled_time + (lower(v_alloc.allocated_range) - v_booking.scheduled_time);
        v_new_item_end := v_new_item_start + v_duration_interval;

        -- Update range and restore allocation_status to 'active'.
        -- If conflicting allocation exists with any OTHER booking, GiST exclusion constraint raises error automatically.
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

-- ==============================================================================
-- 3. CONSERVATIVE AUDITABLE BACKFILL PROCEDURE (Fix 4)
-- ==============================================================================
-- Explicitly audited migration logic for legacy bookings:
-- - Ineligible records (multi-service unrecorded order, past timestamps, unconfirmed timezone)
--   are registered into booking_migration_reconciliation with zero PII.
-- - No status alteration of past confirmed records.
-- - Strictly idempotent and restartable.
CREATE OR REPLACE FUNCTION public.run_scheduling_legacy_backfill()
RETURNS TABLE (
    p_allocated_count INT,
    p_quarantined_count INT
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
    v_rec RECORD;
    v_item_count INT;
    v_null_duration_count INT;
    v_matching_resource_count INT;
    v_item RECORD;
    v_resource RECORD;
    v_shop RECORD;
    v_allocated INT := 0;
    v_quarantined INT := 0;
    v_item_start TIMESTAMPTZ;
    v_item_end TIMESTAMPTZ;
BEGIN
    FOR v_rec IN
        SELECT b.*
        FROM public.bookings b
        ORDER BY b.shop_id, b.scheduled_time ASC
    LOOP
        -- Tier 1: Acquire Shop lock
        SELECT * INTO v_shop FROM public.shops WHERE id = v_rec.shop_id FOR UPDATE;

        -- Tier 2: Acquire Booking row lock
        PERFORM 1 FROM public.bookings WHERE id = v_rec.id FOR UPDATE;

        -- Idempotency check: If already allocated or already reconciled/quarantined, skip
        IF EXISTS (
            SELECT 1 FROM public.booking_assigned_resources
            WHERE booking_id = v_rec.id AND allocation_status = 'active'
        ) OR EXISTS (
            SELECT 1 FROM public.booking_migration_reconciliation
            WHERE booking_id = v_rec.id
        ) THEN
            CONTINUE;
        END IF;

        -- Check line items count and duration nullability
        SELECT
            COUNT(*),
            COUNT(*) FILTER (WHERE duration_minutes IS NULL)
        INTO v_item_count, v_null_duration_count
        FROM public.booking_service_items
        WHERE booking_id = v_rec.id;

        -- Rule 1: No line items
        IF v_item_count = 0 THEN
            INSERT INTO public.booking_migration_reconciliation (
                booking_id, shop_id, reason_code, audit_metadata
            ) VALUES (
                v_rec.id, v_rec.shop_id, 'NO_LINE_ITEMS',
                jsonb_build_object('stored_duration', v_rec.service_duration_minutes)
            ) ON CONFLICT (booking_id, reason_code) DO NOTHING;
            v_quarantined := v_quarantined + 1;
            CONTINUE;
        END IF;

        -- Rule 2: Multi-service bookings with unrecorded execution order -> Quarantine
        IF v_item_count > 1 THEN
            INSERT INTO public.booking_migration_reconciliation (
                booking_id, shop_id, reason_code, audit_metadata
            ) VALUES (
                v_rec.id, v_rec.shop_id, 'AMBIGUOUS_MULTI_SERVICE_SEQUENCE',
                jsonb_build_object(
                    'item_count', v_item_count,
                    'stored_duration', v_rec.service_duration_minutes,
                    'booking_status', v_rec.booking_status,
                    'queue_status', v_rec.queue_status
                )
            ) ON CONFLICT (booking_id, reason_code) DO NOTHING;
            v_quarantined := v_quarantined + 1;
            CONTINUE;
        END IF;

        -- Rule 3: Null duration in line item
        IF v_null_duration_count > 0 THEN
            INSERT INTO public.booking_migration_reconciliation (
                booking_id, shop_id, reason_code, audit_metadata
            ) VALUES (
                v_rec.id, v_rec.shop_id, 'NULL_ITEM_DURATION',
                jsonb_build_object('stored_duration', v_rec.service_duration_minutes)
            ) ON CONFLICT (booking_id, reason_code) DO NOTHING;
            v_quarantined := v_quarantined + 1;
            CONTINUE;
        END IF;

        -- Rule 4: Past historical bookings -> Quarantine, DO NOT mutate lifecycle status
        IF v_rec.scheduled_time < now() THEN
            INSERT INTO public.booking_migration_reconciliation (
                booking_id, shop_id, reason_code, audit_metadata
            ) VALUES (
                v_rec.id, v_rec.shop_id, 'PAST_HISTORICAL_RECORD',
                jsonb_build_object(
                    'scheduled_time', v_rec.scheduled_time,
                    'booking_status', v_rec.booking_status,
                    'queue_status', v_rec.queue_status
                )
            ) ON CONFLICT (booking_id, reason_code) DO NOTHING;
            v_quarantined := v_quarantined + 1;
            CONTINUE;
        END IF;

        -- Rule 5: Lifecycle guard: Only pending or confirmed with notCheckedIn are eligible
        IF v_rec.booking_status NOT IN ('pending', 'confirmed') OR v_rec.queue_status != 'notCheckedIn' THEN
            INSERT INTO public.booking_migration_reconciliation (
                booking_id, shop_id, reason_code, audit_metadata
            ) VALUES (
                v_rec.id, v_rec.shop_id, 'INELIGIBLE_LIFECYCLE_STATUS',
                jsonb_build_object(
                    'booking_status', v_rec.booking_status,
                    'queue_status', v_rec.queue_status
                )
            ) ON CONFLICT (booking_id, reason_code) DO NOTHING;
            v_quarantined := v_quarantined + 1;
            CONTINUE;
        END IF;

        -- Rule 6: Unconfirmed shop timezone -> Quarantine
        IF NOT v_shop.timezone_confirmed THEN
            INSERT INTO public.booking_migration_reconciliation (
                booking_id, shop_id, reason_code, audit_metadata
            ) VALUES (
                v_rec.id, v_rec.shop_id, 'UNCONFIRMED_SHOP_TIMEZONE',
                jsonb_build_object(
                    'shop_timezone', v_shop.timezone,
                    'scheduled_time', v_rec.scheduled_time
                )
            ) ON CONFLICT (booking_id, reason_code) DO NOTHING;
            v_quarantined := v_quarantined + 1;
            CONTINUE;
        END IF;

        -- Fetch the single line item
        SELECT * INTO v_item FROM public.booking_service_items WHERE booking_id = v_rec.id LIMIT 1;
        IF v_item.duration_minutes != v_rec.service_duration_minutes THEN
            INSERT INTO public.booking_migration_reconciliation (
                booking_id, shop_id, reason_code, audit_metadata
            ) VALUES (
                v_rec.id, v_rec.shop_id, 'DURATION_MISMATCH',
                jsonb_build_object(
                    'line_item_duration', v_item.duration_minutes,
                    'stored_duration', v_rec.service_duration_minutes
                )
            ) ON CONFLICT (booking_id, reason_code) DO NOTHING;
            v_quarantined := v_quarantined + 1;
            CONTINUE;
        END IF;

        -- Rule 7: Stylist candidate: Exactly ONE active matching resource
        SELECT COUNT(*) INTO v_matching_resource_count
        FROM public.shop_resources
        WHERE shop_id = v_rec.shop_id
          AND name = v_rec.stylist_name
          AND is_active = true;

        IF v_matching_resource_count != 1 THEN
            INSERT INTO public.booking_migration_reconciliation (
                booking_id, shop_id, reason_code, audit_metadata
            ) VALUES (
                v_rec.id, v_rec.shop_id,
                CASE WHEN v_matching_resource_count = 0 THEN 'NO_ACTIVE_RESOURCE_MATCH' ELSE 'MULTIPLE_RESOURCE_MATCHES' END,
                jsonb_build_object('stylist_name', v_rec.stylist_name, 'match_count', v_matching_resource_count)
            ) ON CONFLICT (booking_id, reason_code) DO NOTHING;
            v_quarantined := v_quarantined + 1;
            CONTINUE;
        END IF;

        SELECT * INTO v_resource
        FROM public.shop_resources
        WHERE shop_id = v_rec.shop_id
          AND name = v_rec.stylist_name
          AND is_active = true;

        -- Rule 8: Service eligibility check: Resource must be qualified for the service
        IF NOT EXISTS (
            SELECT 1 FROM public.shop_resource_services
            WHERE resource_id = v_resource.id AND service_id = v_item.service_id
        ) THEN
            INSERT INTO public.booking_migration_reconciliation (
                booking_id, shop_id, reason_code, audit_metadata
            ) VALUES (
                v_rec.id, v_rec.shop_id, 'RESOURCE_NOT_QUALIFIED_FOR_SERVICE',
                jsonb_build_object('resource_id', v_resource.id, 'service_id', v_item.service_id)
            ) ON CONFLICT (booking_id, reason_code) DO NOTHING;
            v_quarantined := v_quarantined + 1;
            CONTINUE;
        END IF;

        -- Tier 3 Resource Lock
        PERFORM 1 FROM public.shop_resources WHERE id = v_resource.id FOR UPDATE;

        -- Eligible single-service booking: Attempt safe allocation under exclusion constraint
        v_item_start := v_rec.scheduled_time;
        v_item_end := v_item_start + (v_rec.service_duration_minutes || ' minutes')::interval;

        BEGIN
            INSERT INTO public.booking_assigned_resources (
                booking_id,
                shop_id,
                resource_id,
                service_item_id,
                service_id,
                allocated_range,
                allocation_status
            ) VALUES (
                v_rec.id,
                v_rec.shop_id,
                v_resource.id,
                v_item.id,
                v_item.service_id,
                tstzrange(v_item_start, v_item_end, '[)'),
                'active'
            );
            v_allocated := v_allocated + 1;
        EXCEPTION WHEN exclusion_violation THEN
            -- Overlapping allocation conflict detected
            INSERT INTO public.booking_migration_reconciliation (
                booking_id,
                shop_id,
                reason_code,
                audit_metadata
            ) VALUES (
                v_rec.id,
                v_rec.shop_id,
                'SCHEDULE_INTERVAL_OVERLAP',
                jsonb_build_object('resource_id', v_resource.id, 'range', tstzrange(v_item_start, v_item_end, '[)')::text)
            ) ON CONFLICT (booking_id, reason_code) DO NOTHING;
            v_quarantined := v_quarantined + 1;
        END;
    END LOOP;

    RETURN QUERY SELECT v_allocated, v_quarantined;
END;
$$;

-- ==============================================================================
-- 4. FUNCTION PRIVILEGE HARDENING
-- ==============================================================================
REVOKE ALL ON FUNCTION public.create_customer_booking(TEXT, TEXT, TEXT, TEXT, TEXT, TEXT, JSONB, TIMESTAMPTZ, TEXT, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.create_customer_booking(TEXT, TEXT, TEXT, TEXT, TEXT, TEXT, JSONB, TIMESTAMPTZ, TEXT, TEXT) TO authenticated;

REVOKE ALL ON FUNCTION public.cancel_customer_booking(TEXT, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.cancel_customer_booking(TEXT, TEXT) TO authenticated;

REVOKE ALL ON FUNCTION public.cancel_shop_booking(TEXT, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.cancel_shop_booking(TEXT, TEXT) TO authenticated;

REVOKE ALL ON FUNCTION public.check_in_queue_booking(TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.check_in_queue_booking(TEXT) TO authenticated;

REVOKE ALL ON FUNCTION public.start_queue_service(TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.start_queue_service(TEXT) TO authenticated;

REVOKE ALL ON FUNCTION public.complete_queue_service(TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.complete_queue_service(TEXT) TO authenticated;

REVOKE ALL ON FUNCTION public.accept_shop_booking(TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.accept_shop_booking(TEXT) TO authenticated;

REVOKE ALL ON FUNCTION public.reschedule_customer_booking(TEXT, TIMESTAMPTZ) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.reschedule_customer_booking(TEXT, TIMESTAMPTZ) TO authenticated;

REVOKE ALL ON FUNCTION public.run_scheduling_legacy_backfill() FROM PUBLIC, anon, authenticated;
-- run_scheduling_legacy_backfill is restricted to postgres / deployment admin only
