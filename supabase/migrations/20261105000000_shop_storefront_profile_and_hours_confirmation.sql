-- ==============================================================================
-- GlamQ Database Migration: Storefront Profile & Operating Hours Confirmation
-- Migration: 20261105000000_shop_storefront_profile_and_hours_confirmation.sql
-- Workstream: Shop Detail Phase 2B
-- Target: PostgreSQL 15+ / Supabase
--
-- Security Controls:
-- 1. Adds storefront profile fields: description, amenities, operating_hours_confirmed.
-- 2. Revokes direct column-level UPDATE on public.shops from authenticated.
-- 3. Drops legacy direct UPDATE RLS policy on public.shops.
-- 4. Installs public.update_shop_storefront_profile (SECURITY DEFINER, minimal JSON return).
-- 5. Replaces public.set_shop_operating_hours with atomic 7-day requirement (SECURITY DEFINER,
--    preserves bare JSON array response shape).
-- 6. Enforces operating_hours_confirmed in create_customer_booking and reschedule_customer_booking.
-- 7. Zero assumed operating hours: existing shops start unconfirmed (false).
-- ==============================================================================

-- ==============================================================================
-- 1. SCHEMA EXTENSIONS ON public.shops
-- ==============================================================================
ALTER TABLE public.shops
    ADD COLUMN IF NOT EXISTS description TEXT,
    ADD COLUMN IF NOT EXISTS amenities TEXT[] NOT NULL DEFAULT '{}'::text[],
    ADD COLUMN IF NOT EXISTS operating_hours_confirmed BOOLEAN NOT NULL DEFAULT false;

-- Table-level length and cardinality check constraints
DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = 'chk_shops_description_length') THEN
        ALTER TABLE public.shops
            ADD CONSTRAINT chk_shops_description_length
            CHECK (description IS NULL OR length(description) <= 2000);
    END IF;

    IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = 'chk_shops_amenities_count') THEN
        ALTER TABLE public.shops
            ADD CONSTRAINT chk_shops_amenities_count
            CHECK (cardinality(amenities) <= 30);
    END IF;
END;
$$;

COMMENT ON COLUMN public.shops.description IS
'Shop-owner provided public storefront description/bio (max 2000 chars).';

COMMENT ON COLUMN public.shops.amenities IS
'Array of verified shop facilities/amenities. Max 30 elements, max 40 chars each.';

COMMENT ON COLUMN public.shops.operating_hours_confirmed IS
'Whether the shop owner has explicitly reviewed and confirmed all 7 days of their weekly schedule. Mandatory for accepting bookings.';

-- ==============================================================================
-- 2. HARDEN DIRECT ACCESS PRIVILEGES ON public.shops
-- ==============================================================================
-- Revoke legacy column-level direct updates so all storefront modifications pass through validated RPCs
REVOKE UPDATE (name, address, updated_at) ON TABLE public.shops FROM authenticated;
DROP POLICY IF EXISTS "Shop owners update own shop" ON public.shops;

-- ==============================================================================
-- 3. STOREFRONT PROFILE UPDATE RPC
-- ==============================================================================
CREATE OR REPLACE FUNCTION public.update_shop_storefront_profile(
    p_shop_id TEXT,
    p_name TEXT,
    p_address TEXT,
    p_description TEXT,
    p_amenities TEXT[]
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
    v_caller_id UUID;
    v_shop RECORD;
    v_updated_shop RECORD;
    v_clean_name TEXT;
    v_clean_address TEXT;
    v_clean_description TEXT;
    v_clean_amenities TEXT[] := '{}'::text[];
    v_item TEXT;
BEGIN
    v_caller_id := (SELECT auth.uid());
    IF v_caller_id IS NULL THEN
        RAISE EXCEPTION 'Authentication required.';
    END IF;

    -- Tier 1 Lock: Shop
    SELECT * INTO v_shop FROM public.shops WHERE id = p_shop_id FOR UPDATE;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Shop % not found.', p_shop_id;
    END IF;

    -- Ownership verification
    IF v_shop.owner_id IS NULL OR v_shop.owner_id != v_caller_id THEN
        RAISE EXCEPTION 'Unauthorized: You do not own shop %.', p_shop_id;
    END IF;

    -- Validate and trim name
    v_clean_name := trim(p_name);
    IF v_clean_name IS NULL OR length(v_clean_name) < 2 THEN
        RAISE EXCEPTION 'Shop name must be at least 2 characters long.';
    END IF;
    IF length(v_clean_name) > 120 THEN
        RAISE EXCEPTION 'Shop name cannot exceed 120 characters.';
    END IF;

    -- Validate and trim address
    v_clean_address := trim(p_address);
    IF v_clean_address IS NULL OR length(v_clean_address) < 5 THEN
        RAISE EXCEPTION 'Shop address must be at least 5 characters long.';
    END IF;
    IF length(v_clean_address) > 300 THEN
        RAISE EXCEPTION 'Shop address cannot exceed 300 characters.';
    END IF;

    -- Validate and trim description (optional)
    IF p_description IS NOT NULL THEN
        v_clean_description := trim(p_description);
        IF length(v_clean_description) > 2000 THEN
            RAISE EXCEPTION 'Shop description cannot exceed 2000 characters.';
        END IF;
        IF v_clean_description = '' THEN
            v_clean_description := NULL;
        END IF;
    END IF;

    -- Validate and deduplicate amenities (optional)
    IF p_amenities IS NOT NULL AND cardinality(p_amenities) > 0 THEN
        IF cardinality(p_amenities) > 30 THEN
            RAISE EXCEPTION 'Cannot specify more than 30 amenities.';
        END IF;

        FOREACH v_item IN ARRAY p_amenities LOOP
            v_item := trim(v_item);
            IF v_item IS NOT NULL AND v_item != '' THEN
                IF length(v_item) > 40 THEN
                    RAISE EXCEPTION 'Amenity item "%" exceeds maximum length of 40 characters.', v_item;
                END IF;
                IF NOT (v_item = ANY(v_clean_amenities)) THEN
                    v_clean_amenities := array_append(v_clean_amenities, v_item);
                END IF;
            END IF;
        END LOOP;
    END IF;

    -- Execute update strictly on approved storefront columns
    UPDATE public.shops
    SET
        name = v_clean_name,
        address = v_clean_address,
        description = v_clean_description,
        amenities = v_clean_amenities,
        updated_at = now()
    WHERE id = p_shop_id
    RETURNING * INTO v_updated_shop;

    -- Return minimal, non-leaking JSON payload
    RETURN jsonb_build_object(
        'id', v_updated_shop.id,
        'name', v_updated_shop.name,
        'address', v_updated_shop.address,
        'description', v_updated_shop.description,
        'amenities', v_updated_shop.amenities,
        'updated_at', v_updated_shop.updated_at
    );
END;
$$;

REVOKE ALL ON FUNCTION public.update_shop_storefront_profile(TEXT, TEXT, TEXT, TEXT, TEXT[]) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.update_shop_storefront_profile(TEXT, TEXT, TEXT, TEXT, TEXT[]) TO authenticated;

-- ==============================================================================
-- 4. ATOMIC 7-DAY OPERATING HOURS CONFIRMATION RPC
-- ==============================================================================
CREATE OR REPLACE FUNCTION public.set_shop_operating_hours(
    p_shop_id TEXT,
    p_hours JSONB
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
    v_caller_id UUID;
    v_shop RECORD;
    v_elem JSONB;
    v_day INT;
    v_open TIME;
    v_close TIME;
    v_closed BOOLEAN;
    v_seen_days INT[] := '{}'::int[];
    v_day_count INT;
BEGIN
    v_caller_id := (SELECT auth.uid());
    IF v_caller_id IS NULL THEN
        RAISE EXCEPTION 'Authentication required.';
    END IF;

    IF p_hours IS NULL OR jsonb_typeof(p_hours) != 'array' THEN
        RAISE EXCEPTION 'p_hours must be a non-null JSON array.';
    END IF;

    -- Strict 7-day payload requirement
    v_day_count := jsonb_array_length(p_hours);
    IF v_day_count != 7 THEN
        RAISE EXCEPTION 'Weekly schedule must contain exactly 7 days (received %). Partial updates are not permitted.', v_day_count;
    END IF;

    -- Tier 1 Lock: Shop
    SELECT * INTO v_shop FROM public.shops WHERE id = p_shop_id FOR UPDATE;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Shop % not found.', p_shop_id;
    END IF;

    -- Ownership verification
    IF v_shop.owner_id IS NULL OR v_shop.owner_id != v_caller_id THEN
        RAISE EXCEPTION 'Unauthorized: You do not own shop %.', p_shop_id;
    END IF;

    -- =========================================================================
    -- PASS 1: COMPLETE VALIDATION (No table modifications performed)
    -- =========================================================================
    FOR v_elem IN SELECT * FROM jsonb_array_elements(p_hours) LOOP
        IF v_elem->>'day_of_week' IS NULL THEN
            RAISE EXCEPTION 'Each schedule entry must contain a valid day_of_week.';
        END IF;

        BEGIN
            v_day := (v_elem->>'day_of_week')::int;
        EXCEPTION WHEN OTHERS THEN
            RAISE EXCEPTION 'Invalid day_of_week format: %.', v_elem->>'day_of_week';
        END;

        IF v_day NOT BETWEEN 0 AND 6 THEN
            RAISE EXCEPTION 'Invalid day_of_week: %. Must be between 0 (Sunday) and 6 (Saturday).', v_day;
        END IF;

        -- Reject duplicate day entries
        IF v_day = ANY(v_seen_days) THEN
            RAISE EXCEPTION 'Duplicate schedule entry detected for day_of_week %.', v_day;
        END IF;
        v_seen_days := array_append(v_seen_days, v_day);

        -- Validate explicit is_closed boolean field
        IF NOT (v_elem ? 'is_closed') THEN
            RAISE EXCEPTION 'Day % is missing the required is_closed field.', v_day;
        END IF;

        IF jsonb_typeof(v_elem->'is_closed') = 'null' THEN
            RAISE EXCEPTION 'Day % has null is_closed value. An explicit boolean (true or false) is required.', v_day;
        END IF;

        IF jsonb_typeof(v_elem->'is_closed') != 'boolean' THEN
            RAISE EXCEPTION 'Day % has invalid is_closed value: %. Expected a strict boolean (true or false).', v_day, v_elem->>'is_closed';
        END IF;

        v_closed := (v_elem->>'is_closed')::boolean;

        IF NOT v_closed THEN
            IF v_elem->>'opening_time' IS NULL OR v_elem->>'closing_time' IS NULL THEN
                RAISE EXCEPTION 'Day % is marked open but missing opening_time or closing_time.', v_day;
            END IF;

            BEGIN
                v_open := (v_elem->>'opening_time')::time;
                v_close := (v_elem->>'closing_time')::time;
            EXCEPTION WHEN OTHERS THEN
                RAISE EXCEPTION 'Invalid time format for day %. Expected HH:MM:SS.', v_day;
            END;

            IF v_open >= v_close THEN
                RAISE EXCEPTION 'Invalid hours for day %: opening_time (%) must be strictly before closing_time (%).', v_day, v_open, v_close;
            END IF;
        END IF;
    END LOOP;

    -- Ensure all days 0..6 were received exactly once
    IF cardinality(v_seen_days) != 7 THEN
        RAISE EXCEPTION 'Weekly schedule must contain exactly 7 unique days from 0 to 6.';
    END IF;

    -- =========================================================================
    -- PASS 2: ATOMIC WRITE (Executed only after all 7 days pass full validation)
    -- =========================================================================
    FOR v_elem IN SELECT * FROM jsonb_array_elements(p_hours) LOOP
        v_day := (v_elem->>'day_of_week')::int;
        v_closed := (v_elem->>'is_closed')::boolean;

        IF v_closed THEN
            v_open := '00:00:00'::time;
            v_close := '00:00:00'::time;
        ELSE
            v_open := (v_elem->>'opening_time')::time;
            v_close := (v_elem->>'closing_time')::time;
        END IF;

        INSERT INTO public.shop_operating_hours (
            shop_id,
            day_of_week,
            opening_time,
            closing_time,
            is_closed,
            updated_at
        ) VALUES (
            p_shop_id,
            v_day,
            v_open,
            v_close,
            v_closed,
            now()
        )
        ON CONFLICT (shop_id, day_of_week) DO UPDATE SET
            opening_time = EXCLUDED.opening_time,
            closing_time = EXCLUDED.closing_time,
            is_closed = EXCLUDED.is_closed,
            updated_at = now();
    END LOOP;

    -- Mark operating hours verified and confirmed
    UPDATE public.shops
    SET
        operating_hours_confirmed = true,
        updated_at = now()
    WHERE id = p_shop_id;

    -- Preserve the existing RPC's JSON response shape: a bare JSON array of operating-hours row objects
    RETURN (
        SELECT jsonb_agg(to_jsonb(soh) ORDER BY soh.day_of_week ASC)
        FROM public.shop_operating_hours soh
        WHERE soh.shop_id = p_shop_id
    );
END;
$$;

REVOKE ALL ON FUNCTION public.set_shop_operating_hours(TEXT, JSONB) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.set_shop_operating_hours(TEXT, JSONB) TO authenticated;

-- ==============================================================================
-- 5. SURGICAL ENFORCEMENT: create_customer_booking
-- ==============================================================================
CREATE OR REPLACE FUNCTION public.create_customer_booking(
    p_idempotency_key TEXT,
    p_shop_id TEXT,
    p_shop_name TEXT,
    p_shop_address TEXT,
    p_customer_name TEXT,
    p_customer_phone TEXT,
    p_items JSONB,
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

    -- Operating Hours Confirmation Guard
    IF NOT v_shop.operating_hours_confirmed THEN
        RAISE EXCEPTION 'Business operating hours have not been confirmed by the owner. Bookings are disabled until the weekly schedule is verified.';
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
                RAISE EXCEPTION 'The business is closed on this date (%): Please choose another date.', v_override.reason;
            ELSE
                RAISE EXCEPTION 'Business is closed on % (schedule override). Please choose another date.', v_queue_date;
            END IF;
        ELSE
            -- Special opening/closing hours check
            IF v_appointment_start_time < v_override.opening_time THEN
                RAISE EXCEPTION 'The business opens at % on this date (special hours). Please choose a time within operating hours.', to_char(v_override.opening_time, 'HH24:MI');
            END IF;
            IF v_appointment_end_date > v_queue_date OR v_appointment_end_time > v_override.closing_time THEN
                RAISE EXCEPTION 'Booking duration (% minutes) extends past business closing time (% on this date). Please choose an earlier time.', v_total_duration, to_char(v_override.closing_time, 'HH24:MI');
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

        IF NOT FOUND THEN
            RAISE EXCEPTION 'Business operating schedule is incomplete for day %. Bookings are disabled until the full schedule is configured.', v_day_of_week;
        END IF;

        IF v_regular_hours.is_closed = true THEN
            RAISE EXCEPTION 'This business is closed on this day. Please choose another date.';
        END IF;
        IF v_appointment_start_time < v_regular_hours.opening_time THEN
            RAISE EXCEPTION 'This business opens at % on this day. Please choose a time within operating hours.', to_char(v_regular_hours.opening_time, 'HH24:MI');
        END IF;
        IF v_appointment_end_date > v_queue_date OR v_appointment_end_time > v_regular_hours.closing_time THEN
            RAISE EXCEPTION 'Booking duration (% minutes) extends past business closing time (%). Please choose an earlier time.', v_total_duration, to_char(v_regular_hours.closing_time, 'HH24:MI');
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
            RAISE EXCEPTION 'Selected slot is blocked by the business: %. Please choose another time.', v_blocked_reason;
        ELSE
            RAISE EXCEPTION 'Selected slot is blocked by the business. Please choose another time.';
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

-- ==============================================================================
-- 6. SURGICAL ENFORCEMENT: reschedule_customer_booking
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

