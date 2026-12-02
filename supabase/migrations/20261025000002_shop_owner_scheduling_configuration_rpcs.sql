-- ==============================================================================
-- GlamQ Database Migration: Shop Owner Scheduling Configuration & Backfill Preview RPCs
-- Migration: 20261025000002_shop_owner_scheduling_configuration_rpcs.sql
-- Workstream: Gate 3 Scheduling Integrity (Blocker 2, Blocker 4, Blocker 5)
-- Target: PostgreSQL 15+ / Supabase
--
-- Mandatory Boundaries:
-- - Strict authoring only. Created for deployment review; must NOT be executed
--   on live databases without separate authorization.
-- - No financial rules, fee activations, or payment mutations.
-- ==============================================================================

-- ==============================================================================
-- 1. SHOP TIMEZONE CONFIRMATION RPC (Blocker 4)
-- ==============================================================================
-- Allows authenticated shop owner to view, select, and explicitly confirm their shop's IANA timezone.
CREATE OR REPLACE FUNCTION public.confirm_shop_timezone(
    p_shop_id TEXT,
    p_timezone TEXT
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
BEGIN
    v_caller_id := (SELECT auth.uid());
    IF v_caller_id IS NULL THEN
        RAISE EXCEPTION 'Authentication required.';
    END IF;

    IF p_timezone IS NULL OR TRIM(p_timezone) = '' THEN
        RAISE EXCEPTION 'Timezone identifier cannot be empty.';
    END IF;

    -- Strict validation against authoritative IANA validator
    IF NOT public.is_valid_iana_timezone(p_timezone) THEN
        RAISE EXCEPTION 'Invalid IANA timezone identifier: %. Must be a recognized geographic timezone (e.g. Asia/Kolkata, America/New_York).', p_timezone;
    END IF;

    -- Tier 1 Lock: Shop
    SELECT * INTO v_shop FROM public.shops WHERE id = p_shop_id FOR UPDATE;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Shop % not found.', p_shop_id;
    END IF;

    -- Ownership verification: Caller must own the shop
    IF v_shop.owner_id IS NULL OR v_shop.owner_id != v_caller_id THEN
        RAISE EXCEPTION 'Unauthorized: You do not own shop %.', p_shop_id;
    END IF;

    -- Update shop timezone and mark confirmed.
    -- Invariant: Historical booking timestamps are absolute UTC instants and are NOT altered.
    UPDATE public.shops
    SET
        timezone = TRIM(p_timezone),
        timezone_confirmed = true,
        updated_at = now()
    WHERE id = p_shop_id
    RETURNING * INTO v_updated_shop;

    RETURN to_jsonb(v_updated_shop);
END;
$$;

-- ==============================================================================
-- 2. RESOURCE MANAGEMENT RPC (Blocker 2)
-- ==============================================================================
-- Configures a shop staff member, chair, room, or equipment.
-- Enforces safe deactivation: A resource with active future bookings CANNOT be deactivated.
CREATE OR REPLACE FUNCTION public.configure_shop_resource(
    p_shop_id TEXT,
    p_resource_id TEXT,
    p_name TEXT,
    p_resource_type TEXT DEFAULT 'stylist',
    p_is_active BOOLEAN DEFAULT true
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
    v_caller_id UUID;
    v_shop RECORD;
    v_res RECORD;
    v_updated_res RECORD;
    v_new_id TEXT;
    v_trimmed_name TEXT;
BEGIN
    v_caller_id := (SELECT auth.uid());
    IF v_caller_id IS NULL THEN
        RAISE EXCEPTION 'Authentication required.';
    END IF;

    v_trimmed_name := TRIM(p_name);
    IF v_trimmed_name IS NULL OR v_trimmed_name = '' THEN
        RAISE EXCEPTION 'Resource name cannot be empty.';
    END IF;

    IF p_resource_type NOT IN ('stylist', 'chair', 'room', 'equipment') THEN
        RAISE EXCEPTION 'Invalid resource_type: %. Allowed: stylist, chair, room, equipment.', p_resource_type;
    END IF;

    -- Tier 1 Lock: Shop
    SELECT * INTO v_shop FROM public.shops WHERE id = p_shop_id FOR UPDATE;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Shop % not found.', p_shop_id;
    END IF;

    -- Ownership guard
    IF v_shop.owner_id IS NULL OR v_shop.owner_id != v_caller_id THEN
        RAISE EXCEPTION 'Unauthorized: You do not own shop %.', p_shop_id;
    END IF;

    IF p_resource_id IS NOT NULL AND TRIM(p_resource_id) != '' THEN
        -- Tier 3 Lock: Existing Resource
        SELECT * INTO v_res
        FROM public.shop_resources
        WHERE id = TRIM(p_resource_id) AND shop_id = p_shop_id
        FOR UPDATE;

        IF NOT FOUND THEN
            RAISE EXCEPTION 'Resource % not found in shop %.', p_resource_id, p_shop_id;
        END IF;

        -- Safe deactivation guard: Prevent deactivating resource with active future bookings
        IF p_is_active = false AND v_res.is_active = true THEN
            IF EXISTS (
                SELECT 1 FROM public.booking_assigned_resources
                WHERE resource_id = v_res.id
                  AND allocation_status = 'active'
                  AND upper(allocated_range) > now()
            ) THEN
                RAISE EXCEPTION 'Cannot deactivate resource "%": Active future bookings are assigned to this resource. Please reassign or cancel those bookings before deactivating.', v_res.name;
            END IF;
        END IF;

        UPDATE public.shop_resources
        SET
            name = v_trimmed_name,
            resource_type = p_resource_type,
            is_active = COALESCE(p_is_active, true),
            updated_at = now()
        WHERE id = v_res.id
        RETURNING * INTO v_updated_res;
    ELSE
        -- Create new resource with unique name check
        IF EXISTS (
            SELECT 1 FROM public.shop_resources
            WHERE shop_id = p_shop_id AND lower(name) = lower(v_trimmed_name)
        ) THEN
            RAISE EXCEPTION 'A resource named "%" already exists in this shop.', v_trimmed_name;
        END IF;

        v_new_id := 'res_' || substr(md5(random()::text || clock_timestamp()::text), 1, 16);

        INSERT INTO public.shop_resources (
            id,
            shop_id,
            name,
            resource_type,
            is_active
        ) VALUES (
            v_new_id,
            p_shop_id,
            v_trimmed_name,
            p_resource_type,
            COALESCE(p_is_active, true)
        )
        RETURNING * INTO v_updated_res;
    END IF;

    RETURN to_jsonb(v_updated_res);
END;
$$;

-- ==============================================================================
-- 3. RESOURCE SERVICE QUALIFICATIONS RPC (Blocker 2)
-- ==============================================================================
-- Maps a resource to the catalog services they are qualified to perform.
-- Enforces safe qualification removal: Cannot remove qualification if active future bookings exist for that service.
CREATE OR REPLACE FUNCTION public.set_shop_resource_services(
    p_shop_id TEXT,
    p_resource_id TEXT,
    p_service_ids TEXT[]
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
    v_caller_id UUID;
    v_shop RECORD;
    v_res RECORD;
    v_service_id TEXT;
    v_count INT;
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

    IF v_shop.owner_id IS NULL OR v_shop.owner_id != v_caller_id THEN
        RAISE EXCEPTION 'Unauthorized: You do not own shop %.', p_shop_id;
    END IF;

    -- Tier 3 Lock: Resource
    SELECT * INTO v_res FROM public.shop_resources WHERE id = p_resource_id AND shop_id = p_shop_id FOR UPDATE;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Resource % not found in shop %.', p_resource_id, p_shop_id;
    END IF;

    -- Validate that all candidate services exist, are active, and belong to this shop
    IF p_service_ids IS NOT NULL AND array_length(p_service_ids, 1) > 0 THEN
        SELECT COUNT(*) INTO v_count
        FROM public.services
        WHERE id = ANY(p_service_ids) AND shop_id = p_shop_id AND is_active = true;

        IF v_count != array_length(p_service_ids, 1) THEN
            RAISE EXCEPTION 'One or more specified services do not exist, are inactive, or do not belong to shop %.', p_shop_id;
        END IF;
    END IF;

    -- Safe un-qualification guard: Cannot remove qualification if active future allocations exist for that service
    IF EXISTS (
        SELECT 1 FROM public.booking_assigned_resources bar
        WHERE bar.resource_id = p_resource_id
          AND bar.allocation_status = 'active'
          AND upper(bar.allocated_range) > now()
          AND (p_service_ids IS NULL OR bar.service_id != ALL(p_service_ids))
    ) THEN
        RAISE EXCEPTION 'Cannot remove service qualification: Active future bookings exist for services being removed from resource "%". Reassign those bookings first.', v_res.name;
    END IF;

    -- Delete removed service mappings
    IF p_service_ids IS NULL OR array_length(p_service_ids, 1) = 0 THEN
        DELETE FROM public.shop_resource_services WHERE resource_id = p_resource_id;
    ELSE
        DELETE FROM public.shop_resource_services
        WHERE resource_id = p_resource_id AND service_id != ALL(p_service_ids);

        -- Insert new qualifications
        FOREACH v_service_id IN ARRAY p_service_ids LOOP
            INSERT INTO public.shop_resource_services (shop_id, resource_id, service_id)
            VALUES (p_shop_id, p_resource_id, v_service_id)
            ON CONFLICT (resource_id, service_id) DO NOTHING;
        END LOOP;
    END IF;

    RETURN (
        SELECT jsonb_agg(jsonb_build_object('resource_id', srs.resource_id, 'service_id', srs.service_id, 'service_name', s.name))
        FROM public.shop_resource_services srs
        JOIN public.services s ON s.id = srs.service_id
        WHERE srs.resource_id = p_resource_id
    );
END;
$$;

-- ==============================================================================
-- 4. SHOP OPERATING HOURS RPC (Blocker 2)
-- ==============================================================================
-- Configures regular weekly operating hours in shop-local time.
CREATE OR REPLACE FUNCTION public.set_shop_operating_hours(
    p_shop_id TEXT,
    p_hours JSONB -- Array of {day_of_week: 0..6, opening_time: 'HH:MM:SS', closing_time: 'HH:MM:SS', is_closed: boolean}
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
BEGIN
    v_caller_id := (SELECT auth.uid());
    IF v_caller_id IS NULL THEN
        RAISE EXCEPTION 'Authentication required.';
    END IF;

    IF p_hours IS NULL OR jsonb_typeof(p_hours) != 'array' THEN
        RAISE EXCEPTION 'p_hours must be a non-null JSON array.';
    END IF;

    -- Tier 1 Lock: Shop
    SELECT * INTO v_shop FROM public.shops WHERE id = p_shop_id FOR UPDATE;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Shop % not found.', p_shop_id;
    END IF;

    IF v_shop.owner_id IS NULL OR v_shop.owner_id != v_caller_id THEN
        RAISE EXCEPTION 'Unauthorized: You do not own shop %.', p_shop_id;
    END IF;

    FOR v_elem IN SELECT * FROM jsonb_array_elements(p_hours) LOOP
        v_day := (v_elem->>'day_of_week')::int;
        v_closed := COALESCE((v_elem->>'is_closed')::boolean, false);

        IF v_day IS NULL OR v_day NOT BETWEEN 0 AND 6 THEN
            RAISE EXCEPTION 'Invalid day_of_week: %. Must be between 0 (Sunday) and 6 (Saturday).', v_day;
        END IF;

        IF v_closed THEN
            v_open := '00:00:00'::time;
            v_close := '00:00:00'::time;
        ELSE
            v_open := (v_elem->>'opening_time')::time;
            v_close := (v_elem->>'closing_time')::time;
            IF v_open IS NULL OR v_close IS NULL OR v_open >= v_close THEN
                RAISE EXCEPTION 'Invalid hours for day %: opening_time (%) must be strictly before closing_time (%).', v_day, v_open, v_close;
            END IF;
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

    RETURN (
        SELECT jsonb_agg(to_jsonb(soh) ORDER BY soh.day_of_week ASC)
        FROM public.shop_operating_hours soh
        WHERE soh.shop_id = p_shop_id
    );
END;
$$;

-- ==============================================================================
-- 5. RESOURCE SHIFTS RPC (Blocker 2)
-- ==============================================================================
-- Configures staff shifts per day of week in shop-local time.
CREATE OR REPLACE FUNCTION public.set_shop_resource_shifts(
    p_shop_id TEXT,
    p_resource_id TEXT,
    p_shifts JSONB -- Array of {day_of_week: 0..6, start_time: 'HH:MM:SS', end_time: 'HH:MM:SS'}
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
    v_caller_id UUID;
    v_shop RECORD;
    v_res RECORD;
    v_elem JSONB;
    v_day INT;
    v_start TIME;
    v_end TIME;
BEGIN
    v_caller_id := (SELECT auth.uid());
    IF v_caller_id IS NULL THEN
        RAISE EXCEPTION 'Authentication required.';
    END IF;

    IF p_shifts IS NULL OR jsonb_typeof(p_shifts) != 'array' THEN
        RAISE EXCEPTION 'p_shifts must be a non-null JSON array.';
    END IF;

    -- Tier 1 Lock: Shop
    SELECT * INTO v_shop FROM public.shops WHERE id = p_shop_id FOR UPDATE;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Shop % not found.', p_shop_id;
    END IF;

    IF v_shop.owner_id IS NULL OR v_shop.owner_id != v_caller_id THEN
        RAISE EXCEPTION 'Unauthorized: You do not own shop %.', p_shop_id;
    END IF;

    -- Tier 3 Lock: Resource
    SELECT * INTO v_res FROM public.shop_resources WHERE id = p_resource_id AND shop_id = p_shop_id FOR UPDATE;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Resource % not found in shop %.', p_resource_id, p_shop_id;
    END IF;

    -- Replace existing shifts
    DELETE FROM public.shop_resource_shifts WHERE resource_id = p_resource_id;

    FOR v_elem IN SELECT * FROM jsonb_array_elements(p_shifts) LOOP
        v_day := (v_elem->>'day_of_week')::int;
        v_start := (v_elem->>'start_time')::time;
        v_end := (v_elem->>'end_time')::time;

        IF v_day IS NULL OR v_day NOT BETWEEN 0 AND 6 THEN
            RAISE EXCEPTION 'Invalid shift day_of_week: %.', v_day;
        END IF;

        IF v_start IS NULL OR v_end IS NULL OR v_start >= v_end THEN
            RAISE EXCEPTION 'Invalid shift hours for day %: start_time (%) must be strictly before end_time (%).', v_day, v_start, v_end;
        END IF;

        INSERT INTO public.shop_resource_shifts (
            resource_id,
            shop_id,
            day_of_week,
            start_time,
            end_time
        ) VALUES (
            p_resource_id,
            p_shop_id,
            v_day,
            v_start,
            v_end
        );
    END LOOP;

    RETURN (
        SELECT jsonb_agg(to_jsonb(srs) ORDER BY srs.day_of_week ASC, srs.start_time ASC)
        FROM public.shop_resource_shifts srs
        WHERE srs.resource_id = p_resource_id
    );
END;
$$;

-- ==============================================================================
-- 6. SCHEDULE OVERRIDES RPC (Blocker 2)
-- ==============================================================================
-- Configures date-specific overrides (holidays, split hours, emergency closures).
CREATE OR REPLACE FUNCTION public.set_shop_schedule_override(
    p_shop_id TEXT,
    p_override_date DATE,
    p_is_closed BOOLEAN,
    p_opening_time TIME DEFAULT NULL,
    p_closing_time TIME DEFAULT NULL,
    p_reason TEXT DEFAULT NULL
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
    v_caller_id UUID;
    v_shop RECORD;
    v_result RECORD;
BEGIN
    v_caller_id := (SELECT auth.uid());
    IF v_caller_id IS NULL THEN
        RAISE EXCEPTION 'Authentication required.';
    END IF;

    IF p_override_date IS NULL THEN
        RAISE EXCEPTION 'override_date is required.';
    END IF;

    -- Tier 1 Lock: Shop
    SELECT * INTO v_shop FROM public.shops WHERE id = p_shop_id FOR UPDATE;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Shop % not found.', p_shop_id;
    END IF;

    IF v_shop.owner_id IS NULL OR v_shop.owner_id != v_caller_id THEN
        RAISE EXCEPTION 'Unauthorized: You do not own shop %.', p_shop_id;
    END IF;

    IF p_is_closed = false THEN
        IF p_opening_time IS NULL OR p_closing_time IS NULL OR p_opening_time >= p_closing_time THEN
            RAISE EXCEPTION 'Non-closed override requires opening_time to be strictly before closing_time.';
        END IF;
    END IF;

    INSERT INTO public.shop_schedule_overrides (
        shop_id,
        override_date,
        opening_time,
        closing_time,
        is_closed,
        reason,
        updated_at
    ) VALUES (
        p_shop_id,
        p_override_date,
        p_opening_time,
        p_closing_time,
        COALESCE(p_is_closed, true),
        p_reason,
        now()
    )
    ON CONFLICT (shop_id, override_date) DO UPDATE SET
        opening_time = EXCLUDED.opening_time,
        closing_time = EXCLUDED.closing_time,
        is_closed = EXCLUDED.is_closed,
        reason = EXCLUDED.reason,
        updated_at = now()
    RETURNING * INTO v_result;

    RETURN to_jsonb(v_result);
END;
$$;

-- Deletes a schedule override
CREATE OR REPLACE FUNCTION public.delete_shop_schedule_override(
    p_shop_id TEXT,
    p_override_date DATE
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
    v_caller_id UUID;
    v_shop RECORD;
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

    IF v_shop.owner_id IS NULL OR v_shop.owner_id != v_caller_id THEN
        RAISE EXCEPTION 'Unauthorized: You do not own shop %.', p_shop_id;
    END IF;

    DELETE FROM public.shop_schedule_overrides
    WHERE shop_id = p_shop_id AND override_date = p_override_date;

    RETURN jsonb_build_object('deleted', true, 'override_date', p_override_date);
END;
$$;

-- ==============================================================================
-- 7. GENUINELY READ-ONLY BACKFILL PREVIEW (Blocker 5)
-- ==============================================================================
-- Reports aggregate eligibility and quarantine reason counts without inserting,
-- updating, deleting, or exposing any customer personal data (zero PII).
CREATE OR REPLACE FUNCTION public.preview_scheduling_legacy_backfill()
RETURNS TABLE (
    category TEXT,
    booking_count INT
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
    v_caller_id UUID;
    v_rec RECORD;
    v_item_count INT;
    v_null_duration_count INT;
    v_matching_resource_count INT;
    v_item RECORD;
    v_resource RECORD;
    v_shop RECORD;
    v_cat TEXT;
BEGIN
    v_caller_id := (SELECT auth.uid());
    IF v_caller_id IS NULL OR NOT EXISTS (
        SELECT 1 FROM public.platform_admins WHERE user_id = v_caller_id
    ) THEN
        RAISE EXCEPTION 'Platform admin authorization required to view backfill preview.';
    END IF;

    -- Temporary table to hold classifications without writing to persistent database
    CREATE TEMPORARY TABLE IF NOT EXISTS _preview_results (
        category TEXT
    ) ON COMMIT DROP;

    DELETE FROM _preview_results;

    FOR v_rec IN
        SELECT b.*
        FROM public.bookings b
    LOOP
        SELECT * INTO v_shop FROM public.shops WHERE id = v_rec.shop_id;

        -- Check line items count
        SELECT
            COUNT(*),
            COUNT(*) FILTER (WHERE duration_minutes IS NULL)
        INTO v_item_count, v_null_duration_count
        FROM public.booking_service_items
        WHERE booking_id = v_rec.id;

        IF v_item_count = 0 THEN
            v_cat := 'NO_LINE_ITEMS';
        ELSIF v_item_count > 1 THEN
            v_cat := 'AMBIGUOUS_MULTI_SERVICE_SEQUENCE';
        ELSIF v_null_duration_count > 0 THEN
            v_cat := 'NULL_ITEM_DURATION';
        ELSIF v_rec.scheduled_time < now() THEN
            v_cat := 'PAST_HISTORICAL_RECORD';
        ELSIF v_rec.booking_status NOT IN ('pending', 'confirmed') OR v_rec.queue_status != 'notCheckedIn' THEN
            v_cat := 'INELIGIBLE_LIFECYCLE_STATUS';
        ELSIF NOT v_shop.timezone_confirmed THEN
            v_cat := 'UNCONFIRMED_SHOP_TIMEZONE';
        ELSE
            SELECT * INTO v_item FROM public.booking_service_items WHERE booking_id = v_rec.id LIMIT 1;
            IF v_item.duration_minutes != v_rec.service_duration_minutes THEN
                v_cat := 'DURATION_MISMATCH';
            ELSE
                SELECT COUNT(*) INTO v_matching_resource_count
                FROM public.shop_resources
                WHERE shop_id = v_rec.shop_id AND name = v_rec.stylist_name AND is_active = true;

                IF v_matching_resource_count = 0 THEN
                    v_cat := 'NO_ACTIVE_RESOURCE_MATCH';
                ELSIF v_matching_resource_count > 1 THEN
                    v_cat := 'MULTIPLE_RESOURCE_MATCHES';
                ELSE
                    SELECT * INTO v_resource FROM public.shop_resources
                    WHERE shop_id = v_rec.shop_id AND name = v_rec.stylist_name AND is_active = true;

                    IF NOT EXISTS (
                        SELECT 1 FROM public.shop_resource_services
                        WHERE resource_id = v_resource.id AND service_id = v_item.service_id
                    ) THEN
                        v_cat := 'RESOURCE_NOT_QUALIFIED_FOR_SERVICE';
                    ELSE
                        v_cat := 'ELIGIBLE_FOR_ALLOCATION';
                    END IF;
                END IF;
            END IF;
        END IF;

        INSERT INTO _preview_results VALUES (v_cat);
    END LOOP;

    RETURN QUERY
    SELECT r.category, count(*)::int
    FROM _preview_results r
    GROUP BY r.category
    ORDER BY count(*) DESC;
END;
$$;

-- ==============================================================================
-- 8. FUNCTION PRIVILEGE HARDENING
-- ==============================================================================
REVOKE ALL ON FUNCTION public.confirm_shop_timezone(TEXT, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.confirm_shop_timezone(TEXT, TEXT) TO authenticated;

REVOKE ALL ON FUNCTION public.configure_shop_resource(TEXT, TEXT, TEXT, TEXT, BOOLEAN) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.configure_shop_resource(TEXT, TEXT, TEXT, TEXT, BOOLEAN) TO authenticated;

REVOKE ALL ON FUNCTION public.set_shop_resource_services(TEXT, TEXT, TEXT[]) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.set_shop_resource_services(TEXT, TEXT, TEXT[]) TO authenticated;

REVOKE ALL ON FUNCTION public.set_shop_operating_hours(TEXT, JSONB) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.set_shop_operating_hours(TEXT, JSONB) TO authenticated;

REVOKE ALL ON FUNCTION public.set_shop_resource_shifts(TEXT, TEXT, JSONB) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.set_shop_resource_shifts(TEXT, TEXT, JSONB) TO authenticated;

REVOKE ALL ON FUNCTION public.set_shop_schedule_override(TEXT, DATE, BOOLEAN, TIME, TIME, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.set_shop_schedule_override(TEXT, DATE, BOOLEAN, TIME, TIME, TEXT) TO authenticated;

REVOKE ALL ON FUNCTION public.delete_shop_schedule_override(TEXT, DATE) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.delete_shop_schedule_override(TEXT, DATE) TO authenticated;

REVOKE ALL ON FUNCTION public.preview_scheduling_legacy_backfill() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.preview_scheduling_legacy_backfill() TO authenticated;
